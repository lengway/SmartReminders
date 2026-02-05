// ============================================================================
// REMINDER DECISION - RULES ENGINE OUTPUT
// ============================================================================
//
// Represents the outcome of evaluating rules against a reminder.
//
// EXPLAINABILITY:
// A key feature of SmartReminders is that every decision can be explained
// to the user. This builds trust and allows users to understand and refine
// the system's behavior.
//
// The ReminderDecision includes:
// 1. WHAT: The recommended action
// 2. WHY: Human-readable explanation
// 3. CONFIDENCE: How certain the system is
// 4. ALTERNATIVES: Other possible actions considered
//
// ============================================================================

import Foundation

/// The type of action recommended by the rules engine.
///
/// Each action type represents a distinct behavior that can be
/// triggered in response to reminder evaluation.
public enum ReminderAction: String, Sendable, Codable, CaseIterable {
    
    /// Trigger the reminder immediately (show notification)
    case trigger
    
    /// Delay the reminder to a better time
    case delay
    
    /// Snooze the reminder for a period
    case snooze
    
    /// Suggest a time adjustment to the user
    case suggestReschedule
    
    /// Escalate the reminder priority
    case escalate
    
    /// De-escalate the reminder priority
    case deescalate
    
    /// Suppress the reminder (user likely doesn't need it)
    case suppress
    
    /// No action needed - reminder should continue as-is
    case none
}

/// The output of the rules engine after evaluating a reminder.
///
/// ReminderDecision encapsulates what action should be taken, why,
/// and with what confidence level. It also tracks which rules
/// contributed to the decision for transparency.
///
/// ## Explainability
/// Every decision includes a human-readable explanation that can be
/// shown to users. This helps build trust and allows users to understand
/// the system's behavior.
///
/// ## Example
/// ```swift
/// let decision = ReminderDecision(
///     action: .delay,
///     reason: .userBusy,
///     explanation: "You usually don't respond to reminders during meetings. This will be delivered after your calendar event ends.",
///     confidence: 0.85,
///     suggestedTime: Calendar.current.date(byAdding: .hour, value: 1, to: Date())
/// )
/// ```
public struct ReminderDecision: Sendable {
    
    // MARK: - Decision Reason
    
    /// Categories of reasons for decisions
    public enum Reason: String, Sendable, Codable {
        /// Time-based trigger condition met
        case timeConditionMet
        /// Location-based trigger condition met
        case locationConditionMet
        /// Both time and location conditions met
        case allConditionsMet
        /// User appears to be busy (based on behavior patterns)
        case userBusy
        /// Current time is outside preferred hours
        case outsidePreferredHours
        /// User has been ignoring this type of reminder
        case lowEngagement
        /// Reminder has been snoozed multiple times
        case frequentlySnoozed
        /// Reminder is becoming overdue
        case approachingDeadline
        /// Reminder is significantly overdue
        case overdueEscalation
        /// Based on user's completion patterns
        case behaviorPattern
        /// User is at a relevant location
        case locationRelevance
        /// Default scheduled time
        case scheduledTime
        /// No conditions require action
        case noActionRequired
    }
    
    // MARK: - Properties
    
    /// The recommended action to take
    public let action: ReminderAction
    
    /// The primary reason for this decision
    public let reason: Reason
    
    /// Human-readable explanation for the user
    public let explanation: String
    
    /// Confidence level in this decision (0.0 to 1.0)
    /// Higher values indicate more certainty
    public let confidence: Double
    
    /// Suggested time for delayed/rescheduled reminders
    public let suggestedTime: Date?
    
    /// Names of rules that contributed to this decision
    public let contributingRules: [String]
    
    /// Additional context that influenced the decision
    public let context: [String: String]
    
    /// When this decision was made
    public let madeAt: Date
    
    // MARK: - Initialization
    
    /// Creates a new reminder decision
    /// - Parameters:
    ///   - action: The recommended action
    ///   - reason: The primary reason for the decision
    ///   - explanation: Human-readable explanation
    ///   - confidence: Confidence level (0.0 to 1.0, default 1.0)
    ///   - suggestedTime: Optional suggested time for delays
    ///   - contributingRules: Names of rules that contributed
    ///   - context: Additional context information
    public init(
        action: ReminderAction,
        reason: Reason,
        explanation: String,
        confidence: Double = 1.0,
        suggestedTime: Date? = nil,
        contributingRules: [String] = [],
        context: [String: String] = [:]
    ) {
        self.action = action
        self.reason = reason
        self.explanation = explanation
        self.confidence = max(0.0, min(1.0, confidence))
        self.suggestedTime = suggestedTime
        self.contributingRules = contributingRules
        self.context = context
        self.madeAt = Date()
    }
    
    // MARK: - Factory Methods
    
    /// Creates a decision to trigger the reminder immediately
    public static func trigger(
        reason: Reason,
        explanation: String,
        confidence: Double = 1.0,
        contributingRules: [String] = []
    ) -> ReminderDecision {
        ReminderDecision(
            action: .trigger,
            reason: reason,
            explanation: explanation,
            confidence: confidence,
            contributingRules: contributingRules
        )
    }
    
    /// Creates a decision to delay the reminder
    public static func delay(
        until: Date,
        reason: Reason,
        explanation: String,
        confidence: Double = 0.8,
        contributingRules: [String] = []
    ) -> ReminderDecision {
        ReminderDecision(
            action: .delay,
            reason: reason,
            explanation: explanation,
            confidence: confidence,
            suggestedTime: until,
            contributingRules: contributingRules
        )
    }
    
    /// Creates a decision to take no action
    public static func noAction(
        explanation: String = "No conditions require action at this time."
    ) -> ReminderDecision {
        ReminderDecision(
            action: .none,
            reason: .noActionRequired,
            explanation: explanation,
            confidence: 1.0
        )
    }
    
    /// Creates a decision to escalate priority
    public static func escalate(
        reason: Reason,
        explanation: String,
        confidence: Double = 0.7,
        contributingRules: [String] = []
    ) -> ReminderDecision {
        ReminderDecision(
            action: .escalate,
            reason: reason,
            explanation: explanation,
            confidence: confidence,
            contributingRules: contributingRules
        )
    }
}

// MARK: - Decision Evaluation

extension ReminderDecision {
    
    /// Whether this decision recommends taking some action
    public var requiresAction: Bool {
        action != .none
    }
    
    /// Whether this decision is high confidence (>= 0.8)
    public var isHighConfidence: Bool {
        confidence >= 0.8
    }
    
    /// Whether this decision involves showing something to the user
    public var involvesUserNotification: Bool {
        switch action {
        case .trigger, .escalate, .suggestReschedule:
            return true
        default:
            return false
        }
    }
    
    /// Returns a formatted explanation including confidence level
    public var detailedExplanation: String {
        let confidencePercent = Int(confidence * 100)
        return "\(explanation) (Confidence: \(confidencePercent)%)"
    }
}

// MARK: - Codable

extension ReminderDecision: Codable {
    // Uses default synthesis - all properties are Codable
}

// MARK: - Equatable

extension ReminderDecision: Equatable {
    public static func == (lhs: ReminderDecision, rhs: ReminderDecision) -> Bool {
        lhs.action == rhs.action &&
        lhs.reason == rhs.reason &&
        lhs.confidence == rhs.confidence
    }
}
