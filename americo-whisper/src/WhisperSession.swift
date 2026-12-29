//
//  WhisperSession.swift
//  americo-whisper
//
//  Created by Americo Cot on 29/12/26.
//

import Foundation

/// Transcribes audio through a `WhisperState` in short overlapping windows.
///
/// Whisper picks one language per `whisper_full` call, detected from the start
/// of the audio it receives, so a window straddling a language change would be
/// transcribed entirely in the language at its start. Two measures fix that:
///
/// - windows are short (10 s) and overlap by half, so the window following a
///   language change re-transcribes the boundary region in the new language;
///   `TranscriptionAccumulator` then replaces the stale segments by timestamp;
/// - window starts snap to the quietest point within ±1.5 s, so windows begin
///   in pauses instead of cutting words in half.
///
/// Feed contiguous blocks of 16 kHz mono samples — a whole file or a stream of
/// chunks — and get the full accumulated text back after every call.
nonisolated final class WhisperSession {
    static let sampleRate = 16_000
    static let windowSamples = 10 * sampleRate
    static let overlapSamples = 5 * sampleRate
    static let snapRangeSamples = (3 * sampleRate) / 2
    private static let rmsHopSamples = sampleRate / 20

    private let state: WhisperState
    private var tail: [Float] = []
    private var coveredEndSamples = 0
    private var accumulator = TranscriptionAccumulator()

    init(state: WhisperState) {
        self.state = state
    }

    var text: String { accumulator.text }

    /// Processes the next contiguous block of audio and returns the full
    /// text accumulated so far.
    func process(
        _ samples: [Float],
        language: String,
        translate: Bool,
        onChunkComplete: ((String) -> Void)? = nil
    ) -> String {
        guard !samples.isEmpty else { return accumulator.text }

        let chunk = tail + samples
        let chunkStartMs = Int64(coveredEndSamples - tail.count) / 16
        let energies = meanAbsEnergies(of: chunk)

        var windowStart = 0
        var nominalStart = 0
        while windowStart < chunk.count {
            let windowEnd = min(windowStart + Self.windowSamples, chunk.count)
            let window = Array(chunk[windowStart..<windowEnd])
            let windowStartMs = chunkStartMs + Int64(windowStart) / 16

            let windowSegments = state.transcribeSegments(
                audioData: window,
                language: language,
                translate: translate
            )
            accumulator.merge(windowSegments: windowSegments, windowStartMs: windowStartMs)
            onChunkComplete?(accumulator.text)

            if windowEnd == chunk.count { break }
            nominalStart += Self.windowSamples - Self.overlapSamples
            windowStart = snappedWindowStart(nominal: nominalStart, energies: energies)
        }

        tail = Array(chunk.suffix(Self.overlapSamples))
        coveredEndSamples += samples.count

        return accumulator.text
    }

    /// The nominal window start snapped to the quietest 50 ms hop around it, so
    /// the window begins in a pause. No snapping at the very start of the audio.
    /// Monotonic because the snap range is smaller than half the stride.
    private func snappedWindowStart(nominal: Int, energies: [Float]) -> Int {
        guard nominal > 0 else { return nominal }

        let hop = Self.rmsHopSamples
        let firstHop = max(0, (nominal - Self.snapRangeSamples) / hop)
        let lastHop = min(energies.count - 1, (nominal + Self.snapRangeSamples) / hop)
        guard firstHop <= lastHop else { return nominal }

        var quietest = firstHop
        for hopIndex in firstHop...lastHop where energies[hopIndex] < energies[quietest] {
            quietest = hopIndex
        }
        return quietest * hop
    }

    /// Mean absolute amplitude per 50 ms hop — a cheap envelope used to find pauses.
    private func meanAbsEnergies(of chunk: [Float]) -> [Float] {
        let hop = Self.rmsHopSamples
        var energies: [Float] = []
        energies.reserveCapacity(chunk.count / hop + 1)

        var start = 0
        while start < chunk.count {
            let end = min(start + hop, chunk.count)
            var sum: Float = 0
            for index in start..<end {
                sum += abs(chunk[index])
            }
            energies.append(sum / Float(end - start))
            start = end
        }
        return energies
    }
}
