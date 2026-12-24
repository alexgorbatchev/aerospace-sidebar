// Pictures of the interface for the glossary: seeded scenes of the app's real windows (see scenes.sh, which builds and
// runs this).
//
//   GlossaryScenes list
//   GlossaryScenes capture <directory> [scene…]
//
// capture writes <scene>.png for each scene and manifest.json. A scene that moves also saves its frames to
// $GLOSSARY_FRAMES/<scene>/, $GLOSSARY_FPS of them a second, when those are set.
import AppKit
@testable import SidebarKit

struct Picture: Encodable {
    let name: String
    let path: String
    let scale: CGFloat
    let logical_width: CGFloat
    let logical_height: CGFloat
}

func write(_ image: CGImage, to url: URL) throws {
    guard let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else {
        throw SceneError("cannot encode \(url.lastPathComponent)")
    }
    try data.write(to: url)
}

@MainActor
func capture(_ scenes: [SceneDefinition], into directory: URL) async throws {
    let environment = ProcessInfo.processInfo.environment
    let frames = environment["GLOSSARY_FRAMES"].map { URL(fileURLWithPath: $0, isDirectory: true) }
    let rate = environment["GLOSSARY_FPS"].flatMap(Int.init) ?? 30
    var pictures: [Picture] = []
    for scene in scenes {
        let stage = try Stage(size: scene.size, tiles: scene.tiles)
        let images: [CGImage]
        do {
            images = try await scene.render(stage, rate)
        } catch {
            throw SceneError("\(scene.name): \(error)")
        }
        stage.close()
        let url = directory.appendingPathComponent("\(scene.name).png")
        try write(images[images.count * 3 / 4], to: url)
        if images.count > 1, let folder = frames?.appendingPathComponent(scene.name, isDirectory: true) {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            for (index, image) in images.enumerated() {
                try write(image, to: folder.appendingPathComponent(String(format: "%04d.png", index)))
            }
        }
        pictures.append(Picture(name: scene.name, path: url.path, scale: Stage.scale, logical_width: scene.size.width, logical_height: scene.size.height))
        print(scene.name)
    }
    try JSONEncoder().encode(pictures).write(to: directory.appendingPathComponent("manifest.json"))
}

func fail(_ message: String, status: Int32) -> Never {
    FileHandle.standardError.write(Data("\(message)\n".utf8))
    exit(status)
}

let arguments = Array(CommandLine.arguments.dropFirst())
switch arguments.first {
case "list":
    print(SceneDefinition.all.map(\.name).joined(separator: "\n"))
case "capture" where arguments.count > 1:
    let names = arguments.dropFirst(2).filter { $0 != "--manifest" }
    let unknown = names.filter { name in !SceneDefinition.all.contains { $0.name == name } }
    guard unknown.isEmpty else { fail("unknown scenes: \(unknown.joined(separator: ", "))", status: 64) }
    // The sidebar and Settings show the time and dates; everyone's pictures read the same.
    NSTimeZone.default = TimeZone(identifier: "UTC")!
    do {
        _ = try AppIconFont(directory: URL(fileURLWithPath: "Resources/sketchybar-app-font"))
    } catch {
        fail("cannot load the icon font: \(error)", status: 1)
    }
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    app.appearance = NSAppearance(named: .darkAqua)
    Task { @MainActor in
        do {
            let scenes = names.isEmpty ? SceneDefinition.all : SceneDefinition.all.filter { names.contains($0.name) }
            try await capture(scenes, into: URL(fileURLWithPath: arguments[1], isDirectory: true))
            exit(EXIT_SUCCESS)
        } catch {
            fail("\(error)", status: 1)
        }
    }
    app.run()
default:
    fail("usage: GlossaryScenes list | capture <directory> [scene…]", status: 64)
}
