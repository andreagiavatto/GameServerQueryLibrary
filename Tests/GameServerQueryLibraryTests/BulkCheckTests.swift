//
//  BulkCheckTests.swift
//  GameServerQueryLibraryTests
//

import Foundation
import Testing
@testable import GameServerQueryLibrary

/// A game server on this Mac that counts the queries it gets.
private final class LocalServer: @unchecked Sendable {
    let port: UInt16
    private let socketDescriptor: Int32
    private let lock = NSLock()
    private var queries: [String] = []

    var server: Server { Server(ip: "127.0.0.1", port: "\(port)") }
    var received: [String] { lock.withLock { queries } }

    /// Replies are sent after `delay`. A query without a reply is ignored.
    init(info: String? = nil, status: String? = nil, delay: TimeInterval = 0) {
        let descriptor = socket(AF_INET, SOCK_DGRAM, 0)
        var address = sockaddr_in()
        address.sin_family = sa_family_t(AF_INET)
        address.sin_addr.s_addr = inet_addr("127.0.0.1")
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        withUnsafeMutablePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                _ = bind(descriptor, $0, length)
                _ = getsockname(descriptor, $0, &length)
            }
        }
        socketDescriptor = descriptor
        port = UInt16(bigEndian: address.sin_port)

        Thread.detachNewThread { [self] in
            var buffer = [UInt8](repeating: 0, count: 2048)
            while true {
                var sender = sockaddr_storage()
                var senderLength = socklen_t(MemoryLayout<sockaddr_storage>.size)
                let count = withUnsafeMutablePointer(to: &sender) {
                    $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                        recvfrom(descriptor, &buffer, buffer.count, 0, $0, &senderLength)
                    }
                }
                guard count > 4 else { return }
                let query = String(decoding: buffer[4..<count], as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
                lock.withLock { queries.append(query) }
                guard let reply = query == "getinfo" ? info : status else { continue }
                Thread.sleep(forTimeInterval: delay)
                let bytes = [0xff, 0xff, 0xff, 0xff] + Array(reply.utf8)
                withUnsafePointer(to: &sender) {
                    $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                        _ = sendto(descriptor, bytes, bytes.count, 0, $0, senderLength)
                    }
                }
            }
        }
    }

    func stop() { close(socketDescriptor) }
}

@Suite("Checking many servers")
struct BulkCheckTests {
    private func info(clients: Int, extra: String = "") -> String {
        "infoResponse\n\\hostname\\Test\\mapname\\q3dm17\\sv_maxclients\\16\\clients\\\(clients)\\gametype\\0" + extra
    }
    private let status = "statusResponse\n\\mapname\\q3dm17\\g_needpass\\0\n5 40 \"Monk\""

    private func check(_ local: LocalServer, retrying: Set<Server.ID>? = nil) async -> Server? {
        for await check in await Q3Coordinator().checkServers([local.server], retrying: retrying) { return check.server }
        return nil
    }

    @Test("An empty server is asked once, and still has a ping")
    func emptyServer() async {
        let local = LocalServer(info: info(clients: 0), status: status, delay: 0.03)
        defer { local.stop() }
        let server = await check(local)
        #expect(local.received == ["getinfo"])
        #expect((server?.pingInt ?? 0) >= 30)
        #expect(server?.ping == server.map { "\($0.pingInt)" })
    }

    @Test("A server with players is asked for its details")
    func serverWithPlayers() async {
        let local = LocalServer(info: info(clients: 1), status: status)
        defer { local.stop() }
        #expect(await check(local)?.players.map(\.name) == ["Monk"])
        #expect(local.received == ["getinfo", "getstatus"])
    }

    @Test("A reply without a player count is still followed by the details")
    func incompleteInfo() async {
        let local = LocalServer(info: "infoResponse\n\\hostname\\Test", status: status)
        defer { local.stop() }
        _ = await check(local)
        #expect(local.received == ["getinfo", "getstatus"])
    }

    @Test("A server that hides its details keeps the ping from its info reply")
    func noDetails() async {
        let local = LocalServer(info: info(clients: 9), delay: 0.03)
        defer { local.stop() }
        let server = await check(local, retrying: [])
        #expect(server?.rules.isEmpty == true)
        #expect((server?.pingInt ?? 0) >= 30)
    }

    @Test("Only the chosen silent servers are asked twice")
    func retries() async {
        let locals = (0..<4).map { _ in LocalServer() }
        defer { locals.forEach { $0.stop() } }
        async let all = check(locals[0])
        async let none = check(locals[1], retrying: [])
        async let chosen = check(locals[2], retrying: [locals[2].server.id])
        async let other = check(locals[3], retrying: [locals[2].server.id])
        _ = await (all, none, chosen, other)
        #expect(locals.map(\.received.count) == [2, 1, 2, 1])
    }

    @Test("The info reply says whether a password is needed", arguments: [
        ("\\g_needpass\\1", true), ("\\g_needpass\\0", false), ("", nil)
    ] as [(String, Bool?)])
    func password(extra: String, expected: Bool?) async {
        let local = LocalServer(info: info(clients: 0, extra: extra))
        defer { local.stop() }
        #expect(await check(local)?.needsPassword == expected)
    }

    @Test("Earlier details fill in for ones that got lost")
    func keepsDetails() {
        func server(clients: Int) -> Server {
            Server(ip: "1.2.3.4", port: "27960", info: [
                "hostname": "Test", "mapname": "q3dm17", "sv_maxclients": "16",
                "clients": "\(clients)", "gametype": "3", "game": "osp"
            ], ping: 40)
        }
        var earlier = server(clients: 2)
        earlier.rules = [Setting(key: "server_freezetag", value: "1")]
        earlier.players = [Player(line: "5 40 \"Monk\"")!]

        var busy = server(clients: 3)
        busy.keepDetails(of: earlier)
        #expect(busy.rules == earlier.rules)
        #expect(busy.players == earlier.players)
        #expect(busy.gametype == "freeze")
        #expect(busy.currentPlayers == "3")

        var empty = server(clients: 0)
        empty.keepDetails(of: earlier)
        #expect(empty.rules == earlier.rules)
        #expect(empty.players.isEmpty)

        var detailed = server(clients: 1)
        detailed.rules = [Setting(key: "timelimit", value: "15")]
        detailed.keepDetails(of: earlier)
        #expect(detailed.rules.map(\.key) == ["timelimit"])
    }
}
