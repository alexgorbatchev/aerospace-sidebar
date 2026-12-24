import Foundation
@testable import SidebarKit
import Testing

struct SystemCommandTests {
    @Test func collectsOutputErrorsAndStatus() async {
        let result = await SystemCommand.run("/bin/sh", ["-c", "echo out; echo err >&2; exit 3"])

        #expect(result.status == 3)
        #expect(result.output == "out\nerr\n")
    }

    /// Output larger than a pipe holds, which a command can only write while it is read.
    @Test func collectsMoreThanAPipeHolds() async {
        let result = await SystemCommand.run("/usr/bin/head", ["-c", "300000", "/dev/zero"])

        #expect(result.status == 0)
        #expect(result.output.utf8.count == 300_000)
    }

    /// A command that never exits is ended with everything it started, and says so after what it printed.
    @Test func endsACommandThatDoesNotFinish() async throws {
        let result = await SystemCommand.run("/bin/sh", ["-c", "sleep 60 & echo $$ $!; wait"], timeout: 2)

        #expect(result.status == SystemCommand.timedOut)
        #expect(result.output.contains("The command did not finish within"))
        let processes = try Self.processes(in: result.output)
        #expect(processes.count == 2)
        #expect(await Self.areGone(processes))
    }

    /// SIGTERM ends neither the command itself nor, in the second case, what it started.
    @Test(arguments: [
        ("trap '' TERM; echo $$; while :; do sleep 0.1; done", 1),
        ("(trap '' TERM; while :; do sleep 0.1; done) & echo $$ $!; wait", 2),
    ])
    func killsWhatIgnoresTermination(script: String, count: Int) async throws {
        let result = await SystemCommand.run("/bin/sh", ["-c", script], timeout: 2, grace: 0.5)

        #expect(result.status == SystemCommand.timedOut)
        let processes = try Self.processes(in: result.output)
        #expect(processes.count == count)
        #expect(await Self.areGone(processes))
    }

    /// A process a login shell leaves running, such as an agent, keeps the output open. The command itself finished.
    @Test func reportsAFinishedCommandWhoseOutputStaysOpen() async throws {
        let result = await SystemCommand.run("/bin/sh", ["-c", "sleep 60 & echo $!; exit 4"], timeout: 2)
        let left = try Self.processes(in: result.output)
        defer { left.forEach { kill($0, SIGKILL) } }

        #expect(result.status == 4)
        #expect(left.count == 1)
    }

    /// The process identifiers on the first line a command printed.
    private static func processes(in output: String) throws -> [pid_t] {
        try #require(output.split(separator: "\n").first).split(separator: " ").compactMap { pid_t($0) }
    }

    /// Whether the processes exit within a few seconds: one whose parent is gone lingers until launchd reaps it.
    private static func areGone(_ processes: [pid_t]) async -> Bool {
        for _ in 0..<300 {
            if processes.allSatisfy({ kill($0, 0) == -1 && errno == ESRCH }) { return true }
            try? await Task.sleep(for: .milliseconds(10))
        }
        return false
    }
}
