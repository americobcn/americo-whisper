//
//  TranslationLanguage.swift
//  americo-whisper
//
//  Created by Americo Cot on 31/12/26.
//

import Foundation

/// A language to translate the transcript into.
nonisolated struct TranslationLanguage: Identifiable, Hashable {
    /// The code TranslateGemma knows the language by.
    let id: String
    let name: String

    /// The languages TranslateGemma was evaluated on, plus Basque and Galician, sorted by name.
    static let targets = [
        "ar", "bg", "bn", "ca", "cs", "da", "de", "el", "en", "es", "et", "eu", "fa", "fi", "fr", "gl", "gu",
        "he", "hi", "hr", "hu", "id", "is", "it", "ja", "kn", "ko", "lt", "lv", "ml", "mr", "nl", "no", "pa",
        "pl", "pt", "ro", "ru", "sk", "sl", "sr", "sv", "sw", "ta", "te", "th", "tl", "tr", "uk", "ur", "vi",
        "zh-Hans", "zh-Hant", "zu",
    ]
    .map { TranslationLanguage(id: $0, name: Locale(identifier: "en").localizedString(forIdentifier: $0) ?? $0) }
    .sorted { $0.name < $1.name }

    /// The language part of `id`.
    var languageCode: String { String(id.prefix { $0 != "-" }) }

    /// Whisper says "jw" for Javanese, TranslateGemma says "jv".
    static func code(forWhisper code: String) -> String {
        code == "jw" ? "jv" : code
    }
}
