import Foundation

@main
struct HistoryChecks {
    @MainActor static func main() throws {
        let manager = FileManager.default
        let suite = "test.beebo.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        let root = manager.temporaryDirectory.appending(path: suite)
        let folder = root.appending(path: "TranscriptHistory")
        let file = folder.appending(path: "transcripts.json")
        defer {
            defaults.removePersistentDomain(forName: suite)
            try? manager.removeItem(at: root)
        }
        func read() -> TranscriptHistory { TranscriptHistory(defaults: defaults, directory: root) }
        let history = read()
        precondition(!history.enabled && history.entries.isEmpty)
        history.add(text: "private", raw: "", source: "Dictation")
        precondition(!manager.fileExists(atPath: root.path))
        history.enabled = true
        precondition(read().error == nil)
        history.enabled = false
        precondition(history.error == nil)
        history.enabled = true
        history.add(text: "  ", raw: "", source: "Dictation")
        precondition(!manager.fileExists(atPath: root.path))
        for i in 1...105 {
            history.add(text: "Hello \(i)", raw: "hola", source: "Audio file")
            precondition(history.error == nil)
        }
        let saved = read()
        precondition(saved.enabled && saved.entries.count == 100)
        precondition(saved.entries.first?.text == "Hello 105" && saved.entries.last?.text == "Hello 6")
        precondition(saved.entries[0].raw == "hola" && saved.entries[0].source == "Audio file")
        precondition(saved.entries[0].date == history.entries[0].date)
        let info = try folder.resourceValues(forKeys: [.isExcludedFromBackupKey])
        precondition(info.isExcludedFromBackup == true)
        let dirMode = try manager.attributesOfItem(atPath: folder.path)[.posixPermissions] as? Int
        let fileMode = try manager.attributesOfItem(atPath: file.path)[.posixPermissions] as? Int
        precondition(dirMode == 0o700 && fileMode == 0o600)
        history.delete(saved.entries[0].id)
        precondition(read().entries.first?.text == "Hello 104")
        let large = String(repeating: "🌍", count: 510_000)
        history.add(text: large, raw: "", source: "Audio file")
        history.add(text: large, raw: "a", source: "Audio file")
        let data = try Data(contentsOf: file)
        precondition(data.count <= 4_000_000 && read().entries.count == 1)
        history.add(text: String(repeating: "\n", count: 2_100_000) + "end", raw: "", source: "Audio file")
        let unchanged = try Data(contentsOf: file)
        precondition(history.error != nil && unchanged == data)
        history.clear()
        precondition(history.enabled && read().entries.isEmpty && !manager.fileExists(atPath: file.path))
        try Data("broken".utf8).write(to: file)
        let damaged = read()
        damaged.add(text: "new", raw: "", source: "Dictation")
        let original = try Data(contentsOf: file)
        precondition(damaged.error != nil && original == Data("broken".utf8))
        damaged.clear()
        damaged.add(text: "restored", raw: "", source: "Dictation")
        precondition(read().entries.first?.text == "restored")
        damaged.enabled = false
        precondition(!read().enabled && damaged.entries.isEmpty && !manager.fileExists(atPath: file.path))
        // Simulate a failed erase and verify that startup retries it before loading.
        damaged.enabled = true
        try manager.createDirectory(at: file, withIntermediateDirectories: false)
        damaged.enabled = false
        precondition(damaged.error != nil && !damaged.enabled)
        try manager.removeItem(at: file)
        try data.write(to: file)
        let recovered = read()
        precondition(recovered.error == nil && !recovered.enabled && !manager.fileExists(atPath: file.path))
        print("History checks passed")
    }
}
