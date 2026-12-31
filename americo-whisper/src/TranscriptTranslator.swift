//
//  TranscriptTranslator.swift
//  americo-whisper
//
//  Created by Americo Cot on 31/12/26.
//

import Foundation
import GemmaTranslator
import Observation

/// Translates a finished transcript, sentence by sentence.
@Observable
final class TranscriptTranslator {
    private(set) var target: TranslationLanguage?
    private(set) var isTranslating = false
    /// Empty until the whole translation is ready.
    private(set) var text = ""
    private(set) var errorMessage: String?

    private let gemma = GemmaTranslator()
    private var task: Task<Void, Never>?

    /// `transcript` is the engine's text with the user's corrections.
    func translate(_ transcript: String, from engine: TranscriptionEngine, to target: TranslationLanguage, modelURL: URL) {
        reset()
        self.target = target
        isTranslating = true
        task = Task {
            do {
                let blocks = TranscribedBlock.blocks(await engine.blocks, editedInto: transcript)
                var pieces = TranslationPiece.pieces(from: blocks.map {
                    let source = TranslationLanguage.code(forWhisper: $0.language)
                    return .init(text: $0.text, source: source == target.languageCode ? nil : source)
                })
                for index in pieces.indices {
                    guard let source = pieces[index].source else { continue }
                    pieces[index].text = try await gemma.translate(
                        pieces[index].text, from: source, to: target.id, modelURL: modelURL
                    )
                    try Task.checkCancellation()
                }
                try Task.checkCancellation()
                text = pieces.map(\.text).joined(separator: " ")
                isTranslating = false
            } catch {
                if !Task.isCancelled { fail(error) }
            }
        }
    }

    /// Drops the translation and stops the one in progress.
    func reset() {
        task?.cancel()
        target = nil
        isTranslating = false
        text = ""
        errorMessage = nil
    }

    private func fail(_ error: any Error) {
        reset()
        errorMessage = "Translation failed: \(error.localizedDescription)"
    }
}
