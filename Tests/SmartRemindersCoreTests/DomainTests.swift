// ============================================================================
// SMART REMINDERS CORE TESTS
// ============================================================================
//
// Unit tests for the SmartRemindersCore module.
//
// TEST STRUCTURE:
// - ReminderTests: Core entity behavior
// - RulesEngineTests: Rule evaluation logic
// - UseCaseTests: Application flow testing
//
// ============================================================================

import XCTest
@testable import SmartRemindersCore

/// Tests for the Reminder entity and related value objects
final class ReminderTests: XCTestCase {
    
    // MARK: - Reminder Creation Tests
    
    func testReminderCreationWithMinimalData() {
        let reminder = Reminder(title: "Test reminder")
        
        XCTAssertEqual(reminder.title, "Test reminder")
        XCTAssertNil(reminder.notes)
        XCTAssertNil(reminder.triggerDate)
        XCTAssertNil(reminder.locationTrigger)
        XCTAssertEqual(reminder.priority, .normal)
        XCTAssertEqual(reminder.state, .pending)
    }
    
    func testReminderCreationWithFullData() {
        let triggerDate = Date().addingTimeInterval(3600)
        let location = LocationTrigger(
            coordinate: Coordinate(latitude: 37.7749, longitude: -122.4194),
            radiusMeters: 100,
            triggerType: .onEntry,
            name: "Office"
        )
        
        let reminder = Reminder(
            title: "Meeting reminder",
            notes: "Prepare presentation",
            category: "Work",
            tags: ["important", "meeting"],
            triggerDate: triggerDate,
            locationTrigger: location,
            priority: .high,
            recurrenceRule: .weekly
        )
        
        XCTAssertEqual(reminder.title, "Meeting reminder")
        XCTAssertEqual(reminder.notes, "Prepare presentation")
        XCTAssertEqual(reminder.category, "Work")
        XCTAssertTrue(reminder.tags.contains("important"))
        XCTAssertTrue(reminder.tags.contains("meeting"))
        XCTAssertEqual(reminder.triggerDate, triggerDate)
        XCTAssertNotNil(reminder.locationTrigger)
        XCTAssertEqual(reminder.priority, .high)
        XCTAssertTrue(reminder.isRecurring)
    }
    
    // MARK: - State Transition Tests
    
    func testReminderStateTransitions() {
        var reminder = Reminder(title: "Test")
        XCTAssertEqual(reminder.state, .pending)
        
        // Pending -> Triggered
        reminder = reminder.triggered()
        if case .triggered = reminder.state {
            // Success
        } else {
            XCTFail("Expected triggered state")
        }
        
        // Triggered -> Completed
        let completed = reminder.completed()
        if case .completed = completed.state {
            // Success
        } else {
            XCTFail("Expected completed state")
        }
        XCTAssertEqual(completed.completionCount, 1)
    }
    
    func testReminderSnoozing() {
        var reminder = Reminder(title: "Test")
        reminder = reminder.triggered()
        
        let snoozeUntil = Date().addingTimeInterval(900) // 15 minutes
        let snoozed = reminder.snoozed(until: snoozeUntil)
        
        if case .snoozed(let until, let count) = snoozed.state {
            XCTAssertEqual(until, snoozeUntil)
            XCTAssertEqual(count, 1)
        } else {
            XCTFail("Expected snoozed state")
        }
    }
    
    // MARK: - Property Mutation Tests
    
    func testReminderPropertyMutations() {
        let reminder = Reminder(title: "Original")
        
        let updated = reminder
            .withTitle("Updated")
            .withNotes("New notes")
            .withPriority(.critical)
            .addingTag("urgent")
        
        XCTAssertEqual(updated.title, "Updated")
        XCTAssertEqual(updated.notes, "New notes")
        XCTAssertEqual(updated.priority, .critical)
        XCTAssertTrue(updated.tags.contains("urgent"))
        
        // Original should be unchanged (immutability)
        XCTAssertEqual(reminder.title, "Original")
    }
    
    // MARK: - Recurrence Tests
    
    func testRecurringReminderNextOccurrence() {
        let now = Date()
        let reminder = Reminder(
            title: "Daily standup",
            triggerDate: now,
            recurrenceRule: .daily
        )
        
        let completed = reminder.completed()
        let next = completed.nextOccurrence()
        
        XCTAssertNotNil(next)
        XCTAssertNotEqual(next?.id, reminder.id) // New ID
        XCTAssertEqual(next?.title, reminder.title)
        XCTAssertGreaterThan(next?.triggerDate ?? now, now)
    }
}

/// Tests for the Coordinate value object
final class CoordinateTests: XCTestCase {
    
    func testCoordinateCreation() {
        let coord = Coordinate(latitude: 37.7749, longitude: -122.4194)
        
        XCTAssertEqual(coord.latitude, 37.7749)
        XCTAssertEqual(coord.longitude, -122.4194)
    }
    
    func testCoordinateClamping() {
        // Latitude should be clamped to -90...90
        let extreme = Coordinate(latitude: 100, longitude: 200)
        XCTAssertEqual(extreme.latitude, 90)
        XCTAssertEqual(extreme.longitude, 180)
    }
    
    func testCoordinateDistance() {
        // San Francisco
        let sf = Coordinate(latitude: 37.7749, longitude: -122.4194)
        // Los Angeles
        let la = Coordinate(latitude: 34.0522, longitude: -118.2437)
        
        let distance = sf.distance(to: la)
        
        // Distance should be approximately 559 km
        XCTAssertGreaterThan(distance, 550_000)
        XCTAssertLessThan(distance, 570_000)
    }
    
    func testCoordinateProximity() {
        let center = Coordinate(latitude: 37.7749, longitude: -122.4194)
        let nearby = Coordinate(latitude: 37.7750, longitude: -122.4195)
        let faraway = Coordinate(latitude: 38.0, longitude: -123.0)
        
        XCTAssertTrue(nearby.isWithin(radiusMeters: 100, of: center))
        XCTAssertFalse(faraway.isWithin(radiusMeters: 100, of: center))
    }
}

/// Tests for the Priority value object
final class PriorityTests: XCTestCase {
    
    func testPriorityComparison() {
        XCTAssertTrue(Priority.low < Priority.normal)
        XCTAssertTrue(Priority.normal < Priority.high)
        XCTAssertTrue(Priority.high < Priority.critical)
    }
    
    func testPriorityProperties() {
        XCTAssertFalse(Priority.low.isProminent)
        XCTAssertFalse(Priority.normal.isProminent)
        XCTAssertTrue(Priority.high.isProminent)
        XCTAssertTrue(Priority.critical.isProminent)
        
        XCTAssertTrue(Priority.critical.canInterruptDND)
        XCTAssertFalse(Priority.high.canInterruptDND)
    }
}

/// Tests for the TimeWindow value object
final class TimeWindowTests: XCTestCase {
    
    func testTimeWindowContains() {
        let businessHours = TimeWindow.businessHours // 9 AM - 5 PM
        
        XCTAssertTrue(businessHours.contains(hour: 12, minute: 0))
        XCTAssertTrue(businessHours.contains(hour: 9, minute: 0))
        XCTAssertFalse(businessHours.contains(hour: 17, minute: 0)) // End is exclusive
        XCTAssertFalse(businessHours.contains(hour: 8, minute: 59))
        XCTAssertFalse(businessHours.contains(hour: 20, minute: 0))
    }
    
    func testTimeWindowSpansMidnight() {
        let overnight = TimeWindow(startHour: 22, startMinute: 0, endHour: 6, endMinute: 0)
        
        XCTAssertTrue(overnight.spansMidnight)
        XCTAssertTrue(overnight.contains(hour: 23, minute: 0))
        XCTAssertTrue(overnight.contains(hour: 2, minute: 0))
        XCTAssertFalse(overnight.contains(hour: 12, minute: 0))
    }
}

/// Tests for the RecurrenceRule value object
final class RecurrenceRuleTests: XCTestCase {
    
    func testDailyRecurrence() {
        let rule = RecurrenceRule.daily
        let now = Date()
        
        let next = rule.nextOccurrence(after: now)
        
        XCTAssertNotNil(next)
        
        // Should be approximately 24 hours later
        let interval = next!.timeIntervalSince(now)
        XCTAssertEqual(interval, 86400, accuracy: 60) // Within 1 minute
    }
    
    func testWeekdayRecurrence() {
        let rule = RecurrenceRule.weekdays
        
        XCTAssertEqual(rule.displayDescription, "Weekdays")
    }
    
    func testRecurrenceEndCondition() {
        let endDate = Date().addingTimeInterval(86400 * 30) // 30 days
        let rule = RecurrenceRule(
            frequency: .daily,
            endCondition: .onDate(endDate)
        )
        
        // Next occurrence after end date should be nil
        let next = rule.nextOccurrence(after: endDate)
        XCTAssertNil(next)
    }
}
