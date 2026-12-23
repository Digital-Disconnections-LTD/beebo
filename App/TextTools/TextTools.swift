import Foundation

enum WritingMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case verbatim, clean, commands, code
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
}

struct PhraseRule: Identifiable, Codable, Equatable, Sendable {
    var id: UUID
    var trigger: String
    var replacement: String
    var isSnippet: Bool

    init(id: UUID = UUID(), trigger: String, replacement: String, isSnippet: Bool = false) {
        self.id = id
        self.trigger = trigger
        self.replacement = replacement
        self.isSnippet = isSnippet
    }
}

enum TextTools {
    private enum Action {
        case literal(String), punctuation(String), opening(String), join(String), line(String)
        case undo, upper, lower, filler
    }

    // Use the same token boundaries for triggers and speech. Keep identifiers,
    // contractions, links, addresses, decimals and extended graphemes intact.
    private static let pattern = try! NSRegularExpression(
        pattern: #"(?i)(?:https?://|www\.)\S*[^\s,.!?;:]|[\w.+%-]+@[\w.-]+\.\w+|\d+(?:[.,]\d+)+|[\w-]+(?:\.[\w-]+)+|\w+(?:['’\-]\w+)*|\h+|\X"#
    )

    private static func tokens(_ text: String) -> [String] {
        let source = text as NSString
        return pattern.matches(in: text, range: NSRange(location: 0, length: source.length))
            .map { source.substring(with: $0.range) }
    }

    // Index nodes by integer to avoid recursive teardown for long custom rules.
    private struct Lexicon {
        struct Node {
            var children = [String: Int]()
            var action: Action?
        }
        var nodes = [Node()]

        mutating func add(_ phrase: String, _ action: Action) {
            var i = 0
            for key in tokens(phrase.trimmingCharacters(in: .whitespacesAndNewlines)).map(keyForToken) {
                if let next = nodes[i].children[key] {
                    i = next
                } else {
                    nodes[i].children[key] = nodes.count
                    i = nodes.count
                    nodes.append(Node())
                }
            }
            if i != 0 { nodes[i].action = action }
        }

        func match(_ keys: [String], at start: Int) -> (Action, Int)? {
            var i = 0
            var best: (Action, Int)?
            for j in start..<keys.count {
                guard let next = nodes[i].children[keys[j]] else { break }
                i = next
                if let action = nodes[i].action { best = (action, j + 1) }
            }
            return best
        }
    }

    private static func keyForToken(_ token: String) -> String {
        if token.first?.isWhitespace == true && token.first?.isNewline == false { return " " }
        return token.lowercased()
    }

    private static func vocabulary(_ mode: WritingMode, _ language: String) -> Lexicon {
        var result = Lexicon()
        func pair(_ en: String, _ es: String, _ action: Action) {
            if language != "es" { result.add(en, action) }
            if language != "en" { result.add(es, action) }
        }
        if mode != .code {
            pair("um", "eh", .filler)
            pair("uh", "emmm", .filler)
            pair("umm", "ehhh", .filler)
            pair("uhh", "ehh", .filler)
        }
        guard mode == .commands || mode == .code else { return result }
        pair("new line", "nueva línea", .line("\n"))
        pair("new paragraph", "nuevo párrafo", .line("\n\n"))
        pair("undo last sentence", "deshacer última frase", .undo)
        pair("delete last sentence", "borrar última oración", .undo)
        pair("uppercase next", "mayúscula siguiente", .upper)
        pair("lowercase next", "minúscula siguiente", .lower)
        pair("period", "punto", .punctuation("."))
        pair("full stop", "punto final", .punctuation("."))
        pair("comma", "coma", .punctuation(","))
        pair("colon", "dos puntos", .punctuation(":"))
        pair("semicolon", "punto y coma", .punctuation(";"))
        pair("question mark", "signo de interrogación", .punctuation("?"))
        pair("exclamation mark", "signo de exclamación", .punctuation("!"))
        pair("exclamation point", "cerrar exclamación", .punctuation("!"))
        pair("close question mark", "cerrar interrogación", .punctuation("?"))
        pair("open question mark", "abrir interrogación", .opening("¿"))
        pair("open exclamation mark", "abrir exclamación", .opening("¡"))
        pair("open quote", "abrir comillas", .opening(mode == .code ? "\"" : "“"))
        pair("close quote", "cerrar comillas", .punctuation(mode == .code ? "\"" : "”"))
        pair("open paren", "abrir paréntesis", mode == .code ? .join("(") : .opening("("))
        pair("close paren", "cerrar paréntesis", .punctuation(")"))
        if mode == .code {
            pair("dot", "punto", .join("."))
            pair("underscore", "guion bajo", .join("_"))
            pair("hyphen", "guion", .join("-"))
            pair("slash", "barra", .join("/"))
            pair("backslash", "barra invertida", .join("\\"))
            pair("at sign", "arroba", .join("@"))
            pair("open bracket", "abrir corchete", .join("["))
            pair("close bracket", "cerrar corchete", .punctuation("]"))
            pair("open brace", "abrir llave", .opening("{"))
            pair("close brace", "cerrar llave", .punctuation("}"))
            pair("equals", "igual", .literal("="))
            pair("plus", "más", .literal("+"))
        }
        return result
    }

    private static let languages = ["auto", "en", "es"]
    private static let builtins = languages.map { language in
        Dictionary(uniqueKeysWithValues: WritingMode.allCases.map { ($0, vocabulary($0, language)) })
    }

    static func render(_ text: String, mode: WritingMode, language: String, rules: [PhraseRule]) -> String {
        let lang = language.lowercased().prefix { $0 != "-" && $0 != "_" }
        guard mode != .verbatim, let index = languages.firstIndex(of: String(lang)),
              var words = builtins[index][mode] else { return text }
        for rule in rules.reversed() { words.add(rule.trigger, .literal(rule.replacement)) }
        let input = tokens(text)
        let keys = input.map(keyForToken)
        var output = Output(code: mode == .code)
        var i = 0
        while i < input.count {
            let token = input[i]
            if let (action, end) = words.match(keys, at: i) {
                i = end
                switch action {
                case .literal(let value): output.append(value)
                case .opening(let value): output.append(value, tightAfter: true)
                case .join(let value): output.append(value, tightBefore: true, tightAfter: true)
                case .punctuation(let value):
                    output.mark(value)
                    if i < input.count && (input[i] == value || input[i] == ".") { i += 1 }
                case .line(let value):
                    output.line(value)
                    if i < input.count && [".", ","].contains(input[i]) { i += 1 }
                case .undo:
                    output.undo()
                    if i < input.count && [".", ",", "!", "?"].contains(input[i]) { i += 1 }
                case .upper: output.upper = true
                case .lower: output.upper = false
                case .filler:
                    let next = i < keys.count ? keys[i] : ""
                    if token == token.uppercased() || next == "?" || next == "!" {
                        output.word(token)
                    } else if next == "," || (next == "." && output.capitalize) {
                        i += 1
                    }
                }
            } else {
                i += 1
                if keys[i - 1] == " " { output.space = true }
                else if token.first?.isNewline == true { output.line(token) }
                else if [".", "!", "?", ";", ",", ":", ")", "”", "]", "}"].contains(token) {
                    output.mark(token)
                } else if ["¿", "¡", "“", "(", "["].contains(token) {
                    output.append(token, tightAfter: true)
                } else { output.word(token) }
            }
        }
        return output.parts.joined()
    }

    private struct Output {
        let code: Bool
        var parts = [String]()
        var starts = [Int]()
        var pendingLineStart: Int?
        var finished = false
        var capitalize = true
        var space = false
        var tight = false
        var upper: Bool?

        mutating func append(_ value: String, tightBefore: Bool = false, tightAfter: Bool = false) {
            guard !value.isEmpty else { return }
            if starts.isEmpty || finished {
                starts.append(pendingLineStart ?? parts.count)
                pendingLineStart = nil
                finished = false
            }
            if space && !tight && !tightBefore && !parts.isEmpty { parts.append(" ") }
            parts.append(value)
            space = false
            tight = tightAfter
            if !tightAfter { capitalize = false }
        }

        mutating func word(_ token: String) {
            var value = token
            if let first = token.first, first.isLetter && !token.contains("@") && !token.contains("://") && !token.contains(".") {
                if let upper {
                    value = upper ? token.uppercased() : token.lowercased()
                    self.upper = nil
                } else if !code && capitalize && token == token.lowercased() && !token.contains("_") {
                    value = first.uppercased() + token.dropFirst()
                }
            }
            append(value)
        }

        mutating func mark(_ value: String) {
            parts.append(value)
            space = false
            tight = false
            if [".", "!", "?"].contains(value) { finished = true; capitalize = true }
        }

        mutating func line(_ value: String) {
            if pendingLineStart == nil { pendingLineStart = parts.count }
            parts.append(value)
            space = false
            tight = true
            finished = true
            capitalize = true
        }

        mutating func undo() {
            guard let start = starts.popLast() else { return }
            parts.removeSubrange(start...)
            pendingLineStart = nil
            finished = true
            capitalize = true
            upper = nil
            tight = parts.last?.last?.isNewline == true
        }
    }
}
