//
//  TranscriptionEngine.swift
//  americo-whisper
//
//  Created by Americo Cot on 31/12/26.
//

import FluidAudio
import Foundation

/// Transcribes one recording at a time. Each block goes to Cohere Transcribe 2 if it supports the
/// language, and to Whisper otherwise. Dropping the engine frees both models.
///
/// Call `start()`, then `process(_:language:)` with contiguous 16 kHz mono blocks, then
/// `finish(language:)`. Await each call before making the next: blocks are joined in call order.
actor TranscriptionEngine {
    private let pipeline = CoherePipeline()
    private let models: CoherePipeline.LoadedModels
    private let whisper: WhisperState
    private let translatableLanguages: Set<String>
    private var chunker = SpeechChunker()

    /// The transcript so far, in order.
    private(set) var blocks: [TranscribedBlock] = []

    /// Every word so far, timed from the start of the recording.
    private(set) var words: [WordTiming] = []

    init(model: CohereAsrConfig.Model, directory: URL, whisperModel: URL) async throws {
        whisper = try WhisperState(modelPath: whisperModel.path)
        translatableLanguages = await TranslationLanguage.sourceCodes()
        models = try await CoherePipeline.loadModels(
            encoderDir: directory,
            decoderDir: directory,
            vocabDir: directory,
            model: model
        )
    }

    func start() {
        chunker = SpeechChunker()
        blocks = []
        words = []
    }

    /// Returns the full text so far. A `nil` language is detected in each block.
    func process(_ samples: [Float], language: String?) async throws -> String {
        for chunk in chunker.append(samples) {
            try await transcribe(chunk, language: language)
        }
        return text
    }

    /// Transcribes the audio still buffered and returns the full text.
    func finish(language: String?) async throws -> String {
        if let chunk = chunker.finish() {
            try await transcribe(chunk, language: language)
        }
        return text
    }

    /// Translates the speech of a block that kept its audio. English is the only language Whisper translates into.
    func englishTranslation(of block: TranscribedBlock) throws -> String {
        guard let samples = block.samples else { return block.text }
        return Self.join(try whisper.transcribe(samples, language: block.language, translate: true))
    }

    private func transcribe(_ chunk: SpeechChunker.Chunk, language: String?) async throws {
        try Task.checkCancellation()
        // On silence the model makes words up.
        guard !CoherePipeline.isEffectivelySilent(chunk.samples[...]) else { return }

        let code = try language
            ?? whisper.detectLanguage(of: chunk.samples, heard: Set(blocks.map(\.language)))

        let transcript: String
        let timings: [WordTiming]
        var ranOutOfTokens = false
        if let cohereLanguage = CohereAsrConfig.Language(rawValue: code) {
            // A detected language is not passed on: the block may also hold a second one.
            let result = try await pipeline.transcribe(
                audio: chunk.samples,
                models: models,
                language: language == nil ? nil : cohereLanguage
            )
            transcript = result.text
            timings = result.wordTimings ?? []
            ranOutOfTokens = result.cappedWindows > 0
        } else {
            let segments = try whisper.transcribe(chunk.samples, language: code)
            transcript = Self.join(segments)
            timings = segments.map {
                WordTiming(
                    word: $0.text.trimmingCharacters(in: .whitespaces),
                    startTime: Double($0.t0Ms) / 1000,
                    endTime: Double($0.t1Ms) / 1000
                )
            }
        }

        if let cut = Self.retryCut(for: chunk.samples, words: timings, ranOutOfTokens: ranOutOfTokens) {
            for part in [0..<cut, cut..<chunk.samples.count] {
                try await transcribe(
                    .init(samples: Array(chunk.samples[part]), startSample: chunk.startSample + part.lowerBound),
                    language: language
                )
            }
            return
        }

        append(transcript.trimmingCharacters(in: .whitespacesAndNewlines), language: code, of: chunk)
        words += timings.map {
            WordTiming(
                word: $0.word,
                startTime: $0.startTime + chunk.startSeconds,
                endTime: $0.endTime + chunk.startSeconds
            )
        }
    }

    // shortcut: untranslatable languages keep 230 MB of audio per hour in memory; move it to disk for very long recordings.
    private func append(_ text: String, language: String, of chunk: SpeechChunker.Chunk) {
        guard !text.isEmpty else { return }
        let isTranslatable = translatableLanguages.contains(TranslationLanguage.code(forWhisper: language))
        blocks.append(.init(text: text, language: language, samples: isTranslatable ? nil : chunk.samples))
    }

    private static func join(_ segments: [WhisperSegment]) -> String {
        segments.map(\.text).joined().trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Where to split a block whose transcript is missing speech, or `nil` if it looks complete.
    private static func retryCut(for samples: [Float], words: [WordTiming], ranOutOfTokens: Bool) -> Int? {
        let rate = SpeechChunker.sampleRate

        // Very dense speech runs out of output tokens and loses the end of the block.
        if ranOutOfTokens, samples.count > 10 * rate {
            return SpeechChunker.quietestPoint(in: samples, range: (samples.count / 3)..<(samples.count * 2 / 3))
        }

        // After a language change both models can skip a sentence, which leaves speech without words.
        guard !words.isEmpty else { return nil }
        let spoken = words.map { (start: Int($0.startTime * Double(rate)), end: Int($0.endTime * Double(rate))) }
        var gapStart = 0
        for word in spoken + [(start: samples.count, end: samples.count)] {
            let gapEnd = min(word.start, samples.count)
            if gapEnd - gapStart > 3 * rate, soundsLikeSpeech(samples[gapStart..<gapEnd]) {
                // Cut in the pause between the gap and the words next to it.
                let edge = gapStart > 0 ? gapStart..<(gapStart + rate) : (gapEnd - rate)..<gapEnd
                return SpeechChunker.quietestPoint(in: samples, range: edge)
            }
            gapStart = max(gapStart, min(word.end, samples.count))
        }
        return nil
    }

    /// Whether the loudness swings the way speech does. Room noise and pauses stay level, and
    /// comparing swings instead of volume also catches a speaker much quieter than the others.
    private static func soundsLikeSpeech(_ samples: ArraySlice<Float>) -> Bool {
        let levels = SpeechChunker.levels(of: samples).sorted()
        return levels[levels.count * 9 / 10] > levels[levels.count / 10] * 6
    }

    private var text: String {
        blocks.reduce(into: "") { text, block in
            let writesWithoutSpaces = ["zh", "ja", "yue"].contains(block.language)
            text += (text.isEmpty || writesWithoutSpaces ? "" : " ") + block.text
        }
    }
}
