// ============================================================================
// EVALUATE REMINDERS USE CASE
// ============================================================================
//
// Evaluates all active reminders against current conditions using the rules engine.
//
// RESPONSIBILITIES:
// 1. Fetch all active reminders
// 2. Build the current context (time, location, behavior)
// 3. Run each reminder through the rules engine
// 4. Execute appropriate actions based on decisions
// 5. Return evaluation results with explanations
//
// This use case is typically called:
// - Periodically in the background
// - When location changes
// - When the app becomes active
// - When notification settings change
//
// ============================================================================

import Foundation

/// Result of evaluating a single reminder
public struct ReminderEvaluationResult: Sendable {
    /// The reminder that was evaluated
    public let reminder: Reminder
    
    /// The decision made by the rules engine
    public let decision: ReminderDecision
    
    /// Whether the action was executed
    public let actionExecuted: Bool
    
    /// The updated reminder (if state changed)
    public let updatedReminder: Reminder?
    
    /// Error message if action failed
    public let error: String?
}

/// Result of evaluating all reminders
public struct EvaluateRemindersResult: Sendable {
    /// Total number of reminders evaluated
    public let totalEvaluated: Int
    
    /// Reminders that should trigger now
    public let triggeredReminders: [ReminderEvaluationResult]
    
    /// Reminders that were delayed
    public let delayedReminders: [ReminderEvaluationResult]
    
    /// Reminders that had their priority escalated
    public let escalatedReminders: [ReminderEvaluationResult]
    
    /// Reminders where no action was needed
    public let noActionReminders: [ReminderEvaluationResult]
    
    /// Evaluation timestamp
    public let evaluatedAt: Date
    
    /// Context used for evaluation
    public let contextSummary: String
}

/// Options for reminder evaluation
public struct EvaluationOptions: Sendable {
    /// Whether to actually execute actions or just evaluate
    public let executeActions: Bool
    
    /// Whether to include detailed explanations
    public let includeExplanations: Bool
    
    /// Maximum reminders to evaluate (nil = all)
    public let limit: Int?
    
    /// Only evaluate reminders with these priorities
    public let priorityFilter: Set<Priority>?
    
    public init(
        executeActions: Bool = true,
        includeExplanations: Bool = true,
        limit: Int? = nil,
        priorityFilter: Set<Priority>? = nil
    ) {
        self.executeActions = executeActions
        self.includeExplanations = includeExplanations
        self.limit = limit
        self.priorityFilter = priorityFilter
    }
    
    /// Default options with actions enabled
    public static var `default`: EvaluationOptions {
        EvaluationOptions()
    }
    
    /// Dry run - evaluate without executing
    public static var dryRun: EvaluationOptions {
        EvaluationOptions(executeActions: false)
    }
}

/// Use case for evaluating all active reminders.
///
/// This is the main "intelligence" entry point of the application.
/// It runs all active reminders through the rules engine and
/// executes the recommended actions.
///
/// ## Example Usage
/// ```swift
/// // Full evaluation with action execution
/// let result = try await evaluateUseCase.execute()
///
/// // Dry run to preview what would happen
/// let preview = try await evaluateUseCase.execute(options: .dryRun)
///
/// // Evaluate with current location
/// let result = try await evaluateUseCase.execute(
///     currentLocation: userLocation
/// )
/// ```
public final class EvaluateRemindersUseCase: Sendable {
    
    // MARK: - Dependencies
    
    private let persistenceService: any PersistenceService
    private let notificationService: any NotificationService
    private let locationService: any LocationService
    private let liveActivityService: any LiveActivityService
    private let rulesEngine: RulesEngine
    
    // MARK: - Initialization
    
    /// Creates a new EvaluateRemindersUseCase
    public init(
        persistenceService: any PersistenceService,
        notificationService: any NotificationService,
        locationService: any LocationService,
        liveActivityService: any LiveActivityService,
        rulesEngine: RulesEngine = .withDefaultRules()
    ) {
        self.persistenceService = persistenceService
        self.notificationService = notificationService
        self.locationService = locationService
        self.liveActivityService = liveActivityService
        self.rulesEngine = rulesEngine
    }
    
    // MARK: - Execution
    
    /// Executes the evaluate reminders use case
    /// - Parameters:
    ///   - currentLocation: Current location (fetched if not provided)
    ///   - options: Evaluation options
    /// - Returns: The evaluation results
    public func execute(
        currentLocation: Coordinate? = nil,
        options: EvaluationOptions = .default
    ) async throws -> EvaluateRemindersResult {
        let now = Date()
        
        // Step 1: Build the evaluation context
        let context = await buildContext(
            currentTime: now,
            providedLocation: currentLocation
        )
        
        // Step 2: Fetch active reminders
        var reminders = try await persistenceService.fetch(query: .allActive)
        
        // Step 3: Apply priority filter if specified
        if let filter = options.priorityFilter {
            reminders = reminders.filter { filter.contains($0.priority) }
        }
        
        // Step 4: Apply limit if specified
        if let limit = options.limit {
            reminders = Array(reminders.prefix(limit))
        }
        
        // Step 5: Evaluate each reminder
        var triggeredResults: [ReminderEvaluationResult] = []
        var delayedResults: [ReminderEvaluationResult] = []
        var escalatedResults: [ReminderEvaluationResult] = []
        var noActionResults: [ReminderEvaluationResult] = []
        
        for reminder in reminders {
            let decision = rulesEngine.evaluate(reminder: reminder, context: context)
            
            var result: ReminderEvaluationResult
            
            if options.executeActions {
                result = await executeAction(
                    reminder: reminder,
                    decision: decision,
                    context: context
                )
            } else {
                result = ReminderEvaluationResult(
                    reminder: reminder,
                    decision: decision,
                    actionExecuted: false,
                    updatedReminder: nil,
                    error: nil
                )
            }
            
            // Categorize result
            switch decision.action {
            case .trigger:
                triggeredResults.append(result)
            case .delay, .snooze:
                delayedResults.append(result)
            case .escalate:
                escalatedResults.append(result)
            case .none, .deescalate, .suppress, .suggestReschedule:
                noActionResults.append(result)
            }
        }
        
        // Step 6: Build context summary
        let contextSummary = buildContextSummary(context: context)
        
        return EvaluateRemindersResult(
            totalEvaluated: reminders.count,
            triggeredReminders: triggeredResults,
            delayedReminders: delayedResults,
            escalatedReminders: escalatedResults,
            noActionReminders: noActionResults,
            evaluatedAt: now,
            contextSummary: contextSummary
        )
    }
    
    /// Evaluates a single reminder
    /// - Parameters:
    ///   - reminderId: The ID of the reminder to evaluate
    ///   - currentLocation: Current location (optional)
    /// - Returns: The evaluation result for this reminder
    public func evaluateSingle(
        reminderId: ReminderId,
        currentLocation: Coordinate? = nil
    ) async throws -> ReminderEvaluationResult {
        guard let reminder = try await persistenceService.fetch(reminderId: reminderId) else {
            throw NSError(domain: "SmartReminders", code: 404, userInfo: [
                NSLocalizedDescriptionKey: "Reminder not found"
            ])
        }
        
        let context = await buildContext(
            currentTime: Date(),
            providedLocation: currentLocation
        )
        
        let decision = rulesEngine.evaluate(reminder: reminder, context: context)
        
        return await executeAction(
            reminder: reminder,
            decision: decision,
            context: context
        )
    }
    
    // MARK: - Private Helpers
    
    /// Builds the evaluation context
    private func buildContext(
        currentTime: Date,
        providedLocation: Coordinate?
    ) async -> RuleContext {
        // Get location
        let currentLocation: Coordinate?
        if let provided = providedLocation {
            currentLocation = provided
        } else {
            currentLocation = try? await locationService.getCurrentLocation()
        }
        
        // Get user behavior
        let behavior = (try? await persistenceService.fetchUserBehavior()) ?? UserBehavior()
        
        return RuleContext(
            currentTime: currentTime,
            currentLocation: currentLocation,
            previousLocation: nil, // Would need to track this separately
            userBehavior: behavior,
            deviceState: .unknown // Would need platform-specific implementation
        )
    }
    
    /// Executes the action from a decision
    private func executeAction(
        reminder: Reminder,
        decision: ReminderDecision,
        context: RuleContext
    ) async -> ReminderEvaluationResult {
        var updatedReminder: Reminder?
        var error: String?
        var actionExecuted = false
        
        do {
            switch decision.action {
            case .trigger:
                // Update state and send notification
                updatedReminder = reminder.triggered(at: context.currentTime)
                try await persistenceService.save(reminder: updatedReminder!)
                
                let content = NotificationContent.from(
                    reminder: reminder,
                    explanation: decision.explanation
                )
                _ = await notificationService.scheduleImmediate(
                    content: content,
                    identifier: reminder.id.stringValue
                )
                actionExecuted = true
                
            case .delay:
                // Reschedule notification for later
                if let newTime = decision.suggestedTime {
                    await notificationService.cancel(identifier: reminder.id.stringValue)
                    
                    let content = NotificationContent.from(reminder: reminder)
                    _ = await notificationService.schedule(
                        content: content,
                        at: newTime,
                        identifier: reminder.id.stringValue
                    )
                    
                    // Update reminder with new trigger time
                    updatedReminder = reminder.withTriggerDate(newTime)
                    try await persistenceService.save(reminder: updatedReminder!)
                    actionExecuted = true
                }
                
            case .escalate:
                // Increase priority
                let newPriority: Priority
                switch reminder.priority {
                case .low: newPriority = .normal
                case .normal: newPriority = .high
                case .high, .critical: newPriority = .critical
                }
                
                updatedReminder = reminder.withPriority(newPriority)
                try await persistenceService.save(reminder: updatedReminder!)
                
                // Update notification with new priority
                if let triggerDate = reminder.triggerDate, triggerDate > context.currentTime {
                    await notificationService.cancel(identifier: reminder.id.stringValue)
                    let content = NotificationContent.from(reminder: updatedReminder!)
                    _ = await notificationService.schedule(
                        content: content,
                        at: triggerDate,
                        identifier: reminder.id.stringValue
                    )
                }
                actionExecuted = true
                
            case .deescalate:
                // Decrease priority
                let newPriority: Priority
                switch reminder.priority {
                case .low, .normal: newPriority = .low
                case .high: newPriority = .normal
                case .critical: newPriority = .high
                }
                
                updatedReminder = reminder.withPriority(newPriority)
                try await persistenceService.save(reminder: updatedReminder!)
                actionExecuted = true
                
            case .suppress:
                // Cancel notification without changing reminder
                await notificationService.cancel(identifier: reminder.id.stringValue)
                actionExecuted = true
                
            case .snooze, .suggestReschedule, .none:
                // No automatic action - these require user input
                break
            }
        } catch {
            error = error.localizedDescription
        }
        
        return ReminderEvaluationResult(
            reminder: reminder,
            decision: decision,
            actionExecuted: actionExecuted,
            updatedReminder: updatedReminder,
            error: error
        )
    }
    
    /// Builds a human-readable summary of the context
    private func buildContextSummary(context: RuleContext) -> String {
        var parts: [String] = []
        
        let formatter = DateFormatter()
        formatter.timeStyle = .short
        parts.append("Time: \(formatter.string(from: context.currentTime))")
        
        if let location = context.currentLocation {
            parts.append("Location: \(location.description)")
        } else {
            parts.append("Location: Unknown")
        }
        
        parts.append("Device: \(context.deviceState.rawValue)")
        
        return parts.joined(separator: " | ")
    }
}
