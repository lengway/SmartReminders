# SmartReminders

A powerful, intelligent reminders framework for iOS built with Clean Architecture principles. SmartReminders goes beyond basic time-based notifications to provide context-aware, behavior-learning reminder delivery.

## 🎯 Overview

SmartReminders is a **Swift Package** designed to be the core logic layer for an iOS reminders app. It uses only Foundation framework imports, making it:

- ✅ Fully testable without iOS simulators
- ✅ Developable on Windows/Linux in VS Code
- ✅ Compilable on macOS with Xcode
- ✅ Platform-agnostic at the core logic level

The package provides protocol abstractions for iOS-specific features (notifications, location services, Live Activities), allowing you to inject platform implementations when integrating into your iOS app.

## ✨ Features

### Smart Triggering Rules

- **Time-based triggers** - Classic scheduled reminders with timezone support
- **Location-based triggers** - Geofence entry/exit notifications
- **Behavior-based optimization** - Learns when you're most likely to respond
- **Time window constraints** - Respect quiet hours and preferred times
- **Overdue escalation** - Automatically increases priority for ignored reminders
- **Snooze management** - Intelligent snooze patterns with limits

### Clean Architecture

The package follows Clean Architecture principles with clear layer separation:

```
┌─────────────────────────────────────────────────────────┐
│                    Presentation Layer                    │
│                   (iOS App - SwiftUI)                    │
└──────────────────────────┬──────────────────────────────┘
                           │
┌──────────────────────────┴──────────────────────────────┐
│                       UseCases                           │
│  CreateReminder │ CompleteReminder │ EvaluateReminders  │
└──────────────────────────┬──────────────────────────────┘
                           │
┌──────────────────────────┴──────────────────────────────┐
│                     Rules Engine                         │
│   TimeBasedTrigger │ LocationTrigger │ BehaviorDelay    │
└──────────────────────────┬──────────────────────────────┘
                           │
┌──────────────────────────┴──────────────────────────────┐
│                      Domain Layer                        │
│         Reminder │ UserBehavior │ ValueObjects          │
└──────────────────────────┬──────────────────────────────┘
                           │
┌──────────────────────────┴──────────────────────────────┐
│                   Service Protocols                      │
│  NotificationService │ LocationService │ Persistence    │
└─────────────────────────────────────────────────────────┘
```

### Explainability

Every reminder decision includes human-readable explanations:

```swift
let decision = rulesEngine.evaluate(reminder: myReminder, context: context)
print(decision.explanation)
// "Triggering reminder because you've arrived at 'Office'"
// "Delaying notification until 9:00 AM (your preferred hours)"
// "Escalating priority - reminder is 4 hours overdue"
```

## 📦 Installation

### Swift Package Manager

Add SmartReminders to your Xcode project:

1. In Xcode, go to **File → Add Package Dependencies**
2. Enter the repository URL
3. Select the version and click **Add Package**

Or add it to your `Package.swift`:

```swift
dependencies: [
    .package(url: "https://github.com/yourusername/SmartReminders.git", from: "1.0.0")
]
```

## 🚀 Quick Start

### Creating a Basic Reminder

```swift
import SmartRemindersCore

// Create the persistence service (your implementation)
let persistence = YourPersistenceService()

// Initialize the use case
let createReminder = CreateReminderUseCase(persistenceService: persistence)

// Create a time-based reminder
let input = CreateReminderUseCase.Input(
    title: "Team standup meeting",
    notes: "Discuss sprint progress",
    triggerDate: Calendar.current.date(byAdding: .hour, value: 1, to: Date()),
    priority: .high,
    recurrenceRule: .weekdays(at: DateComponents(hour: 9, minute: 0))
)

let result = try await createReminder.execute(input)
print("Created reminder: \(result.reminder.id)")
```

### Creating a Location-Based Reminder

```swift
let locationTrigger = LocationTrigger(
    coordinate: Coordinate(latitude: 37.7749, longitude: -122.4194),
    radiusMeters: 100,
    triggerType: .onEntry,
    name: "Office"
)

let input = CreateReminderUseCase.Input(
    title: "Submit expense report",
    locationTrigger: locationTrigger,
    priority: .normal
)

let result = try await createReminder.execute(input)
```

### Evaluating Reminders with the Rules Engine

```swift
// Set up services
let persistence = YourPersistenceService()
let notifications = YourNotificationService()
let location = YourLocationService()

// Create the evaluation use case
let evaluator = EvaluateRemindersUseCase(
    persistenceService: persistence,
    notificationService: notifications,
    locationService: location,
    rulesEngine: RulesEngine.withDefaultRules()
)

// Run evaluation (call this periodically or on app events)
let result = try await evaluator.execute()

print("Evaluated \(result.evaluatedCount) reminders")
print("Triggered \(result.triggeredCount) notifications")
```

## 🏗️ Integrating into an Xcode iOS App

This package is designed to be developed on Windows/Linux and later integrated into an Xcode iOS project. Here's how to integrate it:

### Step 1: Add the Package to Your iOS Project

```swift
// In your Xcode project's Package Dependencies
// Add this package from your local path or GitHub URL
```

### Step 2: Implement the Service Protocols

The package defines protocols for iOS-specific services. You'll implement these in your iOS app:

#### NotificationService Implementation

```swift
import UserNotifications
import SmartRemindersCore

final class iOSNotificationService: NotificationService {
    
    func requestAuthorization() async -> Bool {
        let center = UNUserNotificationCenter.current()
        do {
            return try await center.requestAuthorization(options: [.alert, .sound, .badge])
        } catch {
            return false
        }
    }
    
    func schedule(_ notification: ReminderNotification) async throws {
        let content = UNMutableNotificationContent()
        content.title = notification.title
        content.body = notification.body ?? ""
        content.sound = notification.playSound ? .default : nil
        content.categoryIdentifier = notification.categoryIdentifier ?? "REMINDER"
        
        let trigger = UNTimeIntervalNotificationTrigger(
            timeInterval: max(1, notification.scheduledTime.timeIntervalSinceNow),
            repeats: false
        )
        
        let request = UNNotificationRequest(
            identifier: notification.id,
            content: content,
            trigger: trigger
        )
        
        try await UNUserNotificationCenter.current().add(request)
    }
    
    func cancel(id: String) async {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [id])
    }
    
    func cancelAll() async {
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
    }
}
```

#### LocationService Implementation

```swift
import CoreLocation
import SmartRemindersCore

final class iOSLocationService: NSObject, LocationService, CLLocationManagerDelegate {
    
    private let locationManager = CLLocationManager()
    private var locationContinuation: CheckedContinuation<Coordinate?, Never>?
    
    override init() {
        super.init()
        locationManager.delegate = self
    }
    
    func requestAuthorization() async -> Bool {
        let status = locationManager.authorizationStatus
        if status == .notDetermined {
            locationManager.requestWhenInUseAuthorization()
            // Wait for authorization response...
        }
        return status == .authorizedWhenInUse || status == .authorizedAlways
    }
    
    func getCurrentLocation() async -> Coordinate? {
        locationManager.requestLocation()
        return await withCheckedContinuation { continuation in
            self.locationContinuation = continuation
        }
    }
    
    func startMonitoring(region: LocationTrigger) async throws {
        let clRegion = CLCircularRegion(
            center: CLLocationCoordinate2D(
                latitude: region.coordinate.latitude,
                longitude: region.coordinate.longitude
            ),
            radius: region.radiusMeters,
            identifier: region.id.uuidString
        )
        clRegion.notifyOnEntry = region.triggerType == .onEntry
        clRegion.notifyOnExit = region.triggerType == .onExit
        
        locationManager.startMonitoring(for: clRegion)
    }
    
    func stopMonitoring(region: LocationTrigger) async {
        let clRegion = CLCircularRegion(
            center: CLLocationCoordinate2D(
                latitude: region.coordinate.latitude,
                longitude: region.coordinate.longitude
            ),
            radius: region.radiusMeters,
            identifier: region.id.uuidString
        )
        locationManager.stopMonitoring(for: clRegion)
    }
    
    // CLLocationManagerDelegate
    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        if let location = locations.last {
            let coordinate = Coordinate(
                latitude: location.coordinate.latitude,
                longitude: location.coordinate.longitude
            )
            locationContinuation?.resume(returning: coordinate)
            locationContinuation = nil
        }
    }
    
    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        locationContinuation?.resume(returning: nil)
        locationContinuation = nil
    }
}
```

#### LiveActivityService Implementation (iOS 16.1+)

```swift
import ActivityKit
import SmartRemindersCore

@available(iOS 16.1, *)
final class iOSLiveActivityService: LiveActivityService {
    
    // Your ActivityAttributes definition
    struct ReminderActivityAttributes: ActivityAttributes {
        public struct ContentState: Codable, Hashable {
            var title: String
            var progress: Double
            var timeRemaining: TimeInterval
        }
        
        var reminderId: String
    }
    
    private var activities: [String: Activity<ReminderActivityAttributes>] = [:]
    
    var isAvailable: Bool {
        ActivityAuthorizationInfo().areActivitiesEnabled
    }
    
    func start(for reminder: Reminder, configuration: LiveActivityConfiguration) async throws -> String {
        let attributes = ReminderActivityAttributes(reminderId: reminder.id.uuidString)
        let state = ReminderActivityAttributes.ContentState(
            title: reminder.title,
            progress: 0,
            timeRemaining: configuration.estimatedDuration ?? 0
        )
        
        let activity = try Activity.request(
            attributes: attributes,
            content: .init(state: state, staleDate: nil)
        )
        
        activities[activity.id] = activity
        return activity.id
    }
    
    func update(activityId: String, state: LiveActivityState) async throws {
        guard let activity = activities[activityId] else { return }
        
        let contentState = ReminderActivityAttributes.ContentState(
            title: state.title,
            progress: state.progress,
            timeRemaining: state.timeRemaining ?? 0
        )
        
        await activity.update(
            ActivityContent(state: contentState, staleDate: nil)
        )
    }
    
    func end(activityId: String, finalState: LiveActivityState?) async {
        guard let activity = activities[activityId] else { return }
        
        if let finalState = finalState {
            let contentState = ReminderActivityAttributes.ContentState(
                title: finalState.title,
                progress: finalState.progress,
                timeRemaining: 0
            )
            await activity.end(
                ActivityContent(state: contentState, staleDate: nil),
                dismissalPolicy: .immediate
            )
        } else {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
        
        activities.removeValue(forKey: activityId)
    }
}
```

#### PersistenceService Implementation (SwiftData)

```swift
import SwiftData
import SmartRemindersCore

@available(iOS 17, *)
final class SwiftDataPersistenceService: PersistenceService {
    
    private let modelContainer: ModelContainer
    private let modelContext: ModelContext
    
    init() throws {
        let schema = Schema([ReminderModel.self, UserBehaviorModel.self])
        let config = ModelConfiguration(isStoredInMemoryOnly: false)
        self.modelContainer = try ModelContainer(for: schema, configurations: config)
        self.modelContext = ModelContext(modelContainer)
    }
    
    func save(_ reminder: Reminder) async throws {
        let model = ReminderModel(from: reminder)
        modelContext.insert(model)
        try modelContext.save()
    }
    
    func fetch(id: ReminderId) async throws -> Reminder? {
        let predicate = #Predicate<ReminderModel> { $0.id == id.uuidString }
        let descriptor = FetchDescriptor(predicate: predicate)
        let models = try modelContext.fetch(descriptor)
        return models.first?.toReminder()
    }
    
    func fetchAll() async throws -> [Reminder] {
        let descriptor = FetchDescriptor<ReminderModel>()
        let models = try modelContext.fetch(descriptor)
        return models.map { $0.toReminder() }
    }
    
    func fetchPending() async throws -> [Reminder] {
        let predicate = #Predicate<ReminderModel> { $0.state == "pending" }
        let descriptor = FetchDescriptor(predicate: predicate)
        let models = try modelContext.fetch(descriptor)
        return models.map { $0.toReminder() }
    }
    
    func update(_ reminder: Reminder) async throws {
        let predicate = #Predicate<ReminderModel> { $0.id == reminder.id.uuidString }
        let descriptor = FetchDescriptor(predicate: predicate)
        let models = try modelContext.fetch(descriptor)
        
        if let model = models.first {
            model.update(from: reminder)
            try modelContext.save()
        }
    }
    
    func delete(id: ReminderId) async throws {
        let predicate = #Predicate<ReminderModel> { $0.id == id.uuidString }
        let descriptor = FetchDescriptor(predicate: predicate)
        let models = try modelContext.fetch(descriptor)
        
        if let model = models.first {
            modelContext.delete(model)
            try modelContext.save()
        }
    }
}
```

### Step 3: Wire Up in Your App

```swift
import SwiftUI
import SmartRemindersCore

@main
struct SmartRemindersApp: App {
    
    // Create service instances
    let persistenceService: PersistenceService
    let notificationService: NotificationService
    let locationService: LocationService
    let liveActivityService: LiveActivityService?
    
    // Create use cases
    let createReminderUseCase: CreateReminderUseCase
    let completeReminderUseCase: CompleteReminderUseCase
    let snoozeReminderUseCase: SnoozeReminderUseCase
    let evaluateRemindersUseCase: EvaluateRemindersUseCase
    
    init() {
        // Initialize services
        self.persistenceService = try! SwiftDataPersistenceService()
        self.notificationService = iOSNotificationService()
        self.locationService = iOSLocationService()
        
        if #available(iOS 16.1, *) {
            self.liveActivityService = iOSLiveActivityService()
        } else {
            self.liveActivityService = nil
        }
        
        // Initialize use cases
        self.createReminderUseCase = CreateReminderUseCase(
            persistenceService: persistenceService
        )
        
        self.completeReminderUseCase = CompleteReminderUseCase(
            persistenceService: persistenceService,
            behaviorTracker: nil
        )
        
        self.snoozeReminderUseCase = SnoozeReminderUseCase(
            persistenceService: persistenceService,
            behaviorTracker: nil
        )
        
        self.evaluateRemindersUseCase = EvaluateRemindersUseCase(
            persistenceService: persistenceService,
            notificationService: notificationService,
            locationService: locationService,
            rulesEngine: RulesEngine.withDefaultRules()
        )
    }
    
    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(\.createReminderUseCase, createReminderUseCase)
                .environment(\.completeReminderUseCase, completeReminderUseCase)
        }
    }
}
```

### Step 4: Background Evaluation

Set up background task processing to evaluate reminders periodically:

```swift
import BackgroundTasks

extension SmartRemindersApp {
    
    func registerBackgroundTasks() {
        BGTaskScheduler.shared.register(
            forTaskWithIdentifier: "com.yourapp.evaluateReminders",
            using: nil
        ) { task in
            self.handleEvaluateReminders(task: task as! BGAppRefreshTask)
        }
    }
    
    func handleEvaluateReminders(task: BGAppRefreshTask) {
        let evaluateTask = Task {
            do {
                let result = try await evaluateRemindersUseCase.execute()
                task.setTaskCompleted(success: true)
                scheduleNextEvaluation()
            } catch {
                task.setTaskCompleted(success: false)
            }
        }
        
        task.expirationHandler = {
            evaluateTask.cancel()
        }
    }
    
    func scheduleNextEvaluation() {
        let request = BGAppRefreshTaskRequest(identifier: "com.yourapp.evaluateReminders")
        request.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60) // 15 minutes
        
        try? BGTaskScheduler.shared.submit(request)
    }
}
```

## 📁 Package Structure

```
SmartReminders/
├── Package.swift                           # Swift Package manifest
├── README.md                               # This file
├── Sources/
│   └── SmartRemindersCore/
│       ├── SmartRemindersCore.swift        # Public API exports
│       ├── Domain/
│       │   ├── Entities/
│       │   │   ├── Reminder.swift          # Core reminder entity
│       │   │   ├── ReminderState.swift     # State machine
│       │   │   └── UserBehavior.swift      # Behavior tracking
│       │   └── ValueObjects/
│       │       ├── ReminderId.swift        # Type-safe ID
│       │       ├── Priority.swift          # Priority levels
│       │       ├── Coordinate.swift        # Geographic coordinate
│       │       ├── LocationTrigger.swift   # Geofence config
│       │       ├── RecurrenceRule.swift    # Recurrence patterns
│       │       └── TimeWindow.swift        # Time constraints
│       ├── Rules/
│       │   ├── ReminderDecision.swift      # Decision model
│       │   ├── RuleContext.swift           # Evaluation context
│       │   ├── ReminderRule.swift          # Rule protocol
│       │   ├── RulesEngine.swift           # Orchestrator
│       │   └── Implementations/
│       │       ├── TimeBasedTriggerRule.swift
│       │       ├── LocationBasedTriggerRule.swift
│       │       ├── TimeWindowRule.swift
│       │       ├── BehaviorBasedDelayRule.swift
│       │       ├── OverdueEscalationRule.swift
│       │       └── SnoozeManagementRule.swift
│       ├── Services/
│       │   ├── NotificationService.swift   # Notification protocol
│       │   ├── LocationService.swift       # Location protocol
│       │   ├── LiveActivityService.swift   # Live Activity protocol
│       │   └── PersistenceService.swift    # Storage protocol
│       └── UseCases/
│           ├── CreateReminderUseCase.swift
│           ├── CompleteReminderUseCase.swift
│           ├── SnoozeReminderUseCase.swift
│           └── EvaluateRemindersUseCase.swift
└── Tests/
    └── SmartRemindersCoreTests/
        ├── DomainTests.swift
        ├── RulesEngineTests.swift
        └── UseCaseTests.swift
```

## 🧪 Testing

Run tests using Swift Package Manager:

```bash
# On macOS
swift test

# With verbose output
swift test --verbose

# Run specific test
swift test --filter RulesEngineTests
```

The package includes comprehensive tests:

- **DomainTests** - Entity and value object behavior
- **RulesEngineTests** - Rule evaluation and aggregation
- **UseCaseTests** - Use case orchestration with mock services

## 🔧 Development Setup

### Prerequisites

- Swift 5.9 or later
- macOS 13+ (for final compilation) or any OS for development

### Building

```bash
# Build the package
swift build

# Build for release
swift build -c release
```

### Development on Windows/Linux

This package can be developed on Windows or Linux using VS Code with the Swift extension:

1. Install Swift from [swift.org](https://swift.org/download/)
2. Install VS Code with the Swift extension
3. Open the SmartReminders folder
4. Use the integrated terminal for `swift build` and `swift test`

## 📋 Requirements

- **iOS 16.0+** (for iOS app integration)
- **macOS 13.0+** (for development)
- **Swift 5.9+**

## 🤝 Contributing

1. Fork the repository
2. Create a feature branch (`git checkout -b feature/amazing-feature`)
3. Commit your changes (`git commit -m 'Add amazing feature'`)
4. Push to the branch (`git push origin feature/amazing-feature`)
5. Open a Pull Request

## 📄 License

This project is licensed under the MIT License - see the [LICENSE](LICENSE) file for details.

## 🙏 Acknowledgments

- Clean Architecture principles by Robert C. Martin
- Swift community for excellent tooling
- Apple for the Swift programming language

---

**SmartReminders** - Making reminders that actually work for you. 🧠⏰
