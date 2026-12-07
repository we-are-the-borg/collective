import Foundation

/// A Rex session's tab (window, in Rex's terms), where a block is.
public struct RexWindow: Sendable, Equatable {
    public let sessionID: String
    public let windowID: String

    public init(sessionID: String, windowID: String) {
        self.sessionID = sessionID
        self.windowID = windowID
    }
}

/// How far Rex.app got in showing a block (`RexControl.show`).
public enum RexShowOutcome: Sendable, Equatable {
    /// Rex.app shows the block's session and tab.
    case shown
    /// The block is closed, or its server can't be reached.
    case noBlock
    /// Rex.app doesn't run, or isn't connected to the block's server.
    case appNotConnected
    /// Rex.app refused: its Remote Control setting is off.
    case notShown
}

/// How Rex.app is asked to show a block: calls of Rex's server API through
/// its documented `rex api call`, in this order:
///
/// 1. `resolveArguments`: the block's session and tab (`window(resolving:)`),
///    none once the block is closed.
/// 2. `focusArguments(in:)`: the server's focus to the block, the pane within
///    its tab. On its own it changes nothing Rex.app shows (Rex 1.0.1).
/// 3. `clientsArguments`: the connected clients, Rex.app's among them
///    (`appClient(in:pid:)`).
/// 4. `selectArguments(in:client:)`: Rex.app shows the session and tab. It
///    performs actions for others only with its Remote Control setting on.
///
/// Every call goes to the block's own server, never starts one, and gives
/// up after two seconds: a step that fails leaves Rex.app as it is.
public struct RexControl: Sendable {
    /// The longest a step may take: `rex` gives up after its own two seconds.
    static let stepTimeout: Duration = .seconds(5)

    /// The bundle that holds the `rex` command: Rex's server, not Rex.app.
    public static let commandBundleID = "com.superlogical.rex.server"
    /// The command's path inside that bundle.
    public static let commandPath = "Contents/MacOS/rex"

    public let block: RexBlock

    public init(block: RexBlock) {
        self.block = block
    }

    /// Runs the steps with `command`, Rex's `rex`. `rexAppPID` is asked once
    /// the block is found, as Rex.app may only just have been launched.
    public func show(with command: URL, environment: [String: String], runner: any CommandRunner,
                     rexAppPID: @Sendable () -> Int32?) async -> RexShowOutcome {
        func output(_ arguments: [String]) async -> Data? {
            let result = await runner.run(executable: command, arguments: arguments, environment: environment,
                                          timeout: Self.stepTimeout)
            return result.succeeded ? Data(result.stdout.utf8) : nil
        }
        guard let resolved = await output(resolveArguments), let window = Self.window(resolving: resolved) else {
            return .noBlock
        }
        // Only the pane within the tab: Rex.app is asked whatever it gives.
        _ = await output(focusArguments(in: window))
        guard let pid = rexAppPID(), let clients = await output(clientsArguments),
              let client = Self.appClient(in: clients, pid: pid) else { return .appNotConnected }
        return await output(selectArguments(in: window, client: client)) == nil ? .notShown : .shown
    }

    var resolveArguments: [String] {
        call("target.resolve", Resolve(kinds: ["block"], queries: [block.id], scope: .init(session: block.id)))
    }

    func focusArguments(in window: RexWindow) -> [String] {
        call("session.focus_block", FocusBlock(block_id: block.id, session_id: window.sessionID))
    }

    var clientsArguments: [String] {
        call("client.list", Empty())
    }

    func selectArguments(in window: RexWindow, client: String) -> [String] {
        call("client.perform", Perform(
            action: "session.select", args: .init(session_id: window.sessionID, window_id: window.windowID),
            client_id: client, session_id: window.sessionID, timeout_ms: 2000))
    }

    /// The block's session and tab from `target.resolve`'s answer; nil unless
    /// it resolved to a block in a tab.
    static func window(resolving output: Data) -> RexWindow? {
        guard let answer = try? JSONDecoder().decode(Resolved.self, from: output),
              let result = answer.results.first, result.status == "resolved",
              let target = result.target, target.kind == "block",
              let sessionID = target.session_id, let windowID = target.window_id else { return nil }
        return RexWindow(sessionID: sessionID, windowID: windowID)
    }

    /// Rex.app's client in `client.list`'s answer: the one that says it is an
    /// app, connected from Rex.app's process. Rex.app's other connection says
    /// nothing about itself and performs no actions.
    static func appClient(in output: Data, pid: Int32) -> String? {
        guard let answer = try? JSONDecoder().decode(Clients.self, from: output) else { return nil }
        return answer.clients?.first { client in
            client.info?.kind == "app" && client.principal?.pid == pid && client.connection_state != "lost"
        }?.client_id
    }

    private func call(_ method: String, _ input: some Encodable) -> [String] {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        // Plain strings and integers always encode.
        let json = String(decoding: (try? encoder.encode(input)) ?? Data("{}".utf8), as: UTF8.self)
        return ["-S", block.server, "--autostart=false", "--timeout", "2s", "api", "call", method, json]
    }
}

// The API's own field names, hence the snake case.

private struct Resolve: Encodable {
    struct Scope: Encodable { let session: String }
    let kinds: [String]
    let queries: [String]
    let scope: Scope
}

private struct FocusBlock: Encodable {
    let block_id: String
    let session_id: String
}

private struct Empty: Encodable {}

private struct Perform: Encodable {
    struct Select: Encodable {
        let session_id: String
        let window_id: String
    }
    let action: String
    let args: Select
    let client_id: String
    let session_id: String
    let timeout_ms: Int
}

private struct Resolved: Decodable {
    struct Result: Decodable {
        struct Target: Decodable {
            let kind: String?
            let session_id: String?
            let window_id: String?
        }
        let status: String?
        let target: Target?
    }
    let results: [Result]
}

private struct Clients: Decodable {
    struct Client: Decodable {
        struct Info: Decodable { let kind: String? }
        struct Principal: Decodable { let pid: Int32? }
        let client_id: String
        let info: Info?
        let principal: Principal?
        let connection_state: String?
    }
    let clients: [Client]?
}
