// ============================================================================
// PRIORITY - VALUE OBJECT
// ============================================================================
//
// Represents the urgency level of a reminder. Priority affects:
// - Notification presentation (sound, badge, alert style)
// - Ordering in reminder lists
// - Smart scheduling decisions
// - Live Activity prominence
//
// Design Decision: Using an enum with raw Int values allows for:
// 1. Type-safe comparisons
// 2. Easy serialization
// 3. Natural ordering (higher number = higher priority)
// 4. Extensibility for future priority levels
//
// ============================================================================

import Foundation

/// The urgency level of a reminder, affecting notification behavior and scheduling.
///
/// Priority values are ordered numerically, with higher values indicating
/// more urgent reminders. This enables natural sorting and comparison.
///
/// ## Notification Behavior by Priority
/// - **critical**: Immediate notification with sound, persists until acknowledged
/// - **high**: Prominent notification with sound
/// - **normal**: Standard notification
/// - **low**: Quiet notification, may be grouped with others
///
/// ## Usage
/// ```swift
/// let priority = Priority.high
/// if priority > .normal {
///     // Handle high-priority case
/// }
/// ```
public enum Priority: Int, Sendable {
    
    /// Low priority - can be deferred, grouped, or shown quietly
    /// Use for optional tasks, nice-to-haves, or background reminders
    case low = 1
    
    /// Normal/default priority - standard notification behavior
    /// Use for regular tasks and everyday reminders
    case normal = 2
    
    /// High priority - prominent notification with sound
    /// Use for important deadlines and time-sensitive tasks
    case high = 3
    
    /// Critical priority - persistent notification, may interrupt Do Not Disturb
    /// Use sparingly for urgent matters requiring immediate attention
    case critical = 4
}

// MARK: - Comparable

extension Priority: Comparable {
    /// Enables natural comparison between priorities
    /// Higher raw values indicate higher priority
    public static func < (lhs: Priority, rhs: Priority) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}

// MARK: - Codable

extension Priority: Codable {
    // Uses default raw value encoding/decoding
}

// MARK: - CustomStringConvertible

extension Priority: CustomStringConvertible {
    /// Human-readable description for logging and UI display
    public var description: String {
        switch self {
        case .low:
            return "Low"
        case .normal:
            return "Normal"
        case .high:
            return "High"
        case .critical:
            return "Critical"
        }
    }
}

// MARK: - CaseIterable

extension Priority: CaseIterable {
    // Enables iteration over all priority levels
    // Useful for building UI pickers
}

// MARK: - Convenience Properties

extension Priority {
    
    /// Returns the default priority for new reminders
    public static var `default`: Priority {
        .normal
    }
    
    /// Indicates whether this priority should trigger prominent notifications
    public var isProminent: Bool {
        self >= .high
    }
    
    /// Indicates whether this priority may interrupt Do Not Disturb
    public var canInterruptDND: Bool {
        self == .critical
    }
    
    /// Suggested notification sound type for this priority level
    public var suggestedSoundBehavior: SoundBehavior {
        switch self {
        case .low:
            return .silent
        case .normal:
            return .default
        case .high:
            return .prominent
        case .critical:
            return .critical
        }
    }
}

// MARK: - Sound Behavior

/// Suggested notification sound behavior based on priority
public enum SoundBehavior: String, Sendable, Codable {
    /// No sound - visual notification only
    case silent
    /// Default system notification sound
    case `default`
    /// Prominent sound that stands out
    case prominent
    /// Critical alert sound (may bypass Do Not Disturb)
    case critical
}
