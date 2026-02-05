// ============================================================================
// TIME WINDOW RULE
// ============================================================================
//
// Ensures reminders only trigger during their allowed time windows.
//
// This rule acts as a FILTER on other trigger decisions. If a reminder
// has an allowed time window and the current time is outside that window,
// this rule recommends delaying until the window opens.
//
// USE CASES:
// - "Don't notify me before 9 AM"
// - "Only remind me during work hours"
// - "Evening reminders only"
//
// ============================================================================

import Foundation

/// Rule that respects reminder time windows and delays triggers outside them.
///
/// When a reminder has an allowed time window, this rule checks if the
/// current time falls within that window. If not, it recommends delaying
/// until the window opens.
///
/// ## Behavior
/// - If no time window: Returns `nil` (doesn't interfere)
/// - If inside window: Returns `nil` (allows other rules to proceed)
/// - If outside window: Returns `.delay` with suggested time
public struct TimeWindowRule: ReminderRule {
    
    // MARK: - ReminderRule Conformance
    
    public let name = "TimeWindowRule"
    
    public let description = "Ensures reminders trigger only during their allowed time windows"
    
    public let priority: RulePriority = .normal
    
    // MARK: - Configuration
    
    /// Whether to use global default window when reminder has none
    private let useDefaultWindow: Bool
    
    /// The default window to apply if enabled
    private let defaultWindow: TimeWindow?
    
    // MARK: - Initialization
    
    /// Creates a time window rule
    /// - Parameters:
    ///   - useDefaultWindow: Whether to apply a default window
    ///   - defaultWindow: The default window (defaults to waking hours 7AM-10PM)
    public init(
        useDefaultWindow: Bool = false,
        defaultWindow: TimeWindow? = .wakingHours
    ) {
        self.useDefaultWindow = useDefaultWindow
        self.defaultWindow = useDefaultWindow ? defaultWindow : nil
    }
    
    // MARK: - Evaluation
    
    public func isApplicable(to reminder: Reminder) -> Bool {
        // Applicable if reminder has a time window, or if we're using defaults
        reminder.allowedTimeWindow != nil || useDefaultWindow
    }
    
    public func evaluate(reminder: Reminder, context: RuleContext) -> ReminderDecision? {
        // Get the applicable window
        let window = reminder.allowedTimeWindow ?? defaultWindow
        
        guard let timeWindow = window else {
            return nil // No window constraint
        }
        
        // Check if current time is within the window
        if timeWindow.contains(date: context.currentTime, calendar: context.calendar) {
            return nil // Inside window - allow other rules to proceed
        }
        
        // Outside window - calculate when to delay until
        let nextValidTime = timeWindow.nextValidTime(
            after: context.currentTime,
            calendar: context.calendar
        )
        
        let explanation = buildExplanation(
            window: timeWindow,
            nextTime: nextValidTime,
            context: context
        )
        
        return ReminderDecision.delay(
            until: nextValidTime,
            reason: .outsidePreferredHours,
            explanation: explanation,
            confidence: 0.9,
            contributingRules: [name]
        )
    }
    
    // MARK: - Private Helpers
    
    /// Builds a human-readable explanation for the delay
    private func buildExplanation(
        window: TimeWindow,
        nextTime: Date,
        context: RuleContext
    ) -> String {
        let formatter = DateFormatter()
        formatter.timeStyle = .short
        
        let windowStart = "\(String(format: "%02d:%02d", window.startHour, window.startMinute))"
        let nextTimeStr = formatter.string(from: nextTime)
        
        let currentHour = context.currentHour
        
        if currentHour < window.startHour {
            return "This reminder is scheduled for after \(windowStart). It will appear at \(nextTimeStr)."
        } else if currentHour >= window.endHour {
            return "It's outside your reminder window. This will appear tomorrow at \(nextTimeStr)."
        } else {
            return "Delaying reminder until your preferred time window opens at \(nextTimeStr)."
        }
    }
}
