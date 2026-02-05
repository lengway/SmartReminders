// ============================================================================
// TIME-BASED TRIGGER RULE
// ============================================================================
//
// Evaluates whether a reminder's time-based trigger condition is met.
//
// This is the most fundamental rule - it checks if the current time has
// reached or passed the reminder's scheduled trigger time.
//
// TRIGGER LOGIC:
// 1. If reminder has a trigger date AND current time >= trigger date
// 2. AND the reminder is in a triggerable state (pending or snoozed)
// 3. THEN recommend triggering the reminder
//
// ============================================================================

import Foundation

/// Rule that triggers reminders when their scheduled time has been reached.
///
/// This is the core time-based triggering logic. It fires when the current
/// time equals or exceeds the reminder's trigger date.
///
/// ## Behavior
/// - Returns `.trigger` if the time condition is met
/// - Returns `nil` if the reminder has no time trigger or time hasn't come
/// - Only applies to reminders in pending or snoozed states
public struct TimeBasedTriggerRule: ReminderRule {
    
    // MARK: - ReminderRule Conformance
    
    public let name = "TimeBasedTriggerRule"
    
    public let description = "Triggers reminders when their scheduled time is reached"
    
    public let priority: RulePriority = .high
    
    // MARK: - Configuration
    
    /// Grace period in seconds before considering a reminder "on time"
    /// Helps with slight timing variations in background execution
    private let gracePeriodSeconds: TimeInterval
    
    // MARK: - Initialization
    
    /// Creates a time-based trigger rule
    /// - Parameter gracePeriodSeconds: Buffer time for trigger evaluation (default 60 seconds)
    public init(gracePeriodSeconds: TimeInterval = 60) {
        self.gracePeriodSeconds = gracePeriodSeconds
    }
    
    // MARK: - Evaluation
    
    public func isApplicable(to reminder: Reminder) -> Bool {
        // Only applicable to time-based reminders in active states
        guard reminder.isTimeBased else { return false }
        
        switch reminder.state {
        case .pending:
            return true
        case .snoozed:
            return true // Snoozed reminders re-trigger at snooze time
        default:
            return false
        }
    }
    
    public func evaluate(reminder: Reminder, context: RuleContext) -> ReminderDecision? {
        // Handle snoozed reminders - check snooze end time
        if case .snoozed(let until, _) = reminder.state {
            if context.currentTime >= until {
                return ReminderDecision.trigger(
                    reason: .timeConditionMet,
                    explanation: "Your snoozed reminder is ready. Time to take action!",
                    confidence: 1.0,
                    contributingRules: [name]
                )
            }
            return nil // Snooze not yet expired
        }
        
        // Check the trigger date for pending reminders
        guard let triggerDate = reminder.triggerDate else {
            return nil
        }
        
        // Apply grace period - trigger slightly before exact time
        let effectiveTriggerTime = triggerDate.addingTimeInterval(-gracePeriodSeconds)
        
        guard context.currentTime >= effectiveTriggerTime else {
            return nil // Not time yet
        }
        
        // Determine how overdue the reminder is for the explanation
        let overdueInterval = context.currentTime.timeIntervalSince(triggerDate)
        let explanation = buildExplanation(
            for: reminder,
            overdueBy: overdueInterval
        )
        
        // Calculate confidence based on how close we are to the trigger time
        let confidence = calculateConfidence(
            triggerDate: triggerDate,
            currentTime: context.currentTime
        )
        
        return ReminderDecision.trigger(
            reason: .timeConditionMet,
            explanation: explanation,
            confidence: confidence,
            contributingRules: [name]
        )
    }
    
    // MARK: - Private Helpers
    
    /// Builds a human-readable explanation for the trigger
    private func buildExplanation(for reminder: Reminder, overdueBy interval: TimeInterval) -> String {
        if interval <= 0 {
            // Triggered at or before scheduled time
            return "It's time for your reminder: \(reminder.title)"
        } else if interval < 60 {
            return "Your reminder is ready now."
        } else if interval < 3600 {
            let minutes = Int(interval / 60)
            return "This reminder was scheduled \(minutes) minute\(minutes == 1 ? "" : "s") ago."
        } else if interval < 86400 {
            let hours = Int(interval / 3600)
            return "This reminder was scheduled \(hours) hour\(hours == 1 ? "" : "s") ago."
        } else {
            let days = Int(interval / 86400)
            return "This reminder is \(days) day\(days == 1 ? "" : "s") overdue."
        }
    }
    
    /// Calculates confidence based on timing accuracy
    private func calculateConfidence(triggerDate: Date, currentTime: Date) -> Double {
        let difference = abs(currentTime.timeIntervalSince(triggerDate))
        
        if difference <= 60 {
            return 1.0 // Within 1 minute - high confidence
        } else if difference <= 300 {
            return 0.95 // Within 5 minutes - very confident
        } else if difference <= 3600 {
            return 0.85 // Within 1 hour - confident
        } else {
            return 0.75 // Over 1 hour - still confident but noting delay
        }
    }
}
