//
//  Player.swift
//  ServerQueryLibrary
//
//  Created by Andrea Giavatto on 3/23/14.
//
//

import Foundation

public struct Player: Identifiable, Equatable, Sendable {
    /// A stable, per-instance unique identifier.  Using `name` caused SwiftUI
    /// identity collisions when two players shared the same name, leading to
    /// incorrect row rendering and missed updates.
    public let id: UUID
    /// The name without colour codes.
    public let name: String
    /// The name as the server sent it, with its Quake colour codes.
    public let originalName: String
    public let ping: String
    public let score: String

    public init?(line: String) {
        guard !line.isEmpty else {
            return nil
        }

        let playerComponents = line.components(separatedBy: CharacterSet.whitespaces)
        guard playerComponents.count >= 3 else {
            return nil
        }

        self.id = UUID()
        self.score = playerComponents[0]
        self.ping = playerComponents[1]
        let restOfName = Array(playerComponents[2...])
        let tempName: String
        if restOfName.count > 1 {
            tempName = restOfName.joined(separator: " ")
        } else {
            tempName = restOfName.first ?? ""
        }
        self.originalName = tempName.replacingOccurrences(of: "\"", with: "")
        self.name = originalName.q3ColorDecoded
    }
}

extension Player: CustomStringConvertible {
    public var description: String {
        return "<Player> \(name) (\(ping)) - \(score)"
    }
}
