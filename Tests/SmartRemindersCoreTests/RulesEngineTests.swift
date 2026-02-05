// ============================================================================
// RULES ENGINE TESTS
// ============================================================================
//
// Unit tests for the rules engine and individual rules.
//
// ============================================================================

import XCTest
@testable import SmartRemindersCore

/// Tests for the RulesEngine
final class RulesEngineTests: XCTestCase {
    
    var engine: RulesEngine!
    
    override func setUp() {
        super.setUp()
        engine = RulesEngine.withDefaultRules()
    }
    
    // MARK: - Basic Evaluation Tests
    
    func testEngineEvaluatesReminder() {
        let reminder = Reminder(
            title: "Test",
            triggerDate: Date().addingTimeInterval(-60) // 1 minute ago
        )
        
        let context = RuleContext.forTesting(at: Date())
        let decision = engine.evaluate(reminder: reminder, context: context)
        
        // Should trigger because it's past the trigger date
        XCTAssertEqual(decision.action, .trigger)
    }
    
    func testEngineFutureReminderNoAction() {
        let reminder = Reminder(
            title: "Future reminder",
            triggerDate: Date().addingTimeInterval(3600) // 1 hour from now
        )
        
        let context = RuleContext.forTesting(at: Date())
        let decision = engine.evaluate(reminder: reminder, context: context)
        
        // Should not trigger yet
        XCTAssertEqual(decision.action, .none)
    }
    
    func testEngineWithCustomRules() {
        // Create engine with only time-based rule
        let customEngine = RulesEngine.forTesting(rules: [
            TimeBasedTriggerRule()
        ])
        
        XCTAssertEqual(customEngine.ruleCount, 1)
        XCTAssertTrue(customEngine.ruleNames.contains("TimeBasedTriggerRule"))
    }
    
    // MARK: - Multiple Reminder Evaluation
    
    func testEngineEvaluatesMultipleReminders() {
        let reminders = [
            Reminder(title: "Past", triggerDate: Date().addingTimeInterval(-60)),
            Reminder(title: "Future", triggerDate: Date().addingTimeInterval(3600)),
            Reminder(title: "No trigger") // Location-only perhaps
        ]
        
        let context = RuleContext.forTesting(at: Date())
        let decisions = engine.evaluateAll(reminders: reminders, context: context)
        
        XCTAssertEqual(decisions.count, 3)
    }
    
    func testRemindersToTrigger() {
        let reminders = [
            Reminder(title: "Past", triggerDate: Date().addingTimeInterval(-60)),
            Reminder(title: "Also Past", triggerDate: Date().addingTimeInterval(-120)),
            Reminder(title: "Future", triggerDate: Date().addingTimeInterval(3600))
        ]
        
        let context = RuleContext.forTesting(at: Date())
        let toTrigger = engine.remindersToTrigger(from: reminders, context: context)
        
        XCTAssertEqual(toTrigger.count, 2)
    }
}

/// Tests for the TimeBasedTriggerRule
final class TimeBasedTriggerRuleTests: XCTestCase {
    
    var rule: TimeBasedTriggerRule!
    
    override func setUp() {
        super.setUp()
        rule = TimeBasedTriggerRule()
    }
    
    func testTriggersPastDueReminder() {
        let reminder = Reminder(
            title: "Test",
            triggerDate: Date().addingTimeInterval(-300) // 5 minutes ago
        )
        
        let context = RuleContext.forTesting(at: Date())
        let decision = rule.evaluate(reminder: reminder, context: context)
        
        XCTAssertNotNil(decision)
        XCTAssertEqual(decision?.action, .trigger)
        XCTAssertEqual(decision?.reason, .timeConditionMet)
    }
    
    func testDoesNotTriggerFutureReminder() {
        let reminder = Reminder(
            title: "Test",
            triggerDate: Date().addingTimeInterval(3600) // 1 hour from now
        )
        
        let context = RuleContext.forTesting(at: Date())
        let decision = rule.evaluate(reminder: reminder, context: context)
        
        XCTAssertNil(decision)
    }
    
    func testNotApplicableToCompletedReminder() {
        var reminder = Reminder(
            title: "Test",
            triggerDate: Date().addingTimeInterval(-300)
        )
        reminder = reminder.triggered().completed()
        
        XCTAssertFalse(rule.isApplicable(to: reminder))
    }
    
    func testHandlesSnoozedReminder() {
        var reminder = Reminder(
            title: "Test",
            triggerDate: Date().addingTimeInterval(-300)
        )
        
        // Snooze until 10 minutes ago
        reminder = reminder.triggered()
        reminder = reminder.snoozed(until: Date().addingTimeInterval(-600))
        
        let context = RuleContext.forTesting(at: Date())
        let decision = rule.evaluate(reminder: reminder, context: context)
        
        // Should trigger because snooze time has passed
        XCTAssertNotNil(decision)
        XCTAssertEqual(decision?.action, .trigger)
    }
}

/// Tests for the LocationBasedTriggerRule
final class LocationBasedTriggerRuleTests: XCTestCase {
    
    var rule: LocationBasedTriggerRule!
    let officeLocation = Coordinate(latitude: 37.7749, longitude: -122.4194)
    
    override func setUp() {
        super.setUp()
        rule = LocationBasedTriggerRule()
    }
    
    func testTriggersOnEntry() {
        let trigger = LocationTrigger(
            coordinate: officeLocation,
            radiusMeters: 100,
            triggerType: .onEntry,
            name: "Office"
        )
        
        let reminder = Reminder(
            title: "At office",
            locationTrigger: trigger
        )
        
        // User was far, now at office
        let farLocation = Coordinate(latitude: 37.8, longitude: -122.5)
        let context = RuleContext(
            currentTime: Date(),
            currentLocation: officeLocation,
            previousLocation: farLocation
        )
        
        let decision = rule.evaluate(reminder: reminder, context: context)
        
        XCTAssertNotNil(decision)
        XCTAssertEqual(decision?.action, .trigger)
        XCTAssertEqual(decision?.reason, .locationConditionMet)
    }
    
    func testDoesNotTriggerWithoutLocationData() {
        let trigger = LocationTrigger(
            coordinate: officeLocation,
            radiusMeters: 100,
            triggerType: .onEntry
        )
        
        let reminder = Reminder(
            title: "At office",
            locationTrigger: trigger
        )
        
        // No location data
        let context = RuleContext(currentTime: Date())
        let decision = rule.evaluate(reminder: reminder, context: context)
        
        XCTAssertNil(decision)
    }
    
    func testTriggersOnExit() {
        let trigger = LocationTrigger(
            coordinate: officeLocation,
            radiusMeters: 100,
            triggerType: .onExit,
            name: "Office"
        )
        
        let reminder = Reminder(
            title: "Leaving office",
            locationTrigger: trigger
        )
        
        // User was at office, now far
        let farLocation = Coordinate(latitude: 37.8, longitude: -122.5)
        let context = RuleContext(
            currentTime: Date(),
            currentLocation: farLocation,
            previousLocation: officeLocation
        )
        
        let decision = rule.evaluate(reminder: reminder, context: context)
        
        XCTAssertNotNil(decision)
        XCTAssertEqual(decision?.action, .trigger)
    }
}

/// Tests for the OverdueEscalationRule
final class OverdueEscalationRuleTests: XCTestCase {
    
    var rule: OverdueEscalationRule!
    
    override func setUp() {
        super.setUp()
        rule = OverdueEscalationRule(
            firstThresholdHours: 1,
            secondThresholdHours: 4,
            criticalThresholdHours: 24
        )
    }
    
    func testEscalatesAfterFirstThreshold() {
        let reminder = Reminder(
            title: "Test",
            triggerDate: Date().addingTimeInterval(-3700), // ~1 hour overdue
            priority: .normal
        )
        
        let context = RuleContext.forTesting(at: Date())
        let decision = rule.evaluate(reminder: reminder, context: context)
        
        XCTAssertNotNil(decision)
        XCTAssertEqual(decision?.action, .escalate)
        XCTAssertEqual(decision?.reason, .overdueEscalation)
    }
    
    func testDoesNotEscalateCriticalReminder() {
        let reminder = Reminder(
            title: "Test",
            triggerDate: Date().addingTimeInterval(-3600 * 25), // 25 hours overdue
            priority: .critical
        )
        
        // Should not be applicable
        XCTAssertFalse(rule.isApplicable(to: reminder))
    }
    
    func testDoesNotEscalateNotOverdue() {
        let reminder = Reminder(
            title: "Test",
            triggerDate: Date().addingTimeInterval(3600), // 1 hour in future
            priority: .normal
        )
        
        let context = RuleContext.forTesting(at: Date())
        let decision = rule.evaluate(reminder: reminder, context: context)
        
        XCTAssertNil(decision)
    }
}

/// Tests for the TimeWindowRule
final class TimeWindowRuleTests: XCTestCase {
    
    func testDelaysReminderOutsideWindow() {
        let rule = TimeWindowRule(useDefaultWindow: false)
        
        // Reminder with morning-only window
        let reminder = Reminder(
            title: "Morning task",
            triggerDate: Date(),
            allowedTimeWindow: TimeWindow.morning // 6 AM - 12 PM
        )
        
        // Create context at 3 PM
        var components = DateComponents()
        components.year = 2024
        components.month = 6
        components.day = 15
        components.hour = 15 // 3 PM
        components.minute = 0
        
        let calendar = Calendar.current
        let afternoonTime = calendar.date(from: components)!
        
        let context = RuleContext.forTesting(at: afternoonTime)
        let decision = rule.evaluate(reminder: reminder, context: context)
        
        XCTAssertNotNil(decision)
        XCTAssertEqual(decision?.action, .delay)
        XCTAssertEqual(decision?.reason, .outsidePreferredHours)
    }
    
    func testAllowsReminderInsideWindow() {
        let rule = TimeWindowRule(useDefaultWindow: false)
        
        let reminder = Reminder(
            title: "Morning task",
            triggerDate: Date(),
            allowedTimeWindow: TimeWindow.morning // 6 AM - 12 PM
        )
        
        // Create context at 9 AM
        var components = DateComponents()
        components.year = 2024
        components.month = 6
        components.day = 15
        components.hour = 9
        components.minute = 0
        
        let calendar = Calendar.current
        let morningTime = calendar.date(from: components)!
        
        let context = RuleContext.forTesting(at: morningTime)
        let decision = rule.evaluate(reminder: reminder, context: context)
        
        // No decision means allow other rules to proceed
        XCTAssertNil(decision)
    }
}

/// Tests for the ReminderDecision
final class ReminderDecisionTests: XCTestCase {
    
    func testTriggerDecisionFactory() {
        let decision = ReminderDecision.trigger(
            reason: .timeConditionMet,
            explanation: "Time to act!"
        )
        
        XCTAssertEqual(decision.action, .trigger)
        XCTAssertEqual(decision.reason, .timeConditionMet)
        XCTAssertEqual(decision.confidence, 1.0)
    }
    
    func testDelayDecisionFactory() {
        let delayUntil = Date().addingTimeInterval(3600)
        let decision = ReminderDecision.delay(
            until: delayUntil,
            reason: .userBusy,
            explanation: "You seem busy"
        )
        
        XCTAssertEqual(decision.action, .delay)
        XCTAssertEqual(decision.suggestedTime, delayUntil)
        XCTAssertEqual(decision.confidence, 0.8)
    }
    
    func testDecisionProperties() {
        let trigger = ReminderDecision.trigger(reason: .timeConditionMet, explanation: "")
        XCTAssertTrue(trigger.requiresAction)
        XCTAssertTrue(trigger.involvesUserNotification)
        
        let noAction = ReminderDecision.noAction()
        XCTAssertFalse(noAction.requiresAction)
    }
}

/// Tests for the RuleAggregator
final class RuleAggregatorTests: XCTestCase {
    
    func testHighestPriorityStrategy() {
        let aggregator = RuleAggregator(strategy: .highestPriority)
        
        // Create mock decisions with different priorities
        struct LowRule: ReminderRule {
            let name = "Low"
            let description = ""
            let priority: RulePriority = .low
            func evaluate(reminder: Reminder, context: RuleContext) -> ReminderDecision? { nil }
        }
        
        struct HighRule: ReminderRule {
            let name = "High"
            let description = ""
            let priority: RulePriority = .high
            func evaluate(reminder: Reminder, context: RuleContext) -> ReminderDecision? { nil }
        }
        
        let lowDecision = ReminderDecision.delay(
            until: Date(),
            reason: .userBusy,
            explanation: "Low priority delay"
        )
        
        let highDecision = ReminderDecision.trigger(
            reason: .timeConditionMet,
            explanation: "High priority trigger"
        )
        
        let decisions: [(rule: any ReminderRule, decision: ReminderDecision)] = [
            (LowRule(), lowDecision),
            (HighRule(), highDecision)
        ]
        
        let result = aggregator.aggregate(decisions)
        
        // High priority rule should win
        XCTAssertEqual(result?.action, .trigger)
    }
}
