//
//  WhisperError.swift
//  americo-whisper
//
//  Created by Americo Cot on 31/12/26.
//

import Foundation

nonisolated enum WhisperError: LocalizedError {
    case loadFailed
    case inferenceFailed

    var errorDescription: String? {
        switch self {
        case .loadFailed: "The Whisper model could not be read. Delete \(ModelFile.whisper.fileName) from the models folder and reload the model."
        case .inferenceFailed: "Whisper could not process the audio."
        }
    }
}
