import AppKit
@testable import SidebarKit
import SwiftUI

/// A made-up piece of desktop on the display: a painted backdrop with the sidebar's real windows over it. Pictures hold
/// only the windows the stage put up, asked for by window number, so nothing else on the display can get into one.
@MainActor
final class Stage {
    let size: CGSize
    /// Where the stage sits on the display, in AppKit's coordinates.
    let frame: CGRect
    /// Which window server windows a picture holds.
    private let shown = ShownWindows()
    /// Kept alive while the scene shows.
    var owned: [AnyObject] = []
    var windows: [NSWindow] = [] {
        didSet { shown.set(windows) }
    }
    private let backdrop: NSWindow

    /// The scale every picture is taken at; the display must have it, or text would be drawn for another one.
    static let scale: CGFloat = 2

    init(size: CGSize, tiles: Bool = false) throws {
        self.size = size
        guard let screen = NSScreen.screens.first, screen.backingScaleFactor == Self.scale else {
            throw SceneError("the main display must be a 2x one")
        }
        // The real pointer would hover what it rests on, so the stage takes the side of the display it is not on.
        let area = screen.visibleFrame
        guard area.width >= size.width, area.height >= size.height else {
            throw SceneError("the main display is smaller than the scene's \(Int(size.width))×\(Int(size.height))")
        }
        let pointer = NSEvent.mouseLocation
        let corners = [area.minX, area.maxX - size.width].flatMap { x in
            [area.minY, area.maxY - size.height].map { CGRect(origin: CGPoint(x: x.rounded(), y: $0.rounded()), size: size) }
        }
        frame = corners.first { !$0.insetBy(dx: -8, dy: -8).contains(pointer) } ?? corners[0]
        backdrop = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
        backdrop.isReleasedWhenClosed = false
        backdrop.level = .floating
        backdrop.contentView = NSHostingView(rootView: Backdrop(tiles: tiles))
        backdrop.orderFrontRegardless()
        windows = [backdrop]
        shown.set(windows)
    }

    /// Puts `window` over the ones already on the stage.
    func add(_ window: NSWindow) {
        windows.insert(window, at: 0)
    }

    /// Puts `window` right over the backdrop, under every other one.
    func addBehind(_ window: NSWindow) {
        windows.insert(window, at: windows.count - 1)
    }

    func close() {
        for window in windows { window.orderOut(nil) }
        windows = []
        owned = []
    }

    /// `rect`, measured from the stage's top left corner, in AppKit's coordinates.
    func onScreen(_ rect: CGRect) -> CGRect {
        CGRect(x: frame.minX + rect.minX, y: frame.maxY - rect.maxY, width: rect.width, height: rect.height)
    }

    // MARK: Pictures

    /// The stage once it has stopped changing.
    func still() async throws -> CGImage {
        let camera = camera
        // Longer than a frame or two of an animation takes to start.
        try await Task.sleep(for: .milliseconds(500))
        var previous: Data?
        var same = 0
        for _ in 0..<80 {
            let image = try camera.picture()
            let pixels = image.dataProvider?.data as Data?
            same = pixels != nil && pixels == previous ? same + 1 : 0
            if same == 3 { return image }
            previous = pixels
            try await Task.sleep(for: .milliseconds(80))
        }
        throw SceneError("the picture never stopped changing")
    }

    /// Pictures of the stage `rate` times a second for `seconds`, while `act` runs.
    func film(seconds: Double, rate: Int, _ act: @MainActor () async throws -> Void) async throws -> [CGImage] {
        let camera = camera
        let shots = Task.detached { try await camera.film(seconds: seconds, rate: rate) }
        try await act()
        return try await shots.value
    }

    private var camera: Camera {
        let top = NSScreen.screens[0].frame.maxY
        return Camera(windows: shown, area: CGRect(x: frame.minX, y: top - frame.maxY, width: size.width, height: size.height))
    }

    // MARK: The user

    /// Moves a made-up pointer to `point`, measured from the stage's top left corner, over `window`. The real one stays
    /// where it is.
    func hover(_ point: CGPoint, in window: NSWindow) {
        guard let content = window.contentView else { return }
        let moved = event(.mouseMoved, at: point, in: window)
        // SwiftUI follows the pointer only once the view's tracking area has reported it.
        for area in content.trackingAreas {
            guard let owner = area.owner as? NSResponder else { continue }
            func crossing(_ type: NSEvent.EventType) -> NSEvent {
                NSEvent.enterExitEvent(
                    with: type, location: moved.locationInWindow, modifierFlags: [], timestamp: moved.timestamp,
                    windowNumber: window.windowNumber, context: nil, eventNumber: 0,
                    trackingNumber: Int(bitPattern: Unmanaged.passUnretained(area).toOpaque()), userData: nil
                )!
            }
            // Leaving first ends the hover of whatever the pointer was on.
            owner.mouseExited(with: crossing(.mouseExited))
            owner.mouseEntered(with: crossing(.mouseEntered))
            owner.mouseMoved(with: moved)
        }
    }

    func press(_ point: CGPoint, in window: NSWindow) {
        window.sendEvent(event(.leftMouseDown, at: point, in: window))
    }

    func release(_ point: CGPoint, in window: NSWindow) {
        window.sendEvent(event(.leftMouseUp, at: point, in: window))
    }

    /// Clicks an AppKit control, which waits for the release in the event queue while it handles the press.
    func click(_ point: CGPoint, in window: NSWindow) {
        NSApplication.shared.postEvent(event(.leftMouseUp, at: point, in: window), atStart: false)
        window.sendEvent(event(.leftMouseDown, at: point, in: window))
    }

    private func event(_ type: NSEvent.EventType, at point: CGPoint, in window: NSWindow) -> NSEvent {
        let onScreen = CGPoint(x: frame.minX + point.x, y: frame.maxY - point.y)
        return NSEvent.mouseEvent(
            with: type, location: window.convertPoint(fromScreen: onScreen), modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil,
            eventNumber: 0, clickCount: 1, pressure: type == .leftMouseDown ? 1 : 0
        )!
    }
}

struct SceneError: Error, CustomStringConvertible {
    let description: String

    init(_ description: String) {
        self.description = description
    }
}

/// The stage's window numbers, front to back, which change while the camera films.
final class ShownWindows: @unchecked Sendable {
    private let lock = NSLock()
    private var numbers: [Int] = []

    @MainActor
    func set(_ windows: [NSWindow]) {
        let numbers = windows.map(\.windowNumber).filter { $0 > 0 }
        lock.withLock { self.numbers = numbers }
    }

    var current: [Int] { lock.withLock { numbers } }
}

struct Camera: Sendable {
    let windows: ShownWindows
    /// In Core Graphics' coordinates, from the display's top left corner.
    let area: CGRect

    private typealias CreateImage = @convention(c) (CGRect, CFArray, UInt32) -> Unmanaged<CGImage>?

    /// The newer ScreenCaptureKit needs the Screen Recording permission even for the process's own windows. This call,
    /// which the SDK no longer declares for Swift, gives them without it.
    private static let createImage: CreateImage? = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGWindowListCreateImageFromArray")
        .map { unsafeBitCast($0, to: CreateImage.self) }

    func picture() throws -> CGImage {
        guard let createImage = Self.createImage else { throw SceneError("macOS no longer offers CGWindowListCreateImageFromArray") }
        var numbers = windows.current.map { UnsafeRawPointer(bitPattern: $0) }
        let list = CFArrayCreate(nil, &numbers, numbers.count, nil)!
        guard let image = createImage(area, list, CGWindowImageOption.bestResolution.rawValue)?.takeRetainedValue(),
              image.width == Int(area.width * 2), image.height == Int(area.height * 2)
        else { throw SceneError("the window server gave no picture (is the screen locked?)") }
        return image
    }

    func film(seconds: Double, rate: Int) async throws -> [CGImage] {
        let clock = ContinuousClock()
        let start = clock.now
        var shots: [(at: Double, image: CGImage)] = []
        repeat {
            let at = (clock.now - start) / .seconds(1)
            shots.append((at, try picture()))
            try await clock.sleep(until: start + .seconds(Double(shots.count) / Double(rate)))
        } while (clock.now - start) / .seconds(1) < seconds
        // A late picture stands for the moments it missed.
        return (0..<Int((seconds * Double(rate)).rounded())).map { index in
            let moment = Double(index) / Double(rate)
            return (shots.last { $0.at <= moment + 0.002 } ?? shots[0]).image
        }
    }
}

/// A painted desktop: a quiet wallpaper, and for wide scenes a menu bar and two made-up tiled windows that stop at the
/// sidebar's strip.
struct Backdrop: View {
    let tiles: Bool
    static let menuBarHeight: CGFloat = 24
    /// What the tiled windows leave free on the right: the strip.
    static let stripWidth: CGFloat = 300

    var body: some View {
        LinearGradient(
            colors: [Color(red: 0.16, green: 0.25, blue: 0.42), Color(red: 0.30, green: 0.30, blue: 0.50), Color(red: 0.52, green: 0.36, blue: 0.46)],
            startPoint: .topLeading, endPoint: .bottomTrailing
        )
        .overlay {
            if tiles {
                VStack(spacing: 0) {
                    Color.black.opacity(0.35).frame(height: Self.menuBarHeight)
                    HStack(spacing: 5) {
                        tile(lines: [0.7, 0.5, 0.8, 0.35, 0.6, 0.75, 0.4])
                        tile(lines: [0.4, 0.8, 0.65, 0.75, 0.5])
                    }
                    .padding(5)
                    .padding(.trailing, Self.stripWidth)
                }
            }
        }
    }

    private func tile(lines: [CGFloat]) -> some View {
        GeometryReader { geometry in
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 6) {
                    ForEach(0..<3, id: \.self) { _ in Circle().fill(.white.opacity(0.22)).frame(width: 9, height: 9) }
                }
                .padding(.bottom, 8)
                ForEach(lines.indices, id: \.self) { index in
                    Capsule().fill(.white.opacity(0.14)).frame(width: (geometry.size.width - 28) * lines[index], height: 7)
                }
            }
            .padding(14)
            .frame(width: geometry.size.width, height: geometry.size.height, alignment: .topLeading)
            .background(Color(red: 0.13, green: 0.14, blue: 0.18), in: RoundedRectangle(cornerRadius: 10))
        }
    }
}
