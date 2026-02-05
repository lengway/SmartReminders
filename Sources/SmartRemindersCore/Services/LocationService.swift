// ============================================================================
// LOCATION SERVICE - PROTOCOL
// ============================================================================
//
// Abstracts the platform location system for geofencing and position tracking.
//
// WHY A PROTOCOL?
// This package cannot import CoreLocation (iOS-only framework).
// By defining a protocol, we:
// 1. Keep the core package compilable on all platforms
// 2. Enable testing with mock implementations
// 3. Allow the iOS app to provide the real implementation
//
// The iOS app will create a class that:
// - Conforms to this protocol
// - Imports CoreLocation
// - Converts between Coordinate and CLLocationCoordinate2D
// - Sets up CLLocationManager for geofencing
//
// ============================================================================

import Foundation

/// The current authorization status for location services
public enum LocationAuthorizationStatus: String, Sendable {
    /// User hasn't been asked for permission yet
    case notDetermined
    /// User denied location access
    case denied
    /// User granted "when in use" permission
    case authorizedWhenInUse
    /// User granted "always" permission (required for geofencing)
    case authorizedAlways
    /// Location services are restricted (parental controls, etc.)
    case restricted
}

/// Represents a region for geofencing
public struct GeofenceRegion: Sendable, Identifiable {
    /// Unique identifier for this region
    public let id: String
    
    /// Center coordinate of the region
    public let center: Coordinate
    
    /// Radius in meters
    public let radius: Double
    
    /// Whether to notify on entry
    public let notifyOnEntry: Bool
    
    /// Whether to notify on exit
    public let notifyOnExit: Bool
    
    /// Creates a geofence region
    public init(
        id: String,
        center: Coordinate,
        radius: Double,
        notifyOnEntry: Bool = true,
        notifyOnExit: Bool = false
    ) {
        self.id = id
        self.center = center
        self.radius = radius
        self.notifyOnEntry = notifyOnEntry
        self.notifyOnExit = notifyOnExit
    }
    
    /// Creates a geofence region from a LocationTrigger
    public static func from(trigger: LocationTrigger, reminderId: ReminderId) -> GeofenceRegion {
        GeofenceRegion(
            id: reminderId.stringValue,
            center: trigger.coordinate,
            radius: trigger.radiusMeters,
            notifyOnEntry: trigger.triggerType == .onEntry || trigger.triggerType == .onBoth,
            notifyOnExit: trigger.triggerType == .onExit || trigger.triggerType == .onBoth
        )
    }
}

/// Events that can occur with geofences
public enum GeofenceEvent: Sendable {
    /// User entered a monitored region
    case entered(regionId: String, at: Date)
    /// User exited a monitored region
    case exited(regionId: String, at: Date)
    /// Monitoring failed for a region
    case monitoringFailed(regionId: String, error: String)
}

/// Errors that can occur with location operations
public enum LocationError: Error, Sendable {
    /// Location services are disabled system-wide
    case servicesDisabled
    /// Permission was denied by the user
    case permissionDenied
    /// The requested region is invalid
    case invalidRegion(reason: String)
    /// Maximum number of monitored regions exceeded
    case regionLimitExceeded
    /// Location could not be determined
    case locationUnavailable
    /// Unknown error
    case unknown(String)
}

/// Protocol for location services.
///
/// Implementations handle location tracking and geofencing using
/// platform-specific APIs (e.g., CoreLocation on iOS).
///
/// ## iOS Implementation Notes
/// - Use CLLocationManager for location updates
/// - Use region monitoring for geofencing
/// - Handle authorization state changes
/// - Convert between Coordinate and CLLocationCoordinate2D
public protocol LocationService: Sendable {
    
    /// The current authorization status
    var authorizationStatus: LocationAuthorizationStatus { get async }
    
    /// Requests "when in use" location permission
    /// - Returns: The resulting authorization status
    func requestWhenInUseAuthorization() async -> LocationAuthorizationStatus
    
    /// Requests "always" location permission (required for geofencing)
    /// - Returns: The resulting authorization status
    func requestAlwaysAuthorization() async -> LocationAuthorizationStatus
    
    /// Gets the user's current location
    /// - Returns: The current coordinate, or throws if unavailable
    func getCurrentLocation() async throws -> Coordinate
    
    /// Starts monitoring a geofence region
    /// - Parameter region: The region to monitor
    /// - Throws: LocationError if monitoring fails
    func startMonitoring(region: GeofenceRegion) async throws
    
    /// Stops monitoring a geofence region
    /// - Parameter regionId: The identifier of the region to stop monitoring
    func stopMonitoring(regionId: String) async
    
    /// Stops monitoring all geofence regions
    func stopMonitoringAllRegions() async
    
    /// Returns all currently monitored region identifiers
    func monitoredRegionIdentifiers() async -> [String]
    
    /// Checks if the user is currently inside a region
    /// - Parameter regionId: The region to check
    /// - Returns: true if inside, false if outside, nil if unknown
    func isInsideRegion(regionId: String) async -> Bool?
    
    /// Registers a handler for geofence events
    /// - Parameter handler: Closure called when geofence events occur
    func onGeofenceEvent(_ handler: @escaping @Sendable (GeofenceEvent) -> Void) async
}

// MARK: - Mock Implementation for Testing

/// A mock location service for testing purposes.
///
/// This implementation simulates location behavior and geofencing
/// without accessing actual device location services.
public actor MockLocationService: LocationService {
    
    /// Simulated current location
    public var currentLocation: Coordinate?
    
    /// Simulated authorization status
    public var simulatedAuthorizationStatus: LocationAuthorizationStatus = .notDetermined
    
    /// Monitored regions
    public private(set) var monitoredRegions: [String: GeofenceRegion] = [:]
    
    /// Regions the user is currently "inside"
    public var insideRegions: Set<String> = []
    
    /// Registered event handler
    private var eventHandler: (@Sendable (GeofenceEvent) -> Void)?
    
    /// Whether to simulate location unavailable errors
    public var simulateLocationUnavailable: Bool = false
    
    public init() {}
    
    public var authorizationStatus: LocationAuthorizationStatus {
        get async { simulatedAuthorizationStatus }
    }
    
    public func requestWhenInUseAuthorization() async -> LocationAuthorizationStatus {
        if simulatedAuthorizationStatus == .notDetermined {
            simulatedAuthorizationStatus = .authorizedWhenInUse
        }
        return simulatedAuthorizationStatus
    }
    
    public func requestAlwaysAuthorization() async -> LocationAuthorizationStatus {
        if simulatedAuthorizationStatus == .notDetermined ||
           simulatedAuthorizationStatus == .authorizedWhenInUse {
            simulatedAuthorizationStatus = .authorizedAlways
        }
        return simulatedAuthorizationStatus
    }
    
    public func getCurrentLocation() async throws -> Coordinate {
        if simulateLocationUnavailable {
            throw LocationError.locationUnavailable
        }
        guard let location = currentLocation else {
            throw LocationError.locationUnavailable
        }
        return location
    }
    
    public func startMonitoring(region: GeofenceRegion) async throws {
        guard simulatedAuthorizationStatus == .authorizedAlways else {
            throw LocationError.permissionDenied
        }
        monitoredRegions[region.id] = region
    }
    
    public func stopMonitoring(regionId: String) async {
        monitoredRegions.removeValue(forKey: regionId)
    }
    
    public func stopMonitoringAllRegions() async {
        monitoredRegions.removeAll()
    }
    
    public func monitoredRegionIdentifiers() async -> [String] {
        Array(monitoredRegions.keys)
    }
    
    public func isInsideRegion(regionId: String) async -> Bool? {
        guard monitoredRegions[regionId] != nil else { return nil }
        return insideRegions.contains(regionId)
    }
    
    public func onGeofenceEvent(_ handler: @escaping @Sendable (GeofenceEvent) -> Void) async {
        self.eventHandler = handler
    }
    
    // MARK: - Test Helpers
    
    /// Simulates entering a region
    public func simulateEntry(regionId: String) {
        guard monitoredRegions[regionId] != nil else { return }
        insideRegions.insert(regionId)
        eventHandler?(.entered(regionId: regionId, at: Date()))
    }
    
    /// Simulates exiting a region
    public func simulateExit(regionId: String) {
        guard monitoredRegions[regionId] != nil else { return }
        insideRegions.remove(regionId)
        eventHandler?(.exited(regionId: regionId, at: Date()))
    }
    
    /// Resets all state
    public func reset() {
        currentLocation = nil
        simulatedAuthorizationStatus = .notDetermined
        monitoredRegions.removeAll()
        insideRegions.removeAll()
        eventHandler = nil
        simulateLocationUnavailable = false
    }
}
