//
//  SpeechChunkerTests.swift
//  americo-whisper
//
//  Created by Americo Cot on 31/12/26.
//

import XCTest

final class SpeechChunkerTests: XCTestCase {
    private let rate = SpeechChunker.sampleRate
    private var sut: SpeechChunker!

    override func setUp() {
        sut = SpeechChunker()
    }

    override func tearDown() {
        sut = nil
    }

    func test_append_upToMaximum_returnsNothing() {
        XCTAssertTrue(sut.append(noise(seconds: 20)).isEmpty)
    }

    func test_append_pauseInRange_cutsInsidePause() {
        var samples = noise(seconds: 21)
        let pause = (12 * rate)..<(12 * rate + rate / 2)
        samples.replaceSubrange(pause, with: repeatElement(0, count: pause.count))

        let chunks = sut.append(samples)

        XCTAssertEqual(chunks.count, 1)
        XCTAssertTrue(pause.contains(chunks[0].samples.count))
    }

    func test_stream_longAudio_keepsEverySampleInOrderWithOffsets() throws {
        let samples = noise(seconds: 95)
        var chunks: [SpeechChunker.Chunk] = []
        for start in stride(from: 0, to: samples.count, by: 7_001) {
            chunks += sut.append(Array(samples[start..<min(start + 7_001, samples.count)]))
        }
        let last = try XCTUnwrap(sut.finish())
        chunks.append(last)

        XCTAssertEqual(chunks.flatMap(\.samples), samples)
        var expectedStart = 0
        for chunk in chunks {
            XCTAssertEqual(chunk.startSample, expectedStart)
            XCTAssertLessThanOrEqual(chunk.samples.count, SpeechChunker.maxSamples)
            expectedStart += chunk.samples.count
        }
        XCTAssertGreaterThanOrEqual(last.samples.count, 5 * rate)
    }

    func test_finish_noAudio_returnsNil() {
        XCTAssertNil(sut.finish())
    }

    private func noise(seconds: Int) -> [Float] {
        (0..<seconds * rate).map { 0.5 + 0.4 * sin(Float($0) * 0.37) }
    }
}
