// ============================================================================
// REMINDER ID - VALUE OBJECT
// ============================================================================
//
// A type-safe identifier for Reminder entities. Using a dedicated type instead
// of raw UUID provides several benefits:
//
// 1. TYPE SAFETY: Prevents mixing up different ID types (e.g., passing a
//    UserId where ReminderId is expected)
// 2. DOMAIN EXPRESSIVENESS: Code clearly indicates what kind of ID is used
// 3. FUTURE FLEXIBILITY: Can change underlying representation without
//    affecting client code
// 4. VALIDATION: Can enforce ID format rules if needed
//
// ============================================================================

import Foundation

/// A unique identifier for a Reminder entity.
///
/// This value object wraps a UUID to provide type safety and domain clarity.
/// It conforms to common protocols to enable use in collections, serialization,
/// and comparison operations.
///
/// ## Usage
/// ```swift
/// let id = ReminderId()           // Generate new ID
/// let id = ReminderId.new()       // Alternative factory method
/// let existing = ReminderId(uuid: savedUUID)  // Recreate from storage
/// ```
public struct ReminderId: Hashable, Sendable {
    
    // MARK: - Properties
    
    /// The underlying UUID value
    /// Kept internal to encapsulate the representation
    public let value: UUID
    
    // MARK: - Initialization
    
    /// Creates a new ReminderId with a randomly generated UUID
    public init() {
        self.value = UUID()
    }
    
    /// Creates a ReminderId from an existing UUID
    /// Use this when reconstructing from persisted data
    /// - Parameter uuid: The UUID to wrap
    public init(uuid: UUID) {
        self.value = uuid
    }
    
    /// Creates a ReminderId from a string representation
    /// Returns nil if the string is not a valid UUID format
    /// - Parameter string: The string representation of a UUID
    public init?(string: String) {
        guard let uuid = UUID(uuidString: string) else {
            return nil
        }
        self.value = uuid
    }
    
    // MARK: - Factory Methods
    
    /// Factory method to create a new ReminderId
    /// Provides a more expressive alternative to the default initializer
    public static func new() -> ReminderId {
        ReminderId()
    }
    
    // MARK: - String Conversion
    
    /// Returns the string representation of the underlying UUID
    /// Useful for persistence, logging, and debugging
    public var stringValue: String {
        value.uuidString
    }
}

// MARK: - CustomStringConvertible

extension ReminderId: CustomStringConvertible {
    /// Provides a human-readable description for logging and debugging
    public var description: String {
        "ReminderId(\(value.uuidString.prefix(8))...)"
    }
}

// MARK: - Codable

extension ReminderId: Codable {
    /// Encodes the ReminderId as its underlying UUID
    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(value)
    }
    
    /// Decodes a ReminderId from its UUID representation
    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        self.value = try container.decode(UUID.self)
    }
}

// MARK: - Equatable

extension ReminderId: Equatable {
    /// Two ReminderIds are equal if their underlying UUIDs are equal
    public static func == (lhs: ReminderId, rhs: ReminderId) -> Bool {
        lhs.value == rhs.value
    }
}
