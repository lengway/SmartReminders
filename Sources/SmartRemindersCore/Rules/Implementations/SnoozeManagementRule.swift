// ============================================================================
// SNOOZE MANAGEMENT RULE
// ============================================================================
//
// Manages reminders that have been snoozed multiple times.
//
// When users repeatedly snooze a reminder, it may indicate:
// - The reminder isn't relevant anymore
// - The timing isn't right
// - The user is procrastinating on something important
//
// This rule provides intelligent suggestions based on snooze patterns.
//
// ============================================================================

import Foundation

/// Rule that manages frequently-snoozed reminders with intelligent suggestions.
///
/// This rule analyzes snooze patterns and makes recommendations:
/// - After many snoozes: Suggest rescheduling or dismissing
/// - Based on snooze duration: Adjust future timing
/// - Pattern detection: Identify procrastination vs. bad timing
///
/// ## Behavior
/// - Counts total snoozes for the reminder
/// - Considers user's general snooze patterns
/// - Provides actionable suggestions
public struct SnoozeManagementRule: ReminderRule {
    
    // MARK: - ReminderRule Conformance
    
    public let name = "SnoozeManagementRule"
    
    public let description = "Manages frequently-snoozed reminders with intelligent suggestions"
    
    public let priority: RulePriority = .normal
    
    // MARK: - Configuration
    
    /// Number of snoozes before suggesting a reschedule
    private let rescheduleThreshold: Int
    
    /// Number of snoozes before suggesting dismissal
    private let dismissalThreshold: Int
    
    /// Whether to factor in user's general snooze behavior
    private let considerUserPatterns: Bool
    
    // MARK: - Initialization
    
    /// Creates a snooze management rule
    /// - Parameters:
    ///   - rescheduleThreshold: Snoozes before suggesting reschedule (default 3)
    ///   - dismissalThreshold: Snoozes before suggesting dismissal (default 5)
    ///   - considerUserPatterns: Whether to use general snooze patterns
    public init(
        rescheduleThreshold: Int = 3,
        dismissalThreshold: Int = 5,
        considerUserPatterns: Bool = true
    ) {
        self.rescheduleThreshold = rescheduleThreshold
        self.dismissalThreshold = dismissalThreshold
        self.considerUserPatterns = considerUserPatterns
    }
    
    // MARK: - Evaluation
    
    public func isApplicable(to reminder: Reminder) -> Bool {
        // Only applicable to snoozed reminders
        guard case .snoozed = reminder.state else {
            return false
        }
        return true
    }
    
    public func evaluate(reminder: Reminder, context: RuleContext) -> ReminderDecision? {
        guard case .snoozed(_, let snoozeCount) = reminder.state else {
            return nil
        }
        
        // Get user's typical snooze behavior for context
        let userIsFrequentSnoozer = context.userBehavior.isFrequentSnoozer
        let typicalMaxSnoozes = context.userBehavior.snoozePattern.maxSnoozesBeforeCompletion
        
        // Adjust thresholds for frequent snoozers
        let adjustedRescheduleThreshold = userIsFrequentSnoozer && considerUserPatterns
            ? rescheduleThreshold + 1
            : rescheduleThreshold
        
        let adjustedDismissalThreshold = userIsFrequentSnoozer && considerUserPatterns
            ? dismissalThreshold + 2
            : dismissalThreshold
        
        // Check thresholds
        if snoozeCount >= adjustedDismissalThreshold {
            return createDismissalSuggestion(
                reminder: reminder,
                snoozeCount: snoozeCount
            )
        }
        
        if snoozeCount >= adjustedRescheduleThreshold {
            return createRescheduleSuggestion(
                reminder: reminder,
                snoozeCount: snoozeCount,
                context: context
            )
        }
        
        // Check if this reminder has been snoozed more than user's typical max
        if considerUserPatterns && typicalMaxSnoozes > 0 && snoozeCount > typicalMaxSnoozes {
            return createPatternBasedSuggestion(
                reminder: reminder,
                snoozeCount: snoozeCount,
                typicalMax: typicalMaxSnoozes
            )
        }
        
        return nil
    }
    
    // MARK: - Private Helpers
    
    /// Creates a suggestion to dismiss a frequently-snoozed reminder
    private func createDismissalSuggestion(
        reminder: Reminder,
        snoozeCount: Int
    ) -> ReminderDecision {
        ReminderDecision(
            action: .suggestReschedule,
            reason: .frequentlySnoozed,
            explanation: "You've snoozed '\(reminder.title)' \(snoozeCount) times. Is this reminder still relevant? Consider completing it, rescheduling for a better time, or dismissing it.",
            confidence: 0.75,
            contributingRules: [name],
            context: [
                "snoozeCount": String(snoozeCount),
                "suggestion": "dismiss_or_reschedule"
            ]
        )
    }
    
    /// Creates a suggestion to reschedule a multi-snoozed reminder
    private func createRescheduleSuggestion(
        reminder: Reminder,
        snoozeCount: Int,
        context: RuleContext
    ) -> ReminderDecision {
        // Calculate a suggested reschedule time based on user patterns
        let suggestedTime = calculateSuggestedRescheduleTime(context: context)
        
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        
        var explanation = "You've snoozed this reminder \(snoozeCount) times. "
        
        if let time = suggestedTime {
            explanation += "Based on your patterns, \(formatter.string(from: time)) might be a better time."
        } else {
            explanation += "Would you like to reschedule it for a better time?"
        }
        
        return ReminderDecision(
            action: .suggestReschedule,
            reason: .frequentlySnoozed,
            explanation: explanation,
            confidence: 0.7,
            suggestedTime: suggestedTime,
            contributingRules: [name],
            context: [
                "snoozeCount": String(snoozeCount),
                "suggestion": "reschedule"
            ]
        )
    }
    
    /// Creates a suggestion based on deviation from user's typical patterns
    private func createPatternBasedSuggestion(
        reminder: Reminder,
        snoozeCount: Int,
        typicalMax: Int
    ) -> ReminderDecision {
        ReminderDecision(
            action: .suggestReschedule,
            reason: .behaviorPattern,
            explanation: "You usually complete reminders after \(typicalMax) snooze\(typicalMax == 1 ? "" : "s"), but you've snoozed '\(reminder.title)' \(snoozeCount) times. Something might be blocking you from completing this task.",
            confidence: 0.65,
            contributingRules: [name],
            context: [
                "snoozeCount": String(snoozeCount),
                "typicalMax": String(typicalMax),
                "suggestion": "investigate"
            ]
        )
    }
    
    /// Calculates a suggested reschedule time based on user behavior
    private func calculateSuggestedRescheduleTime(context: RuleContext) -> Date? {
        let preferredHours = context.userBehavior.timePreference.preferredHours
        
        guard !preferredHours.isEmpty else {
            // No preference data - suggest tomorrow same time
            return context.calendar.date(byAdding: .day, value: 1, to: context.currentTime)
        }
        
        // Find the next preferred hour
        let currentHour = context.currentHour
        let nextGoodHour = preferredHours
            .filter { $0 > currentHour }
            .min() ?? preferredHours.min()!
        
        var components = context.calendar.dateComponents(
            [.year, .month, .day],
            from: context.currentTime
        )
        components.hour = nextGoodHour
        components.minute = 0
        
        var targetDate = context.calendar.date(from: components) ?? context.currentTime
        
        // If the target is today and soon, push to tomorrow
        if targetDate.timeIntervalSince(context.currentTime) < 3600 {
            targetDate = context.calendar.date(byAdding: .day, value: 1, to: targetDate) ?? targetDate
        }
        
        return targetDate
    }
}
