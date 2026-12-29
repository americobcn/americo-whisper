//
//  WhisperSegment.swift
//  americo-whisper
//
//  Created by Americo Cot on 29/12/26.
//

import Foundation

/// A transcription segment with absolute timing.
nonisolated struct WhisperSegment {
    let text: String
    /// Start time in milliseconds from the beginning of the transcribed audio.
    let t0Ms: Int64
    /// End time in milliseconds from the beginning of the transcribed audio.
    let t1Ms: Int64
}
