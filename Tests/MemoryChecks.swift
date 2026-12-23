import Darwin
import Foundation

// From Source, compile with -O -swift-version 6 -target arm64-apple-macosx15.0
// Engine/{Recorder,Whistle,Audio}.swift App/Devices/*.swift App/Export/*.swift Tests/MemoryChecks.swift.
// Pass the packaged Resources directory and the English "dinner" fixture, in that order.
@main @MainActor
struct MemoryChecks {
    private typealias Stream = AsyncThrowingStream<[Float], Error>

    // Demand-driven input. No producer task or queue can run ahead of Recorder.
    private actor Feed {
        let period: [Float]
        let count: Int
        var offset = 0

        init(_ period: [Float], repeats: Int) {
            self.period = period
            count = period.count * repeats
        }

        func next() throws -> [Float]? {
            try Task.checkCancellation()
            guard offset < count else { return nil }
            let start = offset % period.count
            let end = min(period.count, start + 3200)
            offset += end - start
            return Array(period[start..<end])
        }
    }

    private static func stream(_ period: [Float], repeats: Int) -> Stream {
        let feed = Feed(period, repeats: repeats)
        return Stream(unfolding: { try await feed.next() })
    }

    // The kernel high-water mark also includes peaks between samples.
    @discardableResult
    private static func report(_ label: String) throws -> Double {
        var info = task_vm_info_data_t()
        let words = MemoryLayout.size(ofValue: info) / MemoryLayout<integer_t>.size
        var count = mach_msg_type_number_t(words)
        let status = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: words) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        guard status == KERN_SUCCESS, info.ledger_phys_footprint_peak > 0 else {
            throw WhistleError("Missing task VM footprint data.")
        }
        let current = Double(info.phys_footprint) / 1048576
        let peak = Double(info.ledger_phys_footprint_peak) / 1048576
        print(label, String(format: "physical %.2f MiB, lifetime peak %.2f MiB", current, peak))
        return current
    }

    private static func wait(while condition: () -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(600)
        while condition() {
            guard ContinuousClock.now < deadline else { throw WhistleError("Session timed out.") }
            try await Task.sleep(for: .milliseconds(5))
        }
    }

    static func main() async throws {
        let args = CommandLine.arguments
        let meeting = args.count == 4 && args.last == "--meeting-hour"
        guard args.count == 3 || meeting else {
            throw WhistleError("Use MemoryChecks RESOURCES ENGLISH_WAV [--meeting-hour]")
        }
        let fixture = try WhistleAudio.read(URL(fileURLWithPath: args[2]))
        guard fixture.count <= 67200 else { throw WhistleError("Expected 4.18 second English fixture.") }
        let period = fixture + [Float](repeating: 0, count: 80000 - fixture.count)
        let recorder = Recorder(directory: URL(fileURLWithPath: args[1]))
        recorder.language = "en"
        recorder.finalWidth = 3
        try report("Before model")
        var completions = 0
        var cancellations = 0
        recorder.onEnd = { text in
            if text == nil { cancellations += 1 } else { completions += 1 }
        }

        func run(_ repeats: Int, quiet: Bool = false) async throws {
            let pcm = quiet ? [Float](repeating: 0, count: period.count) : period
            let expected = quiet ? 0 : repeats
            let previous = completions
            recorder.clearDraft()
            recorder.begin(input: stream(pcm, repeats: repeats), previews: false, captionsOnly: meeting)
            try await wait { recorder.isBusy || recorder.isRecording }
            if let error = recorder.error { throw WhistleError(error) }
            let cues = recorder.cues
            guard completions == previous + 1, recorder.elapsed == Double(repeats * 5),
                  cues.count == expected, recorder.text == (meeting ? "" : cues.map(\.text).joined(separator: " ")),
                  cues.enumerated().allSatisfy({ index, cue in
                      cue.text.localizedCaseInsensitiveContains("dinner") &&
                      cue.start >= Double(index * 5) - 0.25 && cue.start < cue.end &&
                      cue.end <= Double(index * 5 + 5)
                  }) else {
                throw WhistleError("Unexpected output for \(repeats * 5)s: \(recorder.elapsed)s and \(cues.count)/\(expected) cues")
            }
        }

        try await run(3, quiet: true)
        try report("Silent 15s, no text")
        try await run(3)
        try report("Warm 15s")
        let start = ContinuousClock.now
        let periods = meeting ? 720 : 66
        try await run(periods)
        try report("\(periods * 5)s, \(recorder.cues.count)/\(periods) cues in \(start.duration(to: .now))")

        var samples = [Double]()
        for pass in 1...10 {
            try await run(3)
            samples.append(try report("15s pass \(pass)"))
        }
        let growth = samples.last! - samples.first!
        print(String(format: "Repeated session footprint change %+.2f MiB", growth))

        recorder.clearDraft()
        recorder.begin(input: stream(period, repeats: 66), previews: false)
        try await wait { recorder.elapsed < 4.6 && (recorder.isBusy || recorder.isRecording) }
        guard recorder.isRecording else { throw WhistleError("Cancellation missed active session.") }
        recorder.cancel()
        guard cancellations == 1, recorder.text.isEmpty else { throw WhistleError("Cancel did not roll back.") }
        try await run(3)
        guard cancellations == 1, completions == 14 else { throw WhistleError("Unexpected completion count.") }
        try report("Cancel and immediate restart")
        await recorder.releaseModel()
        try await Task.sleep(for: .milliseconds(500))
        try report("Idle after model release")
        var idle = [Double]()
        for pass in 1...20 {
            try await run(3)
            try report("Reload and decode \(pass)")
            await recorder.releaseModel()
            try await Task.sleep(for: .milliseconds(500))
            idle.append(try report("Idle after reload \(pass)"))
        }
        let idleGrowth = idle.last! - idle.first!
        print(String(format: "Post-release footprint change %+.2f MiB", idleGrowth))
        // Large sustained growth across identical short sessions warrants investigation.
        guard growth < 16, idleGrowth < 16 else { throw WhistleError("Repeated session growth exceeded the 16 MiB regression threshold.") }
        print("PASS  No missing cues, duplicate completions or lost samples.")
    }
}
