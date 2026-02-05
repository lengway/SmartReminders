// ============================================================================
// REMINDER STATE - ENTITY
// ============================================================================
//
// Represents the lifecycle state of a reminder. This is modeled as a
// separate type (not just an enum property) because:
//
// 1. STATE TRANSITIONS: Each state has specific allowed transitions
// 2. ASSOCIATED DATA: Some states carry additional data (snooze until, etc.)
// 3. BUSINESS RULES: State-specific behavior can be encapsulated here
// 4. EXPLAINABILITY: We can track why a state change occurred
//
// STATE MACHINE:
// ┌─────────┐     ┌──────────┐     ┌───────────┐
// │ Pending │────▶│ Triggered│────▶│ Completed │
// └─────────┘     └──────────┘     └───────────┘
//      │               │                 ▲
//      │               │                 │
//      │               ▼                 │
//      │          ┌─────────┐           │
//      └─────────▶│ Snoozed │───────────┘
//                 └─────────┘
//                      │
//                      ▼
//                 ┌─────────┐
//                 │Dismissed│
//                 └─────────┘
//
// ============================================================================

import Foundation

/// The lifecycle state of a reminder, including any associated data.
///
/// Each reminder progresses through states based on user actions and
/// system events. The state determines what actions are available and
/// how the reminder is displayed.
public enum ReminderState: Sendable {
    
    /// Initial state - reminder is scheduled but not yet triggered
    /// The reminder is waiting for its trigger conditions to be met
    case pending
    
    /// Trigger conditions have been met - awaiting user action
    /// The reminder has been presented to the user via notification
    case triggered(at: Date)
    
    /// User has snoozed the reminder
    /// Contains the time when the reminder should re-trigger
    case snoozed(until: Date, count: Int)
    
    /// User has marked the reminder as complete
    /// Contains the completion timestamp
    case completed(at: Date)
    
    /// User has dismissed the reminder without completing
    /// Useful for tracking reminders the user chose to ignore
    case dismissed(at: Date)
    
    /// Reminder has been archived (for recurring reminders that generated new instances)
    case archived
}

// MARK: - State Properties

extension ReminderState {
    
    /// Whether the reminder is in an active state (not completed/dismissed/archived)
    public var isActive: Bool {
        switch self {
        case .pending, .triggered, .snoozed:
            return true
        case .completed, .dismissed, .archived:
            return false
        }
    }
    
    /// Whether the reminder is awaiting user action
    public var needsUserAction: Bool {
        switch self {
        case .triggered:
            return true
        default:
            return false
        }
    }
    
    /// Whether the reminder should be visible in the main list
    public var isVisible: Bool {
        switch self {
        case .pending, .triggered, .snoozed:
            return true
        case .completed, .dismissed, .archived:
            return false
        }
    }
    
    /// The display name of this state for UI purposes
    public var displayName: String {
        switch self {
        case .pending:
            return "Upcoming"
        case .triggered:
            return "Active"
        case .snoozed:
            return "Snoozed"
        case .completed:
            return "Completed"
        case .dismissed:
            return "Dismissed"
        case .archived:
            return "Archived"
        }
    }
    
    /// The number of times this reminder has been snoozed
    public var snoozeCount: Int {
        if case .snoozed(_, let count) = self {
            return count
        }
        return 0
    }
}

// MARK: - State Transitions

extension ReminderState {
    
    /// Checks if transitioning to another state is allowed
    /// - Parameter newState: The proposed new state
    /// - Returns: true if the transition is valid
    public func canTransition(to newState: ReminderState) -> Bool {
        switch (self, newState) {
        // From pending
        case (.pending, .triggered):
            return true
        case (.pending, .snoozed):
            return true
        case (.pending, .dismissed):
            return true
            
        // From triggered
        case (.triggered, .completed):
            return true
        case (.triggered, .snoozed):
            return true
        case (.triggered, .dismissed):
            return true
            
        // From snoozed
        case (.snoozed, .triggered):
            return true
        case (.snoozed, .completed):
            return true
        case (.snoozed, .dismissed):
            return true
            
        // From completed (for undo functionality)
        case (.completed, .pending):
            return true
            
        // To archived (any active state)
        case (.pending, .archived):
            return true
        case (.triggered, .archived):
            return true
        case (.snoozed, .archived):
            return true
        case (.completed, .archived):
            return true
            
        default:
            return false
        }
    }
}

// MARK: - Codable

extension ReminderState: Codable {
    
    private enum CodingKeys: String, CodingKey {
        case type
        case triggeredAt
        case snoozedUntil
        case snoozeCount
        case completedAt
        case dismissedAt
    }
    
    private enum StateType: String, Codable {
        case pending
        case triggered
        case snoozed
        case completed
        case dismissed
        case archived
    }
    
    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        
        switch self {
        case .pending:
            try container.encode(StateType.pending, forKey: .type)
            
        case .triggered(let date):
            try container.encode(StateType.triggered, forKey: .type)
            try container.encode(date, forKey: .triggeredAt)
            
        case .snoozed(let until, let count):
            try container.encode(StateType.snoozed, forKey: .type)
            try container.encode(until, forKey: .snoozedUntil)
            try container.encode(count, forKey: .snoozeCount)
            
        case .completed(let date):
            try container.encode(StateType.completed, forKey: .type)
            try container.encode(date, forKey: .completedAt)
            
        case .dismissed(let date):
            try container.encode(StateType.dismissed, forKey: .type)
            try container.encode(date, forKey: .dismissedAt)
            
        case .archived:
            try container.encode(StateType.archived, forKey: .type)
        }
    }
    
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let type = try container.decode(StateType.self, forKey: .type)
        
        switch type {
        case .pending:
            self = .pending
            
        case .triggered:
            let date = try container.decode(Date.self, forKey: .triggeredAt)
            self = .triggered(at: date)
            
        case .snoozed:
            let until = try container.decode(Date.self, forKey: .snoozedUntil)
            let count = try container.decode(Int.self, forKey: .snoozeCount)
            self = .snoozed(until: until, count: count)
            
        case .completed:
            let date = try container.decode(Date.self, forKey: .completedAt)
            self = .completed(at: date)
            
        case .dismissed:
            let date = try container.decode(Date.self, forKey: .dismissedAt)
            self = .dismissed(at: date)
            
        case .archived:
            self = .archived
        }
    }
}

// MARK: - Equatable

extension ReminderState: Equatable {
    public static func == (lhs: ReminderState, rhs: ReminderState) -> Bool {
        switch (lhs, rhs) {
        case (.pending, .pending):
            return true
        case (.triggered(let lhsDate), .triggered(let rhsDate)):
            return lhsDate == rhsDate
        case (.snoozed(let lhsUntil, let lhsCount), .snoozed(let rhsUntil, let rhsCount)):
            return lhsUntil == rhsUntil && lhsCount == rhsCount
        case (.completed(let lhsDate), .completed(let rhsDate)):
            return lhsDate == rhsDate
        case (.dismissed(let lhsDate), .dismissed(let rhsDate)):
            return lhsDate == rhsDate
        case (.archived, .archived):
            return true
        default:
            return false
        }
    }
}
