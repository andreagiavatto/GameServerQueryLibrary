//
//  Server.swift
//  ServerQueryLibrary
//
//  Created by Andrea Giavatto on 3/19/14.
//
//

import Foundation

// Changed from `class` to `struct` to eliminate the `@unchecked Sendable`
// suppression. As a value type, each actor that needs to work with a Server
// gets its own independent copy, so there is no shared mutable state and no
// data race. The `update` methods are marked `mutating` so call sites that
// need to modify a server create a local var copy and return the result —
// exactly the pattern already used by Q3InfoServer and Q3StatusServer.
public struct Server: Identifiable, Equatable, Sendable {
    public var id: String { hostname }
    public private(set) var ping: String = ""
    public private(set) var pingInt: Int = 0
    public let ip: String
    public let port: String
    public private(set) var originalName: String = ""
    public private(set) var name: String = ""
    public private(set) var map: String = ""
    public private(set) var maxPlayers: String = ""
    public private(set) var currentPlayers: String = ""
    /// Players who aren't bots, when the server reports it.
    public private(set) var humanPlayers: Int?
    public private(set) var mod: String = ""
    public private(set) var gametype: String = ""
    public var rules: [Setting] = []
    public var players: [Player] = []
    public private(set) var inGamePlayers: String = "0/0"
    public let hostname: String

    public init(ip: String, port: String) {
        self.ip = ip
        self.port = port
        self.hostname = "\(ip):\(port)"
    }

    mutating func update(with serverInfo: [String: String]?, game: SupportedGames = .quake3) {
        guard let serverInfo = serverInfo, !serverInfo.isEmpty else {
            return
        }

        guard
            let originalName = serverInfo["hostname"],
            let map = serverInfo["mapname"],
            let maxPlayers = serverInfo["sv_maxclients"],
            let currentPlayers = serverInfo["clients"],
            let gametype = serverInfo["gametype"]
        else {
            return
        }

        self.originalName = originalName
        self.map = map
        self.maxPlayers = maxPlayers
        self.currentPlayers = currentPlayers
        self.inGamePlayers = "\(self.currentPlayers) / \(self.maxPlayers)"
        self.mod = serverInfo["game"] ?? "baseq3"

        self.gametype = Int(gametype).map(game.gametypeName(for:)) ?? "unknown"
        self.humanPlayers = serverInfo["g_humanplayers"].flatMap { Int($0) }

        self.name = originalName.q3Cleaned
    }

    mutating func update(currentPlayers: String, map: String?, ping: String) {
        guard !ping.isEmpty else {
            return
        }
        self.ping = ping
        self.pingInt = Int(ping) ?? 0
        self.map = map ?? self.map
        self.currentPlayers = currentPlayers
        self.inGamePlayers = "\(self.currentPlayers) / \(self.maxPlayers)"
    }
}

extension Server: CustomStringConvertible {
    public var description: String {
        "\(name) -- \(hostname) -- \(inGamePlayers) -- \(map)"
    }
}

public struct Setting: Identifiable, Equatable, Sendable {
    public var id: String { key + value }
    public let key: String
    public let value: String

    public init(key: String, value: String) {
        self.key = key
        self.value = value
    }
}
