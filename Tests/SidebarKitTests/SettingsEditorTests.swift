import AppKit
import PermissionFlow
import QuartzCore
@testable import SidebarKit
import SwiftUI
import Testing
import ViewInspector

@MainActor
struct SettingsEditorTests {
    let directory: TemporaryDirectory
    let store: SettingsStore

    init() throws {
        directory = try TemporaryDirectory()
        store = SettingsStore(file: SettingsFile(url: directory.url.appendingPathComponent("config.toml")))
    }

    @Test func editsStayInDraftUntilSaved() throws {
        let editor = SettingsEditor(store: store)

        editor.draft.history.maxCount = 500
        #expect(editor.draft != store.settings)
        #expect(store.settings.history.maxCount == 200)

        #expect(editor.save())
        #expect(editor.draft == store.settings)
        #expect(try store.file.load().history.maxCount == 500)
        #expect(editor.status == nil)
    }

    @Test func revertDiscardsDraft() {
        let editor = SettingsEditor(store: store)
        editor.draft.notifications.replaceSystem = false

        editor.revert()

        #expect(editor.draft == store.settings)
    }

    @Test func externalChangesReplaceCleanDraftOnly() {
        let editor = SettingsEditor(store: store)
        store.update { $0.history.retentionHours = 6 }
        #expect(editor.draft.history.retentionHours == 6)

        editor.draft.history.maxCount = 20
        store.update { $0.history.retentionHours = 7 }
        #expect(editor.draft.history.retentionHours == 6)
        #expect(editor.draft.history.maxCount == 20)
    }

    @Test func appsTextSplitsAndTrims() {
        let editor = SettingsEditor(store: store)

        editor.appsLeftToMacOSText = " zoom.us ,Calendar,, "

        #expect(editor.draft.notifications.appsLeftToMacOS == ["zoom.us", "Calendar"])
        #expect(editor.appsLeftToMacOSText == "zoom.us, Calendar")
    }

    @Test(arguments: [
        (0, 200, "Keep for must be between 1 and 720 hours."),
        (24, 5000, "Keep at most must be between 10 and 2000 notifications."),
    ])
    func rejectsOutOfRangeValues(hours: Int, count: Int, status: String) {
        rejectsDraft(status: status) { $0.history = SidebarSettings.History(retentionHours: hours, maxCount: count) }
    }

    @Test func rejectsOutOfRangeWidth() {
        rejectsDraft(status: "Width must be between 150 and 1000 points.") { $0.sidebar.width = 20 }
    }

    func rejectsDraft(status: String, _ change: (inout SidebarSettings) -> Void) {
        let editor = SettingsEditor(store: store)
        change(&editor.draft)

        #expect(!editor.save())
        #expect(editor.status == status)
        #expect(store.settings == SidebarSettings())
    }

    @Test(arguments: [
        (SidebarSettings.Font(size: 40), "Size must be between 8 and 32 points."),
        (SidebarSettings.Font(name: "No Such Font Family"), "No installed font family is named “No Such Font Family”."),
    ])
    func rejectsInvalidFont(font: SidebarSettings.Font, status: String) {
        let editor = SettingsEditor(store: store)
        editor.draft.font = font

        #expect(!editor.save())
        #expect(editor.status == status)
        #expect(store.settings.font == SidebarSettings.Font())
    }

    @Test(arguments: [(" menlo ", "Menlo"), ("  ", "")])
    func savesFontFamilyAsInstalled(typed: String, saved: String) {
        let editor = SettingsEditor(store: store)
        editor.draft.font = SidebarSettings.Font(name: typed, size: 15)

        #expect(editor.save())
        #expect(store.settings.font == SidebarSettings.Font(name: saved, size: 15))
    }

    @Test func reportsMissingFontFromFile() throws {
        try directory.write("[font]\nname = \"No Such Font Family\"\n", to: "config.toml")
        store.reload()

        #expect(SettingsEditor(store: store).status == "Font “No Such Font Family” is not installed, so the system font is used.")
    }

    @Test func draftFontPreviewsUntilSavedOrReverted() throws {
        let editor = SettingsEditor(store: store)

        editor.draft.history.maxCount = 300
        #expect(store.fontPreview == nil)

        editor.draft.font.size = 18
        #expect(store.font == SidebarSettings.Font(size: 18))
        #expect(store.settings.font == SidebarSettings.Font())

        editor.revert()
        #expect(store.fontPreview == nil)
        #expect(store.font == SidebarSettings.Font())

        editor.draft.font = SidebarSettings.Font(name: "Menlo", size: 16)
        #expect(editor.save())
        #expect(store.fontPreview == nil)
        #expect(store.font == SidebarSettings.Font(name: "Menlo", size: 16))
        #expect(try store.file.load().font == SidebarSettings.Font(name: "Menlo", size: 16))
    }

    @Test func reportsSaveFailure() {
        let unwritable = SettingsStore(file: SettingsFile(url: URL(fileURLWithPath: "/nonexistent-root/config.toml")))
        let editor = SettingsEditor(store: unwritable)
        editor.draft.history.maxCount = 300

        #expect(!editor.save())
        #expect(editor.status?.hasPrefix("Couldn't save settings:") == true)
    }

    @Test func reportsInvalidFile() throws {
        try directory.write("[history\n", to: "config.toml")
        store.reload()

        #expect(SettingsEditor(store: store).status?.hasPrefix("config.toml is invalid") == true)
    }

    /// Groups without edits follow changes to the file, and Save keeps those changes.
    @Test func savingKeepsChangesToTheFileInGroupsWithoutEdits() throws {
        let editor = SettingsEditor(store: store)
        editor.draft.sidebar.width = 400

        try directory.write("[[rules]]\nsource = \"Slack\"\naction = \"low\"\n", to: "config.toml")
        store.reload()
        let rule = SidebarSettings.Rule(source: "Slack", action: .severity(.low))
        #expect(editor.draft.rules == [rule])
        #expect(editor.draft.sidebar.width == 400)

        #expect(editor.save())
        #expect(try store.file.load() == SidebarSettings(sidebar: .init(width: 400), rules: [rule]))
        #expect(editor.draft == store.settings)
    }

    /// A group edited in Settings and changed in the file is replaced only by saving again after a warning.
    @Test func warnsBeforeReplacingAGroupChangedInTheFile() throws {
        let editor = SettingsEditor(store: store)
        editor.draft.sidebar.width = 400
        editor.draft.history.maxCount = 300
        try directory.write("[sidebar]\nwidth = 500\n[history]\nmax_count = 300\n", to: "config.toml")
        store.reload()

        #expect(!editor.save())
        #expect(editor.status == "Sidebar settings changed in config.toml while you edited them. Save again to replace those changes, or Cancel to keep them.")
        #expect(try store.file.load().sidebar.width == 500)

        #expect(editor.save())
        #expect(try store.file.load().sidebar.width == 400)
        #expect(editor.status == nil)
    }

    /// Appearance holds the font and the background; the warning names it once when both changed in the file.
    @Test func namesAGroupOnceWhenSeveralOfItsTablesChangedInTheFile() throws {
        let editor = SettingsEditor(store: store)
        editor.draft.font.size = 15
        editor.draft.background.opacity = 0.3
        try directory.write("[font]\nsize = 16\n[background]\nopacity = 0.5\n", to: "config.toml")
        store.reload()

        #expect(!editor.save())
        #expect(editor.status == "Appearance settings changed in config.toml while you edited them. Save again to replace those changes, or Cancel to keep them.")
    }

    /// Like the font, the background shows as it is edited, before it is saved.
    @Test func draftBackgroundPreviewsUntilSavedOrReverted() throws {
        let editor = SettingsEditor(store: store)

        editor.draft.background.opacity = 0.4
        #expect(store.background.opacity == 0.4)
        #expect(store.settings.background == SidebarSettings.Background())

        editor.revert()
        #expect(store.backgroundPreview == nil)

        editor.draft.background = SidebarSettings.Background(color: SidebarSettings.RGBColor(red: 9, green: 9, blue: 9), opacity: 1)
        #expect(editor.save())
        #expect(store.backgroundPreview == nil)
        #expect(try store.file.load().background == SidebarSettings.Background(color: SidebarSettings.RGBColor(red: 9, green: 9, blue: 9), opacity: 1))
    }

    /// The status line shows a file that stopped loading while Settings is open, and Save replaces it only
    /// when pressed again.
    @Test func warnsBeforeReplacingAnInvalidFile() throws {
        let editor = SettingsEditor(store: store)
        editor.draft.history.maxCount = 300
        try directory.write("[history\n", to: "config.toml")
        store.reload()
        #expect(editor.status?.hasPrefix("config.toml is invalid, so the previous settings stay in effect:") == true)

        #expect(!editor.save())
        #expect(editor.status?.hasSuffix("Save again to replace it with these settings, or Cancel to fix it by hand.") == true)
        #expect(try String(contentsOf: store.file.url, encoding: .utf8) == "[history\n")

        #expect(editor.save())
        #expect(try store.file.load().history.maxCount == 300)
        #expect(editor.status == nil)
    }

    /// Saving again replaces an invalid file with the settings in effect, also without edits in the draft.
    @Test func replacesAnInvalidFileWithoutEdits() throws {
        store.update { $0.history.maxCount = 300 }
        let editor = SettingsEditor(store: store)
        try directory.write("[history\n", to: "config.toml")
        store.reload()

        #expect(!editor.save())
        #expect(editor.status?.hasSuffix("Save again to replace it with these settings, or Cancel to fix it by hand.") == true)

        #expect(editor.save())
        #expect(store.loadError == nil)
        #expect(try store.file.load().history.maxCount == 300)
        #expect(editor.status == nil)
    }

    /// A file with an unknown key does not load, so Save warns first and a second Save writes the settings
    /// without that key.
    @Test func replacesAFileWithAnUnknownKey() throws {
        let editor = SettingsEditor(store: store)
        editor.draft.history.maxCount = 300
        try directory.write("[notifications]\nreplace_sytem = false\n", to: "config.toml")
        store.reload()

        #expect(!editor.save())
        #expect(editor.status == "config.toml is invalid (notifications: unknown key replace_sytem; expected replace_system, actionable_left_to_macos, apps_left_to_macos, or list_switched_off_apps). Save again to replace it with these settings, or Cancel to fix it by hand.")

        #expect(editor.save())
        #expect(store.loadError == nil)
        #expect(try store.file.load() == SidebarSettings(history: .init(maxCount: 300)))
        #expect(try !String(contentsOf: store.file.url, encoding: .utf8).contains("replace_sytem"))
    }

    /// Once the file loads again, the warning about replacing it is gone.
    @Test func dropsTheWarningOnceTheFileLoadsAgain() throws {
        let editor = SettingsEditor(store: store)
        editor.draft.history.maxCount = 300
        try directory.write("[history\n", to: "config.toml")
        store.reload()
        #expect(!editor.save())

        try directory.write("[sidebar]\nwidth = 320\n", to: "config.toml")
        store.reload()

        #expect(editor.status == nil)
        #expect(editor.save())
        #expect(try store.file.load() == SidebarSettings(sidebar: .init(width: 320), history: .init(maxCount: 300)))
    }

    /// Cancel after a save that failed takes back the settings it applied, which the file does not hold.
    @Test func revertTakesBackAFailedSave() throws {
        try FileManager.default.createDirectory(at: store.file.url, withIntermediateDirectories: true)
        try directory.write("", to: "config.toml/occupied")
        let editor = SettingsEditor(store: store)
        let saved = store.settings
        editor.draft.history.maxCount = 300
        #expect(!editor.save())
        editor.draft.history.maxCount = 400
        #expect(!editor.save())
        #expect(store.settings.history.maxCount == 400)

        editor.revert()

        #expect(store.settings == saved)
        #expect(store.saveError == nil)
        #expect(editor.draft == saved)
    }

    /// A font the file names that this Mac does not have keeps no other setting from being saved, and stays named.
    @Test func savesOtherSettingsWithAMissingFontFromTheFile() throws {
        try directory.write("[font]\nname = \"No Such Font\"\n", to: "config.toml")
        store.reload()
        let editor = SettingsEditor(store: store)
        editor.draft.history.maxCount = 300

        #expect(editor.save())

        #expect(try store.file.load().history.maxCount == 300)
        #expect(try store.file.load().font.name == "No Such Font")
    }

    /// Once the cause of a failed save is gone, saving the same draft again writes it.
    @Test func savesAgainAfterAFailedSave() throws {
        let editor = SettingsEditor(store: store)
        editor.draft.history.maxCount = 300
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: directory.url.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: directory.url.path) }
        #expect(!editor.save())

        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: directory.url.path)

        #expect(editor.save())
        #expect(try store.file.load().history.maxCount == 300)
        #expect(editor.status == nil)
    }
}
