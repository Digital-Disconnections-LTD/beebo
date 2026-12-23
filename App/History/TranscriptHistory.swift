import Foundation
import Observation

@MainActor @Observable
final class TranscriptHistory {
    struct Entry: Identifiable, Codable, Sendable {
        let id: UUID
        let date: Date
        let text: String
        let raw: String
        let source: String
    }

    private static let preference = "transcriptHistoryEnabled"
    private static let erasePending = "transcriptHistoryErasePending"
    private static let maxBytes = 4_000_000
    private static let maxEntries = 100

    private let defaults: UserDefaults
    private let folder: URL
    private var file: URL { folder.appending(path: "transcripts.json") }
    private var staging: URL { folder.appending(path: "transcripts.tmp") }
    private var unreadable = false

    private(set) var entries: [Entry] = []
    var error: String?
    var enabled: Bool {
        didSet {
            guard enabled != oldValue else { return }
            // An opt-in always starts empty, even after a preferences reset.
            defaults.set(true, forKey: Self.erasePending)
            defaults.set(enabled, forKey: Self.preference)
            finishErase()
        }
    }

    init(defaults: UserDefaults = .standard, directory: URL? = nil) {
        self.defaults = defaults
        let root = directory ?? URL.applicationSupportDirectory.appending(path: "Beebo")
        folder = root.appending(path: "TranscriptHistory", directoryHint: .isDirectory)
        enabled = defaults.bool(forKey: Self.preference)
        if defaults.bool(forKey: Self.erasePending) {
            finishErase()
        } else if enabled {
            load()
        }
    }

    func add(text: String, raw: String, source: String) {
        guard enabled, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        let entry = Entry(id: UUID(), date: Date(), text: text, raw: raw, source: source)
        save([entry] + entries.prefix(Self.maxEntries - 1))
    }

    func delete(_ id: UUID) {
        guard enabled, entries.contains(where: { $0.id == id }) else { return }
        let remaining = entries.filter { $0.id != id }
        if remaining.isEmpty { clear() } else { save(remaining) }
    }

    func clear() {
        defaults.set(true, forKey: Self.erasePending)
        finishErase()
    }

    private func finishErase() {
        entries.removeAll()
        do {
            if try prepareFolder(create: false, erasing: true) {
                try removeIfPresent(file)
                try removeIfPresent(staging)
            }
            defaults.removeObject(forKey: Self.erasePending)
            unreadable = false
            error = nil
        } catch {
            unreadable = true
            self.error = "Couldn't erase all history on disk. Try clearing history again."
        }
    }

    private func removeIfPresent(_ url: URL) throws {
        do {
            let values = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
            guard values.isRegularFile == true, values.isSymbolicLink != true else { throw CocoaError(.fileReadUnknown) }
            try FileManager.default.removeItem(at: url)
        } catch CocoaError.fileReadNoSuchFile, CocoaError.fileNoSuchFile {}
    }

    // Never change permissions on Application Support itself or on a caller's directory.
    private func prepareFolder(create: Bool, erasing: Bool = false) throws -> Bool {
        let manager = FileManager.default
        var url = folder
        if create {
            try manager.createDirectory(at: url, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        }
        let values: URLResourceValues
        do {
            values = try url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
        } catch CocoaError.fileReadNoSuchFile where !create {
            return false
        }
        guard values.isDirectory == true, values.isSymbolicLink != true else { throw CocoaError(.fileReadUnknown) }
        // Do not make deletion depend on backup metadata support.
        if erasing { return true }
        try manager.setAttributes([.posixPermissions: 0o700], ofItemAtPath: url.path)
        var flags = URLResourceValues()
        flags.isExcludedFromBackup = true
        try url.setResourceValues(flags)
        return true
    }

    private func load() {
        do {
            guard try prepareFolder(create: false) else { return }
            try removeIfPresent(staging)
            let info: URLResourceValues
            do {
                info = try file.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
            } catch CocoaError.fileReadNoSuchFile { return }
            guard info.isRegularFile == true, info.isSymbolicLink != true,
                  let size = info.fileSize, size <= Self.maxBytes else { throw CocoaError(.fileReadCorruptFile) }
            let saved = try JSONDecoder().decode([Entry].self, from: Data(contentsOf: file))
            guard saved.count <= Self.maxEntries else { throw CocoaError(.fileReadCorruptFile) }
            entries = saved
        } catch {
            // Avoid silently replacing unreadable history with a new recording.
            unreadable = true
            self.error = "Couldn't read saved history. Clear history to start over."
        }
    }

    private func save(_ candidates: [Entry]) {
        guard !unreadable else {
            error = "Clear unreadable history before saving new entries."
            return
        }
        do {
            let encoder = JSONEncoder()
            var data = Data("[".utf8)
            var count = 0
            for entry in candidates {
                guard entry.text.utf8.count + entry.raw.utf8.count + entry.source.utf8.count <= Self.maxBytes else { break }
                let item = try encoder.encode(entry)
                guard data.count + item.count + (count == 0 ? 1 : 2) <= Self.maxBytes else { break }
                if count > 0 { data.append(0x2c) }
                data.append(item)
                count += 1
            }
            guard count > 0 else {
                error = "This transcript is too large to save in history."
                return
            }
            data.append(0x5d)
            let manager = FileManager.default
            _ = try prepareFolder(create: true)
            try removeIfPresent(staging)
            defer { try? removeIfPresent(staging) }
            guard manager.createFile(atPath: staging.path, contents: data, attributes: [.posixPermissions: 0o600]) else {
                throw CocoaError(.fileWriteUnknown)
            }
            if manager.fileExists(atPath: file.path) {
                let values = try file.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
                guard values.isRegularFile == true, values.isSymbolicLink != true else { throw CocoaError(.fileWriteUnknown) }
                _ = try manager.replaceItemAt(file, withItemAt: staging, options: .usingNewMetadataOnly)
            } else {
                try manager.moveItem(at: staging, to: file)
            }
            entries = Array(candidates.prefix(count))
            error = nil
        } catch {
            self.error = "Couldn't update history on disk. Check storage space and permissions."
        }
    }
}
