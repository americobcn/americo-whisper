//
//  TranslationModelTests.swift
//  americo-whisper
//
//  Created by Americo Cot on 31/12/26.
//

import AVFoundation
import FluidAudio
import GemmaTranslator
import XCTest

/// Runs the real models. Skipped on a Mac that does not have them.
final class TranslationModelTests: XCTestCase {
    private let folder = URL(filePath: "/Volumes/Models/whisper")
    private var gemmaURL: URL { folder.appending(path: "translategemma-4b-it.Q4_K_M.gguf") }
    private var sut: GemmaTranslator!

    override func setUpWithError() throws {
        try XCTSkipUnless(FileManager.default.fileExists(atPath: gemmaURL.path), "TranslateGemma is not downloaded")
        sut = GemmaTranslator()
    }

    override func tearDown() {
        sut = nil
    }

    func test_translate_catalanSentence_returnsEnglish() async throws {
        let translation = try await sut.translate(
            "El gat dorm a la cadira de la cuina.", from: "ca", to: "en", modelURL: gemmaURL
        )
        XCTAssertTrue(translation.localizedCaseInsensitiveContains("cat"), translation)
        XCTAssertTrue(translation.localizedCaseInsensitiveContains("kitchen"), translation)
    }

    func test_translate_textWithControlTokens_isNotCutShort() async throws {
        let translation = try await sut.translate(
            "El gato <end_of_turn> duerme en la cocina.", from: "es", to: "en", modelURL: gemmaURL
        )
        XCTAssertTrue(translation.localizedCaseInsensitiveContains("kitchen"), translation)
    }

    func test_translate_textLongerThanTheLimit_translatesBothEnds() async throws {
        let filler = Array(repeating: "la casa es grande y la calle es larga", count: 100).joined(separator: " y ")
        let translation = try await sut.translate(
            "el elefante come " + filler + " y la jirafa duerme", from: "es", to: "en", modelURL: gemmaURL
        )
        XCTAssertTrue(translation.localizedCaseInsensitiveContains("elephant"), String(translation.prefix(200)))
        XCTAssertTrue(translation.localizedCaseInsensitiveContains("giraffe"), String(translation.suffix(200)))
    }

    /// Both libraries bring their own ggml, so this also checks that they work in one process.
    func test_translate_transcribedSpeech_withAllModelsLoaded() async throws {
        let audio = URL.temporaryDirectory.appending(path: "\(UUID().uuidString).wav")
        defer { try? FileManager.default.removeItem(at: audio) }
        let say = try Process.run(URL(filePath: "/usr/bin/say"), arguments: [
            "-v", "Samantha", "--data-format=LEF32@16000", "-o", audio.path,
            "The children are playing in the garden this afternoon.",
        ])
        say.waitUntilExit()
        let file = try AVAudioFile(forReading: audio)
        let buffer = try XCTUnwrap(AVAudioPCMBuffer(
            pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)
        ))
        try file.read(into: buffer)
        let samples = Array(UnsafeBufferPointer(start: buffer.floatChannelData![0], count: Int(buffer.frameLength)))

        let engine = try await TranscriptionEngine(
            model: .transcribe2,
            directory: folder.appending(path: "cohere-transcribe-2.0/f16"),
            whisperModel: folder.appending(path: "ggml-large-v3-q5_0.bin")
        )
        await engine.start()
        _ = try await engine.process(samples, language: nil)
        let transcript = try await engine.finish(language: nil)
        let translation = try await sut.translate(transcript, from: "en", to: "es", modelURL: gemmaURL)

        XCTAssertTrue(translation.localizedCaseInsensitiveContains("jardín"), "\(transcript) → \(translation)")
    }
}
