// ============================================================================
// BEHAVIOR-BASED DELAY RULE
// ============================================================================
//
// Uses historical user behavior patterns to optimize reminder delivery timing.
//
// This rule analyzes when users typically respond well to reminders and
// suggests delays when current conditions suggest low engagement likelihood.
//
// FACTORS CONSIDERED:
// - Historical response rates by hour of day
// - Historical response rates by day of week
// - Device state (locked, DND, etc.)
// - Category-specific completion rates
//
// ============================================================================

import Foundation

/// Rule that delays reminders based on user behavior patterns.
///
/// This rule implements "smart" timing by analyzing historical user
/// behavior and predicting when users are most likely to engage with
/// reminders productively.
///
/// ## Behavior
/// - Delays low-engagement times to better times
/// - Respects device state (delays during DND)
/// - Uses category-specific patterns when available
///
/// ## Privacy
/// All analysis is performed locally using data stored on the device.
/// No behavioral data is transmitted externally.
public struct BehaviorBasedDelayRule: ReminderRule {
    
    // MARK: - ReminderRule Conformance
    
    public let name = "BehaviorBasedDelayRule"
    
    public let description = "Optimizes reminder delivery based on user behavior patterns"
    
    public let priority: RulePriority = .low
    
    // MARK: - Configuration
    
    /// Minimum engagement rate to consider a time "good"
    private let minimumEngagementThreshold: Double
    
    /// Minimum data points needed before making behavior-based decisions
    private let minimumDataPoints: Int
    
    /// Whether to consider device state in decisions
    private let considerDeviceState: Bool
    
    // MARK: - Initialization
    
    /// Creates a behavior-based delay rule
    /// - Parameters:
    ///   - minimumEngagementThreshold: Minimum engagement rate (default 0.4)
    ///   - minimumDataPoints: Data points needed (default 10)
    ///   - considerDeviceState: Whether to factor in device state
    public init(
        minimumEngagementThreshold: Double = 0.4,
        minimumDataPoints: Int = 10,
        considerDeviceState: Bool = true
    ) {
        self.minimumEngagementThreshold = minimumEngagementThreshold
        self.minimumDataPoints = minimumDataPoints
        self.considerDeviceState = considerDeviceState
    }
    
    // MARK: - Evaluation
    
    public func isApplicable(to reminder: Reminder) -> Bool {
        // Don't delay critical reminders based on behavior
        guard reminder.priority != .critical else { return false }
        
        // Only for active reminders
        return reminder.state.isActive
    }
    
    public func evaluate(reminder: Reminder, context: RuleContext) -> ReminderDecision? {
        let behavior = context.userBehavior
        
        // Check device state first
        if considerDeviceState {
            if let deviceDecision = evaluateDeviceState(context: context) {
                return deviceDecision
            }
        }
        
        // Need sufficient data to make behavior-based decisions
        let totalInteractions = behavior.totalCompleted + behavior.totalDismissed
        guard totalInteractions >= minimumDataPoints else {
            return nil // Not enough data
        }
        
        // Check if current hour is a good time based on history
        let currentHour = context.currentHour
        let hourlyRate = behavior.timePreference.hourlyResponseRates[currentHour] ?? 0.5
        
        if hourlyRate < minimumEngagementThreshold {
            // Current time has low engagement - find better time
            return suggestBetterTime(
                currentHour: currentHour,
                behavior: behavior,
                context: context,
                reminder: reminder
            )
        }
        
        // Check category-specific patterns
        if let category = reminder.category,
           let categoryRate = behavior.completionRate(for: category),
           categoryRate < 0.3 {
            // User rarely completes reminders in this category
            return ReminderDecision(
                action: .deescalate,
                reason: .lowEngagement,
                explanation: "You typically dismiss reminders in the '\(category)' category. Consider if this reminder is still relevant.",
                confidence: 0.6,
                contributingRules: [name]
            )
        }
        
        return nil // No behavior-based adjustment needed
    }
    
    // MARK: - Private Helpers
    
    /// Evaluates device state and returns a delay decision if needed
    private func evaluateDeviceState(context: RuleContext) -> ReminderDecision? {
        switch context.deviceState {
        case .doNotDisturb:
            // Calculate when DND might end (assume 1 hour if unknown)
            let suggestedTime = context.currentTime.addingTimeInterval(3600)
            return ReminderDecision.delay(
                until: suggestedTime,
                reason: .userBusy,
                explanation: "Do Not Disturb is enabled. This reminder will appear when you're available.",
                confidence: 0.85,
                contributingRules: [name]
            )
            
        case .locked:
            // Minor delay for locked devices
            let suggestedTime = context.currentTime.addingTimeInterval(300) // 5 minutes
            return ReminderDecision.delay(
                until: suggestedTime,
                reason: .userBusy,
                explanation: "Your device is locked. Delaying for a moment.",
                confidence: 0.6,
                contributingRules: [name]
            )
            
        default:
            return nil
        }
    }
    
    /// Finds a better time based on behavioral patterns
    private func suggestBetterTime(
        currentHour: Int,
        behavior: UserBehavior,
        context: RuleContext,
        reminder: Reminder
    ) -> ReminderDecision? {
        // Find the next hour with good engagement
        let preferredHours = behavior.timePreference.preferredHours
        
        guard !preferredHours.isEmpty else {
            return nil // No pattern data
        }
        
        // Find the next preferred hour after current time
        let nextGoodHour = preferredHours
            .filter { $0 > currentHour }
            .min() ?? preferredHours.min() // Wrap to next day if needed
        
        guard let targetHour = nextGoodHour else {
            return nil
        }
        
        // Calculate the target time
        var components = context.calendar.dateComponents(
            [.year, .month, .day],
            from: context.currentTime
        )
        components.hour = targetHour
        components.minute = 0
        
        var targetDate = context.calendar.date(from: components) ?? context.currentTime
        
        // If target is before current time, add a day
        if targetDate <= context.currentTime {
            targetDate = context.calendar.date(byAdding: .day, value: 1, to: targetDate) ?? targetDate
        }
        
        let currentRate = Int(behavior.timePreference.hourlyResponseRates[currentHour] ?? 0.5 * 100)
        let targetRate = Int(behavior.timePreference.hourlyResponseRates[targetHour] ?? 0.5 * 100)
        
        let formatter = DateFormatter()
        formatter.timeStyle = .short
        
        return ReminderDecision.delay(
            until: targetDate,
            reason: .behaviorPattern,
            explanation: "Based on your history, you're more likely to act on reminders at \(formatter.string(from: targetDate)) (\(targetRate)% engagement vs \(currentRate)% now).",
            confidence: 0.7,
            contributingRules: [name]
        )
    }
}
