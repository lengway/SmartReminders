// ============================================================================
// USE CASE TESTS
// ============================================================================
//
// Unit tests for the application use cases.
// Uses mock implementations of services for isolated testing.
//
// ============================================================================

import XCTest
@testable import SmartRemindersCore

/// Tests for the CreateReminderUseCase
final class CreateReminderUseCaseTests: XCTestCase {
    
    var useCase: CreateReminderUseCase!
    var mockPersistence: MockPersistenceService!
    
    override func setUp() async throws {
        mockPersistence = MockPersistenceService()
        useCase = CreateReminderUseCase(persistenceService: mockPersistence)
    }
    
    func testCreatesReminderWithTime() async throws {
        let triggerDate = Date().addingTimeInterval(3600)
        
        let input = CreateReminderUseCase.Input(
            title: "Test Reminder",
            triggerDate: triggerDate,
            priority: .normal
        )
        
        let result = try await useCase.execute(input)
        
        XCTAssertEqual(result.reminder.title, "Test Reminder")
        XCTAssertEqual(result.reminder.triggerDate, triggerDate)
        XCTAssertEqual(result.reminder.priority, .normal)
        XCTAssertEqual(result.reminder.state, .pending)
        
        // Verify persistence was called
        let saved = await mockPersistence.fetchAll()
        XCTAssertEqual(saved.count, 1)
    }
    
    func testCreatesReminderWithLocation() async throws {
        let coordinate = Coordinate(latitude: 37.7749, longitude: -122.4194)
        let locationTrigger = LocationTrigger(
            coordinate: coordinate,
            radiusMeters: 100,
            triggerType: .onEntry,
            name: "Office"
        )
        
        let input = CreateReminderUseCase.Input(
            title: "At office",
            locationTrigger: locationTrigger,
            priority: .high
        )
        
        let result = try await useCase.execute(input)
        
        XCTAssertNotNil(result.reminder.locationTrigger)
        XCTAssertEqual(result.reminder.locationTrigger?.name, "Office")
        XCTAssertNil(result.reminder.triggerDate) // No time trigger
    }
    
    func testCreatesReminderWithRecurrence() async throws {
        let input = CreateReminderUseCase.Input(
            title: "Daily standup",
            triggerDate: Date(),
            recurrenceRule: .daily(interval: 1)
        )
        
        let result = try await useCase.execute(input)
        
        XCTAssertNotNil(result.reminder.recurrenceRule)
        XCTAssertTrue(result.reminder.isRecurring)
    }
    
    func testValidatesEmptyTitle() async {
        let input = CreateReminderUseCase.Input(
            title: "",
            triggerDate: Date()
        )
        
        do {
            _ = try await useCase.execute(input)
            XCTFail("Should have thrown validation error")
        } catch let error as CreateReminderUseCase.ValidationError {
            XCTAssertEqual(error, .emptyTitle)
        } catch {
            XCTFail("Wrong error type: \(error)")
        }
    }
    
    func testValidatesNoTrigger() async {
        let input = CreateReminderUseCase.Input(
            title: "No trigger",
            triggerDate: nil,
            locationTrigger: nil
        )
        
        do {
            _ = try await useCase.execute(input)
            XCTFail("Should have thrown validation error")
        } catch let error as CreateReminderUseCase.ValidationError {
            XCTAssertEqual(error, .noTriggerCondition)
        } catch {
            XCTFail("Wrong error type: \(error)")
        }
    }
    
    func testValidatesPastDate() async {
        let input = CreateReminderUseCase.Input(
            title: "Past reminder",
            triggerDate: Date().addingTimeInterval(-3600) // 1 hour ago
        )
        
        do {
            _ = try await useCase.execute(input)
            XCTFail("Should have thrown validation error")
        } catch let error as CreateReminderUseCase.ValidationError {
            XCTAssertEqual(error, .triggerDateInPast)
        } catch {
            XCTFail("Wrong error type: \(error)")
        }
    }
}

/// Tests for the CompleteReminderUseCase
final class CompleteReminderUseCaseTests: XCTestCase {
    
    var useCase: CompleteReminderUseCase!
    var mockPersistence: MockPersistenceService!
    var mockBehavior: MockBehaviorTracker!
    
    override func setUp() async throws {
        mockPersistence = MockPersistenceService()
        mockBehavior = MockBehaviorTracker()
        useCase = CompleteReminderUseCase(
            persistenceService: mockPersistence,
            behaviorTracker: mockBehavior
        )
    }
    
    func testCompletesReminder() async throws {
        // Create and save a triggered reminder
        var reminder = Reminder(title: "Test", triggerDate: Date())
        reminder = reminder.triggered()
        await mockPersistence.save(reminder)
        
        let input = CompleteReminderUseCase.Input(
            reminderId: reminder.id,
            completionNotes: "Done!"
        )
        
        let result = try await useCase.execute(input)
        
        XCTAssertEqual(result.completedReminder.state, .completed)
        XCTAssertNotNil(result.completedReminder.completedAt)
        
        // Verify persistence was updated
        let fetched = await mockPersistence.fetch(id: reminder.id)
        XCTAssertEqual(fetched?.state, .completed)
    }
    
    func testCompletesRecurringReminder() async throws {
        // Create recurring reminder
        var reminder = Reminder(
            title: "Daily task",
            triggerDate: Date(),
            recurrenceRule: .daily(interval: 1)
        )
        reminder = reminder.triggered()
        await mockPersistence.save(reminder)
        
        let input = CompleteReminderUseCase.Input(reminderId: reminder.id)
        let result = try await useCase.execute(input)
        
        XCTAssertEqual(result.completedReminder.state, .completed)
        XCTAssertNotNil(result.nextOccurrence)
        XCTAssertEqual(result.nextOccurrence?.state, .pending)
    }
    
    func testTracksResponseTime() async throws {
        var reminder = Reminder(title: "Test", triggerDate: Date())
        reminder = reminder.triggered()
        await mockPersistence.save(reminder)
        
        let input = CompleteReminderUseCase.Input(reminderId: reminder.id)
        _ = try await useCase.execute(input)
        
        // Verify behavior was tracked
        XCTAssertTrue(mockBehavior.responseTracked)
    }
    
    func testFailsForNonExistentReminder() async {
        let input = CompleteReminderUseCase.Input(
            reminderId: ReminderId()
        )
        
        do {
            _ = try await useCase.execute(input)
            XCTFail("Should have thrown error")
        } catch let error as CompleteReminderUseCase.CompletionError {
            XCTAssertEqual(error, .reminderNotFound)
        } catch {
            XCTFail("Wrong error type: \(error)")
        }
    }
    
    func testFailsForAlreadyCompleted() async {
        var reminder = Reminder(title: "Test", triggerDate: Date())
        reminder = reminder.triggered().completed()
        await mockPersistence.save(reminder)
        
        let input = CompleteReminderUseCase.Input(reminderId: reminder.id)
        
        do {
            _ = try await useCase.execute(input)
            XCTFail("Should have thrown error")
        } catch let error as CompleteReminderUseCase.CompletionError {
            XCTAssertEqual(error, .invalidState)
        } catch {
            XCTFail("Wrong error type: \(error)")
        }
    }
}

/// Tests for the SnoozeReminderUseCase
final class SnoozeReminderUseCaseTests: XCTestCase {
    
    var useCase: SnoozeReminderUseCase!
    var mockPersistence: MockPersistenceService!
    var mockBehavior: MockBehaviorTracker!
    
    override func setUp() async throws {
        mockPersistence = MockPersistenceService()
        mockBehavior = MockBehaviorTracker()
        useCase = SnoozeReminderUseCase(
            persistenceService: mockPersistence,
            behaviorTracker: mockBehavior
        )
    }
    
    func testSnoozesReminder() async throws {
        var reminder = Reminder(title: "Test", triggerDate: Date())
        reminder = reminder.triggered()
        await mockPersistence.save(reminder)
        
        let snoozeUntil = Date().addingTimeInterval(900) // 15 minutes
        let input = SnoozeReminderUseCase.Input(
            reminderId: reminder.id,
            snoozeUntil: snoozeUntil
        )
        
        let result = try await useCase.execute(input)
        
        XCTAssertEqual(result.snoozedReminder.state, .snoozed)
        XCTAssertEqual(result.snoozedReminder.snoozeCount, 1)
        XCTAssertEqual(result.snoozeUntil, snoozeUntil)
    }
    
    func testSnoozeWithDuration() async throws {
        var reminder = Reminder(title: "Test", triggerDate: Date())
        reminder = reminder.triggered()
        await mockPersistence.save(reminder)
        
        let input = SnoozeReminderUseCase.Input(
            reminderId: reminder.id,
            snoozeDuration: .fifteenMinutes
        )
        
        let result = try await useCase.execute(input)
        
        XCTAssertEqual(result.snoozedReminder.state, .snoozed)
        // Should be approximately 15 minutes from now
        let expectedTime = Date().addingTimeInterval(15 * 60)
        let timeDiff = abs(result.snoozeUntil.timeIntervalSince(expectedTime))
        XCTAssertLessThan(timeDiff, 5) // Within 5 seconds
    }
    
    func testTracksSnoozePattern() async throws {
        var reminder = Reminder(title: "Test", triggerDate: Date())
        reminder = reminder.triggered()
        await mockPersistence.save(reminder)
        
        let input = SnoozeReminderUseCase.Input(
            reminderId: reminder.id,
            snoozeDuration: .oneHour
        )
        
        _ = try await useCase.execute(input)
        
        XCTAssertTrue(mockBehavior.snoozeTracked)
    }
    
    func testFailsForCompletedReminder() async {
        var reminder = Reminder(title: "Test", triggerDate: Date())
        reminder = reminder.triggered().completed()
        await mockPersistence.save(reminder)
        
        let input = SnoozeReminderUseCase.Input(
            reminderId: reminder.id,
            snoozeDuration: .fifteenMinutes
        )
        
        do {
            _ = try await useCase.execute(input)
            XCTFail("Should have thrown error")
        } catch let error as SnoozeReminderUseCase.SnoozeError {
            XCTAssertEqual(error, .cannotSnooze)
        } catch {
            XCTFail("Wrong error type: \(error)")
        }
    }
}

/// Tests for the EvaluateRemindersUseCase
final class EvaluateRemindersUseCaseTests: XCTestCase {
    
    var useCase: EvaluateRemindersUseCase!
    var mockPersistence: MockPersistenceService!
    var mockNotification: MockNotificationService!
    var mockLocation: MockLocationService!
    
    override func setUp() async throws {
        mockPersistence = MockPersistenceService()
        mockNotification = MockNotificationService()
        mockLocation = MockLocationService()
        
        useCase = EvaluateRemindersUseCase(
            persistenceService: mockPersistence,
            notificationService: mockNotification,
            locationService: mockLocation,
            rulesEngine: RulesEngine.withDefaultRules()
        )
    }
    
    func testTriggersEligibleReminders() async throws {
        // Add a past-due reminder
        let reminder = Reminder(
            title: "Past due",
            triggerDate: Date().addingTimeInterval(-60) // 1 minute ago
        )
        await mockPersistence.save(reminder)
        
        let result = try await useCase.execute()
        
        XCTAssertEqual(result.triggeredCount, 1)
        XCTAssertEqual(result.triggered.count, 1)
        
        // Verify notification was scheduled
        XCTAssertEqual(mockNotification.scheduledNotifications.count, 1)
    }
    
    func testDoesNotTriggerFutureReminders() async throws {
        let reminder = Reminder(
            title: "Future",
            triggerDate: Date().addingTimeInterval(3600) // 1 hour from now
        )
        await mockPersistence.save(reminder)
        
        let result = try await useCase.execute()
        
        XCTAssertEqual(result.triggeredCount, 0)
        XCTAssertEqual(mockNotification.scheduledNotifications.count, 0)
    }
    
    func testEvaluatesMultipleReminders() async throws {
        // Add mix of reminders
        let past1 = Reminder(title: "Past 1", triggerDate: Date().addingTimeInterval(-120))
        let past2 = Reminder(title: "Past 2", triggerDate: Date().addingTimeInterval(-60))
        let future = Reminder(title: "Future", triggerDate: Date().addingTimeInterval(3600))
        
        await mockPersistence.save(past1)
        await mockPersistence.save(past2)
        await mockPersistence.save(future)
        
        let result = try await useCase.execute()
        
        XCTAssertEqual(result.triggeredCount, 2)
        XCTAssertEqual(result.evaluatedCount, 3)
    }
    
    func testUsesLocationContext() async throws {
        // Set up location-based reminder
        let coordinate = Coordinate(latitude: 37.7749, longitude: -122.4194)
        let trigger = LocationTrigger(
            coordinate: coordinate,
            radiusMeters: 100,
            triggerType: .onEntry
        )
        
        let reminder = Reminder(
            title: "At location",
            locationTrigger: trigger
        )
        await mockPersistence.save(reminder)
        
        // Mock that user arrived at location
        mockLocation.currentLocation = coordinate
        mockLocation.previousLocation = Coordinate(latitude: 38.0, longitude: -123.0)
        
        let result = try await useCase.execute()
        
        // Location-based reminder should trigger
        XCTAssertGreaterThanOrEqual(result.triggeredCount, 1)
    }
}

// MARK: - Mock Implementations for Testing

/// Mock behavior tracker for testing
final class MockBehaviorTracker: @unchecked Sendable {
    var responseTracked = false
    var snoozeTracked = false
    
    func trackResponse() {
        responseTracked = true
    }
    
    func trackSnooze() {
        snoozeTracked = true
    }
}

// MARK: - Test Utilities

extension RuleContext {
    /// Creates a test context with just the current time
    static func forTesting(at time: Date) -> RuleContext {
        RuleContext(currentTime: time)
    }
    
    /// Creates a test context with time and location
    static func forTesting(
        at time: Date,
        location: Coordinate?,
        previousLocation: Coordinate? = nil
    ) -> RuleContext {
        RuleContext(
            currentTime: time,
            currentLocation: location,
            previousLocation: previousLocation
        )
    }
}
