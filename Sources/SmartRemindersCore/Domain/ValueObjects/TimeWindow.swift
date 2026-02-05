// ============================================================================
// TIME WINDOW - VALUE OBJECT
// ============================================================================
//
// Represents a time-of-day range during which reminders are appropriate.
//
// DESIGN RATIONALE:
// Time windows enable smart scheduling by defining when users are receptive
// to reminders. This supports features like:
// - "Don't disturb before 9 AM"
// - "Only remind me during work hours"
// - "Evening reminders only"
//
// The window is defined by hour/minute components (not absolute times) so it
// can be evaluated against any calendar day.
//
// ============================================================================

import Foundation

/// A time range within a day, defined by start and end times.
///
/// TimeWindow is used to constrain when reminders can be triggered,
/// enabling features like quiet hours and preferred notification times.
///
/// ## Important Notes
/// - Times are in 24-hour format
/// - Windows can span midnight (e.g., 22:00 to 06:00)
/// - An empty window (start == end) is treated as "any time"
///
/// ## Usage
/// ```swift
/// let workHours = TimeWindow(startHour: 9, startMinute: 0, endHour: 17, endMinute: 0)
/// let evening = TimeWindow(startHour: 18, startMinute: 0, endHour: 22, endMinute: 0)
/// let overnight = TimeWindow(startHour: 22, startMinute: 0, endHour: 6, endMinute: 0) // spans midnight
/// ```
public struct TimeWindow: Sendable {
    
    // MARK: - Properties
    
    /// Start time - hour component (0-23)
    public let startHour: Int
    
    /// Start time - minute component (0-59)
    public let startMinute: Int
    
    /// End time - hour component (0-23)
    public let endHour: Int
    
    /// End time - minute component (0-59)
    public let endMinute: Int
    
    // MARK: - Computed Properties
    
    /// Start time as minutes since midnight
    /// Useful for comparisons
    public var startMinutesSinceMidnight: Int {
        startHour * 60 + startMinute
    }
    
    /// End time as minutes since midnight
    /// Useful for comparisons
    public var endMinutesSinceMidnight: Int {
        endHour * 60 + endMinute
    }
    
    /// Whether this window spans midnight (end time is before start time)
    public var spansMidnight: Bool {
        endMinutesSinceMidnight < startMinutesSinceMidnight
    }
    
    /// Total duration of the window in minutes
    public var durationMinutes: Int {
        if spansMidnight {
            return (24 * 60 - startMinutesSinceMidnight) + endMinutesSinceMidnight
        } else {
            return endMinutesSinceMidnight - startMinutesSinceMidnight
        }
    }
    
    // MARK: - Initialization
    
    /// Creates a time window with the specified start and end times
    /// - Parameters:
    ///   - startHour: Hour of start time (0-23)
    ///   - startMinute: Minute of start time (0-59)
    ///   - endHour: Hour of end time (0-23)
    ///   - endMinute: Minute of end time (0-59)
    public init(
        startHour: Int,
        startMinute: Int = 0,
        endHour: Int,
        endMinute: Int = 0
    ) {
        // Clamp values to valid ranges
        self.startHour = min(max(startHour, 0), 23)
        self.startMinute = min(max(startMinute, 0), 59)
        self.endHour = min(max(endHour, 0), 23)
        self.endMinute = min(max(endMinute, 0), 59)
    }
    
    // MARK: - Time Checking
    
    /// Checks if a given time falls within this window
    /// - Parameters:
    ///   - hour: The hour to check (0-23)
    ///   - minute: The minute to check (0-59)
    /// - Returns: true if the time is within the window
    public func contains(hour: Int, minute: Int) -> Bool {
        let timeMinutes = hour * 60 + minute
        
        if spansMidnight {
            // Window crosses midnight: time is valid if it's after start OR before end
            return timeMinutes >= startMinutesSinceMidnight ||
                   timeMinutes < endMinutesSinceMidnight
        } else {
            // Normal window: time is valid if it's between start and end
            return timeMinutes >= startMinutesSinceMidnight &&
                   timeMinutes < endMinutesSinceMidnight
        }
    }
    
    /// Checks if a given date's time-of-day falls within this window
    /// - Parameters:
    ///   - date: The date to check
    ///   - calendar: The calendar to use (default: current)
    /// - Returns: true if the date's time is within the window
    public func contains(date: Date, calendar: Calendar = .current) -> Bool {
        let hour = calendar.component(.hour, from: date)
        let minute = calendar.component(.minute, from: date)
        return contains(hour: hour, minute: minute)
    }
    
    // MARK: - Next Valid Time Calculation
    
    /// Calculates the next time that falls within this window
    /// If the current time is already within the window, returns the current time
    /// - Parameters:
    ///   - date: The reference date
    ///   - calendar: The calendar to use (default: current)
    /// - Returns: The next date/time within the window
    public func nextValidTime(after date: Date, calendar: Calendar = .current) -> Date {
        // If already in window, return as-is
        if contains(date: date, calendar: calendar) {
            return date
        }
        
        // Calculate start time on the same day
        var components = calendar.dateComponents([.year, .month, .day], from: date)
        components.hour = startHour
        components.minute = startMinute
        components.second = 0
        
        guard let sameDay = calendar.date(from: components) else {
            return date
        }
        
        // If start time today is in the future, use it
        if sameDay > date {
            return sameDay
        }
        
        // Otherwise, use start time tomorrow
        return calendar.date(byAdding: .day, value: 1, to: sameDay) ?? date
    }
}

// MARK: - Common Windows Factory Methods

extension TimeWindow {
    
    /// A window representing all hours (no restriction)
    public static var allDay: TimeWindow {
        TimeWindow(startHour: 0, startMinute: 0, endHour: 23, endMinute: 59)
    }
    
    /// Standard business hours (9 AM to 5 PM)
    public static var businessHours: TimeWindow {
        TimeWindow(startHour: 9, startMinute: 0, endHour: 17, endMinute: 0)
    }
    
    /// Morning hours (6 AM to 12 PM)
    public static var morning: TimeWindow {
        TimeWindow(startHour: 6, startMinute: 0, endHour: 12, endMinute: 0)
    }
    
    /// Afternoon hours (12 PM to 6 PM)
    public static var afternoon: TimeWindow {
        TimeWindow(startHour: 12, startMinute: 0, endHour: 18, endMinute: 0)
    }
    
    /// Evening hours (6 PM to 10 PM)
    public static var evening: TimeWindow {
        TimeWindow(startHour: 18, startMinute: 0, endHour: 22, endMinute: 0)
    }
    
    /// Waking hours (7 AM to 10 PM)
    public static var wakingHours: TimeWindow {
        TimeWindow(startHour: 7, startMinute: 0, endHour: 22, endMinute: 0)
    }
}

// MARK: - Hashable

extension TimeWindow: Hashable {
    public func hash(into hasher: inout Hasher) {
        hasher.combine(startHour)
        hasher.combine(startMinute)
        hasher.combine(endHour)
        hasher.combine(endMinute)
    }
}

// MARK: - Equatable

extension TimeWindow: Equatable {
    public static func == (lhs: TimeWindow, rhs: TimeWindow) -> Bool {
        lhs.startHour == rhs.startHour &&
        lhs.startMinute == rhs.startMinute &&
        lhs.endHour == rhs.endHour &&
        lhs.endMinute == rhs.endMinute
    }
}

// MARK: - Codable

extension TimeWindow: Codable {
    // Uses default synthesis for property-based encoding/decoding
}

// MARK: - CustomStringConvertible

extension TimeWindow: CustomStringConvertible {
    /// Human-readable representation of the time window
    public var description: String {
        let startTime = String(format: "%02d:%02d", startHour, startMinute)
        let endTime = String(format: "%02d:%02d", endHour, endMinute)
        return "\(startTime) - \(endTime)"
    }
}
