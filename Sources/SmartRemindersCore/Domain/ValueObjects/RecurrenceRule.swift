// ============================================================================
// RECURRENCE RULE - VALUE OBJECT
// ============================================================================
//
// Defines how and when a reminder should repeat after completion.
//
// DESIGN CONSIDERATIONS:
// 1. FLEXIBILITY: Supports common patterns (daily, weekly) and custom intervals
// 2. END CONDITIONS: Reminders can repeat indefinitely, until a date, or for
//    a specific count
// 3. NEXT OCCURRENCE CALCULATION: Provides methods to compute the next trigger
//    date based on the recurrence pattern
// 4. SERIALIZATION: Fully Codable for persistence
//
// ============================================================================

import Foundation

/// Defines how a reminder repeats over time.
///
/// Recurrence rules support various patterns from simple daily reminders
/// to complex weekly schedules with specific days.
///
/// ## Example Patterns
/// - Daily at 9 AM
/// - Every weekday (Mon-Fri)
/// - Weekly on Tuesdays and Thursdays
/// - Monthly on the 15th
/// - Every 2 weeks
///
/// ## Usage
/// ```swift
/// let dailyRule = RecurrenceRule(frequency: .daily)
/// let weekdayRule = RecurrenceRule(frequency: .weekly, daysOfWeek: [.monday, .tuesday, .wednesday, .thursday, .friday])
/// let limitedRule = RecurrenceRule(frequency: .daily, endCondition: .afterOccurrences(10))
/// ```
public struct RecurrenceRule: Sendable {
    
    // MARK: - Frequency
    
    /// The base frequency of recurrence
    public enum Frequency: String, Sendable, Codable, CaseIterable {
        case daily
        case weekly
        case biweekly
        case monthly
        case yearly
    }
    
    // MARK: - Day of Week
    
    /// Days of the week for weekly recurrence rules
    public enum DayOfWeek: Int, Sendable, Codable, CaseIterable {
        case sunday = 1
        case monday = 2
        case tuesday = 3
        case wednesday = 4
        case thursday = 5
        case friday = 6
        case saturday = 7
        
        /// Returns the localized name of the day
        public var name: String {
            switch self {
            case .sunday: return "Sunday"
            case .monday: return "Monday"
            case .tuesday: return "Tuesday"
            case .wednesday: return "Wednesday"
            case .thursday: return "Thursday"
            case .friday: return "Friday"
            case .saturday: return "Saturday"
            }
        }
        
        /// Short form of the day name
        public var shortName: String {
            String(name.prefix(3))
        }
    }
    
    // MARK: - End Condition
    
    /// Defines when the recurrence should stop
    public enum EndCondition: Sendable, Codable, Equatable {
        /// Never ends - repeats indefinitely
        case never
        /// Ends after a specific date
        case onDate(Date)
        /// Ends after a specific number of occurrences
        case afterOccurrences(Int)
    }
    
    // MARK: - Properties
    
    /// The base frequency of repetition
    public let frequency: Frequency
    
    /// Interval multiplier for the frequency
    /// e.g., interval=2 with frequency=.weekly means every 2 weeks
    public let interval: Int
    
    /// Specific days of the week for weekly recurrence
    /// Empty means all days matching the frequency
    public let daysOfWeek: Set<DayOfWeek>
    
    /// Specific day of the month for monthly recurrence (1-31)
    /// nil means same day as the original reminder
    public let dayOfMonth: Int?
    
    /// When the recurrence should end
    public let endCondition: EndCondition
    
    // MARK: - Initialization
    
    /// Creates a new recurrence rule
    /// - Parameters:
    ///   - frequency: How often to repeat (daily, weekly, etc.)
    ///   - interval: Multiplier for frequency (default 1)
    ///   - daysOfWeek: Specific days for weekly rules (default empty = all)
    ///   - dayOfMonth: Specific day for monthly rules (default nil = same day)
    ///   - endCondition: When to stop repeating (default never)
    public init(
        frequency: Frequency,
        interval: Int = 1,
        daysOfWeek: Set<DayOfWeek> = [],
        dayOfMonth: Int? = nil,
        endCondition: EndCondition = .never
    ) {
        self.frequency = frequency
        self.interval = max(1, interval)
        self.daysOfWeek = daysOfWeek
        self.dayOfMonth = dayOfMonth.map { min(max($0, 1), 31) }
        self.endCondition = endCondition
    }
    
    // MARK: - Common Patterns Factory Methods
    
    /// Creates a daily recurrence rule
    public static var daily: RecurrenceRule {
        RecurrenceRule(frequency: .daily)
    }
    
    /// Creates a weekday-only recurrence rule (Monday through Friday)
    public static var weekdays: RecurrenceRule {
        RecurrenceRule(
            frequency: .weekly,
            daysOfWeek: [.monday, .tuesday, .wednesday, .thursday, .friday]
        )
    }
    
    /// Creates a weekend-only recurrence rule (Saturday and Sunday)
    public static var weekends: RecurrenceRule {
        RecurrenceRule(
            frequency: .weekly,
            daysOfWeek: [.saturday, .sunday]
        )
    }
    
    /// Creates a weekly recurrence rule on the same day
    public static var weekly: RecurrenceRule {
        RecurrenceRule(frequency: .weekly)
    }
    
    /// Creates a monthly recurrence rule
    public static var monthly: RecurrenceRule {
        RecurrenceRule(frequency: .monthly)
    }
    
    // MARK: - Next Occurrence Calculation
    
    /// Calculates the next occurrence date after a given date
    /// - Parameters:
    ///   - date: The reference date to calculate from
    ///   - calendar: The calendar to use for calculations (default: current)
    /// - Returns: The next occurrence date, or nil if the rule has ended
    public func nextOccurrence(
        after date: Date,
        calendar: Calendar = .current
    ) -> Date? {
        // Check end condition
        switch endCondition {
        case .never:
            break
        case .onDate(let endDate):
            if date >= endDate {
                return nil
            }
        case .afterOccurrences:
            // Note: Occurrence counting requires external state tracking
            // This method assumes the count hasn't been reached yet
            break
        }
        
        var nextDate = date
        
        switch frequency {
        case .daily:
            nextDate = calendar.date(byAdding: .day, value: interval, to: date) ?? date
            
        case .weekly:
            if daysOfWeek.isEmpty {
                // Simple weekly - same day next week
                nextDate = calendar.date(byAdding: .weekOfYear, value: interval, to: date) ?? date
            } else {
                // Find next matching day of week
                nextDate = findNextMatchingDayOfWeek(after: date, calendar: calendar) ?? date
            }
            
        case .biweekly:
            nextDate = calendar.date(byAdding: .weekOfYear, value: 2 * interval, to: date) ?? date
            
        case .monthly:
            nextDate = calendar.date(byAdding: .month, value: interval, to: date) ?? date
            if let day = dayOfMonth {
                var components = calendar.dateComponents([.year, .month], from: nextDate)
                components.day = min(day, daysInMonth(for: nextDate, calendar: calendar))
                nextDate = calendar.date(from: components) ?? nextDate
            }
            
        case .yearly:
            nextDate = calendar.date(byAdding: .year, value: interval, to: date) ?? date
        }
        
        // Verify against end date
        if case .onDate(let endDate) = endCondition, nextDate > endDate {
            return nil
        }
        
        return nextDate
    }
    
    // MARK: - Private Helpers
    
    /// Finds the next date matching one of the specified days of week
    private func findNextMatchingDayOfWeek(
        after date: Date,
        calendar: Calendar
    ) -> Date? {
        var searchDate = calendar.date(byAdding: .day, value: 1, to: date) ?? date
        
        // Search up to 14 days ahead (covers weekly interval of 2)
        for _ in 0..<(7 * interval) {
            let weekday = calendar.component(.weekday, from: searchDate)
            if let dayOfWeek = DayOfWeek(rawValue: weekday),
               daysOfWeek.contains(dayOfWeek) {
                return searchDate
            }
            searchDate = calendar.date(byAdding: .day, value: 1, to: searchDate) ?? searchDate
        }
        
        return nil
    }
    
    /// Returns the number of days in the month containing the given date
    private func daysInMonth(for date: Date, calendar: Calendar) -> Int {
        calendar.range(of: .day, in: .month, for: date)?.count ?? 30
    }
    
    // MARK: - Display
    
    /// Returns a human-readable description of this recurrence rule
    public var displayDescription: String {
        switch frequency {
        case .daily:
            return interval == 1 ? "Daily" : "Every \(interval) days"
            
        case .weekly:
            if daysOfWeek.isEmpty {
                return interval == 1 ? "Weekly" : "Every \(interval) weeks"
            } else if daysOfWeek == Set([.monday, .tuesday, .wednesday, .thursday, .friday]) {
                return "Weekdays"
            } else if daysOfWeek == Set([.saturday, .sunday]) {
                return "Weekends"
            } else {
                let days = daysOfWeek.sorted { $0.rawValue < $1.rawValue }
                    .map { $0.shortName }
                    .joined(separator: ", ")
                return "Weekly on \(days)"
            }
            
        case .biweekly:
            return "Every 2 weeks"
            
        case .monthly:
            if let day = dayOfMonth {
                return "Monthly on the \(ordinal(day))"
            }
            return "Monthly"
            
        case .yearly:
            return "Yearly"
        }
    }
    
    /// Returns ordinal string for a day number (1st, 2nd, 3rd, etc.)
    private func ordinal(_ day: Int) -> String {
        let suffix: String
        switch day {
        case 11, 12, 13:
            suffix = "th"
        default:
            switch day % 10 {
            case 1: suffix = "st"
            case 2: suffix = "nd"
            case 3: suffix = "rd"
            default: suffix = "th"
            }
        }
        return "\(day)\(suffix)"
    }
}

// MARK: - Hashable

extension RecurrenceRule: Hashable {
    public func hash(into hasher: inout Hasher) {
        hasher.combine(frequency)
        hasher.combine(interval)
        hasher.combine(daysOfWeek)
        hasher.combine(dayOfMonth)
    }
}

// MARK: - Equatable

extension RecurrenceRule: Equatable {
    public static func == (lhs: RecurrenceRule, rhs: RecurrenceRule) -> Bool {
        lhs.frequency == rhs.frequency &&
        lhs.interval == rhs.interval &&
        lhs.daysOfWeek == rhs.daysOfWeek &&
        lhs.dayOfMonth == rhs.dayOfMonth &&
        lhs.endCondition == rhs.endCondition
    }
}
