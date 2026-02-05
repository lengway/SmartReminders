// ============================================================================
// RULE CONTEXT - RULES ENGINE INPUT
// ============================================================================
//
// Provides all contextual information needed to evaluate reminder rules.
//
// DESIGN RATIONALE:
// Instead of passing many individual parameters to rule evaluation methods,
// we bundle all context into a single type. This approach:
//
// 1. EXTENSIBILITY: New context can be added without changing signatures
// 2. TESTABILITY: Easy to create mock contexts for testing
// 3. CLARITY: Clear what information rules have access to
// 4. IMMUTABILITY: Context is read-only during evaluation
//
// ============================================================================

import Foundation

/// Provides context for rule evaluation, including current conditions and user data.
///
/// RuleContext bundles all the information that rules need to make decisions.
/// It includes the current time and location, user behavior patterns, and
/// any other relevant state.
///
/// ## Usage
/// ```swift
/// let context = RuleContext(
///     currentTime: Date(),
///     currentLocation: userLocation,
///     userBehavior: storedBehavior,
///     deviceState: .active
/// )
///
/// let decision = rule.evaluate(reminder: reminder, context: context)
/// ```
public struct RuleContext: Sendable {
    
    // MARK: - Device State
    
    /// Represents the current state of the user's device
    public enum DeviceState: String, Sendable, Codable {
        /// Device is active and user is likely engaged
        case active
        /// Device is idle but not locked
        case idle
        /// Device is locked
        case locked
        /// Device is in Do Not Disturb mode
        case doNotDisturb
        /// Device state is unknown
        case unknown
    }
    
    // MARK: - Properties
    
    /// The current date/time for evaluation
    /// Using an explicit time (rather than Date()) enables deterministic testing
    public let currentTime: Date
    
    /// The user's current location (nil if unknown or unavailable)
    public let currentLocation: Coordinate?
    
    /// The user's previous known location (for movement detection)
    public let previousLocation: Coordinate?
    
    /// Historical user behavior patterns
    public let userBehavior: UserBehavior
    
    /// Current device state
    public let deviceState: DeviceState
    
    /// Calendar for date calculations (enables timezone handling)
    public let calendar: Calendar
    
    /// Additional custom context values
    /// Useful for extending context without modifying this type
    public let customContext: [String: String]
    
    // MARK: - Computed Properties
    
    /// The current hour of day (0-23)
    public var currentHour: Int {
        calendar.component(.hour, from: currentTime)
    }
    
    /// The current day of week (1-7, Sunday = 1)
    public var currentDayOfWeek: Int {
        calendar.component(.weekday, from: currentTime)
    }
    
    /// Whether the current time is during typical waking hours (7 AM - 10 PM)
    public var isDuringWakingHours: Bool {
        currentHour >= 7 && currentHour < 22
    }
    
    /// Whether the current time is during typical work hours (9 AM - 5 PM, weekdays)
    public var isDuringWorkHours: Bool {
        let isWeekday = currentDayOfWeek >= 2 && currentDayOfWeek <= 6
        let isWorkTime = currentHour >= 9 && currentHour < 17
        return isWeekday && isWorkTime
    }
    
    /// Whether the device is in a state suitable for notifications
    public var canNotify: Bool {
        switch deviceState {
        case .active, .idle:
            return true
        case .locked, .doNotDisturb, .unknown:
            return false
        }
    }
    
    /// Whether location data is available
    public var hasLocationData: Bool {
        currentLocation != nil
    }
    
    /// Whether there has been significant movement since the previous location
    public var hasMovedSignificantly: Bool {
        guard let current = currentLocation,
              let previous = previousLocation else {
            return false
        }
        // Consider movement of more than 50 meters as significant
        return current.distance(to: previous) > 50
    }
    
    // MARK: - Initialization
    
    /// Creates a new rule context with all required information
    /// - Parameters:
    ///   - currentTime: The time for evaluation (defaults to now)
    ///   - currentLocation: The user's current location
    ///   - previousLocation: The user's previous location
    ///   - userBehavior: Historical behavior patterns
    ///   - deviceState: Current device state
    ///   - calendar: Calendar for date calculations
    ///   - customContext: Additional context values
    public init(
        currentTime: Date = Date(),
        currentLocation: Coordinate? = nil,
        previousLocation: Coordinate? = nil,
        userBehavior: UserBehavior = UserBehavior(),
        deviceState: DeviceState = .unknown,
        calendar: Calendar = .current,
        customContext: [String: String] = [:]
    ) {
        self.currentTime = currentTime
        self.currentLocation = currentLocation
        self.previousLocation = previousLocation
        self.userBehavior = userBehavior
        self.deviceState = deviceState
        self.calendar = calendar
        self.customContext = customContext
    }
    
    // MARK: - Factory Methods
    
    /// Creates a minimal context for testing with just a time
    public static func forTesting(
        at time: Date,
        location: Coordinate? = nil,
        behavior: UserBehavior = UserBehavior()
    ) -> RuleContext {
        RuleContext(
            currentTime: time,
            currentLocation: location,
            userBehavior: behavior,
            deviceState: .active
        )
    }
    
    /// Creates a context with updated location
    public func withLocation(_ location: Coordinate) -> RuleContext {
        RuleContext(
            currentTime: currentTime,
            currentLocation: location,
            previousLocation: currentLocation, // Current becomes previous
            userBehavior: userBehavior,
            deviceState: deviceState,
            calendar: calendar,
            customContext: customContext
        )
    }
    
    /// Creates a context with updated device state
    public func withDeviceState(_ state: DeviceState) -> RuleContext {
        RuleContext(
            currentTime: currentTime,
            currentLocation: currentLocation,
            previousLocation: previousLocation,
            userBehavior: userBehavior,
            deviceState: state,
            calendar: calendar,
            customContext: customContext
        )
    }
    
    /// Creates a context with updated time (for testing time progression)
    public func advancedBy(_ interval: TimeInterval) -> RuleContext {
        RuleContext(
            currentTime: currentTime.addingTimeInterval(interval),
            currentLocation: currentLocation,
            previousLocation: previousLocation,
            userBehavior: userBehavior,
            deviceState: deviceState,
            calendar: calendar,
            customContext: customContext
        )
    }
}

// MARK: - Codable

extension RuleContext: Codable {
    // Uses default synthesis - all properties are Codable
}
