//
//  WhisperState.swift
//  americo-whisper
//
//  Created by Americo Cot on 22/2/26.
//

import Foundation
import whisper

nonisolated class WhisperState {
    private var context: OpaquePointer?
    private var isCleanedUp = false
    
    init?(modelPath: String) {
        let cparams = whisper_context_default_params()
        context = whisper_init_from_file_with_params(modelPath, cparams)
        
        guard context != nil else {
            print("Failed to initialize whisper context")
            return nil
        }
    }
    
    func cleanup() {
        guard !isCleanedUp, let context = context else { return }
        whisper_free(context)
        self.context = nil
        isCleanedUp = true
    }
    
    deinit {
        cleanup()
    }
    
    func transcribe(
        audioData: [Float],
        language: String = "auto",
        translate: Bool = false,
        onChunkComplete: ((String) -> Void)? = nil
    ) -> String? {
        guard !audioData.isEmpty else { return nil }
        guard context != nil else { return nil }

        let session = WhisperSession(state: self)
        let text = session.process(
            audioData,
            language: language,
            translate: translate,
            onChunkComplete: onChunkComplete
        )
        return text.isEmpty ? nil : text
    }

    /// Transcribes `audioData` in a single `whisper_full` pass. Segment
    /// timestamps are relative to the start of `audioData`, in milliseconds.
    func transcribeSegments(audioData: [Float], language: String, translate: Bool) -> [WhisperSegment] {
        guard !audioData.isEmpty, let context else { return [] }

        var params = whisper_full_default_params(WHISPER_SAMPLING_GREEDY)
        params.print_progress = false
        params.print_timestamps = false
        params.print_realtime = false
        params.translate = translate
        // One segment per word, so merging overlapping windows never drops more than it replaces.
        // shortcut: CJK has no spaces to split on, so its segments stay long; merge by token if that matters.
        params.token_timestamps = true
        params.max_len = 1
        params.split_on_word = true

        return language.withCString { langPtr in
            params.language = langPtr

            return audioData.withUnsafeBufferPointer { buffer in
                if whisper_full(context, params, buffer.baseAddress, Int32(buffer.count)) != 0 {
                    print("Failed to process audio")
                }

                let nSegments = whisper_full_n_segments(context)
                var segments: [WhisperSegment] = []
                segments.reserveCapacity(Int(nSegments))

                for i in 0..<nSegments {
                    guard let text = whisper_full_get_segment_text(context, i) else { continue }
                    let word = String(cString: text)
                    guard !word.isEmpty else { continue }
                    // Segment timestamps come in 10 ms units
                    segments.append(WhisperSegment(
                        text: word,
                        t0Ms: whisper_full_get_segment_t0(context, i) * 10,
                        t1Ms: whisper_full_get_segment_t1(context, i) * 10
                    ))
                }

                return segments
            }
        }
    }
}
