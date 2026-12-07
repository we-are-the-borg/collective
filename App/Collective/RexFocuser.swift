import AppKit
import CollectiveKit
import os

/// Has Rex.app show a session's block, by running Rex's own `rex` command
/// in the steps `RexControl` builds. Rex.app has already come forward: a
/// step that fails (no `rex`, the block closed, the server gone, Remote
/// Control off) is only logged and leaves Rex.app as it is, without a dialog.
nonisolated enum RexFocuser {
    private static let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Collective", category: "Terminal")
    /// The steps wait on processes, so they run off the main thread, one jump after the other.
    private static let queue = DispatchQueue(label: "Collective.RexFocuser")

    static func show(_ block: RexBlock) {
        queue.async { run(RexControl(block: block)) }
    }

    private static func run(_ control: RexControl) {
        guard let bundle = NSWorkspace.shared.urlForApplication(withBundleIdentifier: RexControl.commandBundleID) else {
            log.error("No rex command: Rex's server is not installed")
            return
        }
        let command = bundle.appending(path: RexControl.commandPath)
        guard let resolved = output(of: command, control.resolveArguments),
              let window = RexControl.window(resolving: resolved) else {
            log.notice("Rex has no such block anymore, or its server can't be reached")
            return
        }
        _ = output(of: command, control.focusArguments(in: window))
        guard let pid = NSRunningApplication.runningApplications(withBundleIdentifier: RexBlock.appBundleID).first?.processIdentifier,
              let clients = output(of: command, control.clientsArguments),
              let client = RexControl.appClient(in: clients, pid: pid) else {
            log.notice("Rex.app is not connected to the block's server")
            return
        }
        if output(of: command, control.selectArguments(in: window, client: client)) == nil {
            log.notice("Rex.app did not show the block; its Remote Control setting may be off")
        }
    }

    /// The command's standard output; nil unless it exited with 0. `rex`
    /// gives up after its own `--timeout`; the deadline only guards against a
    /// command that hangs anyway.
    private static func output(of command: URL, _ arguments: [String]) -> Data? {
        let process = Process()
        process.executableURL = command
        process.arguments = arguments
        let stdout = Pipe()
        process.standardOutput = stdout
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
        } catch {
            log.error("Could not run rex: \(String(describing: error), privacy: .public)")
            return nil
        }
        let deadline = DispatchWorkItem { if process.isRunning { process.terminate() } }
        DispatchQueue.global().asyncAfter(deadline: .now() + 5, execute: deadline)
        let data = stdout.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        deadline.cancel()
        guard process.terminationReason == .exit, process.terminationStatus == 0 else {
            log.notice("rex exited with \(process.terminationStatus)")
            return nil
        }
        return data
    }
}
