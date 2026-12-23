//
//  String+Q3Name.swift
//  Q3ServerBrowser
//
//  Created by Andrea Giavatto on 27/07/2017.
//
//

import Foundation

public extension String {

    // Compiled once and reused; NSRegularExpression is safe for concurrent matching.
    // Matches "^" plus one letter or digit, or CPMA's "^x" plus six hex digits.
    private static let q3ColorRegex = try! NSRegularExpression(
        pattern: "\\^+(?:x[0-9A-Fa-f]{6}|[0-9A-Za-z])")

    var q3ColorDecoded: String {
        String.q3ColorRegex.stringByReplacingMatches(
            in: self, options: [], range: NSRange(location: 0, length: utf16.count), withTemplate: "")
    }

    /// `q3ColorDecoded` without control characters, stray carets or repeated spaces.
    var q3Cleaned: String {
        let visible = q3ColorDecoded.unicodeScalars.filter {
            $0 != "^" && ($0.properties.isWhitespace || !CharacterSet.controlCharacters.contains($0))
        }
        return String(String.UnicodeScalarView(visible)).split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }
}
