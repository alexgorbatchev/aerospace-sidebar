import AppKit
@testable import SidebarKit
import SidebarProtocol

/// One named state of the interface. `render` returns one picture, or the frames of a clip.
@MainActor
struct SceneDefinition {
    let name: String
    let size: CGSize
    let tiles: Bool
    let render: @MainActor (_ stage: Stage, _ rate: Int) async throws -> [CGImage]

    /// The frame every example of the glossary is shown in.
    static let frame = CGSize(width: 480, height: 288)
    /// The same shape, wide enough for the sidebar beside tiled windows.
    static let desktop = CGSize(width: 800, height: 480)
    /// The same shape, large enough for the Settings window.
    static let settings = CGSize(width: 1300, height: 780)

    static func still(
        _ name: String, size: CGSize = frame, tiles: Bool = false, _ set: @escaping @MainActor (Stage) async throws -> Void
    ) -> SceneDefinition {
        SceneDefinition(name: name, size: size, tiles: tiles) { stage, _ in
            try await set(stage)
            return [try await stage.still()]
        }
    }

    /// A clip `seconds` long: `set` puts the scene up, and `act` plays while it is filmed.
    static func clip<Scene>(
        _ name: String, seconds: Double, set: @escaping @MainActor (Stage) async throws -> Scene,
        act: @escaping @MainActor (Stage, Scene) async throws -> Void
    ) -> SceneDefinition {
        SceneDefinition(name: name, size: frame, tiles: false) { stage, rate in
            let scene = try await set(stage)
            _ = try await stage.still()
            return try await stage.film(seconds: seconds, rate: rate) { try await act(stage, scene) }
        }
    }

    static let all = sidebar + motions + settingsWindow
}

@MainActor
private func pause(_ seconds: Double) async throws { try await Task.sleep(for: .seconds(seconds)) }

/// Waits for the sidebar to have grown out of its corner, which it does as it appears.
@MainActor
private func revealed() async throws { try await pause(0.6) }

/// The strip of a scene about cards: in the middle of the frame, reaching far below it, its first card `top` points down.
@MainActor
private func cardStrip(top: CGFloat) -> CGRect { CGRect(x: 70, y: top - 7, width: 340, height: 700) }

/// The strip on the frame's right edge, as on a display.
@MainActor
private func edgeStrip(height: CGFloat = 288) -> CGRect { CGRect(x: 140, y: 288 - height, width: 340, height: height) }

// MARK: Sidebar

extension SceneDefinition {
    private static let desktopStrip = CGRect(x: 500, y: 24, width: 300, height: 456)
    /// Tall enough for one card of every kind that the everyday ones leave out.
    private static let tallDesktop = CGSize(width: 800, height: 730)

    /// Whole sidebars beside tiled windows. The entries point out their parts, so each scene holds as many as fit.
    private static let sidebar: [SceneDefinition] = [
        .still("sidebar", size: desktop, tiles: true) { stage in
            let rig = try SidebarRig(on: stage, strip: desktopStrip, cards: Fixtures.everyday)
            try await revealed()
            // In the margin, where the scroll indicator shows for it.
            rig.hover(CGPoint(x: 794, y: 200))
        },
        .still("other-cards", size: tallDesktop, tiles: true) { stage in
            let strip = CGRect(x: 500, y: 24, width: 300, height: tallDesktop.height - 24)
            _ = try SidebarRig(on: stage, strip: strip, cards: Fixtures.unusual) { $0.notificationsAreOff = { $0 == "com.apple.podcasts" } }
        },
        .still("in-use", size: desktop, tiles: true) { stage in
            let rig = try SidebarRig(on: stage, strip: desktopStrip, cards: [Fixtures.message, Fixtures.podcast, Fixtures.review]) {
                $0.aeroSpaceProblem = "The config did not load."
                $0.notificationsAreOff = { $0 == "com.apple.podcasts" }
            }
            try await revealed()
            stage.click(CGPoint(x: 588, y: 208), in: rig.panel)
            try await pause(0.6)
            try rig.type("Yes, see you there")
            rig.hover(CGPoint(x: 542, y: 327))
            // The pointer has to rest on the badge before its tooltip shows.
            try await pause(0.8)
        },
        .still("background", size: desktop, tiles: true) { stage in
            var settings = SidebarSettings()
            settings.background = .init(color: .init(red: 12, green: 14, blue: 24), opacity: 0.85)
            _ = try SidebarRig(on: stage, strip: desktopStrip, cards: Array(Fixtures.everyday.prefix(2)), settings: settings)
        },
        .still("empty") { stage in
            _ = try SidebarRig(on: stage, strip: edgeStrip(), cards: [])
        },
        .still("blackout", size: desktop, tiles: true) { stage in
            var settings = SidebarSettings()
            settings.rules = [Fixtures.rules[0]]
            settings.background.opacity = 0.75
            let rig = try SidebarRig(on: stage, strip: desktopStrip, cards: Fixtures.everyday, settings: settings)
            try await revealed()
            rig.interrupt()
        },
    ]
}

// MARK: Motions

extension SceneDefinition {
    private static func motion(
        _ name: String, seconds: Double, _ cards: [SidebarNotification], strip: CGRect, rules: [SidebarSettings.Rule] = [],
        act: @escaping @MainActor (Stage, SidebarRig) async throws -> Void
    ) -> SceneDefinition {
        clip(name, seconds: seconds, set: { stage in
            var settings = SidebarSettings()
            settings.rules = rules
            return try SidebarRig(on: stage, strip: strip, cards: cards, settings: settings)
        }, act: act)
    }

    private static let motions: [SceneDefinition] = [
        .clip("reveal", seconds: 2, set: { _ in }) { stage, _ in
            try await pause(0.4)
            _ = try SidebarRig(on: stage, strip: edgeStrip(), cards: [Fixtures.checklist, Fixtures.tests])
        },
        motion("arrival", seconds: 2, [Fixtures.tests, Fixtures.review], strip: cardStrip(top: 20)) { _, rig in
            try await pause(0.5)
            rig.model.add(Fixtures.checklist)
        },
        motion("removal", seconds: 2, [Fixtures.checklist, Fixtures.tests, Fixtures.review], strip: cardStrip(top: 20)) { _, rig in
            try await pause(0.5)
            rig.model.dismiss(Fixtures.checklist.id)
        },
        motion("restack", seconds: 2, [Fixtures.staging, Fixtures.review], strip: cardStrip(top: 20)) { _, rig in
            try await pause(0.5)
            rig.model.add(SidebarNotification(
                source: Fixtures.review.source, title: Fixtures.review.title, subtitle: Fixtures.review.subtitle, body: Fixtures.review.body,
                icon: Fixtures.review.icon, receivedAt: Fixtures.now
            ))
        },
        motion("press", seconds: 2, [Fixtures.review], strip: cardStrip(top: 90)) { stage, rig in
            try await pause(0.5)
            stage.press(CGPoint(x: 250, y: 130), in: rig.panel)
            try await pause(0.6)
            // Released off the card, so that the click is taken back and the card stays.
            stage.release(CGPoint(x: 250, y: 20), in: rig.panel)
        },
        motion("hover", seconds: 2.5, [Fixtures.review], strip: cardStrip(top: 90)) { _, rig in
            try await pause(0.5)
            rig.hover(CGPoint(x: 250, y: 130))
            try await pause(1.1)
            rig.hover(CGPoint(x: 250, y: 20))
        },
        motion("expand", seconds: 3, Fixtures.many, strip: edgeStrip(height: 500)) { _, rig in
            try await pause(0.5)
            rig.hover(CGPoint(x: 433, y: 271))
            try await pause(0.9)
            rig.hover(CGPoint(x: 455, y: 271))
            try await pause(0.9)
            rig.hover(CGPoint(x: 300, y: 271))
        },
        motion("jiggle", seconds: 2, [Fixtures.checklist, Fixtures.tests], strip: cardStrip(top: 40), rules: [Fixtures.rules[1]]) { _, rig in
            try await pause(0.5)
            rig.interrupt()
        },
    ]
}

// MARK: Settings

extension SceneDefinition {
    private static func settings(
        _ name: String, _ group: SettingsGroup, _ values: SidebarSettings = SidebarSettings(), aeroSpaceWidth: Int = 300,
        act: @escaping @MainActor (SettingsRig) async throws -> Void = { _ in }
    ) -> SceneDefinition {
        still(name, size: settings) { stage in
            let rig = try SettingsRig(on: stage, group: group, settings: values, aeroSpaceWidth: aeroSpaceWidth)
            try await pause(0.3)
            try await act(rig)
        }
    }

    private static let settingsWindow: [SceneDefinition] = [
        settings("settings-general", .general),
        settings("settings-appearance", .appearance, SidebarSettings(background: .init(color: .init(red: 36, green: 52, blue: 96), opacity: 0.6))),
        settings("settings-sidebar", .sidebar, aeroSpaceWidth: 340),
        settings("settings-permissions", .permissions),
        settings("settings-notifications", .notifications),
        settings("settings-rules", .rules, SidebarSettings(rules: Fixtures.rules)) { rig in
            guard let list = rig.window.tabs.tabView.descendant(NSTableView.self) else { throw SceneError("no list of rules") }
            list.selectRowIndexes([1], byExtendingSelection: false)
        },
        settings("settings-problem", .history) { rig in
            rig.window.editor.draft.history.retentionHours = 9000
            rig.window.editor.save()
        },
    ]
}
