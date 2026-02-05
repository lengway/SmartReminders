// ============================================================================
// PERSISTENCE SERVICE - PROTOCOL
// ============================================================================
//
// Abstracts data persistence for reminders and user data.
//
// WHY A PROTOCOL?
// Different apps may want different persistence strategies:
// - Core Data for complex iOS apps
// - SwiftData for modern iOS 17+ apps
// - File-based JSON for simple cases
// - CloudKit for sync across devices
//
// By defining a protocol, we let the iOS app choose the best strategy.
//
// ============================================================================

import Foundation

/// Errors that can occur during persistence operations
public enum PersistenceError: Error, Sendable {
    /// Item with the given ID was not found
    case notFound(id: String)
    /// Failed to save data
    case saveFailed(reason: String)
    /// Failed to load data
    case loadFailed(reason: String)
    /// Failed to delete data
    case deleteFailed(reason: String)
    /// Data corruption detected
    case dataCorrupted(reason: String)
    /// Storage is full
    case storageFull
    /// Unknown error
    case unknown(Error)
}

/// Options for querying reminders
public struct ReminderQuery: Sendable {
    /// Filter by states (empty = all states)
    public let states: Set<String>
    
    /// Filter by categories (empty = all categories)
    public let categories: Set<String>
    
    /// Filter by priority levels (empty = all priorities)
    public let priorities: Set<Priority>
    
    /// Filter by tags (reminder must have ALL specified tags)
    public let tags: Set<String>
    
    /// Only include reminders with trigger date in this range
    public let dateRange: ClosedRange<Date>?
    
    /// Sort order for results
    public let sortBy: SortOption
    
    /// Maximum number of results (nil = unlimited)
    public let limit: Int?
    
    /// Sort options for reminder queries
    public enum SortOption: String, Sendable {
        case triggerDateAscending
        case triggerDateDescending
        case priorityHighFirst
        case priorityLowFirst
        case createdDateNewest
        case createdDateOldest
        case titleAlphabetical
    }
    
    /// Creates a reminder query with the specified filters
    public init(
        states: Set<String> = [],
        categories: Set<String> = [],
        priorities: Set<Priority> = [],
        tags: Set<String> = [],
        dateRange: ClosedRange<Date>? = nil,
        sortBy: SortOption = .triggerDateAscending,
        limit: Int? = nil
    ) {
        self.states = states
        self.categories = categories
        self.priorities = priorities
        self.tags = tags
        self.dateRange = dateRange
        self.sortBy = sortBy
        self.limit = limit
    }
    
    /// Query for all active (pending, triggered, snoozed) reminders
    public static var allActive: ReminderQuery {
        ReminderQuery(states: ["pending", "triggered", "snoozed"])
    }
    
    /// Query for all pending reminders sorted by trigger date
    public static var upcoming: ReminderQuery {
        ReminderQuery(states: ["pending"], sortBy: .triggerDateAscending)
    }
    
    /// Query for all completed reminders
    public static var completed: ReminderQuery {
        ReminderQuery(states: ["completed"], sortBy: .createdDateNewest)
    }
}

/// Protocol for persistence services.
///
/// Implementations handle actual data storage using platform-specific
/// mechanisms (Core Data, SwiftData, files, etc.).
///
/// ## Thread Safety
/// All methods are async and implementations should be thread-safe.
public protocol PersistenceService: Sendable {
    
    // MARK: - Reminder Operations
    
    /// Saves a reminder (creates or updates)
    /// - Parameter reminder: The reminder to save
    /// - Throws: PersistenceError if save fails
    func save(reminder: Reminder) async throws
    
    /// Saves multiple reminders in a batch
    /// - Parameter reminders: The reminders to save
    /// - Throws: PersistenceError if save fails
    func saveAll(reminders: [Reminder]) async throws
    
    /// Retrieves a reminder by ID
    /// - Parameter id: The reminder ID
    /// - Returns: The reminder, or nil if not found
    func fetch(reminderId: ReminderId) async throws -> Reminder?
    
    /// Retrieves reminders matching a query
    /// - Parameter query: The query parameters
    /// - Returns: Matching reminders
    func fetch(query: ReminderQuery) async throws -> [Reminder]
    
    /// Retrieves all reminders
    /// - Returns: All stored reminders
    func fetchAllReminders() async throws -> [Reminder]
    
    /// Deletes a reminder
    /// - Parameter id: The ID of the reminder to delete
    /// - Throws: PersistenceError if delete fails
    func delete(reminderId: ReminderId) async throws
    
    /// Deletes multiple reminders
    /// - Parameter ids: The IDs of reminders to delete
    /// - Throws: PersistenceError if delete fails
    func deleteAll(reminderIds: [ReminderId]) async throws
    
    // MARK: - User Behavior Operations
    
    /// Saves user behavior data
    /// - Parameter behavior: The behavior data to save
    func save(userBehavior: UserBehavior) async throws
    
    /// Retrieves user behavior data
    /// - Returns: The stored behavior data, or a new instance if none exists
    func fetchUserBehavior() async throws -> UserBehavior
    
    // MARK: - Maintenance
    
    /// Removes old completed/dismissed reminders to save space
    /// - Parameter olderThan: Remove items older than this date
    /// - Returns: Number of items removed
    @discardableResult
    func pruneOldReminders(olderThan: Date) async throws -> Int
    
    /// Exports all data for backup
    /// - Returns: Encoded data that can be restored later
    func exportData() async throws -> Data
    
    /// Imports data from a backup
    /// - Parameter data: Previously exported data
    /// - Parameter merge: If true, merge with existing data; if false, replace all
    func importData(_ data: Data, merge: Bool) async throws
}

// MARK: - In-Memory Implementation for Testing

/// An in-memory persistence service for testing.
///
/// This implementation stores all data in memory without any
/// actual persistence. Useful for unit tests and previews.
public actor InMemoryPersistenceService: PersistenceService {
    
    /// Stored reminders by ID
    private var reminders: [ReminderId: Reminder] = [:]
    
    /// Stored user behavior
    private var userBehavior: UserBehavior = UserBehavior()
    
    /// Whether operations should fail (for testing error handling)
    public var simulateFailure: Bool = false
    
    public init() {}
    
    // MARK: - Reminder Operations
    
    public func save(reminder: Reminder) async throws {
        if simulateFailure {
            throw PersistenceError.saveFailed(reason: "Simulated failure")
        }
        reminders[reminder.id] = reminder
    }
    
    public func saveAll(reminders: [Reminder]) async throws {
        if simulateFailure {
            throw PersistenceError.saveFailed(reason: "Simulated failure")
        }
        for reminder in reminders {
            self.reminders[reminder.id] = reminder
        }
    }
    
    public func fetch(reminderId: ReminderId) async throws -> Reminder? {
        if simulateFailure {
            throw PersistenceError.loadFailed(reason: "Simulated failure")
        }
        return reminders[reminderId]
    }
    
    public func fetch(query: ReminderQuery) async throws -> [Reminder] {
        if simulateFailure {
            throw PersistenceError.loadFailed(reason: "Simulated failure")
        }
        
        var results = Array(reminders.values)
        
        // Apply filters
        if !query.states.isEmpty {
            results = results.filter { reminder in
                let stateString = stateToString(reminder.state)
                return query.states.contains(stateString)
            }
        }
        
        if !query.categories.isEmpty {
            results = results.filter { reminder in
                guard let category = reminder.category else { return false }
                return query.categories.contains(category)
            }
        }
        
        if !query.priorities.isEmpty {
            results = results.filter { query.priorities.contains($0.priority) }
        }
        
        if !query.tags.isEmpty {
            results = results.filter { reminder in
                query.tags.isSubset(of: reminder.tags)
            }
        }
        
        if let range = query.dateRange {
            results = results.filter { reminder in
                guard let date = reminder.triggerDate else { return false }
                return range.contains(date)
            }
        }
        
        // Apply sorting
        results.sort { lhs, rhs in
            switch query.sortBy {
            case .triggerDateAscending:
                return (lhs.triggerDate ?? .distantFuture) < (rhs.triggerDate ?? .distantFuture)
            case .triggerDateDescending:
                return (lhs.triggerDate ?? .distantPast) > (rhs.triggerDate ?? .distantPast)
            case .priorityHighFirst:
                return lhs.priority > rhs.priority
            case .priorityLowFirst:
                return lhs.priority < rhs.priority
            case .createdDateNewest:
                return lhs.createdAt > rhs.createdAt
            case .createdDateOldest:
                return lhs.createdAt < rhs.createdAt
            case .titleAlphabetical:
                return lhs.title < rhs.title
            }
        }
        
        // Apply limit
        if let limit = query.limit {
            results = Array(results.prefix(limit))
        }
        
        return results
    }
    
    public func fetchAllReminders() async throws -> [Reminder] {
        if simulateFailure {
            throw PersistenceError.loadFailed(reason: "Simulated failure")
        }
        return Array(reminders.values)
    }
    
    public func delete(reminderId: ReminderId) async throws {
        if simulateFailure {
            throw PersistenceError.deleteFailed(reason: "Simulated failure")
        }
        reminders.removeValue(forKey: reminderId)
    }
    
    public func deleteAll(reminderIds: [ReminderId]) async throws {
        if simulateFailure {
            throw PersistenceError.deleteFailed(reason: "Simulated failure")
        }
        for id in reminderIds {
            reminders.removeValue(forKey: id)
        }
    }
    
    // MARK: - User Behavior Operations
    
    public func save(userBehavior: UserBehavior) async throws {
        if simulateFailure {
            throw PersistenceError.saveFailed(reason: "Simulated failure")
        }
        self.userBehavior = userBehavior
    }
    
    public func fetchUserBehavior() async throws -> UserBehavior {
        if simulateFailure {
            throw PersistenceError.loadFailed(reason: "Simulated failure")
        }
        return userBehavior
    }
    
    // MARK: - Maintenance
    
    public func pruneOldReminders(olderThan: Date) async throws -> Int {
        if simulateFailure {
            throw PersistenceError.deleteFailed(reason: "Simulated failure")
        }
        
        let toRemove = reminders.values.filter { reminder in
            switch reminder.state {
            case .completed(let at), .dismissed(let at):
                return at < olderThan
            case .archived:
                return reminder.modifiedAt < olderThan
            default:
                return false
            }
        }
        
        for reminder in toRemove {
            reminders.removeValue(forKey: reminder.id)
        }
        
        return toRemove.count
    }
    
    public func exportData() async throws -> Data {
        let exportable = ExportableData(
            reminders: Array(reminders.values),
            userBehavior: userBehavior
        )
        return try JSONEncoder().encode(exportable)
    }
    
    public func importData(_ data: Data, merge: Bool) async throws {
        let imported = try JSONDecoder().decode(ExportableData.self, from: data)
        
        if !merge {
            reminders.removeAll()
        }
        
        for reminder in imported.reminders {
            reminders[reminder.id] = reminder
        }
        
        if !merge {
            userBehavior = imported.userBehavior
        }
    }
    
    // MARK: - Helpers
    
    private func stateToString(_ state: ReminderState) -> String {
        switch state {
        case .pending: return "pending"
        case .triggered: return "triggered"
        case .snoozed: return "snoozed"
        case .completed: return "completed"
        case .dismissed: return "dismissed"
        case .archived: return "archived"
        }
    }
    
    /// Resets all data (for testing)
    public func reset() {
        reminders.removeAll()
        userBehavior = UserBehavior()
        simulateFailure = false
    }
}

// MARK: - Export Data Structure

/// Structure for data export/import
private struct ExportableData: Codable {
    let reminders: [Reminder]
    let userBehavior: UserBehavior
}
