//
//  ModeAndNameTests.swift
//  GameServerQueryLibraryTests
//

import Foundation
import Testing
@testable import GameServerQueryLibrary

@Suite("Mode names by mod, and coloured names")
struct ModeAndNameTests {

    private func server(mod: String, gametype: String, rules: [Setting] = []) -> Server {
        var server = Server(ip: "1.2.3.4", port: "27960", info: [
            "hostname": "^1Red", "mapname": "q3dm17", "sv_maxclients": "16",
            "clients": "3", "gametype": gametype, "game": mod
        ], ping: 40)
        server.rules = rules
        server.refineGametype()
        return server
    }

    @Test("Mode 5 is Clan Arena in OSP and One Flag CTF elsewhere", arguments: [
        ("osp", "ca"), ("OSP2-BE", "ca"), ("baseq3", "1fctf"), ("missionpack", "1fctf")
    ])
    func modeFive(mod: String, expected: String) {
        #expect(server(mod: mod, gametype: "5").gametype == expected)
    }

    @Test("Clan Arena is a team mode")
    func clanArenaHasTeams() {
        #expect(server(mod: "osp", gametype: "5").isATeamMode)
    }

    @Test("OSP Freeze Tag is recognised by its setting", arguments: [
        ("osp", "1", "freeze"), ("osp", "2", "freeze"), ("osp", "0", "tdm"), ("baseq3", "1", "tdm")
    ])
    func freezeTag(mod: String, value: String, expected: String) {
        let rules = [Setting(key: "server_freezetag", value: value)]
        #expect(server(mod: mod, gametype: "3", rules: rules).gametype == expected)
    }

    @Test("A server that turns Freeze Tag off goes back to TDM")
    func freezeTagTurnedOff() {
        var frozen = server(mod: "osp", gametype: "3", rules: [Setting(key: "server_freezetag", value: "1")])
        frozen.rules = []
        frozen.refineGametype()
        #expect(frozen.gametype == "tdm")
    }

    @Test("Freeze Tag doesn't rename other OSP modes")
    func freezeTagOutsideTDM() {
        let rules = [Setting(key: "server_freezetag", value: "1")]
        #expect(server(mod: "osp", gametype: "4", rules: rules).gametype == "ctf")
    }

    @Test("Player names keep their colour codes beside the plain name")
    func colouredPlayerName() {
        let player = Player(line: "5 40 \"^1Red ^7Baron\"")
        #expect(player?.originalName == "^1Red ^7Baron")
        #expect(player?.name == "Red Baron")
    }

    @Test("Every server is reported, including one that can't be queried")
    func everyServerIsReported() async {
        let servers = [Server(ip: "127.0.0.1", port: "1"), Server(ip: "127.0.0.1", port: "2")]
        var checked = Set<String>()
        for await check in await Q3Coordinator(maxConcurrentQueries: 2).checkServers(servers) {
            checked.insert(check.id)
            #expect(check.server == nil)
        }
        #expect(checked == Set(servers.map(\.id)))
    }
}
