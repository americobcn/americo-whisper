//
//  TranscriptionAccumulator.swift
//  americo-whisper
//
//  Created by Americo Cot on 29/12/26.
//

import Foundation

/// Accumulates word segments from overlapping transcription windows, replacing —
/// rather than duplicating — the words a later window re-transcribes.
///
/// Whisper picks one language per `whisper_full` call, detected from the start
/// of the audio it receives, so a window straddling a language change is
/// transcribed entirely in the language at its start. Overlapping windows make
/// the next window re-transcribe the boundary region in the right language.
///
/// Windows are stitched where their text matches: Whisper's word timestamps are
/// unreliable, especially for the first words of a window. Timestamps are only
/// the fallback for when there is no common text (e.g. the language changed).
nonisolated struct TranscriptionAccumulator {
    private(set) var segments: [WhisperSegment] = []

    var text: String {
        segments.map(\.text).joined()
    }

    private static func normalized(_ word: String) -> String {
        word.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .filter { $0.isLetter || $0.isNumber }
    }

    /// Merges the segments of a window starting at `windowStartMs` (absolute ms).
    /// - Parameters:
    ///   - windowSegments: segments relative to the window start, in ms.
    ///   - windowStartMs: absolute start of the window, in ms.
    mutating func merge(windowSegments: [WhisperSegment], windowStartMs: Int64) {
        guard let first = windowSegments.first else { return }

        let old = segments.map { Self.normalized($0.text) }
        let new = windowSegments.map { Self.normalized($0.text) }
        let overlapStart = segments.firstIndex { $0.t1Ms >= windowStartMs - 1000 } ?? segments.count

        // Longest run of at least two words shared by the old overlap and the new window.
        var best = (length: 1, old: 0, new: 0)
        for i in overlapStart..<old.count {
            // New words skipped before the match must be covered by old ones kept before it.
            for j in 0..<min(new.count, i - overlapStart + 3) {
                var length = 0
                while i + length < old.count, j + length < new.count, old[i + length] == new[j + length] {
                    length += 1
                }
                if length > best.length { best = (length, i, j) }
            }
        }

        var newStart = 0
        if best.length > 1 {
            // Cut mid-match: the older window has the better punctuation at the start of the
            // shared words, the newer one at their end.
            let half = best.length / 2
            segments.removeSubrange((best.old + half)...)
            newStart = best.new + half
        } else {
            // Words mostly before the window's first word are kept; the rest are replaced.
            let cutoffMs = windowStartMs + first.t0Ms
            segments.removeAll { ($0.t0Ms + $0.t1Ms) / 2 >= cutoffMs }
            // The word at the seam can show up in both windows.
            if let last = segments.last, cutoffMs - last.t1Ms < 500,
               Self.normalized(last.text) == new[0] {
                segments.removeLast()
            }
        }

        segments.append(contentsOf: windowSegments[newStart...].map {
            WhisperSegment(text: $0.text, t0Ms: windowStartMs + $0.t0Ms, t1Ms: windowStartMs + $0.t1Ms)
        })
    }
}
