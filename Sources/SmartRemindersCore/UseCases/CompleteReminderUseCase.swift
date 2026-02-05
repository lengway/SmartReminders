// ============================================================================
// COMPLETE REMINDER USE CASE
// ============================================================================
//
// Handles marking a reminder as completed.
//
// RESPONSIBILITIES:
// 1. Update reminder state to completed
// 2. Cancel pending notifications
// 3. Stop geofence monitoring
// 4. End Live Activity
// 5. Record completion in user behavior
// 6. Create next occurrence (if recurring)
//
// ============================================================================

import Foundation

/// Result of completing a reminder
public struct CompleteReminderResult: Sendable {
    /// The completed reminder (with updated state)
    public let completedReminder: Reminder
    
    /// The next occurrence (for recurring reminders)
    public let nextOccurrence: Reminder?
    
    /// Updated user behavior data
    public let updatedBehavior: UserBehavior
    
    /// Time taken to complete (from trigger to completion)
    public let responseTime: TimeInterval?
}

/// Errors that can occur when completing a reminder
public enum CompleteReminderError: Error, Sendable {
    /// Reminder was not found
    case reminderNotFound
    /// Reminder cannot be completed from its current state
    case invalidState(currentState: String)
    /// Persistence operation failed
    case persistenceFailed(reason: String)
}

/// Use case for completing reminders.
///
/// This use case handles the complete flow when a user marks a reminder
/// as done, including cleanup and creating the next occurrence for
/// recurring reminders.
///
/// ## Example Usage
/// ```swift
/// let result = try await completeUseCase.execute(reminderId: reminder.id)
/// print("Completed: \(result.completedReminder.title)")
/// if let next = result.nextOccurrence {
///     print("Next occurrence: \(next.triggerDate!)")
/// }
/// ```
public final class CompleteReminderUseCase: Sendable {
    
    // MARK: - Dependencies
    
    private let persistenceService: any PersistenceService
    private let notificationService: any NotificationService
    private let locationService: any LocationService
    private let liveActivityService: any LiveActivityService
    
    // MARK: - Initialization
    
    /// Creates a new CompleteReminderUseCase
    public init(
        persistenceService: any PersistenceService,
        notificationService: any NotificationService,
        locationService: any LocationService,
        liveActivityService: any LiveActivityService
    ) {
        self.persistenceService = persistenceService
        self.notificationService = notificationService
        self.locationService = locationService
        self.liveActivityService = liveActivityService
    }
    
    // MARK: - Execution
    
    /// Executes the complete reminder use case
    /// - Parameters:
    ///   - reminderId: The ID of the reminder to complete
    ///   - completionDate: When the completion occurred (defaults to now)
    /// - Returns: The result including the completed reminder
    /// - Throws: CompleteReminderError if completion fails
    public func execute(
        reminderId: ReminderId,
        completionDate: Date = Date()
    ) async throws -> CompleteReminderResult {
        // Step 1: Fetch the reminder
        guard let reminder = try await persistenceService.fetch(reminderId: reminderId) else {
            throw CompleteReminderError.reminderNotFound
        }
        
        // Step 2: Validate state transition
        guard reminder.state.canTransition(to: .completed(at: completionDate)) else {
            throw CompleteReminderError.invalidState(
                currentState: reminder.state.displayName
            )
        }
        
        // Step 3: Calculate response time
        let responseTime = calculateResponseTime(reminder: reminder, completionDate: completionDate)
        
        // Step 4: Update reminder state
        let completedReminder = reminder.completed(at: completionDate)
        
        // Step 5: Clean up notifications and triggers
        await cleanupTriggers(for: reminder)
        
        // Step 6: End Live Activity
        _ = await liveActivityService.end(
            identifier: reminder.id.stringValue,
            finalContent: LiveActivityContent(
                title: "✓ \(reminder.title)",
                subtitle: "Completed",
                priority: reminder.priority
            )
        )
        
        // Step 7: Update user behavior
        var behavior = try await persistenceService.fetchUserBehavior()
        
        // Record the trigger time based on state
        let triggeredAt: Date
        if case .triggered(let at) = reminder.state {
            triggeredAt = at
        } else if let date = reminder.triggerDate {
            triggeredAt = date
        } else {
            triggeredAt = completionDate
        }
        
        behavior = behavior.recordingInteraction(
            reminder: reminder,
            action: .completed,
            triggeredAt: triggeredAt,
            respondedAt: completionDate
        )
        
        // Step 8: Create next occurrence for recurring reminders
        var nextOccurrence: Reminder?
        if reminder.isRecurring {
            if let next = completedReminder.nextOccurrence() {
                nextOccurrence = next
                
                // Save and set up the next occurrence
                try await persistenceService.save(reminder: next)
                await setupTriggers(for: next)
            }
        }
        
        // Step 9: Save completed reminder and behavior
        try await persistenceService.save(reminder: completedReminder)
        try await persistenceService.save(userBehavior: behavior)
        
        return CompleteReminderResult(
            completedReminder: completedReminder,
            nextOccurrence: nextOccurrence,
            updatedBehavior: behavior,
            responseTime: responseTime
        )
    }
    
    // MARK: - Private Helpers
    
    /// Calculates the time between trigger and completion
    private func calculateResponseTime(reminder: Reminder, completionDate: Date) -> TimeInterval? {
        switch reminder.state {
        case .triggered(let at):
            return completionDate.timeIntervalSince(at)
        case .snoozed(let until, _):
            // For snoozed reminders, use the snooze end time
            if completionDate > until {
                return completionDate.timeIntervalSince(until)
            }
            return nil
        default:
            // Use trigger date if available
            if let triggerDate = reminder.triggerDate, completionDate > triggerDate {
                return completionDate.timeIntervalSince(triggerDate)
            }
            return nil
        }
    }
    
    /// Cleans up all triggers for a reminder
    private func cleanupTriggers(for reminder: Reminder) async {
        // Cancel notification
        await notificationService.cancel(identifier: reminder.id.stringValue)
        
        // Stop geofence monitoring
        if reminder.isLocationBased {
            await locationService.stopMonitoring(regionId: reminder.id.stringValue)
        }
    }
    
    /// Sets up triggers for a new reminder
    private func setupTriggers(for reminder: Reminder) async {
        // Schedule notification
        if let triggerDate = reminder.triggerDate {
            let content = NotificationContent.from(reminder: reminder)
            _ = await notificationService.schedule(
                content: content,
                at: triggerDate,
                identifier: reminder.id.stringValue
            )
        }
        
        // Set up geofence
        if let locationTrigger = reminder.locationTrigger {
            let region = GeofenceRegion.from(
                trigger: locationTrigger,
                reminderId: reminder.id
            )
            try? await locationService.startMonitoring(region: region)
        }
    }
}
