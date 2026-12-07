import Foundation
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
