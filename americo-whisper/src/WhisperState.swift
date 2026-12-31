//
//  WhisperState.swift
//  americo-whisper
//
//  Created by Americo Cot on 22/2/26.
//

import Foundation
import whisper

/// A loaded Whisper model. Not thread-safe: `TranscriptionEngine` owns it and serializes the calls.
nonisolated final class WhisperState {
    private let context: OpaquePointer

    init(modelPath: String) throws {
        // Without this, ggml aborts the app when it quits with a model loaded.
        setenv("GGML_METAL_NO_RESIDENCY", "1", 1)
        guard let context = whisper_init_from_file_with_params(modelPath, whisper_context_default_params()) else {
            throw WhisperError.loadFailed
        }
        self.context = context
    }

    deinit {
        whisper_free(context)
    }

    /// The code of the language spoken in up to 30 s of 16 kHz mono audio. When the model is
    /// unsure, picks the likeliest of the languages already `heard` in the recording.
    func detectLanguage(of samples: [Float], heard: Set<String> = []) throws -> String {
        let threads = Int32(min(4, ProcessInfo.processInfo.activeProcessorCount))
        guard whisper_pcm_to_mel(context, samples, Int32(samples.count), threads) == 0 else {
            throw WhisperError.inferenceFailed
        }
        var probabilities = [Float](repeating: 0, count: Int(whisper_lang_max_id()) + 1)
        let best = Int(whisper_lang_auto_detect(context, 0, threads, &probabilities))
        guard best >= 0 else { throw WhisperError.inferenceFailed }

        // On clear speech the right language scored above 0.8; the wrong guesses were mostly below 0.6.
        if probabilities[best] < 0.6 {
            let known = heard.map { Int(whisper_lang_id($0)) }.filter { $0 >= 0 }
            if let likeliest = known.max(by: { probabilities[$0] < probabilities[$1] }) {
                return Self.code(of: likeliest)
            }
        }
        return Self.code(of: best)
    }

    static func code(of id: Int) -> String {
        String(cString: whisper_lang_str(Int32(id)))
    }

    /// Transcribes `samples`, or translates them into English, as one segment per word.
    func transcribe(_ samples: [Float], language: String, translate: Bool = false) throws -> [WhisperSegment] {
        var params = whisper_full_default_params(WHISPER_SAMPLING_GREEDY)
        params.print_progress = false
        params.print_timestamps = false
        params.print_realtime = false
        params.translate = translate
        params.no_context = true
        // One segment per word, to time each word.
        params.token_timestamps = true
        params.max_len = 1
        params.split_on_word = true

        let status = language.withCString { code in
            params.language = code
            return whisper_full(context, params, samples, Int32(samples.count))
        }
        guard status == 0 else { throw WhisperError.inferenceFailed }

        return (0..<whisper_full_n_segments(context)).compactMap { index in
            guard let text = whisper_full_get_segment_text(context, index).map({ String(cString: $0) }),
                  !text.isEmpty else { return nil }
            // Whisper counts time in units of 10 ms.
            return WhisperSegment(
                text: text,
                t0Ms: whisper_full_get_segment_t0(context, index) * 10,
                t1Ms: whisper_full_get_segment_t1(context, index) * 10
            )
        }
    }
}
