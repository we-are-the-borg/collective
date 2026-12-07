import Foundation
import Synchronization
import Testing
@testable import CollectiveKit

// How the app has Rex.app show a session's block: the `rex api call`
// command lines, and what it reads from Rex's answers, captured from Rex 1.0.1
// (`Fixtures/rex/1.0.1/`).

private func answer(_ name: String) throws -> Data {
    try Data(contentsOf: Bundle.module.resourceURL!.appendingPathComponent("Fixtures/rex/1.0.1/\(name).json"))
}

/// The block of 2.1.337 run 21's `terminal`.
private let block = RexBlock(
    id: "block:01a24cc7-c05d-7743-80c7-4b4c96f8bd20",
    server: "unix:///Users/user/Library/Application%20Support/rex/server.sock")

/// The window `resolve-resolved.json` names.
private let window = RexWindow(
    sessionID: "session:01a247d2-69e9-7631-905c-8679ad02a5f2",
    windowID: "window:01a247d2-6a17-76d9-a14a-9c9ff642ce55")

/// Rex.app's process in `client-list.json`.
private let rexAppPID: Int32 = 63387

/// Every call goes to the block's server, never starts one, and gives up
/// after two seconds.
private func call(_ method: String, _ input: String) -> [String] {
    ["-S", block.server, "--autostart=false", "--timeout", "2s", "api", "call", method, input]
}

// MARK: - Seam: RexControl

@Suite struct RexControlTests {
    private let control = RexControl(block: block)

    @Test func resolvesTheBlocksWindowInItsOwnSession() {
        #expect(control.resolveArguments == call(
            "target.resolve",
            #"{"kinds":["block"],"queries":["block:01a24cc7-c05d-7743-80c7-4b4c96f8bd20"],"#
                + #""scope":{"session":"block:01a24cc7-c05d-7743-80c7-4b4c96f8bd20"}}"#))
    }

    @Test func readsTheResolvedWindow() throws {
        #expect(RexControl.window(resolving: try answer("resolve-resolved")) == window)
    }

    /// The block was closed: nothing to show, Rex.app has come forward anyway.
    @Test func aClosedBlockHasNoWindow() throws {
        #expect(RexControl.window(resolving: try answer("resolve-not-found")) == nil)
        #expect(RexControl.window(resolving: Data()) == nil)
        #expect(RexControl.window(resolving: try answer("client-list")) == nil)
    }

    @Test func focusesTheBlockOnTheServer() {
        #expect(control.focusArguments(in: window) == call(
            "session.focus_block",
            #"{"block_id":"block:01a24cc7-c05d-7743-80c7-4b4c96f8bd20","session_id":"session:01a247d2-69e9-7631-905c-8679ad02a5f2"}"#))
    }

    @Test func listsTheClients() {
        #expect(control.clientsArguments == call("client.list", "{}"))
    }

    /// Rex.app connects twice from one process; only the connection that
    /// says it is an app performs actions. The CLI is not Rex.app.
    @Test func findsRexAppsClientByItsProcess() throws {
        let clients = try answer("client-list")
        #expect(RexControl.appClient(in: clients, pid: rexAppPID) == "client:01a23d33-0cf9-7343-b764-0ad739d976df")
        #expect(RexControl.appClient(in: clients, pid: 69947) == nil)
        #expect(RexControl.appClient(in: clients, pid: 1) == nil)
        #expect(RexControl.appClient(in: Data(), pid: rexAppPID) == nil)
    }

    @Test func asksRexAppToShowTheSessionAndTab() {
        #expect(control.selectArguments(in: window, client: "client:01a23d33-0cf9-7343-b764-0ad739d976df") == call(
            "client.perform",
            #"{"action":"session.select","args":{"session_id":"session:01a247d2-69e9-7631-905c-8679ad02a5f2","#
                + #""window_id":"window:01a247d2-6a17-76d9-a14a-9c9ff642ce55"},"#
                + #""client_id":"client:01a23d33-0cf9-7343-b764-0ad739d976df","#
                + #""session_id":"session:01a247d2-69e9-7631-905c-8679ad02a5f2","timeout_ms":2000}"#))
    }
}

// MARK: - Seam: RexControl.show(with:environment:runner:rexAppPID:)

/// Answers each API method with a captured answer or an exit code, and
/// records the methods in the order they were called.
private final class FakeRex: CommandRunner, Sendable {
    private let answers: [String: CommandResult]
    private let recorded = Mutex<[String]>([])
    init(_ answers: [String: CommandResult]) { self.answers = answers }
    var methods: [String] { recorded.withLock { $0 } }

    func run(executable: URL, arguments: [String], environment: [String: String], timeout: Duration) async -> CommandResult {
        let method = arguments.firstIndex(of: "call").map { arguments[$0 + 1] } ?? ""
        recorded.withLock { $0.append(method) }
        return answers[method] ?? CommandResult(exitCode: 127)
    }
}

private func succeeded(_ name: String) throws -> CommandResult {
    CommandResult(exitCode: 0, stdout: String(decoding: try answer(name), as: UTF8.self))
}

/// Every call answered as Rex 1.0.1 did with Remote Control on.
private func rexWithRemoteControl() throws -> [String: CommandResult] {
    [
        "target.resolve": try succeeded("resolve-resolved"),
        "session.focus_block": try succeeded("focus"),
        "client.list": try succeeded("client-list"),
        "client.perform": try succeeded("perform"),
    ]
}

private let command = URL(filePath: "/Applications/Rex Server.app/Contents/MacOS/rex")

@Suite struct RexShowTests {
    private func show(_ rex: FakeRex, pid: Int32? = rexAppPID) async -> RexShowOutcome {
        await RexControl(block: block).show(with: command, environment: [:], runner: rex) { pid }
    }

    @Test func rexAppShowsTheBlocksSessionAndTab() async throws {
        let rex = FakeRex(try rexWithRemoteControl())
        #expect(await show(rex) == .shown)
        #expect(rex.methods == ["target.resolve", "session.focus_block", "client.list", "client.perform"])
    }

    /// Remote Control off: Rex.app refuses (exit 1).
    @Test func withoutRemoteControlRexAppDoesNotShowIt() async throws {
        var answers = try rexWithRemoteControl()
        answers["client.perform"] = CommandResult(exitCode: 1)
        #expect(await show(FakeRex(answers)) == .notShown)
    }

    /// The block was closed (its answer), or the server can't be reached
    /// (exit 4) or hangs: nothing else is asked.
    @Test func aClosedBlockOrAGoneServerEndsAtOnce() async throws {
        var answers = try rexWithRemoteControl()
        for resolve in [try succeeded("resolve-not-found"), CommandResult(exitCode: 4), CommandResult(exitCode: -1, timedOut: true)] {
            answers["target.resolve"] = resolve
            let rex = FakeRex(answers)
            #expect(await show(rex) == .noBlock)
            #expect(rex.methods == ["target.resolve"])
        }
    }

    /// The server's focus is only for the pane within the tab: Rex.app is
    /// still asked without it.
    @Test func aFailedFocusStillAsksRexApp() async throws {
        var answers = try rexWithRemoteControl()
        answers["session.focus_block"] = CommandResult(exitCode: 3)
        #expect(await show(FakeRex(answers)) == .shown)
    }

    /// Rex.app doesn't run (yet), or isn't one of the server's clients.
    @Test func withoutRexAppsClientNothingIsAsked() async throws {
        let notRunning = FakeRex(try rexWithRemoteControl())
        #expect(await show(notRunning, pid: nil) == .appNotConnected)
        #expect(!notRunning.methods.contains("client.perform"))

        let otherProcess = FakeRex(try rexWithRemoteControl())
        #expect(await show(otherProcess, pid: 1) == .appNotConnected)
        #expect(!otherProcess.methods.contains("client.perform"))
    }
}
