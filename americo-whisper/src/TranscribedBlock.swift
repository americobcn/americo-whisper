//
//  TranscribedBlock.swift
//  americo-whisper
//
//  Created by Americo Cot on 31/12/26.
//

/// The transcript of one stretch of speech in a single language.
nonisolated struct TranscribedBlock {
    let text: String
    /// Whisper's code for the language, such as "ca".
    let language: String
    /// The audio, kept only when the text cannot be translated and Whisper has to translate the speech.
    let samples: [Float]?
}
