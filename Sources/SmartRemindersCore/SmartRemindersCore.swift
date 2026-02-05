// ============================================================================
// SMART REMINDERS CORE - PUBLIC API
// ============================================================================
//
// This file serves as the main entry point for the SmartRemindersCore module.
// It re-exports all public types to provide a clean, organized API surface.
//
// USAGE:
// ```swift
// import SmartRemindersCore
//
// // All types are now available
// let reminder = Reminder(title: "Buy groceries", triggerDate: Date())
// let engine = RulesEngine.withDefaultRules()
// ```
//
// ============================================================================

// MARK: - Domain Layer

// Entities
@_exported import struct Foundation.Date
@_exported import struct Foundation.UUID
@_exported import struct Foundation.TimeInterval
@_exported import struct Foundation.Data

// Note: All public types are automatically exported when using
// `import SmartRemindersCore`. This file exists primarily for
// documentation purposes and to provide a clear view of the API.

// MARK: - Module Overview
/// SmartRemindersCore provides the business logic for a smart reminders app.
///
/// ## Architecture
/// The module follows Clean Architecture principles:
///
/// ### Domain Layer
/// Core business entities and value objects:
/// - ``Reminder`` - The main entity representing a reminder
/// - ``ReminderState`` - Lifecycle states for reminders
/// - ``ReminderId`` - Type-safe identifier
/// - ``Priority`` - Urgency levels
/// - ``Coordinate`` - Geographic position
/// - ``LocationTrigger`` - Geofence configuration
/// - ``RecurrenceRule`` - Repetition patterns
/// - ``TimeWindow`` - Time-of-day constraints
/// - ``UserBehavior`` - Behavioral tracking for smart decisions
///
/// ### Rules Engine Layer
/// Decision-making components:
/// - ``RulesEngine`` - Orchestrates rule evaluation
/// - ``ReminderRule`` - Protocol for custom rules
/// - ``ReminderDecision`` - Output of rule evaluation
/// - ``RuleContext`` - Input context for rules
///
/// Built-in rules:
/// - ``TimeBasedTriggerRule`` - Time-based triggering
/// - ``LocationBasedTriggerRule`` - Geofencing
/// - ``TimeWindowRule`` - Time window constraints
/// - ``BehaviorBasedDelayRule`` - Smart timing
/// - ``OverdueEscalationRule`` - Priority escalation
/// - ``SnoozeManagementRule`` - Snooze pattern handling
///
/// ### Use Cases Layer
/// Application-specific operations:
/// - ``CreateReminderUseCase`` - Creating new reminders
/// - ``CompleteReminderUseCase`` - Marking reminders done
/// - ``SnoozeReminderUseCase`` - Deferring reminders
/// - ``EvaluateRemindersUseCase`` - Running the rules engine
///
/// ### Services Layer
/// Platform abstraction protocols:
/// - ``NotificationService`` - Push notification delivery
/// - ``LocationService`` - Geofencing and location
/// - ``LiveActivityService`` - iOS Live Activities
/// - ``PersistenceService`` - Data storage
///
/// ## Platform Integration
/// This module uses only Foundation and is fully compilable on
/// Linux, Windows, and macOS without Xcode.
///
/// To integrate with iOS:
/// 1. Add this package as a dependency in your Xcode project
/// 2. Implement the service protocols using iOS frameworks
/// 3. Wire up the use cases to your UI layer
///
/// See the README for detailed integration instructions.

// MARK: - Version Information

/// The version of the SmartRemindersCore module
public struct SmartRemindersCore {
    /// Current version string
    public static let version = "1.0.0"
    
    /// Minimum iOS version supported
    public static let minimumIOSVersion = "16.0"
    
    /// Module description
    public static let description = "Platform-agnostic business logic for smart reminders"
    
    private init() {} // Prevent instantiation
}
