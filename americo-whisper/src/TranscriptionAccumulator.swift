//
//  TranscriptionAccumulator.swift
//  americo-whisper
//
//  Created by Americo Cot on 29/12/26.
//

import Foundation

/// Accumulates segments from overlapping transcription windows, replacing —
/// rather than duplicating — the segments a later window re-transcribes.
///
/// Whisper picks one language per `whisper_full` call, detected from the start
/// of the audio it receives, so a window straddling a language change is
/// transcribed entirely in the language at its start. Overlapping windows make
/// the next window re-transcribe the boundary region in the right language;
/// merging by timestamp drops the stale segments instead of appending them.
nonisolated struct TranscriptionAccumulator {
    private(set) var segments: [WhisperSegment] = []

    var text: String {
        segments.map(\.text).joined()
    }

    /// Merges the segments of a window starting at `windowStartMs` (absolute ms).
    /// - Parameters:
    ///   - windowSegments: segments relative to the window start, in ms.
    ///   - windowStartMs: absolute start of the window, in ms.
    mutating func merge(windowSegments: [WhisperSegment], windowStartMs: Int64) {
        guard let first = windowSegments.first else { return }

        // Segments ending before the window's first word are kept as they are;
        // from there on they are replaced by the new window, which re-transcribes
        // the overlap region — possibly in a different language.
        let cutoffMs = windowStartMs + first.t0Ms

        segments.removeAll { $0.t1Ms > cutoffMs }
        segments.append(contentsOf: windowSegments.map {
            WhisperSegment(text: $0.text, t0Ms: windowStartMs + $0.t0Ms, t1Ms: windowStartMs + $0.t1Ms)
        })
        segments.sort { $0.t0Ms < $1.t0Ms }
    }
}
