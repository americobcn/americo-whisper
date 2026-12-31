//
//  TranslationPiece.swift
//  americo-whisper
//
//  Created by Americo Cot on 31/12/26.
//

import Foundation

/// A sentence to translate, or one that is ready.
nonisolated struct TranslationPiece: Equatable {
    var text: String
    /// Language still to translate from, or `nil` once the text is in the target language.
    var source: String?

    /// Joins neighbouring texts in the same language, because blocks can end mid-sentence, and splits
    /// what needs translating into sentences.
    static func pieces(from texts: [TranslationPiece]) -> [TranslationPiece] {
        var runs: [TranslationPiece] = []
        for text in texts {
            if let last = runs.last, last.source == text.source {
                runs[runs.count - 1].text += " " + text.text
            } else {
                runs.append(text)
            }
        }

        return runs.flatMap { run -> [TranslationPiece] in
            guard run.source != nil else { return [run] }
            var sentences: [TranslationPiece] = []
            run.text.enumerateSubstrings(in: run.text.startIndex..., options: .bySentences) { sentence, _, _, _ in
                let trimmed = sentence?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                if !trimmed.isEmpty { sentences.append(.init(text: trimmed, source: run.source)) }
            }
            return sentences
        }
    }
}
