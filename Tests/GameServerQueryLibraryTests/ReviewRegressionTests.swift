//
//  ReviewRegressionTests.swift
//  GameServerQueryLibraryTests
//
//  One test per parsing or data issue found in the December 2026 code review.
//

import Foundation
import Testing
@testable import GameServerQueryLibrary

@Suite("Review regressions")
struct ReviewRegressionTests {

    private func packet(_ text: String, _ suffix: [UInt8] = []) -> Data {
        Data([0xff, 0xff, 0xff, 0xff] + Array(text.utf8) + suffix)
    }
    private let endOfList: [UInt8] = [0x5c, 0x45, 0x4f, 0x54, 0, 0, 0]
    private let entry: [UInt8] = [0x5c, 1, 2, 3, 4, 0x6d, 0x38]

    @Test("A master reply with no servers is an empty list, not a crash")
    func emptyMasterReply() {
        #expect(Q3Parser.parseServers(packet("getserversResponse", endOfList)).isEmpty)
    }

    @Test("Truncated master replies don't crash")
    func truncatedMasterReply() {
        let full = packet("getserversResponse", entry + endOfList)
        for length in 0...full.count { _ = Q3Parser.parseServers(full.prefix(length)) }
        #expect(Q3Parser.parseServers(full) == ["1.2.3.4:27960"])
    }

    @Test("Only the packet with the end marker ends the list")
    func endOfListMarker() {
        #expect(!Q3Parser.isEndOfServerList(packet("getserversResponse", entry)))
        #expect(Q3Parser.isEndOfServerList(packet("getserversResponse", entry + endOfList)))
    }

    @Test("A blank setting keeps the others intact")
    func blankSetting() {
        let rules = Q3Parser.parseServerStatus(
            packet("statusResponse\n\\g_motd\\\\mapname\\q3dm17\\g_needpass\\1"))?.rules ?? []
        #expect(rules.map(\.key) == ["g_motd", "mapname", "g_needpass"])
        #expect(rules.map(\.value) == ["", "q3dm17", "1"])
    }

    @Test("Colour codes are removed without eating the name", arguments: [
        ("^bPlayer", "Player"), ("^1Red^7Name", "RedName"), ("^xFF8800Orange", "Orange"), ("^^1Bob", "Bob")
    ])
    func colourCodes(raw: String, expected: String) {
        #expect(raw.q3ColorDecoded == expected)
    }

    @Test("Modes are numbered per game")
    func modesPerGame() {
        let info = ["hostname": "a", "mapname": "b", "sv_maxclients": "8", "clients": "0", "gametype": "4"]
        var server = Server(ip: "1.2.3.4", port: "27960")
        server.update(with: info, game: .urbanTerror)
        #expect(server.gametype == "ts")
        server.update(with: info, game: .quake3)
        #expect(server.gametype == "ctf")
    }

    @Test("Servers with different players are not equal")
    func equalityIncludesPlayers() {
        let before = Server(ip: "1.2.3.4", port: "27960")
        var after = before
        after.players = [Player(line: "5 40 \"Bob\"")!]
        #expect(before != after)
    }
}
