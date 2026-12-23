//
//  Q3Parser.swift
//  ServerQueryLibrary
//
//  Created by Andrea Giavatto on 12/14/13.
//
//

import Foundation

class Q3Parser: Parsable {
    private static let getServersResponseMarker: [UInt8] = [0xff, 0xff, 0xff, 0xff, 0x67, 0x65, 0x74, 0x73, 0x65, 0x72, 0x76, 0x65, 0x72, 0x73, 0x52, 0x65, 0x73, 0x70, 0x6f, 0x6e, 0x73, 0x65, 0x5c] // YYYYgetserversResponse\
    private static let endOfListEntry: [UInt8] = [0x45, 0x4f, 0x54, 0x00, 0x00, 0x00] // EOT\0\0\0
    private static let infoResponseMarker: [UInt8] = [0xff, 0xff, 0xff, 0xff, 0x69, 0x6e, 0x66, 0x6f, 0x52, 0x65, 0x73, 0x70, 0x6f, 0x6e, 0x73, 0x65, 0x0a, 0x5c] // YYYYinfoResponse\n\
    private static let statusResponseMarker: [UInt8] = [0xff, 0xff, 0xff, 0xff, 0x73, 0x74, 0x61, 0x74, 0x75, 0x73, 0x52, 0x65, 0x73, 0x70, 0x6f, 0x6e, 0x73, 0x65, 0x0a, 0x5c] // YYYYstatusResponse\n\
    
    /// Reads one packet of a master server's reply. After the header, each server
    /// is '\' + IP (4 bytes) + port (2 bytes), and the list ends with "\EOT\0\0\0".
    static func parseServers(_ data: Data) -> [String] {
        let bytes = [UInt8](data)
        let header = getServersResponseMarker.dropLast()  // without the first '\'
        guard bytes.starts(with: header) else { return [] }

        var servers = [String]()
        var offset = header.count
        while offset + 7 <= bytes.count, bytes[offset] == 0x5c {
            let entry = bytes[(offset + 1)..<(offset + 7)]
            if entry.elementsEqual(endOfListEntry) { break }
            servers.append(parseServerData(Data(entry)))
            offset += 7
        }
        return servers
    }

    /// True for the packet that ends a master server's reply.
    static func isEndOfServerList(_ data: Data) -> Bool {
        data.suffix(7).elementsEqual([0x5c] + endOfListEntry)
    }

    static func parseServer(_ data: Data) -> [String: String]? {
        
        guard data.count > 0 else {
            return nil
        }
        
        var infoResponse = asciiString(from: data)
        infoResponse = infoResponse.trimmingCharacters(in: .whitespacesAndNewlines)
        
        let prefix = asciiString(from: infoResponseMarker)
        if infoResponse.starts(with: prefix) {
            let actualDataStart = infoResponse.index(infoResponse.startIndex, offsetBy: prefix.count)
            infoResponse = String(infoResponse[actualDataStart...])
        }
        
        return Dictionary(parsePairs(infoResponse).map { ($0.key, $0.value) },
                          uniquingKeysWith: { _, last in last })
    }
    
    static func parseServerStatus(_ data: Data) -> (rules: [Setting], players: [Player])? {
        
        guard data.count > 0 else {
            return nil
        }
        
        var rules = [Setting]()
        var players = [Player]()
        
        var statusResponse = asciiString(from: data)
        statusResponse = statusResponse.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines)
        
        let prefix = asciiString(from: statusResponseMarker)
        if statusResponse.starts(with: prefix) {
            let actualDataStart = statusResponse.index(statusResponse.startIndex, offsetBy: prefix.count)
            statusResponse = String(statusResponse[actualDataStart...])
        }
        
        let statusComponents = statusResponse.components(separatedBy: "\n")
        let serverStatus = statusComponents[0]
        if statusComponents.count > 1 {
            // -- We got players
            let playerStrings = statusComponents[1..<statusComponents.count]
            let playersStatus = Array(playerStrings)
            players = parsePlayersStatus(playersStatus)
        }
        rules = parsePairs(serverStatus)
        
        return (rules, players)
    }
    
    // MARK: - Private methods

    /// Splits "\key\value\key\value" into settings. A blank value is kept, so the
    /// keys after it stay matched to their own values.
    private static func parsePairs(_ text: String) -> [Setting] {
        let parts = Array(text.components(separatedBy: "\\").drop(while: \.isEmpty))
        return stride(from: 0, to: parts.count, by: 2).map { index in
            Setting(key: parts[index], value: index + 1 < parts.count ? parts[index + 1] : "")
        }
    }
    
    private static func parseServerData(_ data: Data) -> String {
        // Layout: byte[0..3] = IP octets, byte[4..5] = port (big-endian),
        // byte[6] = '\' separator (present in 7-byte chunks, absent in the
        // final 6-byte chunk — both are handled safely by the guard below).
        let bytes = [UInt8](data)
        guard bytes.count >= 6 else { return "" }
        let ip = "\(bytes[0]).\(bytes[1]).\(bytes[2]).\(bytes[3])"
        let port = UInt32(bytes[4]) << 8 | UInt32(bytes[5])
        return "\(ip):\(port)"
    }
    
    private static func parsePlayersStatus(_ players: [String]) -> [Player] {
        
        guard players.count > 0 else {
            return []
        }
        
        var q3Players = [Player]()
        
        for playerString in players {
            if let player = Player(line: playerString) {
                q3Players.append(player)
            }
        }
        
        return q3Players
    }
    
    private static func asciiString(from data: Data) -> String {
        String(decoding: bytesFromData(data), as: Unicode.ASCII.self)
    }
    
    private static func asciiString(from bytes: [UInt8]) -> String {
        String(decoding: bytes, as: Unicode.ASCII.self)
    }
    
    private static func bytesFromData(_ data: Data) -> [UInt8] {
        data.withUnsafeBytes { pointer in
            [UInt8](UnsafeBufferPointer(start: pointer, count: data.count))
        }
    }
}
