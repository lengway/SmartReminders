// ============================================================================
// NOTIFICATION SERVICE - PROTOCOL
// ============================================================================
//
// Abstracts the platform notification system for reminder delivery.
//
// WHY A PROTOCOL?
// This package cannot import UserNotifications (iOS-only framework).
// By defining a protocol, we:
// 1. Keep the core package compilable on all platforms
// 2. Enable testing with mock implementations
// 3. Allow the iOS app to provide the real implementation
//
// The iOS app will create a class that:
// - Conforms to this protocol
// - Imports UserNotifications
// - Translates our domain types to UNNotificationRequest
//
// ============================================================================

import Foundation

/// The result of attempting to schedule or deliver a notification
public enum NotificationResult: Sendable {
    /// Notification was successfully scheduled/delivered
    case success(notificationId: String)
    /// Notification failed with an error
    case failure(NotificationError)
}

/// Errors that can occur during notification operations
public enum NotificationError: Error, Sendable {
    /// User has not granted notification permissions
    case permissionDenied
    /// The system refused to schedule the notification
    case schedulingFailed(reason: String)
    /// The notification request was invalid
    case invalidRequest(reason: String)
    /// A notification with this ID was not found
    case notFound
    /// Unknown or unexpected error
    case unknown(Error)
}

/// Configuration for how a notification should be presented
public struct NotificationContent: Sendable {
    /// The main title of the notification
    public let title: String
    
    /// The subtitle (smaller text below title)
    public let subtitle: String?
    
    /// The body text of the notification
    public let body: String
    
    /// Badge number to show on app icon (nil to leave unchanged)
    public let badgeCount: Int?
    
    /// Sound behavior for this notification
    public let sound: SoundBehavior
    
    /// Category identifier for actionable notifications
    public let categoryIdentifier: String?
    
    /// Custom data to include with the notification
    public let userInfo: [String: String]
    
    /// Thread identifier for grouping notifications
    public let threadIdentifier: String?
    
    /// Creates notification content
    public init(
        title: String,
        subtitle: String? = nil,
        body: String,
        badgeCount: Int? = nil,
        sound: SoundBehavior = .default,
        categoryIdentifier: String? = nil,
        userInfo: [String: String] = [:],
        threadIdentifier: String? = nil
    ) {
        self.title = title
        self.subtitle = subtitle
        self.body = body
        self.badgeCount = badgeCount
        self.sound = sound
        self.categoryIdentifier = categoryIdentifier
        self.userInfo = userInfo
        self.threadIdentifier = threadIdentifier
    }
    
    /// Creates notification content from a reminder
    public static func from(reminder: Reminder, explanation: String? = nil) -> NotificationContent {
        NotificationContent(
            title: reminder.title,
            subtitle: reminder.category,
            body: explanation ?? reminder.notes ?? "",
            sound: reminder.priority.suggestedSoundBehavior,
            categoryIdentifier: "reminder",
            userInfo: ["reminderId": reminder.id.stringValue],
            threadIdentifier: reminder.category
        )
    }
}

/// Protocol for notification delivery services.
///
/// Implementations of this protocol handle the actual notification delivery
/// using platform-specific APIs (e.g., UserNotifications on iOS).
///
/// ## iOS Implementation Example
/// ```swift
/// class iOSNotificationService: NotificationService {
///     func schedule(content: NotificationContent, at date: Date, identifier: String) async -> NotificationResult {
///         // Use UNUserNotificationCenter to schedule
///     }
/// }
/// ```
public protocol NotificationService: Sendable {
    
    /// Requests notification permission from the user
    /// - Returns: true if permission was granted
    func requestPermission() async -> Bool
    
    /// Checks the current notification permission status
    /// - Returns: true if notifications are authorized
    func checkPermissionStatus() async -> Bool
    
    /// Schedules a notification for a specific date/time
    /// - Parameters:
    ///   - content: The notification content to display
    ///   - date: When to deliver the notification
    ///   - identifier: Unique identifier for this notification
    /// - Returns: Result indicating success or failure
    func schedule(
        content: NotificationContent,
        at date: Date,
        identifier: String
    ) async -> NotificationResult
    
    /// Schedules a notification to appear immediately
    /// - Parameters:
    ///   - content: The notification content to display
    ///   - identifier: Unique identifier for this notification
    /// - Returns: Result indicating success or failure
    func scheduleImmediate(
        content: NotificationContent,
        identifier: String
    ) async -> NotificationResult
    
    /// Cancels a scheduled notification
    /// - Parameter identifier: The identifier of the notification to cancel
    func cancel(identifier: String) async
    
    /// Cancels all scheduled notifications
    func cancelAll() async
    
    /// Returns all pending notification identifiers
    func pendingNotificationIdentifiers() async -> [String]
    
    /// Updates the app badge count
    /// - Parameter count: The badge count (0 to clear)
    func updateBadgeCount(_ count: Int) async
}

// MARK: - Mock Implementation for Testing

/// A mock notification service for testing purposes.
///
/// This implementation records all operations for verification in tests
/// without actually scheduling any system notifications.
public actor MockNotificationService: NotificationService {
    
    /// Records of scheduled notifications
    public private(set) var scheduledNotifications: [(content: NotificationContent, date: Date?, identifier: String)] = []
    
    /// Records of cancelled notification identifiers
    public private(set) var cancelledIdentifiers: [String] = []
    
    /// Whether permission is granted (configurable for testing)
    public var permissionGranted: Bool = true
    
    /// Whether scheduling should fail (configurable for testing)
    public var shouldFailScheduling: Bool = false
    
    public init() {}
    
    public func requestPermission() async -> Bool {
        return permissionGranted
    }
    
    public func checkPermissionStatus() async -> Bool {
        return permissionGranted
    }
    
    public func schedule(
        content: NotificationContent,
        at date: Date,
        identifier: String
    ) async -> NotificationResult {
        if shouldFailScheduling {
            return .failure(.schedulingFailed(reason: "Mock failure"))
        }
        scheduledNotifications.append((content, date, identifier))
        return .success(notificationId: identifier)
    }
    
    public func scheduleImmediate(
        content: NotificationContent,
        identifier: String
    ) async -> NotificationResult {
        if shouldFailScheduling {
            return .failure(.schedulingFailed(reason: "Mock failure"))
        }
        scheduledNotifications.append((content, nil, identifier))
        return .success(notificationId: identifier)
    }
    
    public func cancel(identifier: String) async {
        cancelledIdentifiers.append(identifier)
        scheduledNotifications.removeAll { $0.identifier == identifier }
    }
    
    public func cancelAll() async {
        cancelledIdentifiers.append(contentsOf: scheduledNotifications.map { $0.identifier })
        scheduledNotifications.removeAll()
    }
    
    public func pendingNotificationIdentifiers() async -> [String] {
        scheduledNotifications.map { $0.identifier }
    }
    
    public func updateBadgeCount(_ count: Int) async {
        // No-op for mock
    }
    
    /// Resets all recorded data (for test cleanup)
    public func reset() {
        scheduledNotifications.removeAll()
        cancelledIdentifiers.removeAll()
    }
}
