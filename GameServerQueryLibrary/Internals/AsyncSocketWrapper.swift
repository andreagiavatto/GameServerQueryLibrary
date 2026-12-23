//
//  SocketWrapper.swift
//  
//
//  Created by Andrea G on 16/06/2023.
//

import Foundation
import Network

/// Sends one UDP request and collects the reply. Each instance is used once:
/// the connection is closed as soon as the request succeeds, fails, times out
/// or is cancelled.
public final actor AsyncSocketWrapper {
    private let requestMarker: [UInt8]
    private let host: NWEndpoint.Host
    private let port: NWEndpoint.Port
    private let connection: NWConnection
    private let requestTimeout: TimeInterval
    private let queue = DispatchQueue(label: "com.gameServerQueryLibrary.socketQueue")

    private var continuation: CheckedContinuation<[SocketResponse], Error>?
    private var isLastPacket: @Sendable (Data) -> Bool = { _ in true }
    private var responses: [SocketResponse] = []
    private var sentAt: TimeInterval?
    private var timeoutTask: Task<Void, Never>?
    private var isFinished = false

    public init(
        requestMarker: [UInt8],
        host: NWEndpoint.Host,
        port: NWEndpoint.Port,
        timeout: TimeInterval = 2.0
    ) {
        self.requestMarker = requestMarker
        self.host = host
        self.port = port
        self.requestTimeout = timeout
        connection = NWConnection(host: host, port: port, using: .udp)
        connection.stateUpdateHandler = { [weak self] newState in
            Task { [weak self] in await self?.handleNewState(newState) }
        }
        connection.start(queue: queue)
    }

    /// Sends the request and returns the first packet of the reply.
    public func sendRequest() async throws -> SocketResponse {
        let packets = try await sendRequest(until: { _ in true })
        guard let first = packets.first else { throw SocketError.unknown }
        return first
    }

    /// Sends the request and collects packets until `isLastPacket` returns true.
    /// If the timeout is reached first, returns the packets received so far, or
    /// throws when there were none.
    public func sendRequest(until isLastPacket: @escaping @Sendable (Data) -> Bool) async throws -> [SocketResponse] {
        guard !isFinished else { throw SocketError.closed(nil) }
        guard continuation == nil else { throw SocketError.requestAlreadyInProgress }
        self.isLastPacket = isLastPacket

        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                self.continuation = continuation
                guard !Task.isCancelled else {
                    finish(.failure(CancellationError()))
                    return
                }
                // The clock starts now, not when the connection becomes ready, so
                // a failed name lookup or missing network also times out.
                startTimeout()
                if connection.state == .ready { sendIfNeeded() }
            }
        } onCancel: {
            Task { await self.finish(.failure(CancellationError())) }
        }
    }

    private func handleNewState(_ state: NWConnection.State) {
        switch state {
        case .ready:
            sendIfNeeded()
        case .failed(let error):
            finish(.failure(error))
        default:
            break
        }
    }

    private func sendIfNeeded() {
        guard continuation != nil, sentAt == nil else { return }
        sentAt = Date.timeIntervalSinceReferenceDate
        connection.send(content: Data(requestMarker), completion: .contentProcessed({ [weak self] error in
            guard let error else { return }
            Task { [weak self] in await self?.finish(.failure(error)) }
        }))
        receiveNextPacket()
    }

    private func receiveNextPacket() {
        connection.receiveMessage { [weak self] data, _, _, error in
            // Taken here, before switching task, so the ping isn't inflated.
            let receivedAt = Date.timeIntervalSinceReferenceDate
            Task { [weak self] in await self?.handlePacket(data, error: error, receivedAt: receivedAt) }
        }
    }

    private func handlePacket(_ data: Data?, error: Error?, receivedAt: TimeInterval) {
        guard continuation != nil else { return }
        if let error {
            finish(.failure(error))
            return
        }
        if let data, !data.isEmpty {
            let elapsed = ((receivedAt - (sentAt ?? receivedAt)) * 1000).rounded()
            responses.append(SocketResponse(data: data, runningTime: Int(elapsed)))
            if isLastPacket(data) {
                finish(.success(responses))
                return
            }
        }
        receiveNextPacket()
    }

    private func startTimeout() {
        let seconds = requestTimeout
        timeoutTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            guard !Task.isCancelled else { return }
            await self?.handleTimeout()
        }
    }

    private func handleTimeout() {
        if responses.isEmpty {
            finish(.failure(SocketError.timeout(host.debugDescription, port.rawValue)))
        } else {
            finish(.success(responses))
        }
    }

    /// Resumes the caller at most once, then closes the connection.
    private func finish(_ result: Result<[SocketResponse], Error>) {
        guard let continuation else { return }
        self.continuation = nil
        isFinished = true
        timeoutTask?.cancel()
        timeoutTask = nil
        connection.cancel()
        continuation.resume(with: result)
    }
}
