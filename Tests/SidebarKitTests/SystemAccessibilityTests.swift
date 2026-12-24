import AppKit
import ApplicationServices
@testable import SidebarKit
import Testing

/// Read-only checks against the real Accessibility API, using the Dock because every logged-in
/// session runs it. Assertions hold whether or not the test process has the Accessibility
/// permission; nothing here moves or closes real windows.
@MainActor
struct SystemAccessibilityTests {
    let platform = SystemAccessibility()

    nonisolated static var dockPID: pid_t? {
        NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first?.processIdentifier
    }

    @Test(.enabled(if: dockPID != nil, "requires a logged-in session"))
    func readsRunningAppWithOrWithoutPermission() throws {
        let pid = try #require(Self.dockPID)
        let trusted = platform.isTrusted()
        let application = AXElement(AXUIElementCreateApplication(pid))

        #expect(application.string(kAXRoleAttribute) == (trusted ? kAXApplicationRole : nil))
        #expect(application.bool(kAXRoleAttribute) == nil)
        #expect(application.children.isEmpty == !trusted)
        _ = application.actionNames
        if trusted {
            _ = application.position
        } else {
            #expect(application.position == nil)
            #expect((platform.windows(ofProcess: pid) ?? []).isEmpty)
        }
        let observation = platform.observe(process: pid) { _ in }
        if trusted {
            #expect(observation != nil)
        }
    }

    @Test func reportsWhenAProcessExits() async throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sleep")
        process.arguments = ["30"]
        try process.run()
        var exited = false
        let watch = platform.watchExit(of: process.processIdentifier) { exited = true }
        #expect(watch != nil)

        process.terminate()
        for _ in 0..<200 where !exited {
            try await Task.sleep(for: .milliseconds(10))
        }

        #expect(exited)
        #expect(platform.watchExit(of: -1) { } == nil)
    }

    @Test func findsNotificationCenterProcess() {
        let running = NSRunningApplication.runningApplications(
            withBundleIdentifier: NotificationCenterMonitor.notificationCenterBundleID
        ).first

        #expect(platform.notificationCenterPID() == running?.processIdentifier)
    }

    /// The clock is the one menu extra with its identifier; the test process may lack the permission to see it.
    @Test func findsTheMenuBarClock() {
        let clock = platform.menuBarClock()

        #expect(clock == nil || clock?.string(kAXIdentifierAttribute) == SystemAccessibility.clockIdentifier)
    }

    /// An observer the process did not take would report nothing, so it counts as none. A notification the element
    /// does not support leaves the others reporting.
    @Test(.enabled(if: dockPID != nil, "requires a logged-in session"), arguments: [
        (AXError.cannotComplete, false), (.invalidUIElement, false), (.apiDisabled, false),
        (.notificationUnsupported, true), (.success, true),
    ])
    func observesOnlyAProcessThatTakesTheNotifications(error: AXError, observes: Bool) throws {
        let pid = try #require(Self.dockPID)
        var asked = 0

        let observation = AXNotificationObservation(pid: pid, add: { _, _, _, _ in
            asked += 1
            return error
        }, handler: { _ in })

        #expect((observation != nil) == observes)
        #expect((asked > 1) == observes)
    }

    @Test func refusesInvalidProcess() {
        let element = AXElement(AXUIElementCreateApplication(-1))

        #expect((platform.windows(ofProcess: -1) ?? []).isEmpty)
        #expect(platform.observe(process: -1) { _ in } == nil)
        #expect(platform.application(ofProcess: -1)?.bool("AXExpanded") == nil)
        #expect(element.string(kAXRoleAttribute) == nil)
        #expect(element.actionNames.isEmpty)
        #expect(!element.perform(kAXPressAction))
        #expect(!element.setPosition(.zero))
        #expect(!element.setValue("text"))
    }
}
