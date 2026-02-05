// ============================================================================
// RULES ENGINE - ORCHESTRATOR
// ============================================================================
//
// The central coordinator for reminder rule evaluation.
//
// RESPONSIBILITIES:
// 1. Maintain the collection of active rules
// 2. Evaluate reminders against all applicable rules
// 3. Aggregate multiple decisions into a final recommendation
// 4. Track decision history for explainability
//
// ARCHITECTURE:
// The RulesEngine follows the Chain of Responsibility pattern combined with
// the Strategy pattern. Each rule is a strategy for making decisions, and
// the engine chains them together and selects the best outcome.
//
// ============================================================================

import Foundation

/// The central orchestrator for reminder rule evaluation.
///
/// RulesEngine manages a collection of rules and coordinates their
/// evaluation against reminders. It handles rule prioritization,
/// decision aggregation, and provides explainability support.
///
/// ## Usage
/// ```swift
/// // Create engine with default rules
/// let engine = RulesEngine.withDefaultRules()
///
/// // Evaluate a single reminder
/// let decision = engine.evaluate(reminder: myReminder, context: context)
///
/// // Evaluate multiple reminders
/// let decisions = engine.evaluateAll(reminders: myReminders, context: context)
/// ```
///
/// ## Thread Safety
/// RulesEngine is designed to be thread-safe. Rules are evaluated
/// synchronously, and the engine itself is immutable after construction.
public final class RulesEngine: @unchecked Sendable {
    
    // MARK: - Properties
    
    /// The collection of rules to evaluate
    private let rules: [any ReminderRule]
    
    /// The strategy for aggregating rule decisions
    private let aggregator: RuleAggregator
    
    /// Whether to include evaluation details in decisions
    public let includeEvaluationDetails: Bool
    
    // MARK: - Initialization
    
    /// Creates a rules engine with the specified rules
    /// - Parameters:
    ///   - rules: The rules to use for evaluation
    ///   - aggregationStrategy: How to combine multiple decisions
    ///   - includeEvaluationDetails: Whether to track contributing rules
    public init(
        rules: [any ReminderRule],
        aggregationStrategy: RuleAggregator.Strategy = .highestPriority,
        includeEvaluationDetails: Bool = true
    ) {
        self.rules = rules
        self.aggregator = RuleAggregator(strategy: aggregationStrategy)
        self.includeEvaluationDetails = includeEvaluationDetails
    }
    
    // MARK: - Factory Methods
    
    /// Creates a rules engine with the default set of rules
    ///
    /// The default rules cover:
    /// - Time-based triggering
    /// - Location-based triggering
    /// - Time window constraints
    /// - Behavior-based adjustments
    /// - Overdue escalation
    public static func withDefaultRules() -> RulesEngine {
        RulesEngine(rules: [
            TimeBasedTriggerRule(),
            LocationBasedTriggerRule(),
            TimeWindowRule(),
            BehaviorBasedDelayRule(),
            OverdueEscalationRule(),
            SnoozeManagementRule()
        ])
    }
    
    /// Creates a minimal rules engine for testing
    public static func forTesting(rules: [any ReminderRule]) -> RulesEngine {
        RulesEngine(
            rules: rules,
            aggregationStrategy: .highestPriority,
            includeEvaluationDetails: true
        )
    }
    
    // MARK: - Evaluation
    
    /// Evaluates a single reminder against all rules
    /// - Parameters:
    ///   - reminder: The reminder to evaluate
    ///   - context: The current evaluation context
    /// - Returns: The recommended decision, or a no-action decision if no rules apply
    public func evaluate(
        reminder: Reminder,
        context: RuleContext
    ) -> ReminderDecision {
        // Filter to applicable rules
        let applicableRules = rules.filter { $0.isApplicable(to: reminder) }
        
        // Evaluate each rule and collect decisions
        let decisions: [(rule: any ReminderRule, decision: ReminderDecision)] = applicableRules.compactMap { rule in
            guard let decision = rule.evaluate(reminder: reminder, context: context) else {
                return nil
            }
            return (rule, decision)
        }
        
        // No decisions means no action needed
        guard let aggregatedDecision = aggregator.aggregate(decisions) else {
            return ReminderDecision.noAction()
        }
        
        // Optionally enhance with evaluation details
        if includeEvaluationDetails {
            let contributingRules = decisions.map { $0.rule.name }
            return ReminderDecision(
                action: aggregatedDecision.action,
                reason: aggregatedDecision.reason,
                explanation: aggregatedDecision.explanation,
                confidence: aggregatedDecision.confidence,
                suggestedTime: aggregatedDecision.suggestedTime,
                contributingRules: contributingRules,
                context: aggregatedDecision.context
            )
        }
        
        return aggregatedDecision
    }
    
    /// Evaluates multiple reminders and returns decisions for each
    /// - Parameters:
    ///   - reminders: The reminders to evaluate
    ///   - context: The current evaluation context
    /// - Returns: Dictionary mapping reminder IDs to decisions
    public func evaluateAll(
        reminders: [Reminder],
        context: RuleContext
    ) -> [ReminderId: ReminderDecision] {
        var results: [ReminderId: ReminderDecision] = [:]
        
        for reminder in reminders {
            results[reminder.id] = evaluate(reminder: reminder, context: context)
        }
        
        return results
    }
    
    /// Returns reminders that should be triggered now
    /// - Parameters:
    ///   - reminders: The reminders to check
    ///   - context: The current evaluation context
    /// - Returns: Reminders with trigger decisions and their decisions
    public func remindersToTrigger(
        from reminders: [Reminder],
        context: RuleContext
    ) -> [(reminder: Reminder, decision: ReminderDecision)] {
        reminders.compactMap { reminder in
            let decision = evaluate(reminder: reminder, context: context)
            guard decision.action == .trigger else { return nil }
            return (reminder, decision)
        }
    }
    
    // MARK: - Rule Management
    
    /// Creates a new engine with an additional rule
    public func adding(rule: any ReminderRule) -> RulesEngine {
        RulesEngine(
            rules: rules + [rule],
            aggregationStrategy: aggregator.strategy,
            includeEvaluationDetails: includeEvaluationDetails
        )
    }
    
    /// Creates a new engine without the specified rule
    public func removing(ruleNamed name: String) -> RulesEngine {
        RulesEngine(
            rules: rules.filter { $0.name != name },
            aggregationStrategy: aggregator.strategy,
            includeEvaluationDetails: includeEvaluationDetails
        )
    }
    
    /// Returns the names of all registered rules
    public var ruleNames: [String] {
        rules.map { $0.name }
    }
    
    /// Returns the number of registered rules
    public var ruleCount: Int {
        rules.count
    }
}

// MARK: - Evaluation Result

/// Extended result from evaluation including debug information
public struct EvaluationResult: Sendable {
    
    /// The final decision
    public let decision: ReminderDecision
    
    /// All individual rule evaluations
    public let ruleEvaluations: [RuleEvaluation]
    
    /// Time taken to evaluate (for performance monitoring)
    public let evaluationDuration: TimeInterval
    
    /// Individual rule evaluation result
    public struct RuleEvaluation: Sendable {
        /// Name of the rule
        public let ruleName: String
        /// Whether the rule was applicable
        public let wasApplicable: Bool
        /// The decision produced (nil if not applicable or no decision)
        public let decision: ReminderDecision?
    }
}
