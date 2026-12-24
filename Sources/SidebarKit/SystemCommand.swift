import Foundation
import SidebarProtocol

/// Runs an executable to completion on a Dispatch thread (see `onBlockingQueue`) and collects its standard
/// output and error.
public enum SystemCommand {
    /// How long a command may take. `aerospace` and `tccutil` answer in well under a second, a slow login shell in a
    /// few; one that never exits would leave the step waiting for it, and every later one, waiting too.
    static let timeout: TimeInterval = 30
    /// The status of a command ended for taking too long, as `timeout(1)` reports it.
    static let timedOut: Int32 = 124

    public static func run(_ executable: String, _ arguments: [String]) async -> CommandResult {
        await run(executable, arguments, timeout: timeout)
    }

    /// - Parameters:
    ///   - timeout: How long the command may take before it is ended and reported as `timedOut`.
    ///   - grace: How long it then has to exit on SIGTERM before it is killed.
    static func run(_ executable: String, _ arguments: [String], timeout: TimeInterval, grace: TimeInterval = 2) async -> CommandResult {
        await onBlockingQueue {
            let process = Process()
            let pipe = Pipe()
            let exited = DispatchSemaphore(value: 0)
            process.executableURL = URL(fileURLWithPath: executable)
            process.arguments = arguments
            process.standardOutput = pipe
            process.standardError = pipe
            process.standardInput = FileHandle.nullDevice
            process.terminationHandler = { _ in exited.signal() }
            let deadline = DispatchTime.now() + timeout
            do {
                try process.run()
            } catch {
                return CommandResult(status: 127, output: String(describing: error))
            }
            let output = String(decoding: read(pipe.fileHandleForReading.fileDescriptor, until: deadline), as: UTF8.self)
            guard exited.wait(timeout: deadline) == .success else {
                end(process, exited: exited, grace: grace)
                let limit = Duration.seconds(timeout).formatted(.units(allowed: [.minutes, .seconds], width: .wide))
                return CommandResult(status: timedOut, output: "\(output)The command did not finish within \(limit).")
            }
            return CommandResult(status: process.terminationStatus, output: output)
        }
    }

    /// What arrives on `descriptor` until its last writer closes it, or until `deadline`: a process the command left
    /// running, such as an agent a login shell starts, can hold it open long after the command exited.
    private static func read(_ descriptor: Int32, until deadline: DispatchTime) -> Data {
        var output = Data()
        var buffer = [UInt8](repeating: 0, count: 16384)
        while true {
            let now = DispatchTime.now()
            guard now < deadline else { return output }
            var poller = pollfd(fd: descriptor, events: Int16(POLLIN), revents: 0)
            let milliseconds = (deadline.uptimeNanoseconds - now.uptimeNanoseconds) / 1_000_000 + 1
            let ready = poll(&poller, 1, Int32(clamping: milliseconds))
            if ready < 0, errno == EINTR { continue }
            guard ready > 0 else { return output }
            let count = Foundation.read(descriptor, &buffer, buffer.count)
            if count < 0, errno == EINTR { continue }
            guard count > 0 else { return output }
            output.append(contentsOf: buffer[..<count])
        }
    }

    /// Ends the command, and what it started when it leads a process group of its own.
    private static func end(_ process: Process, exited: DispatchSemaphore, grace: TimeInterval) {
        let pid = process.processIdentifier
        let target = getpgid(pid) == pid ? -pid : pid
        kill(target, SIGTERM)
        let hasExited = exited.wait(timeout: .now() + grace) == .success
        // What it started may ignore SIGTERM although it did not itself.
        if !hasExited || target < 0 { kill(target, SIGKILL) }
        // A process stuck in the kernel outlives even this; nothing waits for it.
        if !hasExited { _ = exited.wait(timeout: .now() + grace) }
    }
}
