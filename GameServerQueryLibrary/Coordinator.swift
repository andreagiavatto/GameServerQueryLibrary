//
//  Coordinator.swift
//  SQL
//
//  Created by Andrea on 08/06/2018.
//

import Foundation

public protocol Coordinator: Actor {
    func getServersList(ip: String, port: String) async throws -> [Server]
    func checkServers(_ servers: [Server], retrying: Set<Server.ID>?) -> AsyncStream<ServerCheck>
    func fetchServersInfo(for servers: [Server]) -> AsyncThrowingStream<Server, Error>
    func updateServerInfo(_ server: Server) async throws -> Server
    func updateServerStatus(_ server: Server) async throws -> Server
}

public extension Coordinator {
    /// Asks every silent server a second time.
    func checkServers(_ servers: [Server]) -> AsyncStream<ServerCheck> {
        checkServers(servers, retrying: nil)
    }
}

/// The outcome of querying one server.
public struct ServerCheck: Sendable {
    public let id: Server.ID
    /// The updated server, or `nil` when it didn't answer.
    public let server: Server?

    public init(id: Server.ID, server: Server?) {
        self.id = id
        self.server = server
    }
}
