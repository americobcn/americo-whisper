//
//  SpeechChunker.swift
//  americo-whisper
//
//  Created by Americo Cot on 31/12/26.
//

import Foundation

/// Splits a stream of 16 kHz mono samples into blocks that end in a pause.
///
/// The model hears up to 35 s at a time, but when the language changes inside a long
/// block it can skip whole sentences, so blocks are kept shorter. Above 20 s, the
/// buffer is cut at the quietest 100 ms between 8 s and 15 s, so whatever is
/// left when the recording ends is never a scrap too short to detect its language.
nonisolated struct SpeechChunker {
    struct Chunk: Equatable {
        let samples: [Float]
        /// Position of the first sample in the whole recording.
        let startSample: Int

        var startSeconds: Double { Double(startSample) / Double(SpeechChunker.sampleRate) }
    }

    static let sampleRate = 16_000
    static let maxSamples = 20 * sampleRate
    static let cutRange = (8 * sampleRate)..<(15 * sampleRate)
    private static let hop = sampleRate / 10

    private var buffer: [Float] = []
    private var bufferStart = 0

    /// Adds samples and returns the blocks that are ready to transcribe.
    mutating func append(_ samples: [Float]) -> [Chunk] {
        buffer += samples
        var chunks: [Chunk] = []
        while buffer.count > Self.maxSamples {
            chunks.append(removeFirst(Self.quietestPoint(in: buffer, range: Self.cutRange)))
        }
        return chunks
    }

    /// Returns what is left once the audio has ended.
    mutating func finish() -> Chunk? {
        buffer.isEmpty ? nil : removeFirst(buffer.count)
    }

    /// The middle of the quietest 100 ms of `samples` within `range`.
    static func quietestPoint(in samples: [Float], range: Range<Int>) -> Int {
        let levels = levels(of: samples[range])
        let quietest = levels.indices.min { levels[$0] < levels[$1] } ?? 0
        return range.lowerBound + quietest * hop + hop / 2
    }

    /// Mean amplitude of each whole 100 ms of `samples`.
    static func levels(of samples: ArraySlice<Float>) -> [Float] {
        stride(from: samples.startIndex, through: samples.endIndex - hop, by: hop).map { start in
            samples[start..<start + hop].reduce(0) { $0 + abs($1) } / Float(hop)
        }
    }

    private mutating func removeFirst(_ count: Int) -> Chunk {
        let chunk = Chunk(samples: Array(buffer.prefix(count)), startSample: bufferStart)
        buffer.removeFirst(count)
        bufferStart += count
        return chunk
    }
}
