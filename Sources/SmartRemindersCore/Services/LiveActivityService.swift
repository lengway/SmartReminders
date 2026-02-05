// ============================================================================
// LIVE ACTIVITY SERVICE - PROTOCOL
// ============================================================================
//
// Abstracts iOS Live Activities for real-time reminder displays.
//
// WHY A PROTOCOL?
// This package cannot import ActivityKit (iOS 16.1+ only framework).
// By defining a protocol, we:
// 1. Keep the core package compilable on all platforms
// 2. Enable testing with mock implementations
// 3. Allow the iOS app to provide the real implementation
//
// LIVE ACTIVITIES USE CASE:
// Live Activities show persistent, glanceable information on the Lock Screen
// and Dynamic Island. For reminders, they're useful for:
// - Showing countdown to important deadlines
// - Displaying active reminders that need attention
// - Tracking progress on multi-step tasks
//
// ============================================================================

import Foundation

/// State of a Live Activity
public enum LiveActivityState: String, Sendable {
    /// Activity is active and visible
    case active
    /// Activity is ending or ended
    case ended
    /// Activity was dismissed by the user
    case dismissed
    /// Activity state is unknown
    case unknown
}

/// Content to display in a Live Activity
public struct LiveActivityContent: Sendable {
    /// Title displayed prominently
    public let title: String
    
    /// Subtitle or secondary text
    public let subtitle: String?
    
    /// Target date for countdown displays
    public let targetDate: Date?
    
    /// Progress value (0.0 to 1.0) for progress displays
    public let progress: Double?
    
    /// Priority affects visual prominence
    public let priority: Priority
    
    /// Additional string data for custom rendering
    public let customData: [String: String]
    
    /// Creates Live Activity content
    public init(
        title: String,
        subtitle: String? = nil,
        targetDate: Date? = nil,
        progress: Double? = nil,
        priority: Priority = .normal,
        customData: [String: String] = [:]
    ) {
        self.title = title
        self.subtitle = subtitle
        self.targetDate = targetDate
        self.progress = progress
        self.priority = priority
        self.customData = customData
    }
    
    /// Creates Live Activity content from a reminder
    public static func from(reminder: Reminder, explanation: String? = nil) -> LiveActivityContent {
        LiveActivityContent(
            title: reminder.title,
            subtitle: explanation ?? reminder.category,
            targetDate: reminder.triggerDate,
            priority: reminder.priority,
            customData: ["reminderId": reminder.id.stringValue]
        )
    }
}

/// Errors that can occur with Live Activities
public enum LiveActivityError: Error, Sendable {
    /// Live Activities are not available on this device/OS version
    case notAvailable
    /// User has disabled Live Activities for this app
    case disabled
    /// Too many Live Activities are already running
    case limitExceeded
    /// The activity was not found
    case notFound
    /// Failed to start or update the activity
    case operationFailed(reason: String)
}

/// Result of Live Activity operations
public enum LiveActivityResult: Sendable {
    /// Operation succeeded with the activity identifier
    case success(activityId: String)
    /// Operation failed with an error
    case failure(LiveActivityError)
}

/// Protocol for Live Activity management.
///
/// Implementations handle the actual Live Activity lifecycle using
/// ActivityKit on iOS 16.1+.
///
/// ## iOS Implementation Notes
/// - Check ActivityAuthorizationInfo.areActivitiesEnabled
/// - Use Activity<ReminderActivityAttributes> for type-safe activities
/// - Handle activity state changes
/// - Implement proper cleanup when activities end
public protocol LiveActivityService: Sendable {
    
    /// Whether Live Activities are available and enabled
    var isAvailable: Bool { get async }
    
    /// Starts a new Live Activity
    /// - Parameters:
    ///   - content: Content to display
    ///   - identifier: Unique identifier for this activity
    /// - Returns: Result indicating success or failure
    func start(content: LiveActivityContent, identifier: String) async -> LiveActivityResult
    
    /// Updates an existing Live Activity
    /// - Parameters:
    ///   - content: New content to display
    ///   - identifier: Identifier of the activity to update
    /// - Returns: Result indicating success or failure
    func update(content: LiveActivityContent, identifier: String) async -> LiveActivityResult
    
    /// Ends a Live Activity
    /// - Parameters:
    ///   - identifier: Identifier of the activity to end
    ///   - finalContent: Optional final content to show briefly
    /// - Returns: Result indicating success or failure
    func end(identifier: String, finalContent: LiveActivityContent?) async -> LiveActivityResult
    
    /// Ends all Live Activities for this app
    func endAll() async
    
    /// Returns identifiers of all active Live Activities
    func activeActivityIdentifiers() async -> [String]
    
    /// Gets the current state of a Live Activity
    /// - Parameter identifier: The activity to check
    /// - Returns: The activity state
    func state(of identifier: String) async -> LiveActivityState
}

// MARK: - Mock Implementation for Testing

/// A mock Live Activity service for testing purposes.
///
/// This implementation simulates Live Activity behavior without
/// requiring iOS 16.1+ or actual system integration.
public actor MockLiveActivityService: LiveActivityService {
    
    /// Simulated availability state
    public var simulatedAvailability: Bool = true
    
    /// Active activities and their content
    public private(set) var activeActivities: [String: LiveActivityContent] = [:]
    
    /// Activity states
    private var activityStates: [String: LiveActivityState] = [:]
    
    /// Whether operations should fail
    public var simulateFailure: Bool = false
    
    public init() {}
    
    public var isAvailable: Bool {
        get async { simulatedAvailability }
    }
    
    public func start(content: LiveActivityContent, identifier: String) async -> LiveActivityResult {
        if !simulatedAvailability {
            return .failure(.notAvailable)
        }
        if simulateFailure {
            return .failure(.operationFailed(reason: "Simulated failure"))
        }
        activeActivities[identifier] = content
        activityStates[identifier] = .active
        return .success(activityId: identifier)
    }
    
    public func update(content: LiveActivityContent, identifier: String) async -> LiveActivityResult {
        guard activeActivities[identifier] != nil else {
            return .failure(.notFound)
        }
        if simulateFailure {
            return .failure(.operationFailed(reason: "Simulated failure"))
        }
        activeActivities[identifier] = content
        return .success(activityId: identifier)
    }
    
    public func end(identifier: String, finalContent: LiveActivityContent?) async -> LiveActivityResult {
        guard activeActivities[identifier] != nil else {
            return .failure(.notFound)
        }
        activeActivities.removeValue(forKey: identifier)
        activityStates[identifier] = .ended
        return .success(activityId: identifier)
    }
    
    public func endAll() async {
        for id in activeActivities.keys {
            activityStates[id] = .ended
        }
        activeActivities.removeAll()
    }
    
    public func activeActivityIdentifiers() async -> [String] {
        Array(activeActivities.keys)
    }
    
    public func state(of identifier: String) async -> LiveActivityState {
        activityStates[identifier] ?? .unknown
    }
    
    // MARK: - Test Helpers
    
    /// Simulates user dismissing an activity
    public func simulateDismissal(identifier: String) {
        activeActivities.removeValue(forKey: identifier)
        activityStates[identifier] = .dismissed
    }
    
    /// Resets all state
    public func reset() {
        simulatedAvailability = true
        activeActivities.removeAll()
        activityStates.removeAll()
        simulateFailure = false
    }
}
