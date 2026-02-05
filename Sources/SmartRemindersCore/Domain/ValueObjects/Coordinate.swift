// ============================================================================
// COORDINATE - VALUE OBJECT
// ============================================================================
//
// Platform-agnostic representation of a geographic coordinate.
//
// DESIGN RATIONALE:
// We intentionally avoid importing CoreLocation to keep this package
// platform-independent. This struct mirrors CLLocationCoordinate2D's
// functionality while remaining compilable on Linux and Windows.
//
// When integrating with iOS, the LocationService protocol implementation
// will convert between Coordinate and CLLocationCoordinate2D as needed.
//
// ============================================================================

import Foundation

/// A geographic coordinate represented by latitude and longitude.
///
/// This is a platform-agnostic alternative to CLLocationCoordinate2D,
/// allowing the business logic to work with location data without
/// depending on CoreLocation.
///
/// ## Coordinate System
/// - Latitude: -90° (South Pole) to +90° (North Pole)
/// - Longitude: -180° (West) to +180° (East)
///
/// ## Usage
/// ```swift
/// let sanFrancisco = Coordinate(latitude: 37.7749, longitude: -122.4194)
/// let distance = sanFrancisco.distance(to: losAngeles)
/// ```
public struct Coordinate: Sendable {
    
    // MARK: - Properties
    
    /// Latitude in degrees (-90 to +90)
    /// Positive values indicate North, negative indicate South
    public let latitude: Double
    
    /// Longitude in degrees (-180 to +180)
    /// Positive values indicate East, negative indicate West
    public let longitude: Double
    
    // MARK: - Initialization
    
    /// Creates a coordinate with the specified latitude and longitude
    /// - Parameters:
    ///   - latitude: Latitude in degrees (-90 to +90)
    ///   - longitude: Longitude in degrees (-180 to +180)
    public init(latitude: Double, longitude: Double) {
        // Clamp values to valid ranges
        self.latitude = min(max(latitude, -90), 90)
        self.longitude = min(max(longitude, -180), 180)
    }
    
    // MARK: - Distance Calculation
    
    /// Calculates the great-circle distance to another coordinate
    /// Uses the Haversine formula for accuracy on a spherical Earth
    /// - Parameter other: The destination coordinate
    /// - Returns: Distance in meters
    public func distance(to other: Coordinate) -> Double {
        // Earth's radius in meters
        let earthRadius: Double = 6_371_000
        
        // Convert to radians
        let lat1 = latitude * .pi / 180
        let lat2 = other.latitude * .pi / 180
        let deltaLat = (other.latitude - latitude) * .pi / 180
        let deltaLon = (other.longitude - longitude) * .pi / 180
        
        // Haversine formula
        let a = sin(deltaLat / 2) * sin(deltaLat / 2) +
                cos(lat1) * cos(lat2) *
                sin(deltaLon / 2) * sin(deltaLon / 2)
        let c = 2 * atan2(sqrt(a), sqrt(1 - a))
        
        return earthRadius * c
    }
    
    /// Checks if this coordinate is within a specified radius of another coordinate
    /// - Parameters:
    ///   - other: The center coordinate to check against
    ///   - radius: The radius in meters
    /// - Returns: true if within the radius, false otherwise
    public func isWithin(radiusMeters radius: Double, of other: Coordinate) -> Bool {
        distance(to: other) <= radius
    }
}

// MARK: - Equatable

extension Coordinate: Equatable {
    /// Two coordinates are equal if their latitude and longitude match
    /// Note: Uses exact equality - for proximity checks, use isWithin(radiusMeters:of:)
    public static func == (lhs: Coordinate, rhs: Coordinate) -> Bool {
        lhs.latitude == rhs.latitude && lhs.longitude == rhs.longitude
    }
}

// MARK: - Hashable

extension Coordinate: Hashable {
    public func hash(into hasher: inout Hasher) {
        hasher.combine(latitude)
        hasher.combine(longitude)
    }
}

// MARK: - Codable

extension Coordinate: Codable {
    // Uses default synthesis for property-based encoding/decoding
}

// MARK: - CustomStringConvertible

extension Coordinate: CustomStringConvertible {
    /// Provides a human-readable representation of the coordinate
    public var description: String {
        let latDirection = latitude >= 0 ? "N" : "S"
        let lonDirection = longitude >= 0 ? "E" : "W"
        return String(format: "%.4f°%@ %.4f°%@", 
                      abs(latitude), latDirection, 
                      abs(longitude), lonDirection)
    }
}

// MARK: - Well-Known Locations

extension Coordinate {
    
    /// A coordinate representing an invalid or unknown location
    /// Useful as a placeholder or default value
    public static let invalid = Coordinate(latitude: 0, longitude: 0)
    
    /// Checks if this coordinate is likely a valid, intentional location
    /// (Not at the null island 0,0)
    public var isValid: Bool {
        !(latitude == 0 && longitude == 0)
    }
}
