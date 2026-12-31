//
//  ModelInfo.swift
//  americo-whisper
//
//  Created by Americo Cot on 22/2/26.
//

import FluidAudio

enum ModelInfo: String, CaseIterable, Identifiable {
    case full = "Cohere Transcribe 2"
    case nano = "Cohere Transcribe 2 Nano"

    var id: String { rawValue }
    var name: String { rawValue }

    var cohereModel: CohereAsrConfig.Model {
        switch self {
        case .full: .transcribe2
        case .nano: .transcribe2Nano
        }
    }

    var downloadBytes: Int64 {
        switch self {
        case .full: 4_340_000_000
        case .nano: 510_000_000
        }
    }
}
