// ============================================================================
// LOCATION-BASED TRIGGER RULE
// ============================================================================
//
// Evaluates whether a reminder's location-based trigger condition is met.
//
// This rule handles geofencing logic - detecting when the user enters or
// exits a defined geographic region.
//
// TRIGGER LOGIC:
// 1. If reminder has a location trigger
// 2. AND we have current location data
// 3. AND the user has crossed the geofence boundary in the right direction
// 4. THEN recommend triggering the reminder
//
// ============================================================================

import Foundation

/// Rule that triggers reminders when location conditions are met.
///
/// This rule implements geofencing logic for location-based reminders.
/// It detects when users enter or exit defined regions and triggers
/// accordingly.
///
/// ## Trigger Types
/// - **onEntry**: Triggers when entering the geofence
/// - **onExit**: Triggers when leaving the geofence
/// - **onBoth**: Triggers on any boundary crossing
///
/// ## Behavior
/// - Returns `.trigger` if the location condition is met
/// - Returns `nil` if no location trigger or location data unavailable
public struct LocationBasedTriggerRule: ReminderRule {
    
    // MARK: - ReminderRule Conformance
    
    public let name = "LocationBasedTriggerRule"
    
    public let description = "Triggers reminders when location conditions are met (geofencing)"
    
    public let priority: RulePriority = .high
    
    // MARK: - Configuration
    
    /// Whether to trigger if we don't have previous location data
    /// When true, being inside the region counts as entry
    private let triggerOnInitialPresence: Bool
    
    /// Minimum confidence required for location-based triggers
    /// Lower values mean triggers even with less certain position data
    private let minimumLocationConfidence: Double
    
    // MARK: - Initialization
    
    /// Creates a location-based trigger rule
    /// - Parameters:
    ///   - triggerOnInitialPresence: Whether to trigger when app starts inside geofence
    ///   - minimumLocationConfidence: Minimum confidence for triggering (0.0-1.0)
    public init(
        triggerOnInitialPresence: Bool = true,
        minimumLocationConfidence: Double = 0.6
    ) {
        self.triggerOnInitialPresence = triggerOnInitialPresence
        self.minimumLocationConfidence = minimumLocationConfidence
    }
    
    // MARK: - Evaluation
    
    public func isApplicable(to reminder: Reminder) -> Bool {
        // Only applicable to location-based reminders in active states
        guard reminder.isLocationBased else { return false }
        
        switch reminder.state {
        case .pending, .snoozed:
            return true
        default:
            return false
        }
    }
    
    public func evaluate(reminder: Reminder, context: RuleContext) -> ReminderDecision? {
        guard let locationTrigger = reminder.locationTrigger else {
            return nil
        }
        
        guard let currentLocation = context.currentLocation else {
            // No location data available
            return nil
        }
        
        // Check if the trigger condition is met
        let shouldTrigger = locationTrigger.shouldTrigger(
            previousLocation: context.previousLocation,
            currentLocation: currentLocation
        )
        
        // Handle initial presence case
        if !shouldTrigger && triggerOnInitialPresence && context.previousLocation == nil {
            // No previous location - check if we're inside the region now
            let isInside = currentLocation.isWithin(
                radiusMeters: locationTrigger.radiusMeters,
                of: locationTrigger.coordinate
            )
            
            if isInside && locationTrigger.triggerType != .onExit {
                return createTriggerDecision(
                    for: reminder,
                    trigger: locationTrigger,
                    context: context,
                    wasInitialPresence: true
                )
            }
        }
        
        guard shouldTrigger else {
            return nil
        }
        
        return createTriggerDecision(
            for: reminder,
            trigger: locationTrigger,
            context: context,
            wasInitialPresence: false
        )
    }
    
    // MARK: - Private Helpers
    
    /// Creates a trigger decision for a location-based reminder
    private func createTriggerDecision(
        for reminder: Reminder,
        trigger: LocationTrigger,
        context: RuleContext,
        wasInitialPresence: Bool
    ) -> ReminderDecision {
        let explanation = buildExplanation(
            for: reminder,
            trigger: trigger,
            wasInitialPresence: wasInitialPresence
        )
        
        let confidence = calculateConfidence(
            trigger: trigger,
            currentLocation: context.currentLocation!,
            wasInitialPresence: wasInitialPresence
        )
        
        // Additional context for debugging/logging
        var decisionContext: [String: String] = [
            "locationName": trigger.name ?? "Unknown location",
            "triggerType": trigger.triggerType.rawValue
        ]
        
        if let distance = context.currentLocation?.distance(to: trigger.coordinate) {
            decisionContext["distanceMeters"] = String(format: "%.0f", distance)
        }
        
        return ReminderDecision(
            action: .trigger,
            reason: .locationConditionMet,
            explanation: explanation,
            confidence: confidence,
            contributingRules: [name],
            context: decisionContext
        )
    }
    
    /// Builds a human-readable explanation for the trigger
    private func buildExplanation(
        for reminder: Reminder,
        trigger: LocationTrigger,
        wasInitialPresence: Bool
    ) -> String {
        let locationName = trigger.name ?? trigger.address ?? "this location"
        
        if wasInitialPresence {
            return "You're at \(locationName). Here's your reminder: \(reminder.title)"
        }
        
        switch trigger.triggerType {
        case .onEntry:
            return "You've arrived at \(locationName). Remember to: \(reminder.title)"
        case .onExit:
            return "You're leaving \(locationName). Don't forget: \(reminder.title)"
        case .onBoth:
            return "Location update at \(locationName): \(reminder.title)"
        }
    }
    
    /// Calculates confidence based on location accuracy
    private func calculateConfidence(
        trigger: LocationTrigger,
        currentLocation: Coordinate,
        wasInitialPresence: Bool
    ) -> Double {
        // Base confidence - lower for initial presence since we didn't observe the transition
        var confidence = wasInitialPresence ? 0.7 : 0.9
        
        // Adjust based on distance from geofence center
        let distance = currentLocation.distance(to: trigger.coordinate)
        let radiusRatio = distance / trigger.radiusMeters
        
        if radiusRatio < 0.5 {
            // Well inside the region - high confidence
            confidence = min(1.0, confidence + 0.1)
        } else if radiusRatio > 0.9 {
            // Near the edge - slightly lower confidence
            confidence = max(0.5, confidence - 0.1)
        }
        
        return confidence
    }
}
