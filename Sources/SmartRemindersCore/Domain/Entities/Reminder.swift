// ============================================================================
// REMINDER - CORE ENTITY
// ============================================================================
//
// The central entity of the SmartReminders domain. A Reminder represents
// a task or event that the user wants to be notified about.
//
// DESIGN PRINCIPLES:
// 1. IMMUTABILITY: Reminder is a struct with copy-on-write semantics,
//    ensuring thread safety and predictable behavior
// 2. RICH DOMAIN MODEL: Business logic is encapsulated within the entity
//    rather than spread across services
// 3. COMPLETE DATA: All information needed to evaluate, display, and
//    manage a reminder is contained within this type
// 4. EXTENSIBILITY: New trigger types and behaviors can be added without
//    breaking existing code
//
// RELATIONSHIPS:
// - Reminder *has-a* ReminderId (identity)
// - Reminder *has-a* ReminderState (lifecycle)
// - Reminder *may-have* LocationTrigger (optional)
// - Reminder *may-have* RecurrenceRule (optional)
// - Reminder *may-have* TimeWindow (optional)
//
// ============================================================================

import Foundation

/// A reminder entity representing a task or event the user wants to be notified about.
///
/// Reminders can be triggered by time, location, or a combination of both.
/// They support recurrence, priority levels, and smart scheduling based on
/// user behavior patterns.
///
/// ## Example Usage
/// ```swift
/// // Simple time-based reminder
/// var reminder = Reminder(
///     title: "Take medication",
///     triggerDate: Date().addingTimeInterval(3600),
///     priority: .high
/// )
///
/// // Location-based reminder
/// let groceryStore = LocationTrigger(
///     coordinate: Coordinate(latitude: 37.7749, longitude: -122.4194),
///     triggerType: .onEntry,
///     name: "Grocery Store"
/// )
/// var shoppingReminder = Reminder(
///     title: "Buy milk",
///     locationTrigger: groceryStore
/// )
/// ```
public struct Reminder: Identifiable, Sendable {
    
    // MARK: - Identity
    
    /// Unique identifier for this reminder
    public let id: ReminderId
    
    // MARK: - Content
    
    /// The main text displayed to the user
    public var title: String
    
    /// Optional additional details or notes
    public var notes: String?
    
    /// Optional category/list for organization
    public var category: String?
    
    /// User-assigned tags for filtering and organization
    public var tags: Set<String>
    
    // MARK: - Trigger Conditions
    
    /// When the reminder should trigger (for time-based reminders)
    /// nil for location-only reminders
    public var triggerDate: Date?
    
    /// Location trigger configuration (for location-based reminders)
    /// nil for time-only reminders
    public var locationTrigger: LocationTrigger?
    
    /// Time window during which the reminder can trigger
    /// Used to respect user preferences (e.g., don't notify at night)
    public var allowedTimeWindow: TimeWindow?
    
    // MARK: - Behavior
    
    /// The urgency level of this reminder
    public var priority: Priority
    
    /// Recurrence configuration for repeating reminders
    public var recurrenceRule: RecurrenceRule?
    
    /// Current lifecycle state
    public var state: ReminderState
    
    // MARK: - Metadata
    
    /// When this reminder was created
    public let createdAt: Date
    
    /// When this reminder was last modified
    public var modifiedAt: Date
    
    /// Number of times this reminder has been completed (for recurring)
    public var completionCount: Int
    
    /// Custom metadata for extensions and integrations
    public var metadata: [String: String]
    
    // MARK: - Initialization
    
    /// Creates a new reminder with the specified configuration
    /// - Parameters:
    ///   - id: Unique identifier (auto-generated if not provided)
    ///   - title: The main reminder text
    ///   - notes: Optional additional details
    ///   - category: Optional category for organization
    ///   - tags: Tags for filtering
    ///   - triggerDate: When to trigger (for time-based)
    ///   - locationTrigger: Location trigger config
    ///   - allowedTimeWindow: Time window constraints
    ///   - priority: Urgency level
    ///   - recurrenceRule: Repeat configuration
    ///   - createdAt: Creation timestamp (defaults to now)
    public init(
        id: ReminderId = .new(),
        title: String,
        notes: String? = nil,
        category: String? = nil,
        tags: Set<String> = [],
        triggerDate: Date? = nil,
        locationTrigger: LocationTrigger? = nil,
        allowedTimeWindow: TimeWindow? = nil,
        priority: Priority = .normal,
        recurrenceRule: RecurrenceRule? = nil,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.title = title
        self.notes = notes
        self.category = category
        self.tags = tags
        self.triggerDate = triggerDate
        self.locationTrigger = locationTrigger
        self.allowedTimeWindow = allowedTimeWindow
        self.priority = priority
        self.recurrenceRule = recurrenceRule
        self.state = .pending
        self.createdAt = createdAt
        self.modifiedAt = createdAt
        self.completionCount = 0
        self.metadata = [:]
    }
    
    // MARK: - Computed Properties
    
    /// Whether this reminder has a time-based trigger
    public var isTimeBased: Bool {
        triggerDate != nil
    }
    
    /// Whether this reminder has a location-based trigger
    public var isLocationBased: Bool {
        locationTrigger != nil
    }
    
    /// Whether this reminder requires both time AND location conditions
    public var requiresBothTriggers: Bool {
        isTimeBased && isLocationBased
    }
    
    /// Whether this reminder is recurring
    public var isRecurring: Bool {
        recurrenceRule != nil
    }
    
    /// Whether the reminder is in an active state
    public var isActive: Bool {
        state.isActive
    }
    
    /// Whether the reminder is overdue (past trigger time and not completed)
    public var isOverdue: Bool {
        guard let trigger = triggerDate, state.isActive else {
            return false
        }
        return trigger < Date()
    }
    
    /// Time until the reminder triggers (nil if not time-based or overdue)
    public var timeUntilTrigger: TimeInterval? {
        guard let trigger = triggerDate else { return nil }
        let interval = trigger.timeIntervalSinceNow
        return interval > 0 ? interval : nil
    }
    
    /// A display-friendly summary of the trigger conditions
    public var triggerSummary: String {
        var components: [String] = []
        
        if let date = triggerDate {
            let formatter = DateFormatter()
            formatter.dateStyle = .medium
            formatter.timeStyle = .short
            components.append(formatter.string(from: date))
        }
        
        if let location = locationTrigger {
            components.append(location.displayDescription)
        }
        
        if let window = allowedTimeWindow {
            components.append("During \(window.description)")
        }
        
        return components.joined(separator: " • ")
    }
}

// MARK: - State Mutations

extension Reminder {
    
    /// Creates a copy of this reminder with the state changed to triggered
    /// - Parameter date: The trigger timestamp (defaults to now)
    /// - Returns: A new Reminder with triggered state
    public func triggered(at date: Date = Date()) -> Reminder {
        guard state.canTransition(to: .triggered(at: date)) else {
            return self
        }
        var copy = self
        copy.state = .triggered(at: date)
        copy.modifiedAt = date
        return copy
    }
    
    /// Creates a copy of this reminder with the state changed to snoozed
    /// - Parameters:
    ///   - until: When to re-trigger the reminder
    ///   - now: Current timestamp for modification date
    /// - Returns: A new Reminder with snoozed state
    public func snoozed(until: Date, now: Date = Date()) -> Reminder {
        let newCount = state.snoozeCount + 1
        let newState = ReminderState.snoozed(until: until, count: newCount)
        guard state.canTransition(to: newState) else {
            return self
        }
        var copy = self
        copy.state = newState
        copy.modifiedAt = now
        return copy
    }
    
    /// Creates a copy of this reminder with the state changed to completed
    /// - Parameter date: The completion timestamp (defaults to now)
    /// - Returns: A new Reminder with completed state
    public func completed(at date: Date = Date()) -> Reminder {
        guard state.canTransition(to: .completed(at: date)) else {
            return self
        }
        var copy = self
        copy.state = .completed(at: date)
        copy.modifiedAt = date
        copy.completionCount += 1
        return copy
    }
    
    /// Creates a copy of this reminder with the state changed to dismissed
    /// - Parameter date: The dismissal timestamp (defaults to now)
    /// - Returns: A new Reminder with dismissed state
    public func dismissed(at date: Date = Date()) -> Reminder {
        guard state.canTransition(to: .dismissed(at: date)) else {
            return self
        }
        var copy = self
        copy.state = .dismissed(at: date)
        copy.modifiedAt = date
        return copy
    }
    
    /// Creates the next occurrence of a recurring reminder
    /// - Returns: A new Reminder for the next occurrence, or nil if no recurrence
    public func nextOccurrence() -> Reminder? {
        guard let rule = recurrenceRule,
              let currentTrigger = triggerDate else {
            return nil
        }
        
        guard let nextDate = rule.nextOccurrence(after: currentTrigger) else {
            return nil
        }
        
        var next = Reminder(
            title: title,
            notes: notes,
            category: category,
            tags: tags,
            triggerDate: nextDate,
            locationTrigger: locationTrigger,
            allowedTimeWindow: allowedTimeWindow,
            priority: priority,
            recurrenceRule: recurrenceRule
        )
        next.completionCount = completionCount
        next.metadata = metadata
        
        return next
    }
}

// MARK: - Content Updates

extension Reminder {
    
    /// Creates a copy with updated title
    public func withTitle(_ newTitle: String) -> Reminder {
        var copy = self
        copy.title = newTitle
        copy.modifiedAt = Date()
        return copy
    }
    
    /// Creates a copy with updated notes
    public func withNotes(_ newNotes: String?) -> Reminder {
        var copy = self
        copy.notes = newNotes
        copy.modifiedAt = Date()
        return copy
    }
    
    /// Creates a copy with updated priority
    public func withPriority(_ newPriority: Priority) -> Reminder {
        var copy = self
        copy.priority = newPriority
        copy.modifiedAt = Date()
        return copy
    }
    
    /// Creates a copy with updated trigger date
    public func withTriggerDate(_ newDate: Date?) -> Reminder {
        var copy = self
        copy.triggerDate = newDate
        copy.modifiedAt = Date()
        return copy
    }
    
    /// Creates a copy with updated location trigger
    public func withLocationTrigger(_ newTrigger: LocationTrigger?) -> Reminder {
        var copy = self
        copy.locationTrigger = newTrigger
        copy.modifiedAt = Date()
        return copy
    }
    
    /// Creates a copy with a tag added
    public func addingTag(_ tag: String) -> Reminder {
        var copy = self
        copy.tags.insert(tag)
        copy.modifiedAt = Date()
        return copy
    }
    
    /// Creates a copy with a tag removed
    public func removingTag(_ tag: String) -> Reminder {
        var copy = self
        copy.tags.remove(tag)
        copy.modifiedAt = Date()
        return copy
    }
    
    /// Creates a copy with metadata updated
    public func withMetadata(key: String, value: String?) -> Reminder {
        var copy = self
        if let value = value {
            copy.metadata[key] = value
        } else {
            copy.metadata.removeValue(forKey: key)
        }
        copy.modifiedAt = Date()
        return copy
    }
}

// MARK: - Hashable

extension Reminder: Hashable {
    public func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
    
    public static func == (lhs: Reminder, rhs: Reminder) -> Bool {
        lhs.id == rhs.id
    }
}

// MARK: - Codable

extension Reminder: Codable {
    // Uses default synthesis - all properties are Codable
}
