import Foundation
@testable import SidebarKit
import SidebarProtocol
import Testing

@MainActor
struct WorkspaceActionPerformerTests {
    @Test func runsCommandInWorkingDirectory() throws {
        let directory = try TemporaryDirectory()

        let process = try WorkspaceActionPerformer.run("echo ran > marker.txt", in: directory.url.path)
        process.waitUntilExit()

        #expect(process.terminationStatus == 0)
        #expect(try String(contentsOf: directory.url.appendingPathComponent("marker.txt"), encoding: .utf8) == "ran\n")
    }

    /// Text a user typed reaches the command as an environment variable, never as part of its text.
    @Test func runsCommandsWithAddedEnvironment() throws {
        let directory = try TemporaryDirectory()
        let reply = "it's $HOME; `touch hacked`"

        let process = try WorkspaceActionPerformer.run(
            #"printf '%s|%s|%s' "$AEROSPACE_SIDEBAR_CHOICE" "$AEROSPACE_SIDEBAR_REPLY" "$HOME" > choice.txt"#,
            in: directory.url.path,
            environment: ["AEROSPACE_SIDEBAR_CHOICE": "Note", "AEROSPACE_SIDEBAR_REPLY": reply]
        )
        process.waitUntilExit()

        let written = try String(contentsOf: directory.url.appendingPathComponent("choice.txt"), encoding: .utf8)
        #expect(written == "Note|\(reply)|\(NSHomeDirectory())")
        #expect(!FileManager.default.fileExists(atPath: directory.url.appendingPathComponent("hacked").path))
    }

    @Test func performingAChoiceStartsItsCommand() async throws {
        let directory = try TemporaryDirectory()
        let marker = directory.url.appendingPathComponent("Deploy")

        let problem = WorkspaceActionPerformer().run(
            #"touch "$AEROSPACE_SIDEBAR_CHOICE""#, in: directory.url.path, environment: ["AEROSPACE_SIDEBAR_CHOICE": "Deploy"]
        )
        #expect(problem == nil)

        for _ in 0..<100 where !FileManager.default.fileExists(atPath: marker.path) {
            try await Task.sleep(for: .milliseconds(50))
        }
        #expect(FileManager.default.fileExists(atPath: marker.path))
    }

    /// A command is started only where it was asked to run.
    @Test func refusesMissingWorkingDirectories() {
        #expect(throws: (any Error).self) { try WorkspaceActionPerformer.run("true", in: "/nonexistent-directory") }
    }

    /// A command is never started with a NUL character, which `Process` would raise as an Objective-C exception
    /// that aborts the app. It runs in a process of its own, which such an exception ends.
    @Test func refusesNULCharactersInsteadOfAborting() async {
        await #expect(processExitsWith: .success) {
            let directory = try TemporaryDirectory()
            for (command, workingDirectory, environment) in [
                ("touch marker\u{0}", directory.url.path, [:]),
                ("touch marker", directory.url.path + "\u{0}", [:]),
                ("touch marker", directory.url.path, ["AEROSPACE_SIDEBAR_REPLY": "a\u{0}b"]),
                ("touch marker", directory.url.path, ["A\u{0}": "b"]),
            ] {
                do {
                    try await MainActor.run { _ = try WorkspaceActionPerformer.run(command, in: workingDirectory, environment: environment) }
                    exit(EXIT_FAILURE)
                } catch let error as CocoaError where error.code == .fileReadInvalidFileName {}
            }
            guard try FileManager.default.contentsOfDirectory(atPath: directory.url.path).isEmpty else { exit(EXIT_FAILURE) }
        }
    }

    @Test func runsWithLoginShell() {
        #expect(WorkspaceActionPerformer.loginShell == String(cString: getpwuid(getuid()).pointee.pw_shell))
    }

    /// Opens links through the system and says which one no app takes.
    @Test func reportsLinksThatDoNotOpen() {
        let url = URL(string: "https://a.example/page")!
        var opened: [URL] = []
        let opens = Mutable(true)
        let sut = WorkspaceActionPerformer(applicationURL: { _ in nil }, openURL: { opened.append($0); return opens.value })

        #expect(sut.perform(.open(url), bundleIdentifier: nil) == nil)
        opens.value = false
        #expect(sut.perform(.open(url), bundleIdentifier: nil) == "Cannot open https://a.example/page.")
        #expect(opened == [url, url])
    }

    @Test func performingRunStartsCommand() async throws {
        let directory = try TemporaryDirectory()
        let marker = directory.url.appendingPathComponent("performed.txt")

        let problem = WorkspaceActionPerformer().perform(.run(command: "touch performed.txt", workingDirectory: directory.url.path), bundleIdentifier: nil)
        #expect(problem == nil)

        for _ in 0..<100 where !FileManager.default.fileExists(atPath: marker.path) {
            try await Task.sleep(for: .milliseconds(50))
        }
        #expect(FileManager.default.fileExists(atPath: marker.path))
    }

    @Test func failingCommandsDoNotThrowFromPerform() throws {
        #expect(WorkspaceActionPerformer().perform(.run(command: "exit 3", workingDirectory: "/"), bundleIdentifier: nil) == nil)
        let problem = WorkspaceActionPerformer().perform(.run(command: "true", workingDirectory: "/nonexistent-directory"), bundleIdentifier: nil)
        #expect(problem?.hasPrefix("Cannot run the command in /nonexistent-directory: ") == true)
        #expect(WorkspaceActionPerformer().perform(.activateApp(name: "No Such App \(UUID())"), bundleIdentifier: nil) == nil)
        #expect(WorkspaceActionPerformer().perform(.activateApp(name: "No Such App"), bundleIdentifier: "com.example.no-such-app-\(UUID())") == nil)
    }

    /// The app a card switches to is the one that posted its notification, found by bundle identifier, which
    /// LaunchServices launches when it is not running, as clicking the notification in macOS would. A running
    /// copy comes before the one LaunchServices prefers, since two copies can share a bundle identifier. Only
    /// without a bundle identifier is a running app found by name.
    @Test func switchesToTheAppThatPostedTheNotification() async throws {
        let calendar = URL(fileURLWithPath: "/System/Applications/Calendar.app")
        let mail = URL(fileURLWithPath: "/System/Applications/Mail.app")
        let directory = try TemporaryDirectory()
        let release = directory.url.appendingPathComponent("Xcode.app")
        let beta = directory.url.appendingPathComponent("Xcode-beta.app")
        let opened = Mutable<[URL]>([])
        let performer = WorkspaceActionPerformer(
            applicationURL: { ["com.apple.iCal": calendar, "com.apple.dt.Xcode": release][$0] },
            runningApplications: {
                [(name: "Mail", bundleIdentifier: "com.apple.mail", url: mail), (name: "Xcode", bundleIdentifier: "com.apple.dt.Xcode", url: beta)]
            },
            openApplication: { url in
                opened.value.append(url)
                if url == mail { throw CocoaError(.fileReadNoPermission) }
            }
        )

        await performer.activateApp(named: "Calendar", bundleIdentifier: "com.apple.iCal")?.value
        await performer.activateApp(named: "Mail", bundleIdentifier: nil)?.value
        await performer.activateApp(named: "Mail", bundleIdentifier: "com.apple.mail")?.value
        await performer.activateApp(named: "Xcode", bundleIdentifier: "com.apple.dt.Xcode")?.value

        #expect(opened.value == [calendar, mail, mail, beta])
        #expect(performer.activateApp(named: "Gone", bundleIdentifier: "com.example.gone") == nil)
        #expect(performer.activateApp(named: "Gone", bundleIdentifier: nil) == nil)
    }

    /// A helper without a user interface stands for the app around it: Chromium browsers post their alerts
    /// from one (Google Chrome Helper (Alerts), whose Info.plist sets `LSUIElement` to the string "1"), and
    /// opening it would leave the browser where it is. An app with a user interface inside another one, such
    /// as Simulator inside Xcode, and an agent of its own are opened as they are.
    @Test func opensTheAppAroundAHelperWithoutAUserInterface() async throws {
        let directory = try TemporaryDirectory()
        func app(_ path: String, _ keys: String = "") throws -> URL {
            try directory.write("""
                <?xml version="1.0" encoding="UTF-8"?>
                <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
                <plist version="1.0"><dict><key>CFBundlePackageType</key><string>APPL</string>\(keys)</dict></plist>
                """, to: "\(path)/Contents/Info.plist")
            return directory.url.appendingPathComponent(path, isDirectory: true)
        }
        let browser = try app("Browser.app")
        let alerts = try app(
            "Browser.app/Contents/Frameworks/Browser Framework.framework/Helpers/Browser Helper (Alerts).app",
            "<key>LSUIElement</key><string>1</string>"
        )
        let updater = try app("Browser.app/Contents/Frameworks/Updater.framework/Updater.app", "<key>LSBackgroundOnly</key><true/>")
        let simulator = try app("IDE.app/Contents/Developer/Applications/Simulator.app")
        let agent = try app("Agent.app", "<key>LSUIElement</key><true/>")
        _ = try app("IDE.app")

        #expect(WorkspaceActionPerformer.app(standingFor: alerts).path == browser.path)
        #expect(WorkspaceActionPerformer.app(standingFor: updater).path == browser.path)
        #expect(WorkspaceActionPerformer.app(standingFor: browser).path == browser.path)
        #expect(WorkspaceActionPerformer.app(standingFor: simulator).path == simulator.path)
        #expect(WorkspaceActionPerformer.app(standingFor: agent).path == agent.path)

        let opened = Mutable<[URL]>([])
        let performer = WorkspaceActionPerformer(
            applicationURL: { _ in nil },
            runningApplications: { [(name: "Browser Helper (Alerts)", bundleIdentifier: "com.example.browser.framework.AlertNotificationService", url: alerts)] },
            openApplication: { opened.value.append($0) }
        )
        await performer.activateApp(named: "Browser", bundleIdentifier: "com.example.browser.framework.AlertNotificationService")?.value
        #expect(opened.value.map(\.path) == [browser.path])
    }
}
