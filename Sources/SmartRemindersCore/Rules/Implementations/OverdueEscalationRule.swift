// ============================================================================
// OVERDUE ESCALATION RULE
// ============================================================================
//
// Escalates the priority of reminders that become significantly overdue.
//
// This rule ensures important reminders don't get lost. If a reminder has
// been pending past its trigger time for too long, this rule can:
// - Escalate its priority
// - Recommend more persistent notification
// - Add urgency to the explanation
//
// ============================================================================

import Foundation

/// Rule that escalates overdue reminders to ensure they get attention.
///
/// As reminders become more overdue, this rule increases their urgency
/// to help users catch up on missed items.
///
/// ## Escalation Thresholds
/// - 1+ hour overdue: Add urgency note
/// - 4+ hours overdue: Consider escalation to high priority
/// - 24+ hours overdue: Consider escalation to critical
///
/// ## Behavior
/// - Doesn't escalate already-critical reminders
/// - Considers original priority in escalation decisions
/// - Provides clear explanation of why escalation occurred
public struct OverdueEscalationRule: ReminderRule {
    
    // MARK: - ReminderRule Conformance
    
    public let name = "OverdueEscalationRule"
    
    public let description = "Escalates overdue reminders to ensure they receive attention"
    
    public let priority: RulePriority = .high
    
    // MARK: - Configuration
    
    /// Hours overdue before first escalation threshold
    private let firstThresholdHours: Double
    
    /// Hours overdue before second escalation threshold
    private let secondThresholdHours: Double
    
    /// Hours overdue before critical escalation
    private let criticalThresholdHours: Double
    
    /// Whether to escalate low-priority reminders
    private let escalateLowPriority: Bool
    
    // MARK: - Initialization
    
    /// Creates an overdue escalation rule
    /// - Parameters:
    ///   - firstThresholdHours: Hours until first escalation (default 1)
    ///   - secondThresholdHours: Hours until second escalation (default 4)
    ///   - criticalThresholdHours: Hours until critical escalation (default 24)
    ///   - escalateLowPriority: Whether to escalate low-priority items
    public init(
        firstThresholdHours: Double = 1.0,
        secondThresholdHours: Double = 4.0,
        criticalThresholdHours: Double = 24.0,
        escalateLowPriority: Bool = false
    ) {
        self.firstThresholdHours = firstThresholdHours
        self.secondThresholdHours = secondThresholdHours
        self.criticalThresholdHours = criticalThresholdHours
        self.escalateLowPriority = escalateLowPriority
    }
    
    // MARK: - Evaluation
    
    public func isApplicable(to reminder: Reminder) -> Bool {
        // Must be time-based and active
        guard reminder.isTimeBased, reminder.state.isActive else {
            return false
        }
        
        // Don't escalate already-critical reminders
        guard reminder.priority != .critical else {
            return false
        }
        
        // Optional: skip low-priority escalation
        if reminder.priority == .low && !escalateLowPriority {
            return false
        }
        
        return true
    }
    
    public func evaluate(reminder: Reminder, context: RuleContext) -> ReminderDecision? {
        guard let triggerDate = reminder.triggerDate else {
            return nil
        }
        
        // Calculate how overdue the reminder is
        let overdueInterval = context.currentTime.timeIntervalSince(triggerDate)
        
        // Not overdue yet
        guard overdueInterval > 0 else {
            return nil
        }
        
        let overdueHours = overdueInterval / 3600
        
        // Determine escalation level
        let (shouldEscalate, newPriority, explanation) = determineEscalation(
            currentPriority: reminder.priority,
            overdueHours: overdueHours,
            reminder: reminder
        )
        
        guard shouldEscalate else {
            return nil
        }
        
        let confidence = calculateConfidence(overdueHours: overdueHours)
        
        var decisionContext: [String: String] = [
            "overdueHours": String(format: "%.1f", overdueHours),
            "originalPriority": reminder.priority.description,
            "suggestedPriority": newPriority.description
        ]
        
        return ReminderDecision(
            action: .escalate,
            reason: .overdueEscalation,
            explanation: explanation,
            confidence: confidence,
            contributingRules: [name],
            context: decisionContext
        )
    }
    
    // MARK: - Private Helpers
    
    /// Determines if and how to escalate based on how overdue the reminder is
    private func determineEscalation(
        currentPriority: Priority,
        overdueHours: Double,
        reminder: Reminder
    ) -> (shouldEscalate: Bool, newPriority: Priority, explanation: String) {
        
        // Critical threshold - escalate to critical
        if overdueHours >= criticalThresholdHours && currentPriority < .critical {
            let days = Int(overdueHours / 24)
            return (
                true,
                .critical,
                "⚠️ This reminder is \(days) day\(days == 1 ? "" : "s") overdue: \(reminder.title). Escalating to critical priority."
            )
        }
        
        // Second threshold - escalate to high
        if overdueHours >= secondThresholdHours && currentPriority < .high {
            let hours = Int(overdueHours)
            return (
                true,
                .high,
                "This reminder has been waiting for \(hours) hours. Increasing priority to ensure you see it."
            )
        }
        
        // First threshold - add urgency note but don't change priority yet
        if overdueHours >= firstThresholdHours && currentPriority == .normal {
            return (
                true,
                .high,
                "This reminder is over an hour overdue. You might want to take care of it soon."
            )
        }
        
        return (false, currentPriority, "")
    }
    
    /// Calculates confidence based on how overdue the reminder is
    private func calculateConfidence(overdueHours: Double) -> Double {
        if overdueHours >= criticalThresholdHours {
            return 0.95 // Very confident this needs attention
        } else if overdueHours >= secondThresholdHours {
            return 0.85
        } else if overdueHours >= firstThresholdHours {
            return 0.7
        }
        return 0.5
    }
}
