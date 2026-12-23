import SwiftUI

/// Sidebar: the side and width of the strip the sidebar occupies, and whether AeroSpace reserves it.
struct SidebarPane: View {
    @Bindable var editor: SettingsEditor
    /// Reports the AeroSpace update that saving a new side or width starts.
    let aeroSpace: AeroSpaceSync
    /// Shows a file in Finder.
    let reveal: (URL) -> Void
    let close: () -> Void

    var body: some View {
        SettingsPage(buttonBar: SettingsButtonBar(editor: editor, close: close)) {
            SettingsRow(label: "Side") {
                Picker("Side", selection: $editor.draft.sidebar.side) {
                    Text("Left").tag(SidebarSettings.Sidebar.Side.left)
                    Text("Right").tag(SidebarSettings.Sidebar.Side.right)
                }
                .pickerStyle(.radioGroup)
                .horizontalRadioGroupLayout()
                .labelsHidden()
                .fixedSize()
            }
            SettingsRow(label: "Width") {
                NumberField(title: "Width", value: $editor.draft.sidebar.width, stepRange: SidebarSettings.Sidebar.widthRange, unit: "points")
            }
            SettingsHint(text: "On the main display. Saving also updates AeroSpace.")
            AeroSpaceRows(aeroSpace: aeroSpace, reveal: reveal)
        }
        // The AeroSpace config may be edited by hand while this window is open.
        .refreshingWhileShown(aeroSpace.refresh)
    }
}

/// Notifications: which macOS notifications the sidebar takes over, and the apps whose notifications macOS
/// keeps from it.
struct NotificationsPane: View {
    @Bindable var editor: SettingsEditor
    let appNotifications: AppNotificationsModel
    let close: () -> Void

    @Environment(\.typography) private var typography

    var body: some View {
        SettingsPage(buttonBar: SettingsButtonBar(editor: editor, close: close)) {
            SettingsRow(label: "Banners") {
                Toggle("Hide banners and list them here", isOn: $editor.draft.notifications.replaceSystem)
                    .toggleStyle(.checkbox)
                    .fixedSize()
            }
            SettingsHint(text: "Needs Accessibility. Off, only pushed ones are listed.")
            SettingsRow(label: "With buttons") {
                Toggle("Keep banners with buttons cards cannot offer", isOn: $editor.draft.notifications.actionableLeftToMacOS)
                    .toggleStyle(.checkbox)
                    .fixedSize()
            }
            SettingsHint(text: "Cards offer most buttons with Full Disk Access.")
            SettingsRow(label: "Keep banners for") {
                TextField("Keep banners for", text: $editor.appsLeftToMacOSText, prompt: Text("zoom.us, Calendar"))
                    .labelsHidden()
                    .frame(width: SettingsMetrics.fieldWidth * typography.scale)
            }
            SettingsHint(text: "Comma-separated app names, also listed here.")
            SettingsRow(label: "Switched off") {
                Toggle("List notifications macOS keeps hidden", isOn: $editor.draft.notifications.listsSwitchedOffApps)
                    .toggleStyle(.checkbox)
                    .fixedSize()
            }
            SettingsHint(text: "From apps with notifications off in System Settings.")
            SwitchedOffAppsRows(model: appNotifications)
        }
        // Notifications are switched on and off in System Settings while this window is open.
        .refreshingWhileShown(appNotifications.refresh)
    }
}

/// The apps that notified lately with their notifications switched off in System Settings, each with Allow,
/// which switches them back on there. Its buttons act immediately, like the AeroSpace rows.
struct SwitchedOffAppsRows: View {
    let model: AppNotificationsModel

    @Environment(\.typography) private var typography
    @Environment(\.appIcon) private var appIcon

    var body: some View {
        SettingsRow(label: "Apps") {
            if model.appsWithNotificationsOff.isEmpty {
                HStack(alignment: .firstTextBaseline, spacing: SettingsMetrics.columnSpacing) {
                    Image(systemName: model.canTell ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(model.canTell ? .green : .secondary)
                        .accessibilityHidden(true)
                    Text(model.canTell ? "None" : "Unknown")
                }
            } else {
                VStack(alignment: .leading, spacing: SettingsMetrics.rowSpacing) {
                    ForEach(model.appsWithNotificationsOff) { app in
                        row(app)
                    }
                }
                // The grid would otherwise squeeze the rows to fit, truncating their buttons.
                .fixedSize()
            }
        }
        if !model.canTell {
            SettingsHint(text: "Needs Full Disk Access to read macOS's notification settings.")
        } else if model.appsWithNotificationsOff.isEmpty {
            SettingsHint(text: "Apps that notify with notifications off in macOS show here.")
        } else {
            SettingsHint(text: "Notification Center never shows their notifications.")
            SettingsHint(text: "Their cards can switch to the app but not open the message.")
            SettingsHint(text: "Allow switches them on in System Settings › Notifications.")
        }
        SettingsHint(text: model.message, wraps: true)
    }

    private func row(_ app: AppNotificationsModel.App) -> some View {
        let iconSize = typography.size * 1.4
        let descent = typography.size * 0.25
        return HStack(alignment: .firstTextBaseline, spacing: SettingsMetrics.columnSpacing) {
            if let icon = appIcon(app.bundleIdentifier) {
                Image(nsImage: icon)
                    .resizable()
                    .frame(width: iconSize, height: iconSize)
                    // Its bottom just below the text's baseline, as an icon in a line of text sits.
                    .alignmentGuide(.firstTextBaseline) { $0[.bottom] - descent }
                    .accessibilityHidden(true)
            }
            Text(app.name)
                .help(app.bundleIdentifier)
            if let installedName = app.installedName {
                // System Settings names an app and its notification helper alike; the helper's own name tells them apart.
                Text(installedName)
                    .font(typography.font(.subheadline))
                    .foregroundStyle(.secondary)
                    .help(app.bundleIdentifier)
            }
            Button("Allow", font: typography.font(.body)) {
                Task { await model.allow(app) }
            }
            .disabled(model.allowing != nil)
            .accessibilityLabel("Allow notifications from \(app.title)")
        }
    }
}

/// History: how long and how many notifications the list keeps.
struct HistoryPane: View {
    @Bindable var editor: SettingsEditor
    let close: () -> Void

    var body: some View {
        SettingsPage(buttonBar: SettingsButtonBar(editor: editor, close: close)) {
            SettingsRow(label: "Keep for") {
                NumberField(
                    title: "Keep for", value: $editor.draft.history.retentionHours,
                    stepRange: SidebarSettings.History.retentionRange, unit: "hours"
                )
            }
            SettingsRow(label: "Keep at most") {
                NumberField(
                    title: "Keep at most", value: $editor.draft.history.maxCount,
                    stepRange: SidebarSettings.History.maxCountRange, unit: "notifications"
                )
            }
            SettingsHint(text: "Kept across restarts until too old or the list is full.")
        }
    }
}

/// Appearance: the font and size of all text in the sidebar and Settings.
struct AppearancePane: View {
    @Bindable var editor: SettingsEditor
    /// Opens the font panel on the draft font.
    let chooseFont: () -> Void
    /// The sidebar's saved side, which the color panel opens away from.
    var sidebarSide: @MainActor () -> SidebarSettings.Sidebar.Side = { .right }
    let close: () -> Void

    @Environment(\.typography) private var typography

    var body: some View {
        SettingsPage(buttonBar: SettingsButtonBar(editor: editor, close: close)) {
            SettingsRow(label: "Font") {
                TextField("Font", text: $editor.draft.font.name, prompt: Text("System font"))
                    .labelsHidden()
                    .frame(width: SettingsMetrics.fieldWidth * typography.scale)
            } accessory: {
                Button("Choose…", font: typography.font(.body), action: chooseFont)
            }
            SettingsHint(text: "Empty for the system font.")
            SettingsRow(label: "Size") {
                NumberField(title: "Size", value: $editor.draft.font.size, stepRange: SidebarSettings.Font.sizeRange, unit: "points")
            }
            SettingsHint(text: "All text scales with it.")
            // Neither the color well nor the slider has a text baseline, so their rows center the label.
            SettingsRow(label: "Background", alignment: .center) {
                ColorWell(title: "Background color", color: $editor.draft.background.color, sidebarSide: sidebarSide)
                    .fixedSize()
            }
            SettingsRow(label: "Opacity", alignment: .center) {
                // As wide as the font field, so the column keeps its width; the percentage keeps room for 100%, so the
                // slider does not change length as it is dragged.
                HStack(spacing: SettingsMetrics.columnSpacing) {
                    Slider(value: $editor.draft.background.opacity, in: SidebarSettings.Background.opacityRange)
                        .accessibilityLabel("Background opacity")
                    ZStack(alignment: .trailing) {
                        Text(1.0.formatted(.percent)).hidden()
                        Text(editor.draft.background.opacity.formatted(.percent.precision(.fractionLength(0))))
                    }
                    .monospacedDigit()
                    .fixedSize()
                }
                .frame(width: SettingsMetrics.fieldWidth * typography.scale)
            }
            SettingsHint(text: "Fills the sidebar's strip from the top of the screen down. 0% shows none.")
        }
    }
}

/// `Label:` | a file's path, with `~` for the home folder and truncated in the middle | Show in Finder.
struct SettingsFileRow: View {
    let label: String
    let url: URL
    let reveal: (URL) -> Void

    @Environment(\.typography) private var typography

    var body: some View {
        let path = (url.path as NSString).abbreviatingWithTildeInPath
        SettingsRow(label: label) {
            Text(path)
                .font(typography.font(.subheadline))
                .lineLimit(1)
                .truncationMode(.middle)
                .help(url.path)
                .textSelection(.enabled)
                // A text that may truncate gets no more than an even share of the grid, however much is free.
                .frame(minWidth: min(typography.width(of: path, .subheadline), SettingsMetrics.pathWidth * typography.scale), alignment: .leading)
        } accessory: {
            Button("Show in Finder", font: typography.font(.body)) { reveal(url) }
        }
    }
}

private extension VerticalAlignment {
    enum NumberFieldBaseline: AlignmentID {
        static func defaultValue(in context: ViewDimensions) -> CGFloat { context[.firstTextBaseline] }
    }

    /// The baseline of a `NumberField`'s number.
    static let numberFieldBaseline = VerticalAlignment(NumberFieldBaseline.self)
}

/// An 80-point number field followed by its unit, with stepper arrows when it has a `stepRange`.
struct NumberField<Format: ParseableFormatStyle>: View where Format.FormatOutput == String, Format.FormatInput: Strideable {
    let title: String
    @Binding var value: Format.FormatInput
    let format: Format
    /// The values the arrows step through by 1; `nil` shows no arrows.
    var stepRange: ClosedRange<Format.FormatInput>?
    let unit: String

    @Environment(\.typography) private var typography

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: SettingsMetrics.columnSpacing) {
            HStack(spacing: SettingsMetrics.stepperSpacing) {
                TextField(title, value: $value, format: format)
                    .labelsHidden()
                    .alignmentGuide(.numberFieldBaseline) { $0[.firstTextBaseline] }
                    .frame(width: SettingsMetrics.numberFieldWidth * typography.scale)
                if let stepRange {
                    Stepper(title, value: $value, in: stepRange)
                        .labelsHidden()
                        .controlSize(typography.controlSize)
                        // SwiftUI keeps the arrows' first measured height when their size changes, as with the font.
                        .id(typography.controlSize)
                }
            }
            // A stack's own baseline averages its children's, and the arrows' is not the text's.
            .alignmentGuide(.firstTextBaseline) { $0[.numberFieldBaseline] }
            Text(unit)
        }
        // The grid would otherwise squeeze the unit to fit, wrapping it mid-word.
        .fixedSize()
    }
}

extension NumberField where Format == IntegerFormatStyle<Int> {
    init(title: String, value: Binding<Int>, stepRange: ClosedRange<Int>? = nil, unit: String) {
        self.init(title: title, value: value, format: .number.grouping(.never), stepRange: stepRange, unit: unit)
    }
}

extension NumberField where Format == FloatingPointFormatStyle<Double> {
    init(title: String, value: Binding<Double>, stepRange: ClosedRange<Double>? = nil, unit: String) {
        self.init(title: title, value: value, format: .number.grouping(.never), stepRange: stepRange, unit: unit)
    }
}
