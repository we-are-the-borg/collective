import AppKit
import CollectiveKit
import os

/// Has Rex.app show a session's block with Rex's own `rex` command, in the
/// steps of `RexControl`. Rex.app has already come forward: a step that fails
/// (no `rex`, the block closed, the server gone, Remote Control off) is only
/// logged and leaves Rex.app as it is, without a dialog.
enum RexFocuser {
    nonisolated private static let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Collective", category: "Terminal")

    static func show(_ block: RexBlock) {
        guard let bundle = NSWorkspace.shared.urlForApplication(withBundleIdentifier: RexControl.commandBundleID) else {
            log.error("No rex command: Rex's server is not installed")
            return
        }
        let command = bundle.appending(path: RexControl.commandPath)
        let environment = ProcessInfo.processInfo.environment
        Task.detached {
            let outcome = await RexControl(block: block).show(with: command, environment: environment, runner: ProcessCommandRunner()) {
                NSRunningApplication.runningApplications(withBundleIdentifier: RexBlock.appBundleID).first?.processIdentifier
            }
            switch outcome {
            case .shown: break
            case .noBlock: log.notice("Rex has no such block anymore, or its server can't be reached")
            case .appNotConnected: log.notice("Rex.app is not connected to the block's server")
            case .notShown: log.notice("Rex.app did not show the block; its Remote Control setting may be off")
            }
        }
    }
}
