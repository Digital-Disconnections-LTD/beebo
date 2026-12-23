import Foundation

struct CaptionCue: Codable, Hashable, Sendable {
    var start: Double
    var end: Double
    var text: String
}

enum TranscriptFormat: String, CaseIterable, Identifiable, Sendable {
    case txt, markdown, srt, vtt

    var id: String { rawValue }
    var title: String {
        switch self {
        case .txt: "Plain Text"
        case .markdown: "Markdown"
        case .srt: "SubRip"
        case .vtt: "WebVTT"
        }
    }
    var fileExtension: String { self == .markdown ? "md" : rawValue }
    var needsTiming: Bool { self == .srt || self == .vtt }

    func render(text: String, cues: [CaptionCue]) -> String {
        switch self {
        case .txt: return text
        case .markdown:
            // Keep dictated punctuation literal, including links, images and raw HTML.
            let syntax = Set("\\`*_{}[]()#+-.!|>~<&".unicodeScalars)
            var body = "# Transcript\n\n"
            for character in text.unicodeScalars {
                if syntax.contains(character) { body.append("\\") }
                body.unicodeScalars.append(character)
            }
            return body
        case .srt, .vtt: break
        }

        var result = self == .vtt ? "WEBVTT\n\n" : ""
        var number = 0
        var cursor = 0
        for cue in cues {
            let lines = Self.wrap(cue.text)
            guard !lines.isEmpty else { continue }
            // Preserve spoken order. Round once to milliseconds, then take each
            // boundary from the same interval so adjacent pieces meet exactly.
            let start = max(cursor, Self.milliseconds(cue.start) ?? cursor)
            let weights = lines.map(\.count)
            let total = weights.reduce(0, +)
            let proposed = Self.milliseconds(cue.end) ?? start
            let duration = proposed > start ? proposed - start : max(1_000, total * 60)
            // Extremely short intervals may need more than two lines per block.
            let groups = min((lines.count + 1) / 2, duration)
            var consumed = 0
            var index = 0
            cursor = start
            for part in 1...groups {
                let next = (lines.count * part + groups - 1) / groups
                consumed += weights[index..<next].reduce(0, +)
                let offset = Int((Double(duration) * Double(consumed) / Double(total)).rounded())
                let end = min(start + duration - (groups - part), max(cursor + 1, start + offset))
                number += 1
                if self == .srt { result += "\(number)\n" }
                result += "\(stamp(cursor)) --> \(stamp(end))\n"
                result += escape(lines[index..<next].joined(separator: "\n")) + "\n\n"
                cursor = end
                index = next
            }
        }
        return result
    }

    private static func milliseconds(_ seconds: Double) -> Int? {
        guard seconds.isFinite, seconds >= 0, seconds < 100_000 * 3600 else { return nil }
        return Int((seconds * 1_000).rounded())
    }

    private func stamp(_ ms: Int) -> String {
        let mark = self == .srt ? "," : "."
        return String(format: "%02lld:%02lld:%02lld%@%03lld",
                      ms / 3_600_000, ms / 60_000 % 60, ms / 1_000 % 60, mark, ms % 1_000)
    }

    private func escape(_ text: String) -> String {
        // Match ASCII syntax as scalars even next to combining marks.
        var escaped = ""
        for scalar in text.unicodeScalars {
            switch scalar {
            case "&": escaped += "&amp;"
            case "<": escaped += "&lt;"
            case ">": escaped += "&gt;"
            default: escaped.unicodeScalars.append(scalar)
            }
        }
        // Some SRT readers also interpret ASS override tags.
        if self == .srt {
            return escaped.replacingOccurrences(of: "{\\", with: "&#123;\\", options: .literal)
        }
        return escaped
    }

    private static func wrap(_ text: String) -> [String] {
        let limit = 42
        var lines = [String]()
        var line = ""
        // Whitespace must not introduce an empty line or a new timing block.
        // Keep combining marks and joiners intact when splitting unspaced text.
        var sanitized = ""
        for scalar in text.unicodeScalars {
            let separator = scalar.properties.isWhitespace || scalar.properties.generalCategory == .control
            sanitized.unicodeScalars.append(separator ? " " : scalar)
        }
        for word in sanitized.split(whereSeparator: { $0.isWhitespace }) {
            if !line.isEmpty && line.count + 1 + word.count > limit {
                lines.append(line)
                line = ""
            }
            if !line.isEmpty { line.append(" ") }
            for character in word {
                if line.count == limit {
                    lines.append(line)
                    line = ""
                }
                line.append(character)
            }
        }
        if !line.isEmpty { lines.append(line) }
        return lines
    }
}
