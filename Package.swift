// swift-tools-version: 5.9
// The swift-tools-version declares the minimum version of Swift required to build this package.

// ============================================================================
// SMART REMINDERS CORE PACKAGE
// ============================================================================
//
// This Swift Package contains the platform-agnostic business logic for the
// SmartReminders iOS application. It is designed to be developed on any platform
// (Windows, Linux, macOS) using VS Code or any text editor, and later integrated
// into an Xcode project for iOS deployment.
//
// ARCHITECTURAL DECISIONS:
// - Pure Swift Package with Foundation-only dependencies
// - No UIKit, SwiftUI, CoreLocation, or other iOS-specific imports
// - Protocol-based abstractions for all platform-specific features
// - Clean Architecture with clear layer separation
//
// LAYERS:
// 1. Domain: Core entities and value objects (no external dependencies)
// 2. Rules: Decision-making engine for smart reminder logic
// 3. UseCases: Application-specific business operations
// 4. Services: Protocol definitions for platform integrations
//
// ============================================================================

import PackageDescription

let package = Package(
    // Package name matches the module name for import statements
    name: "SmartRemindersCore",
    
    // Minimum platform versions - these are evaluated only when building for iOS
    // When building as a pure Swift package on Linux/Windows, these are ignored
    platforms: [
        .iOS(.v16),      // iOS 16+ for Live Activities support
        .macOS(.v13)     // macOS 13+ for development/testing on Mac
    ],
    
    // Public products exposed by this package
    products: [
        // The main library containing all business logic
        // This will be imported as: import SmartRemindersCore
        .library(
            name: "SmartRemindersCore",
            targets: ["SmartRemindersCore"]
        ),
    ],
    
    // External dependencies
    // Currently none - we only use Foundation to maximize portability
    dependencies: [
        // Future: Consider adding swift-algorithms for collection utilities
        // .package(url: "https://github.com/apple/swift-algorithms", from: "1.0.0"),
    ],
    
    // Build targets
    targets: [
        // Main library target containing all source code
        .target(
            name: "SmartRemindersCore",
            dependencies: [],
            path: "Sources/SmartRemindersCore",
            // Strict concurrency checking for Swift 6 readiness
            swiftSettings: [
                .enableExperimentalFeature("StrictConcurrency")
            ]
        ),
        
        // Unit test target
        .testTarget(
            name: "SmartRemindersCoreTests",
            dependencies: ["SmartRemindersCore"],
            path: "Tests/SmartRemindersCoreTests"
        ),
    ]
)
