// ============================================================================
// LOCATION TRIGGER - VALUE OBJECT
// ============================================================================
//
// Defines the geographic conditions that can trigger a reminder.
//
// DESIGN DECISIONS:
// 1. SEPARATION FROM COORDINATE: LocationTrigger adds semantic meaning
//    (trigger radius, enter/exit) on top of raw coordinate data
// 2. TRIGGER TYPES: Supports both arrival (enter) and departure (exit)
//    triggers, which are common use cases for location reminders
// 3. OPTIONAL NAME: Human-readable location names improve UX but aren't
//    required for the trigger logic to function
//
// ============================================================================

import Foundation

/// Defines when a location-based reminder should trigger.
///
/// A location trigger combines a geographic coordinate with a radius and
/// trigger type (enter/exit) to define precise activation conditions.
///
/// ## Example Use Cases
/// - "Remind me when I arrive at the grocery store" (enter trigger)
/// - "Remind me when I leave work" (exit trigger)
///
/// ## Usage
/// ```swift
/// let officeTrigger = LocationTrigger(
///     coordinate: Coordinate(latitude: 37.7749, longitude: -122.4194),
///     radiusMeters: 100,
///     triggerType: .onExit,
///     name: "Office"
/// )
/// ```
public struct LocationTrigger: Sendable {
    
    // MARK: - Trigger Type
    
    /// Defines whether the trigger activates on entering or exiting a region
    public enum TriggerType: String, Sendable, Codable, CaseIterable {
        /// Trigger when the user enters the defined region
        case onEntry
        /// Trigger when the user exits the defined region
        case onExit
        /// Trigger on both entry and exit (useful for check-in/check-out)
        case onBoth
    }
    
    // MARK: - Properties
    
    /// The center point of the trigger region
    public let coordinate: Coordinate
    
    /// The radius of the trigger region in meters
    /// Determines how close the user must be to trigger (for entry)
    /// or how far they must move to trigger (for exit)
    public let radiusMeters: Double
    
    /// When this trigger should activate (entry, exit, or both)
    public let triggerType: TriggerType
    
    /// Optional human-readable name for the location (e.g., "Home", "Office")
    /// Used for display purposes and explainability
    public let name: String?
    
    /// Optional address string for display purposes
    public let address: String?
    
    // MARK: - Initialization
    
    /// Creates a new location trigger
    /// - Parameters:
    ///   - coordinate: The center of the trigger region
    ///   - radiusMeters: The radius in meters (default 100m)
    ///   - triggerType: When to trigger (default: onEntry)
    ///   - name: Optional human-readable name
    ///   - address: Optional address string
    public init(
        coordinate: Coordinate,
        radiusMeters: Double = 100,
        triggerType: TriggerType = .onEntry,
        name: String? = nil,
        address: String? = nil
    ) {
        self.coordinate = coordinate
        // Ensure minimum radius for practical geofencing
        self.radiusMeters = max(radiusMeters, 50)
        self.triggerType = triggerType
        self.name = name
        self.address = address
    }
    
    // MARK: - Evaluation
    
    /// Checks if a transition from one location to another should trigger
    /// - Parameters:
    ///   - previousLocation: The user's previous location (nil if unknown)
    ///   - currentLocation: The user's current location
    /// - Returns: true if this transition triggers the reminder
    public func shouldTrigger(
        previousLocation: Coordinate?,
        currentLocation: Coordinate
    ) -> Bool {
        let isCurrentlyInside = currentLocation.isWithin(
            radiusMeters: radiusMeters,
            of: coordinate
        )
        
        // If we don't know the previous location, we can only detect if we're inside
        guard let previous = previousLocation else {
            // For entry triggers, being inside counts as triggered
            // (user may have opened app while already at location)
            return triggerType != .onExit && isCurrentlyInside
        }
        
        let wasPreviouslyInside = previous.isWithin(
            radiusMeters: radiusMeters,
            of: coordinate
        )
        
        switch triggerType {
        case .onEntry:
            // Trigger only when transitioning from outside to inside
            return !wasPreviouslyInside && isCurrentlyInside
            
        case .onExit:
            // Trigger only when transitioning from inside to outside
            return wasPreviouslyInside && !isCurrentlyInside
            
        case .onBoth:
            // Trigger on any boundary crossing
            return wasPreviouslyInside != isCurrentlyInside
        }
    }
    
    /// Returns a human-readable description of this trigger for UI display
    public var displayDescription: String {
        let locationName = name ?? address ?? coordinate.description
        let action = switch triggerType {
        case .onEntry: "Arriving at"
        case .onExit: "Leaving"
        case .onBoth: "Arriving at or leaving"
        }
        return "\(action) \(locationName)"
    }
}

// MARK: - Hashable

extension LocationTrigger: Hashable {
    public func hash(into hasher: inout Hasher) {
        hasher.combine(coordinate)
        hasher.combine(radiusMeters)
        hasher.combine(triggerType)
    }
}

// MARK: - Equatable

extension LocationTrigger: Equatable {
    public static func == (lhs: LocationTrigger, rhs: LocationTrigger) -> Bool {
        lhs.coordinate == rhs.coordinate &&
        lhs.radiusMeters == rhs.radiusMeters &&
        lhs.triggerType == rhs.triggerType
    }
}

// MARK: - Codable

extension LocationTrigger: Codable {
    // Uses default synthesis for property-based encoding/decoding
}
