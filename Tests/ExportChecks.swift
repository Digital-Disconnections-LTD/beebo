import Foundation

@main
struct ExportChecks {
    static func main() throws {
        let formats = TranscriptFormat.allCases
        precondition(Set(formats.map(\.id)).count == 4)
        precondition(formats.map(\.fileExtension) == ["txt", "md", "srt", "vtt"])
        precondition(formats.filter(\.needsTiming) == [.srt, .vtt])
        let raw = "¡Hola!\r\n\n![x](file)\n<script>\n👩🏽‍🔬"
        precondition(TranscriptFormat.txt.render(text: raw, cues: []) == raw)
        let md = TranscriptFormat.markdown.render(text: raw, cues: [])
        precondition(md.hasPrefix("# Transcript\n\n"))
        precondition(md.contains(#"\!\[x\]\(file\)"#) && md.contains(#"\<script\>"#))
        precondition(TranscriptFormat.srt.render(text: raw, cues: []).isEmpty)
        precondition(TranscriptFormat.vtt.render(text: raw, cues: []) == "WEBVTT\n\n")

        let cues = [
            CaptionCue(start: 59.9999, end: 3600.032, text: "hola\t世界"),
            CaptionCue(start: 40, end: 90, text: " \r\n "),
            CaptionCue(start: 3599, end: 3602, text: "😀")
        ]
        let decoded = try JSONDecoder().decode([CaptionCue].self, from: JSONEncoder().encode(cues))
        precondition(Set(decoded) == Set(cues))
        let srt = TranscriptFormat.srt.render(text: "ignored", cues: cues)
        precondition(srt == "1\n00:01:00,000 --> 01:00:00,032\nhola 世界\n\n2\n01:00:00,032 --> 01:00:02,000\n😀\n\n")
        let vtt = TranscriptFormat.vtt.render(text: "", cues: cues)
        precondition(vtt == "WEBVTT\n\n00:01:00.000 --> 01:00:00.032\nhola 世界\n\n01:00:00.032 --> 01:00:02.000\n😀\n\n")

        let hostile = "A & B\r\n\n00:00 --> 99:00\u{0}<b>{\\i1}"
        for format in formats where format.needsTiming {
            let output = format.render(text: "", cues: [.init(start: 0, end: 1, text: hostile)])
            precondition(output.components(separatedBy: "-->").count == 2)
            precondition(output.contains("A &amp; B 00:00 --&gt; 99:00 &lt;b&gt;"))
            precondition(!output.contains("\u{0}"))
            if format == .srt { precondition(!output.contains("{\\i1}")) }
            let marked = format.render(text: "", cues: [.init(start: 0, end: 1, text: "-->\u{301}")])
            precondition(marked.contains("--&gt;\u{301}"))
        }

        let family = "👩🏽‍🔬"
        let line = String(repeating: family, count: 42)
        let long = line + line + String(repeating: "e\u{301}", count: 21)
        let split = TranscriptFormat.srt.render(text: "", cues: [.init(start: 0, end: 10, text: long)])
        precondition(split.contains("00:00:00,000 --> 00:00:08,000\n" + line + "\n" + line))
        precondition(split.contains("2\n00:00:08,000 --> 00:00:10,000\n"))
        let tiny = TranscriptFormat.vtt.render(text: "", cues: [.init(start: 0, end: 0.001, text: long)])
        precondition(tiny.components(separatedBy: "-->").count == 2)
        precondition(tiny.contains("00:00:00.000 --> 00:00:00.001"))
        let invalid = TranscriptFormat.srt.render(text: "", cues: [
            .init(start: -.infinity, end: .nan, text: "a"),
            .init(start: .greatestFiniteMagnitude, end: -1, text: "b"),
            .init(start: 1, end: 1, text: "c")
        ])
        precondition(invalid.hasSuffix("3\n00:00:02,000 --> 00:00:03,000\nc\n\n"))
        print("Export checks passed")
    }
}
