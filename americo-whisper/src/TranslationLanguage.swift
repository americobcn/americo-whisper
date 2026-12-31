//
//  TranslationLanguage.swift
//  americo-whisper
//
//  Created by Americo Cot on 31/12/26.
//

import Foundation
import Translation

/// A language macOS can translate into, on device.
nonisolated struct TranslationLanguage: Identifiable, Hashable {
    let language: Locale.Language
    let name: String

    var id: String { language.minimalIdentifier }

    /// One entry per language and script, leaving out regional variants, sorted by name.
    static func targets() async -> [TranslationLanguage] {
        let supported = await LanguageAvailability().supportedLanguages
            .sorted { ($0.minimalIdentifier.count, $0.minimalIdentifier) < ($1.minimalIdentifier.count, $1.minimalIdentifier) }
        var seen: Set<String> = []
        return supported.compactMap { language in
            guard let code = language.languageCode?.identifier else { return nil }
            // Only Chinese is offered in two scripts.
            let identifier = code == "zh" ? "zh-\(language.script?.identifier ?? "Hans")" : code
            guard seen.insert(identifier).inserted,
                  let name = Locale(identifier: "en").localizedString(forIdentifier: identifier) else { return nil }
            return TranslationLanguage(language: language, name: name)
        }
        .sorted { $0.name < $1.name }
    }

    /// Codes of the languages macOS can translate from.
    static func sourceCodes() async -> Set<String> {
        Set(await LanguageAvailability().supportedLanguages.compactMap { $0.languageCode?.identifier })
    }

    /// Whisper says "no" for Norwegian, macOS says "nb".
    static func code(forWhisper code: String) -> String {
        code == "no" ? "nb" : code
    }
}
