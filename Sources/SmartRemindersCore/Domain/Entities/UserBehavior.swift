// ============================================================================
// USER BEHAVIOR - ENTITY
// ============================================================================
//
// Tracks patterns in user behavior to enable smart reminder decisions.
//
// DESIGN PHILOSOPHY:
// This entity collects and analyzes user interaction patterns WITHOUT
// using machine learning. Instead, it uses simple statistical measures
// (averages, frequencies) to make decisions that feel "smart" to users.
//
// TRACKED BEHAVIORS:
// 1. Response times: How quickly users respond to reminders
// 2. Snooze patterns: How often and for how long users snooze
// 3. Completion rates: Likelihood of completing reminders
// 4. Time preferences: When users are most responsive
// 5. Location affinity: Places where users often complete tasks
//
// PRIVACY CONSIDERATIONS:
// All data is stored locally and used only for improving the user's
// own experience. No data is transmitted or shared.
//
// ============================================================================

import Foundation

/// Tracks and analyzes user behavior patterns for smart reminder decisions.
///
/// UserBehavior maintains historical data about how users interact with
/// reminders, enabling the rules engine to make personalized decisions
/// about timing, priority adjustments, and delivery strategies.
///
/// ## Tracked Metrics
/// - Average response time to notifications
/// - Snooze frequency and duration patterns
/// - Completion rates by category, time, and priority
/// - Preferred reminder times based on engagement
public struct UserBehavior: Sendable {
    
    // MARK: - Interaction Records
    
    /// Records a single interaction with a reminder
    public struct InteractionRecord: Sendable, Codable {
        /// When the reminder was triggered (notification shown)
        public let triggeredAt: Date
        /// When the user responded (nil if no response yet)
        public let respondedAt: Date?
        /// The action taken by the user
        public let action: InteractionAction
        /// The reminder's priority at the time
        public let priority: Priority
        /// The reminder's category (if any)
        public let category: String?
        /// Hour of day when triggered (0-23) for time pattern analysis
        public let hourOfDay: Int
        /// Day of week when triggered (1-7) for day pattern analysis
        public let dayOfWeek: Int
        
        /// Time between trigger and response (nil if no response)
        public var responseTime: TimeInterval? {
            guard let response = respondedAt else { return nil }
            return response.timeIntervalSince(triggeredAt)
        }
    }
    
    /// Types of actions users can take on reminders
    public enum InteractionAction: String, Sendable, Codable {
        case completed
        case snoozed
        case dismissed
        case ignored // No action taken within a time window
    }
    
    // MARK: - Snooze Pattern
    
    /// Records snooze behavior patterns
    public struct SnoozePattern: Sendable, Codable {
        /// Number of times user has snoozed reminders
        public var totalSnoozes: Int
        /// Total duration of all snoozes (for averaging)
        public var totalSnoozeDuration: TimeInterval
        /// Most commonly chosen snooze duration
        public var preferredDuration: TimeInterval
        /// Maximum snoozes before eventual completion
        public var maxSnoozesBeforeCompletion: Int
        
        /// Average snooze duration chosen by user
        public var averageSnoozeDuration: TimeInterval {
            guard totalSnoozes > 0 else { return 15 * 60 } // Default 15 min
            return totalSnoozeDuration / Double(totalSnoozes)
        }
    }
    
    // MARK: - Time Preference
    
    /// Records when users are most responsive
    public struct TimePreference: Sendable, Codable {
        /// Response rates by hour of day (0-23)
        /// Value is completion rate (0.0 to 1.0)
        public var hourlyResponseRates: [Int: Double]
        
        /// Response rates by day of week (1-7)
        public var dailyResponseRates: [Int: Double]
        
        /// Returns the best hours for sending reminders
        public var preferredHours: [Int] {
            hourlyResponseRates
                .filter { $0.value > 0.5 }
                .sorted { $0.value > $1.value }
                .map { $0.key }
        }
    }
    
    // MARK: - Properties
    
    /// Historical interaction records (limited to recent history)
    public private(set) var recentInteractions: [InteractionRecord]
    
    /// Aggregated snooze behavior patterns
    public private(set) var snoozePattern: SnoozePattern
    
    /// Time-based preference patterns
    public private(set) var timePreference: TimePreference
    
    /// Completion rates by category
    public private(set) var categoryCompletionRates: [String: Double]
    
    /// Number of reminders completed overall
    public private(set) var totalCompleted: Int
    
    /// Number of reminders dismissed without completion
    public private(set) var totalDismissed: Int
    
    /// Maximum interactions to keep in history
    private let maxHistorySize: Int
    
    // MARK: - Initialization
    
    /// Creates a new UserBehavior tracker with empty history
    public init(maxHistorySize: Int = 1000) {
        self.recentInteractions = []
        self.snoozePattern = SnoozePattern(
            totalSnoozes: 0,
            totalSnoozeDuration: 0,
            preferredDuration: 15 * 60, // Default 15 minutes
            maxSnoozesBeforeCompletion: 0
        )
        self.timePreference = TimePreference(
            hourlyResponseRates: [:],
            dailyResponseRates: [:]
        )
        self.categoryCompletionRates = [:]
        self.totalCompleted = 0
        self.totalDismissed = 0
        self.maxHistorySize = maxHistorySize
    }
    
    // MARK: - Recording Interactions
    
    /// Records a new interaction with a reminder
    /// - Parameters:
    ///   - reminder: The reminder that was interacted with
    ///   - action: The action taken by the user
    ///   - triggeredAt: When the reminder was triggered
    ///   - respondedAt: When the user responded (nil for ignored)
    /// - Returns: Updated UserBehavior with the new interaction recorded
    public func recordingInteraction(
        reminder: Reminder,
        action: InteractionAction,
        triggeredAt: Date,
        respondedAt: Date?,
        calendar: Calendar = .current
    ) -> UserBehavior {
        let record = InteractionRecord(
            triggeredAt: triggeredAt,
            respondedAt: respondedAt,
            action: action,
            priority: reminder.priority,
            category: reminder.category,
            hourOfDay: calendar.component(.hour, from: triggeredAt),
            dayOfWeek: calendar.component(.weekday, from: triggeredAt)
        )
        
        var updated = self
        updated.recentInteractions.append(record)
        
        // Trim history if too large
        if updated.recentInteractions.count > maxHistorySize {
            updated.recentInteractions.removeFirst(
                updated.recentInteractions.count - maxHistorySize
            )
        }
        
        // Update aggregates
        switch action {
        case .completed:
            updated.totalCompleted += 1
            updated = updated.updatingTimePreferences(for: record, wasSuccessful: true)
            updated = updated.updatingCategoryRate(for: reminder.category, wasCompleted: true)
            
        case .snoozed:
            // Snooze patterns updated separately via recordSnooze
            break
            
        case .dismissed:
            updated.totalDismissed += 1
            updated = updated.updatingCategoryRate(for: reminder.category, wasCompleted: false)
            
        case .ignored:
            updated = updated.updatingTimePreferences(for: record, wasSuccessful: false)
        }
        
        return updated
    }
    
    /// Records a snooze action with duration
    /// - Parameters:
    ///   - duration: How long the user chose to snooze
    ///   - snoozeCountForReminder: How many times this specific reminder was snoozed
    /// - Returns: Updated UserBehavior with snooze patterns updated
    public func recordingSnooze(
        duration: TimeInterval,
        snoozeCountForReminder: Int
    ) -> UserBehavior {
        var updated = self
        updated.snoozePattern.totalSnoozes += 1
        updated.snoozePattern.totalSnoozeDuration += duration
        
        // Update preferred duration (simple moving towards common choice)
        let currentPreferred = updated.snoozePattern.preferredDuration
        updated.snoozePattern.preferredDuration = (currentPreferred + duration) / 2
        
        // Track max snoozes before completion
        if snoozeCountForReminder > updated.snoozePattern.maxSnoozesBeforeCompletion {
            updated.snoozePattern.maxSnoozesBeforeCompletion = snoozeCountForReminder
        }
        
        return updated
    }
    
    // MARK: - Private Helpers
    
    private func updatingTimePreferences(
        for record: InteractionRecord,
        wasSuccessful: Bool
    ) -> UserBehavior {
        var updated = self
        
        // Update hourly rate
        let hour = record.hourOfDay
        let currentHourlyRate = updated.timePreference.hourlyResponseRates[hour] ?? 0.5
        let adjustment = wasSuccessful ? 0.1 : -0.1
        updated.timePreference.hourlyResponseRates[hour] = max(0, min(1, currentHourlyRate + adjustment))
        
        // Update daily rate
        let day = record.dayOfWeek
        let currentDailyRate = updated.timePreference.dailyResponseRates[day] ?? 0.5
        updated.timePreference.dailyResponseRates[day] = max(0, min(1, currentDailyRate + adjustment))
        
        return updated
    }
    
    private func updatingCategoryRate(
        for category: String?,
        wasCompleted: Bool
    ) -> UserBehavior {
        guard let category = category else { return self }
        
        var updated = self
        let currentRate = updated.categoryCompletionRates[category] ?? 0.5
        let adjustment = wasCompleted ? 0.05 : -0.05
        updated.categoryCompletionRates[category] = max(0, min(1, currentRate + adjustment))
        
        return updated
    }
    
    // MARK: - Analysis Methods
    
    /// Returns the overall completion rate (completed / total finished)
    public var overallCompletionRate: Double {
        let total = totalCompleted + totalDismissed
        guard total > 0 else { return 0.5 } // No data, assume 50%
        return Double(totalCompleted) / Double(total)
    }
    
    /// Checks if the user tends to snooze reminders frequently
    public var isFrequentSnoozer: Bool {
        let totalInteractions = totalCompleted + totalDismissed
        guard totalInteractions > 10 else { return false } // Not enough data
        let snoozeRate = Double(snoozePattern.totalSnoozes) / Double(totalInteractions)
        return snoozeRate > 0.3 // More than 30% snooze rate
    }
    
    /// Returns the average response time in seconds
    public var averageResponseTime: TimeInterval? {
        let responseTimes = recentInteractions.compactMap { $0.responseTime }
        guard !responseTimes.isEmpty else { return nil }
        return responseTimes.reduce(0, +) / Double(responseTimes.count)
    }
    
    /// Checks if a given hour is a good time for reminders
    /// - Parameter hour: Hour of day (0-23)
    /// - Returns: true if the user is typically responsive at this hour
    public func isGoodHour(_ hour: Int) -> Bool {
        let rate = timePreference.hourlyResponseRates[hour] ?? 0.5
        return rate >= 0.5
    }
    
    /// Returns the completion rate for a specific category
    /// - Parameter category: The category to check
    /// - Returns: Completion rate (0.0 to 1.0) or nil if no data
    public func completionRate(for category: String) -> Double? {
        categoryCompletionRates[category]
    }
}

// MARK: - Codable

extension UserBehavior: Codable {
    // Uses default synthesis - all properties are Codable
}
