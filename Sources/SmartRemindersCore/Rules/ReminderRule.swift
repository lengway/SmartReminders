// ============================================================================
// REMINDER RULE - PROTOCOL
// ============================================================================
//
// Defines the interface for all reminder rules in the system.
//
// DESIGN PATTERN: Strategy Pattern
// Each rule encapsulates a specific decision-making strategy. Rules can be
// composed, prioritized, and swapped without changing the evaluation logic.
//
// RULE CHARACTERISTICS:
// 1. SINGLE RESPONSIBILITY: Each rule addresses one concern
// 2. COMPOSABLE: Rules can be combined via RulesEngine
// 3. TESTABLE: Rules are pure functions of (Reminder, Context) -> Decision
// 4. EXPLAINABLE: Every rule provides human-readable explanations
//
// ============================================================================

import Foundation

/// Protocol defining the interface for all reminder rules.
///
/// Rules are the decision-making components of the SmartReminders system.
/// Each rule evaluates a reminder against the current context and produces
/// a decision about what action (if any) should be taken.
///
/// ## Implementing a Rule
/// ```swift
/// struct MyCustomRule: ReminderRule {
///     let name = "MyCustomRule"
///     let description = "Does something custom"
///     let priority: RulePriority = .normal
///
///     func evaluate(reminder: Reminder, context: RuleContext) -> ReminderDecision? {
///         // Return nil if this rule doesn't apply
///         // Return a ReminderDecision if it does
///     }
/// }
/// ```
///
/// ## Rule Priority
/// When multiple rules return decisions, higher-priority decisions take
/// precedence. Within the same priority, confidence levels break ties.
public protocol ReminderRule: Sendable {
    
    /// Unique identifier for this rule (used in logging and decision tracking)
    var name: String { get }
    
    /// Human-readable description of what this rule does
    var description: String { get }
    
    /// The priority level of decisions from this rule
    var priority: RulePriority { get }
    
    /// Evaluates the rule against a reminder and context
    /// - Parameters:
    ///   - reminder: The reminder to evaluate
    ///   - context: The current evaluation context
    /// - Returns: A decision if this rule applies, nil if it doesn't
    func evaluate(reminder: Reminder, context: RuleContext) -> ReminderDecision?
    
    /// Checks if this rule is applicable to the given reminder
    /// Used for early filtering before full evaluation
    /// - Parameter reminder: The reminder to check
    /// - Returns: true if this rule should be evaluated
    func isApplicable(to reminder: Reminder) -> Bool
}

// MARK: - Default Implementations

extension ReminderRule {
    
    /// Default implementation: all reminders are applicable
    public func isApplicable(to reminder: Reminder) -> Bool {
        true
    }
}

// MARK: - Rule Priority

/// Priority levels for rules, determining which decisions take precedence.
///
/// When multiple rules produce decisions, higher-priority rules win.
/// This allows critical rules (like overdue escalation) to override
/// convenience rules (like time preferences).
public enum RulePriority: Int, Sendable, Comparable, Codable {
    
    /// Lowest priority - convenience and optimization rules
    case low = 1
    
    /// Normal priority - standard behavior rules
    case normal = 2
    
    /// High priority - important business logic
    case high = 3
    
    /// Critical priority - safety and escalation rules
    case critical = 4
    
    public static func < (lhs: RulePriority, rhs: RulePriority) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}

// MARK: - Rule Result Aggregation

/// Utility for combining multiple rule decisions.
///
/// When multiple rules produce decisions, we need a strategy for
/// selecting the final action. This type provides that logic.
public struct RuleAggregator: Sendable {
    
    /// Strategies for combining rule decisions
    public enum Strategy: Sendable {
        /// Highest priority rule wins, ties broken by confidence
        case highestPriority
        /// Highest confidence decision wins, regardless of rule priority
        case highestConfidence
        /// First applicable rule wins (short-circuit evaluation)
        case firstMatch
        /// All trigger decisions must agree (unanimous)
        case unanimous
    }
    
    /// The aggregation strategy to use
    public let strategy: Strategy
    
    /// Creates an aggregator with the specified strategy
    public init(strategy: Strategy = .highestPriority) {
        self.strategy = strategy
    }
    
    /// Combines multiple decisions into a final decision
    /// - Parameters:
    ///   - decisions: Array of (rule, decision) tuples
    /// - Returns: The winning decision, or nil if no decisions
    public func aggregate(
        _ decisions: [(rule: any ReminderRule, decision: ReminderDecision)]
    ) -> ReminderDecision? {
        guard !decisions.isEmpty else { return nil }
        
        switch strategy {
        case .highestPriority:
            // Sort by rule priority (desc), then confidence (desc)
            return decisions
                .sorted { lhs, rhs in
                    if lhs.rule.priority != rhs.rule.priority {
                        return lhs.rule.priority > rhs.rule.priority
                    }
                    return lhs.decision.confidence > rhs.decision.confidence
                }
                .first?
                .decision
            
        case .highestConfidence:
            return decisions
                .max { $0.decision.confidence < $1.decision.confidence }?
                .decision
            
        case .firstMatch:
            return decisions.first?.decision
            
        case .unanimous:
            // All trigger decisions must have the same action
            let actions = Set(decisions.map { $0.decision.action })
            guard actions.count == 1 else {
                // Conflicting decisions - no action
                return ReminderDecision.noAction(
                    explanation: "Rules produced conflicting recommendations."
                )
            }
            // Return the highest confidence decision
            return decisions
                .max { $0.decision.confidence < $1.decision.confidence }?
                .decision
        }
    }
}
