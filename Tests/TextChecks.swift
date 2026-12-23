import Foundation

@main
struct TextChecks {
    static func main() throws {
        let rules = [
            PhraseRule(trigger: "my card", replacement: "iPhone $1\\\nnew line", isSnippet: true),
            PhraseRule(trigger: "card", replacement: "AAA"),
            PhraseRule(trigger: "my", replacement: "B"),
            PhraseRule(trigger: "AAA", replacement: "oops"),
            PhraseRule(trigger: "café", replacement: "Café™"),
            PhraseRule(trigger: ".*", replacement: "$0"),
            PhraseRule(trigger: " ", replacement: "oops"),
        ]
        let decoded = try JSONDecoder().decode([PhraseRule].self, from: JSONEncoder().encode(rules))
        precondition(decoded == rules)
        var failures = 0
        func check(_ raw: String, _ expected: String, _ mode: WritingMode = .commands,
                   _ language: String = "auto", _ dictionary: [PhraseRule] = []) {
            let text = TextTools.render(raw, mode: mode, language: language, rules: dictionary)
            if text != expected {
                failures += 1
                print("\(raw.debugDescription) yielded \(text.debugDescription), expected \(expected.debugDescription)")
            }
        }
        let raw = "  my card,   um.\n"
        check(raw, raw, .verbatim, "en", rules)
        check("um, I  like, uh, this .", "I like, this.", .clean, "en")
        check("eh, este es mi equipo", "Este es mi equipo", .clean, "es-MX")
        check("um, ein Beispiel.", "um, ein Beispiel.", .clean, "de")
        check("iPhone and NASA at UM", "iPhone and NASA at UM", .clean)
        check("hello comma world period new paragraph next question mark", "Hello, world.\n\nNext?")
        check("abrir interrogación cómo estás cerrar interrogación nueva línea sí punto y coma no", "¿Cómo estás?\nSí; no", .commands, "es")
        check("coma and punto", "Coma and punto", .commands, "en")
        check("one period two period undo last sentence three", "One. Three")
        check("uno punto dos deshacer última frase", "Uno.", .commands, "es")
        check("undo last sentence hello", "Hello")
        check("hello period delete last sentence.", "")
        check("first period second period undo last sentence undo last sentence", "")
        check("one new paragraph two undo last sentence.", "One")
        check("start new line. finish", "Start\nFinish")
        check("card.com. my card!", "card.com. iPhone $1\\\nnew line!", .clean, "auto", rules)
        check("upper uppercase next abc lowercase next XYZ", "Upper ABC xyz")
        check("abc underscore def dot foo open paren bar comma baz close paren", "abc_def.foo(bar, baz)", .code)
        check("mi guion bajo dato igual lista abrir corchete cero cerrar corchete", "mi_dato = lista[cero]", .code, "es")
        check("MY   card! card. postcard card_id card's", "iPhone $1\\\nnew line! AAA. Postcard card_id card's", .commands, "auto", rules)
        check("cafe\u{301} .* 👨‍👩‍👧‍👦", "Café™ $0 👨‍👩‍👧‍👦", .clean, "auto", rules)
        check("a@card.com https://example.org/card 3.14", "a@card.com https://example.org/card 3.14", .commands, "auto", rules)
        check("um. hello https://example.com. next", "Hello https://example.com. Next", .clean)
        check("uh", "", .clean)
        check("um?", "Um?", .clean)
        check("I mean you know like actually", "I mean you know like actually", .clean)
        let many = (0..<500).map { PhraseRule(trigger: "shortcut \($0)", replacement: "ok") }
        let input = String(repeating: "shortcut 499 comma word period ", count: 2500)
        let duration = ContinuousClock().measure {
            let result = TextTools.render(input, mode: .commands, language: "en", rules: many)
            if result != String(repeating: "ok, word. ", count: 2500).dropLast() { failures += 1 }
        }
        print("500 rules, 10,000 words in \(duration), \(failures) failures")
        if failures > 0 { exit(1) }
    }
}
