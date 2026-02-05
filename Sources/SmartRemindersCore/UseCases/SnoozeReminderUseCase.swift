// ============================================================================
// SNOOZE REMINDER USE CASE
// ============================================================================
//
// Handles snoozing a reminder for later.
//
// RESPONSIBILITIES:
// 1. Update reminder state to snoozed
// 2. Reschedule notification for snooze time
// 3. Update Live Activity with new time
// 4. Record snooze in user behavior
// 5. Provide intelligent snooze duration suggestions
//
// ============================================================================

import Foundation

/// Predefined snooze duration options
public enum SnoozeDuration: Int, Sendable, CaseIterable {
    /// 5 minutes
    case fiveMinutes = 5
    /// 15 minutes
    case fifteenMinutes = 15
    /// 30 minutes
    case thirtyMinutes = 30
    /// 1 hour
    case oneHour = 60
    /// 2 hours
    case twoHours = 120
    /// 4 hours
    case fourHours = 240
    /// Tomorrow morning (9 AM)
    case tomorrowMorning = -1
    /// Custom (use snoozeUntil date instead)
    case custom = 0
    
    /// Minutes for this duration (or nil for special cases)
    public var minutes: Int? {
        if rawValue > 0 {
            return rawValue
        }
        return nil
    }
    
    /// Display name for this duration
    public var displayName: String {
        switch self {
        case .fiveMinutes: return "5 minutes"
        case .fifteenMinutes: return "15 minutes"
        case .thirtyMinutes: return "30 minutes"
        case .oneHour: return "1 hour"
        case .twoHours: return "2 hours"
        case .fourHours: return "4 hours"
        case .tomorrowMorning: return "Tomorrow morning"
        case .custom: return "Custom time"
        }
    }
}

/// Input for snoozing a reminder
public struct SnoozeReminderInput: Sendable {
    /// The reminder ID to snooze
    public let reminderId: ReminderId
    
    /// Predefined duration option
    public let duration: SnoozeDuration
    
    /// Custom snooze end time (used when duration is .custom)
    public let snoozeUntil: Date?
    
    /// Creates snooze input with a predefined duration
    public init(reminderId: ReminderId, duration: SnoozeDuration) {
        self.reminderId = reminderId
        self.duration = duration
        self.snoozeUntil = nil
    }
    
    /// Creates snooze input with a custom time
    public init(reminderId: ReminderId, snoozeUntil: Date) {
        self.reminderId = reminderId
        self.duration = .custom
        self.snoozeUntil = snoozeUntil
    }
}

/// Result of snoozing a reminder
public struct SnoozeReminderResult: Sendable {
    /// The snoozed reminder (with updated state)
    public let snoozedReminder: Reminder
    
    /// When the reminder will re-trigger
    public let snoozeUntil: Date
    
    /// Total number of times this reminder has been snoozed
    public let totalSnoozeCount: Int
    
    /// Suggested duration based on user patterns
    public let suggestedDuration: SnoozeDuration?
    
    /// Warning if reminder has been snoozed many times
    public let frequentSnoozeWarning: String?
}

/// Errors that can occur when snoozing
public enum SnoozeReminderError: Error, Sendable {
    /// Reminder was not found
    case reminderNotFound
    /// Reminder cannot be snoozed from its current state
    case invalidState(currentState: String)
    /// Snooze time is invalid
    case invalidSnoozeTime(reason: String)
    /// Maximum snooze count exceeded
    case maxSnoozesExceeded(limit: Int)
}

/// Use case for snoozing reminders.
///
/// This use case handles temporarily deferring a reminder, rescheduling
/// its notification, and tracking snooze patterns.
///
/// ## Example Usage
/// ```swift
/// // Snooze for 15 minutes
/// let result = try await snoozeUseCase.execute(
///     input: SnoozeReminderInput(
///         reminderId: reminder.id,
///         duration: .fifteenMinutes
///     )
/// )
///
/// // Snooze until a specific time
/// let customResult = try await snoozeUseCase.execute(
///     input: SnoozeReminderInput(
///         reminderId: reminder.id,
///         snoozeUntil: tomorrowAt9AM
///     )
/// )
/// ```
public final class SnoozeReminderUseCase: Sendable {
    
    // MARK: - Dependencies
    
    private let persistenceService: any PersistenceService
    private let notificationService: any NotificationService
    private let liveActivityService: any LiveActivityService
    
    // MARK: - Configuration
    
    /// Maximum times a reminder can be snoozed
    private let maxSnoozeCount: Int
    
    /// Warning threshold for snooze count
    private let snoozeWarningThreshold: Int
    
    // MARK: - Initialization
    
    /// Creates a new SnoozeReminderUseCase
    public init(
        persistenceService: any PersistenceService,
        notificationService: any NotificationService,
        liveActivityService: any LiveActivityService,
        maxSnoozeCount: Int = 10,
        snoozeWarningThreshold: Int = 3
    ) {
        self.persistenceService = persistenceService
        self.notificationService = notificationService
        self.liveActivityService = liveActivityService
        self.maxSnoozeCount = maxSnoozeCount
        self.snoozeWarningThreshold = snoozeWarningThreshold
    }
    
    // MARK: - Execution
    
    /// Executes the snooze reminder use case
    /// - Parameter input: The snooze input parameters
    /// - Returns: The result including the snoozed reminder
    /// - Throws: SnoozeReminderError if snooze fails
    public func execute(input: SnoozeReminderInput) async throws -> SnoozeReminderResult {
        let now = Date()
        
        // Step 1: Fetch the reminder
        guard let reminder = try await persistenceService.fetch(reminderId: input.reminderId) else {
            throw SnoozeReminderError.reminderNotFound
        }
        
        // Step 2: Calculate current snooze count
        let currentSnoozeCount = reminder.state.snoozeCount
        
        // Step 3: Check max snooze limit
        if currentSnoozeCount >= maxSnoozeCount {
            throw SnoozeReminderError.maxSnoozesExceeded(limit: maxSnoozeCount)
        }
        
        // Step 4: Calculate snooze end time
        let snoozeUntil = try calculateSnoozeEndTime(
            duration: input.duration,
            customTime: input.snoozeUntil,
            from: now
        )
        
        // Step 5: Validate state transition
        let newState = ReminderState.snoozed(until: snoozeUntil, count: currentSnoozeCount + 1)
        guard reminder.state.canTransition(to: newState) else {
            throw SnoozeReminderError.invalidState(
                currentState: reminder.state.displayName
            )
        }
        
        // Step 6: Update reminder state
        let snoozedReminder = reminder.snoozed(until: snoozeUntil, now: now)
        
        // Step 7: Cancel old notification and schedule new one
        await notificationService.cancel(identifier: reminder.id.stringValue)
        
        let content = NotificationContent(
            title: "⏰ \(reminder.title)",
            subtitle: "Snoozed reminder",
            body: reminder.notes ?? "Time to get back to this!",
            sound: reminder.priority.suggestedSoundBehavior,
            userInfo: ["reminderId": reminder.id.stringValue]
        )
        
        _ = await notificationService.schedule(
            content: content,
            at: snoozeUntil,
            identifier: reminder.id.stringValue
        )
        
        // Step 8: Update Live Activity
        let activityContent = LiveActivityContent(
            title: reminder.title,
            subtitle: "Snoozed until \(formatTime(snoozeUntil))",
            targetDate: snoozeUntil,
            priority: reminder.priority
        )
        
        _ = await liveActivityService.update(
            content: activityContent,
            identifier: reminder.id.stringValue
        )
        
        // Step 9: Record snooze in user behavior
        var behavior = try await persistenceService.fetchUserBehavior()
        let snoozeDuration = snoozeUntil.timeIntervalSince(now)
        behavior = behavior.recordingSnooze(
            duration: snoozeDuration,
            snoozeCountForReminder: currentSnoozeCount + 1
        )
        
        // Step 10: Save updates
        try await persistenceService.save(reminder: snoozedReminder)
        try await persistenceService.save(userBehavior: behavior)
        
        // Step 11: Calculate suggested duration and warning
        let suggestedDuration = calculateSuggestedDuration(behavior: behavior)
        let warning = generateWarningIfNeeded(
            snoozeCount: currentSnoozeCount + 1,
            reminderTitle: reminder.title
        )
        
        return SnoozeReminderResult(
            snoozedReminder: snoozedReminder,
            snoozeUntil: snoozeUntil,
            totalSnoozeCount: currentSnoozeCount + 1,
            suggestedDuration: suggestedDuration,
            frequentSnoozeWarning: warning
        )
    }
    
    // MARK: - Snooze Duration Suggestions
    
    /// Returns suggested snooze durations based on user patterns
    public func suggestedDurations(
        for reminderId: ReminderId
    ) async -> [SnoozeDuration] {
        let behavior = try? await persistenceService.fetchUserBehavior()
        
        // Start with common options
        var suggestions: [SnoozeDuration] = [
            .fifteenMinutes,
            .thirtyMinutes,
            .oneHour
        ]
        
        // If user has a preferred duration, prioritize it
        if let preferredMinutes = behavior?.snoozePattern.averageSnoozeDuration {
            let preferredInMinutes = preferredMinutes / 60
            
            if preferredInMinutes <= 7 {
                suggestions.insert(.fiveMinutes, at: 0)
            } else if preferredInMinutes <= 20 {
                suggestions.insert(.fifteenMinutes, at: 0)
            } else if preferredInMinutes <= 45 {
                suggestions.insert(.thirtyMinutes, at: 0)
            } else if preferredInMinutes <= 90 {
                suggestions.insert(.oneHour, at: 0)
            } else {
                suggestions.insert(.twoHours, at: 0)
            }
        }
        
        // Remove duplicates while preserving order
        var seen = Set<SnoozeDuration>()
        return suggestions.filter { seen.insert($0).inserted }
    }
    
    // MARK: - Private Helpers
    
    /// Calculates the snooze end time based on duration and current time
    private func calculateSnoozeEndTime(
        duration: SnoozeDuration,
        customTime: Date?,
        from now: Date
    ) throws -> Date {
        switch duration {
        case .custom:
            guard let customTime = customTime else {
                throw SnoozeReminderError.invalidSnoozeTime(
                    reason: "Custom time not provided"
                )
            }
            guard customTime > now else {
                throw SnoozeReminderError.invalidSnoozeTime(
                    reason: "Snooze time must be in the future"
                )
            }
            return customTime
            
        case .tomorrowMorning:
            var calendar = Calendar.current
            calendar.timeZone = TimeZone.current
            
            // Get tomorrow at 9 AM
            var components = calendar.dateComponents([.year, .month, .day], from: now)
            components.day! += 1
            components.hour = 9
            components.minute = 0
            components.second = 0
            
            guard let tomorrowMorning = calendar.date(from: components) else {
                throw SnoozeReminderError.invalidSnoozeTime(
                    reason: "Failed to calculate tomorrow morning"
                )
            }
            return tomorrowMorning
            
        default:
            guard let minutes = duration.minutes else {
                throw SnoozeReminderError.invalidSnoozeTime(
                    reason: "Invalid duration"
                )
            }
            return now.addingTimeInterval(TimeInterval(minutes * 60))
        }
    }
    
    /// Calculates suggested duration based on user behavior
    private func calculateSuggestedDuration(behavior: UserBehavior) -> SnoozeDuration? {
        let avgDuration = behavior.snoozePattern.averageSnoozeDuration
        let avgMinutes = avgDuration / 60
        
        // Find the closest predefined duration
        if avgMinutes <= 7 {
            return .fiveMinutes
        } else if avgMinutes <= 20 {
            return .fifteenMinutes
        } else if avgMinutes <= 45 {
            return .thirtyMinutes
        } else if avgMinutes <= 90 {
            return .oneHour
        } else if avgMinutes <= 180 {
            return .twoHours
        } else {
            return .fourHours
        }
    }
    
    /// Generates a warning message if reminder has been snoozed many times
    private func generateWarningIfNeeded(snoozeCount: Int, reminderTitle: String) -> String? {
        if snoozeCount >= snoozeWarningThreshold {
            if snoozeCount >= maxSnoozeCount - 1 {
                return "You've snoozed '\(reminderTitle)' \(snoozeCount) times. This is the last snooze allowed. Consider completing or rescheduling it."
            } else {
                return "You've snoozed '\(reminderTitle)' \(snoozeCount) times. Is there something blocking you from completing it?"
            }
        }
        return nil
    }
    
    /// Formats a time for display
    private func formatTime(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.timeStyle = .short
        formatter.dateStyle = .none
        return formatter.string(from: date)
    }
}
