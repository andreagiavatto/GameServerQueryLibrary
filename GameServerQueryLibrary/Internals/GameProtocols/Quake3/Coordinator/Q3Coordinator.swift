//
//  Q3Coordinator.swift
//  Q3ServerBrowser
//
//  Created by Andrea Giavatto on 3/7/14.
//
//

import Foundation

enum Q3Error: Error {
    case emptyServers
    case infoError(Error)
    case status(Error)
}

public final actor Q3Coordinator: Coordinator, Sendable {
    private let game: SupportedGames
    private let maxConcurrentQueries: Int

    public init(game: SupportedGames = .quake3, maxConcurrentQueries: Int = 32) {
        self.game = game
        self.maxConcurrentQueries = maxConcurrentQueries
    }

    public func getServersList(ip: String, port: String) async throws -> [Server] {
        do {
            guard let q3master = Q3Master(host: ip, port: port) else {
                return []
            }
            return try await q3master.getServers()
        } catch {
            NLog.error(error)
            throw error
        }
    }
    
    /// Queries info for each server, in the order given and a limited number at a
    /// time, and then status for those with players. Every server is reported once,
    /// including those that never answer, so callers can show progress. An empty
    /// server, or one that answers only the info query, has no rules or players.
    ///
    /// A query without an answer is repeated once for the servers in `retrying`,
    /// or for all of them when it is `nil`. Dropping the stream cancels the
    /// remaining queries.
    public func checkServers(_ servers: [Server], retrying: Set<Server.ID>?) -> AsyncStream<ServerCheck> {
        let limit = maxConcurrentQueries
        return AsyncStream { continuation in
            let task = Task {
                await withTaskGroup(of: ServerCheck.self) { group in
                    var remaining = servers.makeIterator()
                    func addNext() {
                        guard let server = remaining.next() else { return }
                        let attempts = retrying?.contains(server.id) ?? true ? 2 : 1
                        group.addTask {
                            ServerCheck(id: server.id, server: await self.refresh(server, attempts: attempts))
                        }
                    }
                    for _ in 0..<limit { addNext() }
                    while let check = await group.next() {
                        continuation.yield(check)
                        if !Task.isCancelled { addNext() }
                    }
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// Like `checkServers`, but leaves out the servers that never answer.
    public func fetchServersInfo(for servers: [Server]) -> AsyncThrowingStream<Server, Error> {
        let checks = checkServers(servers)
        return AsyncThrowingStream { continuation in
            let task = Task {
                for await check in checks {
                    if let server = check.server { continuation.yield(server) }
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    private func refresh(_ server: Server, attempts: Int) async -> Server? {
        guard let info = await firstAnswer(attempts, { try await self.updateServerInfo(server) }) else { return nil }
        // Most servers are empty, and their details can wait until one is selected.
        guard Int(info.currentPlayers) != 0 else { return info }
        return await firstAnswer(attempts, { try await self.updateServerStatus(info) }) ?? info
    }

    /// UDP packets get lost, so one silent attempt doesn't mean the server is down.
    private func firstAnswer(_ attempts: Int, _ query: () async throws -> Server) async -> Server? {
        for _ in 0..<attempts where !Task.isCancelled {
            if let result = try? await query() { return result }
        }
        return nil
    }

    public func updateServerInfo(_ server: Server) async throws -> Server {
        guard let q3InfoServer = Q3InfoServer(host: server.ip, port: server.port) else {
            return server
        }
        do {
            return try await q3InfoServer.updateInfo(server: server, game: game)
        } catch {
            NLog.error(error)
            throw error
        }
    }
    
    public func updateServerStatus(_ server: Server) async throws -> Server {
        guard let q3StatusServer = Q3StatusServer(host: server.ip, port: server.port) else {
            return server
        }
        do {
            return try await q3StatusServer.updateStatus(server: server)
        } catch {
            NLog.error(error)
            throw error
        }
    }
}
