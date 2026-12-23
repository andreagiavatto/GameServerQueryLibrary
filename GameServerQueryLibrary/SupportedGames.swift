//
//  SupportedGames.swift
//  SQL
//
//  Created by Andrea on 08/06/2018.
//

import Foundation

public enum SupportedGames: CaseIterable, Sendable {
    
    case quake3
    case urbanTerror
    
    public var name: String {
        switch self {
        case .quake3:
            return "Quake 3 Arena"
        case .urbanTerror:
            return "Urban Terror"
        }
    }
    
    var masterServers: [MasterServer] {
        switch self {
        case .quake3:
            return [
                MasterServer(hostname: "master.ioquake3.org", port:"27950"),
                MasterServer(hostname: "master0.excessiveplus.net", port:"27950"),
                MasterServer(hostname: "master.maverickservers.com", port:"27950"),
                MasterServer(hostname: "dpmaster.deathmask.net", port:"27950"),
                MasterServer(hostname: "master.quake3arena.com", port:"27950"),
                MasterServer(hostname: "master.huxxer.de", port:"27950"),
                MasterServer(hostname: "master.fpsclasico.eu", port:"27950"),
            ]
        case .urbanTerror:
            return [MasterServer(hostname: "master.urbanterror.info", port: "27900"),
                    MasterServer(hostname: "master2.urbanterror.info", port: "27900")]
        }
    }
    
    var coordinator: Coordinator {
        switch self {
        case .quake3:
            return Q3Coordinator()
        case .urbanTerror:
            return Q3Coordinator(game: .urbanTerror)
        }
    }
    
    var defaultMasterServer: MasterServer {
        switch self {
        case .quake3:
            return MasterServer(hostname: "dpmaster.deathmask.net", port:"27950")
        case .urbanTerror:
            return MasterServer(hostname: "master.urbanterror.info", port: "27900")
        }
    }

    /// Each game numbers its modes differently, and so do some mods: OSP's mode 5
    /// is Clan Arena, not One Flag CTF.
    func gametypeName(for number: Int, mod: String = "") -> String {
        if self == .quake3, mod.isOSP, number == 5 { return "ca" }
        let names: [Int: String]
        switch self {
        case .quake3:
            names = [0: "ffa", 1: "tourney", 2: "ffa", 3: "tdm", 4: "ctf",
                     5: "1fctf", 6: "overload", 7: "harvester"]
        case .urbanTerror:
            names = [0: "ffa", 1: "lms", 2: "ffa", 3: "tdm", 4: "ts", 5: "ftl", 6: "cah",
                     7: "ctf", 8: "bomb", 9: "jump", 10: "freeze", 11: "gungame"]
        }
        return names[number] ?? "unknown"
    }

    public var launchArguments: String {
        return "+connect"
    }
}

extension String {
    /// True for the OSP mod and its descendants, such as OSP2.
    var isOSP: Bool { lowercased().hasPrefix("osp") }
}
