//
//  TranscriptionLanguage.swift
//  americo-whisper
//
//  Created by Americo Cot on 22/2/26.
//

import Foundation
import whisper

struct TranscriptionLanguage: Identifiable, Hashable {
    /// `nil` detects the language.
    let whisperCode: String?
    let name: String

    var id: String { code }
    var code: String { whisperCode ?? "auto" }
    var displayName: String { "\(name) (\(code.uppercased()))" }

    static let autoDetect = TranscriptionLanguage(whisperCode: nil, name: "Auto-detect")

    /// Every language Whisper knows, which includes all of Cohere's.
    static let all = (0...whisper_lang_max_id())
        .map {
            TranscriptionLanguage(
                whisperCode: String(cString: whisper_lang_str($0)),
                name: String(cString: whisper_lang_str_full($0)).capitalized
            )
        }
        .sorted { $0.name < $1.name }
}
