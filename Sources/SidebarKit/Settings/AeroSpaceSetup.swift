import AppKit
import SidebarProtocol

/// Output of an `aerospace` CLI invocation.
public struct CommandResult: Equatable, Sendable {
    public let status: Int32
    public let output: String

    public init(status: Int32, output: String) {
        self.status = status
        self.output = output
    }
}

/// Runs the `aerospace` CLI; `LoginShellAeroSpaceCLI` is the real implementation.
public protocol AeroSpaceCommandRunning: Sendable {
    func run(_ arguments: [String]) async -> CommandResult
}

/// Runs `aerospace` through the user's login shell, which has the PATH a terminal would have
/// (GUI apps do not see Homebrew's `/opt/homebrew/bin`).
public struct LoginShellAeroSpaceCLI: AeroSpaceCommandRunning {
    public init() {}

    public func run(_ arguments: [String]) async -> CommandResult {
        let shell = await WorkspaceActionPerformer.loginShell
        return await SystemCommand.run(shell, ["-lc", "exec aerospace \"$@\"", "aerospace"] + arguments)
    }
}

/// Reports and applies the AeroSpace configuration the sidebar needs.
public struct AeroSpaceSetup: Sendable {
    public enum State: Equatable, Sendable {
        case ready(AeroSpaceConfigEditor.Analysis, url: URL)
        case notFound
        case unreadable(String)
    }

    public enum Outcome: Equatable, Sendable {
        case updated(backup: URL)
        /// Written, with AeroSpace asked to reload it, while AeroSpace reports `problems` the config already had.
        case updatedWithExistingProblems(backup: URL, problems: String)
        /// Written, but the `aerospace` CLI was unavailable to validate and reload it.
        case updatedWithoutReload(backup: URL)
        /// Written and checked, but AeroSpace did not answer the request to reload it.
        case updatedWithoutAnswer(backup: URL)
        /// Written while AeroSpace was not running; it reads the config when it starts.
        case updatedWhileStopped(backup: URL)
    }

    public enum SetupError: Error, Equatable {
        case notFound
        case unsupported(String)
        /// AeroSpace reports problems the edit added; `original`, the config before it, was restored.
        case rejected(String, original: String)
        /// AeroSpace reports problems the edit added, but the config was saved again while AeroSpace checked
        /// it; that version was kept.
        case rejectedAndReplaced(String)
        /// AeroSpace did not answer the check of the edit; `original`, the config before it, was restored.
        case unanswered(original: String)
        case io(String)
    }

    let home: URL
    let environment: [String: String]
    let cli: any AeroSpaceCommandRunning
    let isAeroSpaceRunning: @Sendable () -> Bool

    /// - Parameter isAeroSpaceRunning: The CLI talks to the running AeroSpace app, so it cannot validate
    ///   or reload a config while AeroSpace is stopped.
    public init(
        home: URL = FileManager.default.homeDirectoryForCurrentUser,
        environment: [String: String] = ProcessInfo.processInfo.environment,
        cli: any AeroSpaceCommandRunning = LoginShellAeroSpaceCLI(),
        isAeroSpaceRunning: @escaping @Sendable () -> Bool = AeroSpaceSetup.aeroSpaceAppIsRunning
    ) {
        self.home = home
        self.environment = environment
        self.cli = cli
        self.isAeroSpaceRunning = isAeroSpaceRunning
    }

    public static let aeroSpaceBundleIdentifier = "bobko.aerospace"

    @Sendable public static func aeroSpaceAppIsRunning() -> Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: aeroSpaceBundleIdentifier).isEmpty
    }

    /// The files to watch for changes: every place AeroSpace looks for its config, so a config created or
    /// moved there is seen, and the target of each symlinked one (`FileWatchers.followingSymlinks(_:)`).
    public func configsToWatch() -> [URL] {
        FileWatchers.followingSymlinks(AeroSpaceConfig.candidates(home: home, environment: environment))
    }

    /// The config compared with `sidebar`.
    public func state(for sidebar: SidebarSettings.Sidebar) -> State {
        do {
            let url = try AeroSpaceConfig.locate(home: home, environment: environment)
            return .ready(AeroSpaceConfigEditor.analyze(try String(contentsOf: url, encoding: .utf8), sidebar: sidebar), url: url)
        } catch AeroSpaceConfig.Error.notFound {
            return .notFound
        } catch {
            return .unreadable(Self.describe(error))
        }
    }

    /// The TOML to add by hand: the gaps the config has now with `sidebar`'s strip reserved, and the float rule
    /// unless the config has it. Without a config that parses, the other gaps are 0.
    public func snippet(for sidebar: SidebarSettings.Sidebar) -> String {
        let text = (try? AeroSpaceConfig.locate(home: home, environment: environment)).flatMap { try? String(contentsOf: $0, encoding: .utf8) }
        return AeroSpaceConfigEditor.snippet(for: sidebar, addingTo: text ?? "")
    }

    /// `error` in words: which configs are in each other's way, or what the system says about a file.
    static func describe(_ error: any Error) -> String {
        guard case .ambiguous(let urls) = error as? AeroSpaceConfig.Error else { return error.localizedDescription }
        let paths = urls.map { ($0.path as NSString).abbreviatingWithTildeInPath }.formatted(.list(type: .and))
        return "AeroSpace finds more than one config, \(paths); keep one."
    }

    /// Edits the config to reserve `sidebar`'s strip, checks it with `aerospace reload-config --dry-run` before
    /// and after the edit, restores the original when AeroSpace reports problems the edit added, and reloads
    /// AeroSpace. While AeroSpace is not running the edit is kept without either step. The previous config is
    /// kept next to it as `aerospace.toml.bak`, replacing an older backup, with the config's permissions, which the
    /// edit and a restore keep. Symlinked configs are edited at their target (`URL.symlinkTarget`).
    /// Generated configs are edited too: the sidebar puts its block back after each regeneration. Nothing is written
    /// while a running AeroSpace does not answer (`SystemCommand.timedOut`).
    /// - Parameter rewritingBlock: Writes the managed block and reloads even when the config already matches.
    public func apply(sidebar: SidebarSettings.Sidebar, rewritingBlock: Bool = false) async throws(SetupError) -> Outcome {
        let url: URL
        do {
            let located = try AeroSpaceConfig.locate(home: home, environment: environment)
            url = located.symlinkTarget ?? located
        } catch .notFound {
            throw .notFound
        } catch {
            throw .io(Self.describe(error))
        }
        // A config the editor cannot change is refused before AeroSpace is asked about it.
        _ = try edit(url, sidebar: sidebar, rewritingBlock: rewritingBlock)
        // AeroSpace reports some problems and still loads the config, such as a key the running version does
        // not know; problems the config already has do not count against the edit.
        let before = isAeroSpaceRunning() ? await cli.run(Self.check) : nil
        // One that does not answer now could not check the edit either, nor load it.
        guard before?.status != SystemCommand.timedOut else { throw .io("AeroSpace does not answer. Try again once it does.") }
        // Read again, so that a version saved during the check is the one edited.
        let (original, edited) = try edit(url, sidebar: sidebar, rewritingBlock: rewritingBlock)

        let backup = url.appendingPathExtension("bak")
        do {
            // Atomic writes keep an existing file's permissions, so the config keeps its own, and the backup, a
            // copy of it, takes them: a new backup would get the defaults, an older one keeps whatever it had.
            try original.write(to: backup, atomically: true, encoding: .utf8)
            if let permissions = try FileManager.default.attributesOfItem(atPath: url.path)[.posixPermissions] {
                try FileManager.default.setAttributes([.posixPermissions: permissions], ofItemAtPath: backup.path)
            }
            try edited.write(to: url, atomically: true, encoding: .utf8)
        } catch {
            throw .io(Self.describe(error))
        }

        guard let before else { return .updatedWhileStopped(backup: backup) }
        guard before.status != 127 else { return .updatedWithoutReload(backup: backup) }
        let validation = await cli.run(Self.check)
        if let added = Self.problems(addedBy: validation, to: before) {
            // Restoring would overwrite a version saved while AeroSpace checked the edit.
            guard (try? String(contentsOf: url, encoding: .utf8)) == edited else { throw .rejectedAndReplaced(added) }
            try? original.write(to: url, atomically: true, encoding: .utf8)
            if validation.status == SystemCommand.timedOut { throw .unanswered(original: original) }
            throw .rejected(added, original: original)
        }
        let reload = await cli.run(["reload-config", "--no-gui"])
        guard reload.status != SystemCommand.timedOut else { return .updatedWithoutAnswer(backup: backup) }
        if validation.status == 0 {
            return .updated(backup: backup)
        }
        return .updatedWithExistingProblems(backup: backup, problems: validation.output.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    static let check = ["reload-config", "--dry-run", "--no-gui"]

    /// The config at `url` and its edited version.
    private func edit(_ url: URL, sidebar: SidebarSettings.Sidebar, rewritingBlock: Bool) throws(SetupError) -> (original: String, edited: String) {
        let original: String
        do {
            original = try String(contentsOf: url, encoding: .utf8)
        } catch {
            throw .io(Self.describe(error))
        }
        do {
            return (original, try AeroSpaceConfigEditor.apply(to: original, sidebar: sidebar, rewritingBlock: rewritingBlock))
        } catch let AeroSpaceConfigEditor.EditError.unsupported(reason) {
            throw .unsupported(reason)
        } catch {
            throw .unsupported(String(describing: error))
        }
    }

    /// The problems `validation` of the edited config reports that `before`, the check of the original, did
    /// not; nil when the edited config passes or reports only problems the original had. AeroSpace separates
    /// the problems it reports with blank lines and names array elements by index (`gaps.outer.right[1]`).
    /// The edit inserts and drops gap entries, which moves the problems of the entries after them to other
    /// indices, so problems are compared without their indices, each one matching one problem of the original.
    static func problems(addedBy validation: CommandResult, to before: CommandResult) -> String? {
        guard validation.status != 0 else { return nil }
        guard before.status != 0 else { return validation.output.trimmingCharacters(in: .whitespacesAndNewlines) }
        func problems(in output: String) -> [String] {
            output.components(separatedBy: "\n\n")
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
        }
        func withoutIndices(_ problem: String) -> String {
            problem.replacing(/\[\d+\]/, with: "[]")
        }
        var existing = problems(in: before.output).map(withoutIndices)
        let added = problems(in: validation.output).filter { problem in
            guard let match = existing.firstIndex(of: withoutIndices(problem)) else { return true }
            existing.remove(at: match)
            return false
        }
        return added.isEmpty ? nil : added.joined(separator: "\n\n")
    }
}
