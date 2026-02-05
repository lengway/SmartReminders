// ============================================================================
// CREATE REMINDER USE CASE
// ============================================================================
//
// Handles the creation of new reminders with validation and setup.
//
// RESPONSIBILITIES:
// 1. Validate reminder input data
// 2. Create the reminder entity
// 3. Schedule notifications (if time-based)
// 4. Set up geofencing (if location-based)
// 5. Start Live Activity (if appropriate)
// 6. Persist the reminder
//
// USE CASE PATTERN:
// Use cases encapsulate application-specific business operations.
// They orchestrate the flow between domain entities and services.
//
// ============================================================================

import Foundation

/// Input data for creating a reminder
public struct CreateReminderInput: Sendable {
    /// The reminder title (required)
    public let title: String
    
    /// Optional notes/description
    public let notes: String?
    
    /// Optional category for organization
    public let category: String?
    
    /// Tags for filtering
    public let tags: Set<String>
    
    /// When to trigger (for time-based reminders)
    public let triggerDate: Date?
    
    /// Location trigger configuration
    public let locationTrigger: LocationTrigger?
    
    /// Time window constraints
    public let allowedTimeWindow: TimeWindow?
    
    /// Priority level
    public let priority: Priority
    
    /// Recurrence configuration
    public let recurrenceRule: RecurrenceRule?
    
    /// Whether to show a Live Activity for this reminder
    public let showLiveActivity: Bool
    
    /// Creates input for a new reminder
    public init(
        title: String,
        notes: String? = nil,
        category: String? = nil,
        tags: Set<String> = [],
        triggerDate: Date? = nil,
        locationTrigger: LocationTrigger? = nil,
        allowedTimeWindow: TimeWindow? = nil,
        priority: Priority = .normal,
        recurrenceRule: RecurrenceRule? = nil,
        showLiveActivity: Bool = false
    ) {
        self.title = title
        self.notes = notes
        self.category = category
        self.tags = tags
        self.triggerDate = triggerDate
        self.locationTrigger = locationTrigger
        self.allowedTimeWindow = allowedTimeWindow
        self.priority = priority
        self.recurrenceRule = recurrenceRule
        self.showLiveActivity = showLiveActivity
    }
}

/// Validation errors for reminder creation
public enum CreateReminderValidationError: Error, Sendable, CustomStringConvertible {
    /// Title is empty or whitespace only
    case emptyTitle
    /// Title exceeds maximum length
    case titleTooLong(maxLength: Int)
    /// Neither time nor location trigger specified
    case noTriggerSpecified
    /// Trigger date is in the past
    case triggerDateInPast
    /// Location trigger has invalid coordinates
    case invalidLocationTrigger(reason: String)
    /// Recurrence rule is invalid
    case invalidRecurrence(reason: String)
    
    public var description: String {
        switch self {
        case .emptyTitle:
            return "Reminder title cannot be empty"
        case .titleTooLong(let max):
            return "Title exceeds maximum length of \(max) characters"
        case .noTriggerSpecified:
            return "A reminder must have either a time or location trigger"
        case .triggerDateInPast:
            return "Trigger date must be in the future"
        case .invalidLocationTrigger(let reason):
            return "Invalid location trigger: \(reason)"
        case .invalidRecurrence(let reason):
            return "Invalid recurrence rule: \(reason)"
        }
    }
}

/// Result of creating a reminder
public struct CreateReminderResult: Sendable {
    /// The created reminder
    public let reminder: Reminder
    
    /// Whether notification was scheduled
    public let notificationScheduled: Bool
    
    /// Whether geofence was set up
    public let geofenceSetUp: Bool
    
    /// Whether Live Activity was started
    public let liveActivityStarted: Bool
    
    /// Any warnings generated during creation
    public let warnings: [String]
}

/// Use case for creating new reminders.
///
/// This use case handles the complete flow of creating a reminder,
/// including validation, persistence, and setting up all triggers.
///
/// ## Example Usage
/// ```swift
/// let useCase = CreateReminderUseCase(
///     persistenceService: persistence,
///     notificationService: notifications,
///     locationService: location,
///     liveActivityService: liveActivity
/// )
///
/// let input = CreateReminderInput(
///     title: "Buy groceries",
///     triggerDate: Date().addingTimeInterval(3600),
///     priority: .normal
/// )
///
/// let result = try await useCase.execute(input: input)
/// ```
public final class CreateReminderUseCase: Sendable {
    
    // MARK: - Dependencies
    
    private let persistenceService: any PersistenceService
    private let notificationService: any NotificationService
    private let locationService: any LocationService
    private let liveActivityService: any LiveActivityService
    
    // MARK: - Configuration
    
    /// Maximum allowed title length
    private let maxTitleLength: Int
    
    /// Whether to allow reminders with past trigger dates
    private let allowPastDates: Bool
    
    /// Whether a trigger (time or location) is required
    private let requireTrigger: Bool
    
    // MARK: - Initialization
    
    /// Creates a new CreateReminderUseCase
    /// - Parameters:
    ///   - persistenceService: Service for saving reminders
    ///   - notificationService: Service for scheduling notifications
    ///   - locationService: Service for geofencing
    ///   - liveActivityService: Service for Live Activities
    ///   - maxTitleLength: Maximum title length (default 500)
    ///   - allowPastDates: Whether to allow past dates (default false)
    ///   - requireTrigger: Whether trigger is required (default true)
    public init(
        persistenceService: any PersistenceService,
        notificationService: any NotificationService,
        locationService: any LocationService,
        liveActivityService: any LiveActivityService,
        maxTitleLength: Int = 500,
        allowPastDates: Bool = false,
        requireTrigger: Bool = true
    ) {
        self.persistenceService = persistenceService
        self.notificationService = notificationService
        self.locationService = locationService
        self.liveActivityService = liveActivityService
        self.maxTitleLength = maxTitleLength
        self.allowPastDates = allowPastDates
        self.requireTrigger = requireTrigger
    }
    
    // MARK: - Execution
    
    /// Executes the create reminder use case
    /// - Parameter input: The input data for the new reminder
    /// - Returns: The result including the created reminder
    /// - Throws: CreateReminderValidationError if validation fails
    public func execute(input: CreateReminderInput) async throws -> CreateReminderResult {
        // Step 1: Validate input
        try validate(input: input)
        
        // Step 2: Create the reminder entity
        let reminder = Reminder(
            title: input.title.trimmingCharacters(in: .whitespacesAndNewlines),
            notes: input.notes,
            category: input.category,
            tags: input.tags,
            triggerDate: input.triggerDate,
            locationTrigger: input.locationTrigger,
            allowedTimeWindow: input.allowedTimeWindow,
            priority: input.priority,
            recurrenceRule: input.recurrenceRule
        )
        
        var warnings: [String] = []
        var notificationScheduled = false
        var geofenceSetUp = false
        var liveActivityStarted = false
        
        // Step 3: Schedule notification (if time-based)
        if let triggerDate = reminder.triggerDate {
            let content = NotificationContent.from(reminder: reminder)
            let result = await notificationService.schedule(
                content: content,
                at: triggerDate,
                identifier: reminder.id.stringValue
            )
            
            switch result {
            case .success:
                notificationScheduled = true
            case .failure(let error):
                warnings.append("Failed to schedule notification: \(error)")
            }
        }
        
        // Step 4: Set up geofencing (if location-based)
        if let locationTrigger = reminder.locationTrigger {
            // Check authorization first
            let authStatus = await locationService.authorizationStatus
            
            if authStatus == .authorizedAlways {
                let region = GeofenceRegion.from(
                    trigger: locationTrigger,
                    reminderId: reminder.id
                )
                
                do {
                    try await locationService.startMonitoring(region: region)
                    geofenceSetUp = true
                } catch {
                    warnings.append("Failed to set up geofence: \(error)")
                }
            } else {
                warnings.append("Location-based reminder requires 'Always' location permission. Currently: \(authStatus)")
            }
        }
        
        // Step 5: Start Live Activity (if requested and appropriate)
        if input.showLiveActivity && reminder.priority.isProminent {
            let content = LiveActivityContent.from(reminder: reminder)
            let result = await liveActivityService.start(
                content: content,
                identifier: reminder.id.stringValue
            )
            
            switch result {
            case .success:
                liveActivityStarted = true
            case .failure(let error):
                warnings.append("Failed to start Live Activity: \(error)")
            }
        }
        
        // Step 6: Persist the reminder
        try await persistenceService.save(reminder: reminder)
        
        return CreateReminderResult(
            reminder: reminder,
            notificationScheduled: notificationScheduled,
            geofenceSetUp: geofenceSetUp,
            liveActivityStarted: liveActivityStarted,
            warnings: warnings
        )
    }
    
    // MARK: - Validation
    
    /// Validates the input data
    private func validate(input: CreateReminderInput) throws {
        // Title validation
        let trimmedTitle = input.title.trimmingCharacters(in: .whitespacesAndNewlines)
        
        if trimmedTitle.isEmpty {
            throw CreateReminderValidationError.emptyTitle
        }
        
        if trimmedTitle.count > maxTitleLength {
            throw CreateReminderValidationError.titleTooLong(maxLength: maxTitleLength)
        }
        
        // Trigger validation
        if requireTrigger && input.triggerDate == nil && input.locationTrigger == nil {
            throw CreateReminderValidationError.noTriggerSpecified
        }
        
        // Date validation
        if let triggerDate = input.triggerDate, !allowPastDates {
            if triggerDate < Date() {
                throw CreateReminderValidationError.triggerDateInPast
            }
        }
        
        // Location trigger validation
        if let trigger = input.locationTrigger {
            if !trigger.coordinate.isValid {
                throw CreateReminderValidationError.invalidLocationTrigger(
                    reason: "Invalid coordinates"
                )
            }
            
            if trigger.radiusMeters < 50 {
                throw CreateReminderValidationError.invalidLocationTrigger(
                    reason: "Radius must be at least 50 meters"
                )
            }
        }
        
        // Recurrence validation
        if let rule = input.recurrenceRule {
            if rule.interval < 1 {
                throw CreateReminderValidationError.invalidRecurrence(
                    reason: "Interval must be at least 1"
                )
            }
            
            if case .afterOccurrences(let count) = rule.endCondition, count < 1 {
                throw CreateReminderValidationError.invalidRecurrence(
                    reason: "Occurrence count must be at least 1"
                )
            }
        }
    }
}
