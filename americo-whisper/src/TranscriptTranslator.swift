//
//  TranscriptTranslator.swift
//  americo-whisper
//
//  Created by Americo Cot on 31/12/26.
//

import Foundation
import Observation
import Translation

/// Translates a finished transcript with the translator built into macOS.
///
/// A session translates from one language, so a transcript in several takes one session after
/// another: the view passes `configuration` to `translationTask`, which calls `run(_:)`.
@Observable
final class TranscriptTranslator {
    private(set) var configuration: TranslationSession.Configuration?
    private(set) var target: TranslationLanguage?
    private(set) var isTranslating = false
    /// Empty until the whole translation is ready.
    private(set) var text = ""
    private(set) var errorMessage: String?

    private var pieces: [TranslationPiece] = []
    private var preparation: Task<Void, Never>?

    func translate(_ engine: TranscriptionEngine, to target: TranslationLanguage) {
        reset()
        self.target = target
        isTranslating = true
        preparation = Task {
            do {
                let texts = try await Self.texts(of: engine, target: target)
                try Task.checkCancellation()
                pieces = TranslationPiece.pieces(from: texts)
                translateNextLanguage()
            } catch {
                if !Task.isCancelled { fail(error) }
            }
        }
    }

    /// Drops the translation and stops the one in progress.
    func reset() {
        preparation?.cancel()
        configuration = nil
        target = nil
        isTranslating = false
        text = ""
        errorMessage = nil
        pieces = []
    }

    func run(_ session: TranslationSession) async {
        let source = configuration?.source?.languageCode?.identifier
        let pending = pieces.indices.filter { pieces[$0].source == source }
        do {
            let responses = try await session.translations(from: pending.map {
                .init(sourceText: pieces[$0].text)
            })
            // `reset()` cancels this task by clearing the configuration.
            guard !Task.isCancelled, isTranslating else { return }
            for (index, response) in zip(pending, responses) {
                pieces[index] = .init(text: response.targetText, source: nil)
            }
            translateNextLanguage()
        } catch {
            if !Task.isCancelled, isTranslating { fail(error) }
        }
    }

    private func translateNextLanguage() {
        if let source = pieces.lazy.compactMap(\.source).first, let target {
            configuration = .init(source: .init(identifier: source), target: target.language)
        } else {
            configuration = nil
            isTranslating = false
            text = pieces.map(\.text).joined(separator: " ")
        }
    }

    private func fail(_ error: any Error) {
        reset()
        errorMessage = "Translation failed: \(error.localizedDescription)"
    }

    /// The text of each block and the language to translate it from. What macOS cannot translate goes through English.
    private static func texts(of engine: TranscriptionEngine, target: TranslationLanguage) async throws -> [TranslationPiece] {
        let targetCode = target.language.languageCode?.identifier
        var texts: [TranslationPiece] = []
        for block in await engine.blocks {
            try Task.checkCancellation()
            var piece = TranslationPiece(
                text: block.text,
                source: TranslationLanguage.code(forWhisper: block.language)
            )
            if block.samples != nil {
                piece = .init(text: try await engine.englishTranslation(of: block), source: "en")
            }
            if piece.source == targetCode { piece.source = nil }
            texts.append(piece)
        }
        return texts
    }
}
