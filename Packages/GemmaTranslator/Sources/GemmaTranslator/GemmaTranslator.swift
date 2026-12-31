//
//  GemmaTranslator.swift
//  americo-whisper
//
//  Created by Americo Cot on 31/12/26.
//

import Foundation
internal import LlamaSwift

/// Translates text with TranslateGemma on llama.cpp. The model is loaded by the first call and kept.
public actor GemmaTranslator {
    enum Failure: LocalizedError {
        case loadFailed, inferenceFailed

        var errorDescription: String? {
            switch self {
            case .loadFailed: "The translation model could not be loaded."
            case .inferenceFailed: "The translation model failed."
            }
        }
    }

    private static let contextLength: Int32 = 4096
    /// Longer texts are split, to leave room in the context for the translation.
    private static let maxTextTokens = 1024

    private var model: OpaquePointer?
    private var context: OpaquePointer?

    public init() {}

    isolated deinit {
        if let context { llama_free(context) }
        if let model { llama_model_free(model) }
    }

    /// `source` and `target` are language codes such as "ca" or "zh-Hant".
    public func translate(_ text: String, from source: String, to target: String, modelURL: URL) throws -> String {
        try load(modelURL)
        return try translate(text, from: source, to: target)
    }

    private func load(_ url: URL) throws {
        guard context == nil else { return }
        // Without this, ggml aborts the app when it quits with a model loaded.
        setenv("GGML_METAL_NO_RESIDENCY", "1", 1)
        llama_backend_init()
        guard let model = llama_model_load_from_file(url.path, llama_model_default_params()) else {
            throw Failure.loadFailed
        }
        var params = llama_context_default_params()
        params.n_ctx = UInt32(Self.contextLength)
        params.n_batch = UInt32(Self.contextLength)
        guard let context = llama_init_from_model(model, params) else {
            llama_model_free(model)
            throw Failure.loadFailed
        }
        self.model = model
        self.context = context
    }

    private func translate(_ text: String, from source: String, to target: String) throws -> String {
        let textTokens = try tokens(of: text, isTemplate: false)
        if textTokens.count <= Self.maxTextTokens {
            // TranslateGemma's chat template, which llama.cpp's C API cannot render.
            let from = Self.englishName(of: source), into = Self.englishName(of: target)
            let prompt = try tokens(of: """
                <start_of_turn>user
                You are a professional \(from) (\(source)) to \(into) (\(target)) translator. Your goal is to accurately convey the meaning and nuances of the original \(from) text while adhering to \(into) grammar, vocabulary, and cultural sensitivities.
                Produce only the \(into) translation, without any additional explanations or commentary. Please translate the following \(from) text into \(into):



                """, isTemplate: true, addBOS: true)
                + textTokens
                + tokens(of: "<end_of_turn>\n<start_of_turn>model\n", isTemplate: true)
            if let translation = try generate(prompt, limit: textTokens.count * 3 + 64) {
                return translation
            }
        }

        // Too long, or the model kept going: translate each half on its own.
        guard text.count > 1 else { throw Failure.inferenceFailed }
        let middle = text.index(text.startIndex, offsetBy: text.count / 2)
        let cut = text[middle...].firstIndex(of: " ") ?? middle
        return try [text[..<cut], text[cut...]]
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .map { try translate($0, from: source, to: target) }
            .joined(separator: " ")
    }

    /// The model's answer, or `nil` if it did not finish within `limit` tokens.
    private func generate(_ prompt: [llama_token], limit: Int) throws -> String? {
        guard let model, let context, let sampler = llama_sampler_chain_init(llama_sampler_chain_default_params()) else {
            throw Failure.inferenceFailed
        }
        defer { llama_sampler_free(sampler) }
        llama_sampler_chain_add(sampler, llama_sampler_init_greedy())
        llama_memory_clear(llama_get_memory(context), true)

        let vocabulary = llama_model_get_vocab(model)
        var next = prompt
        var bytes: [UInt8] = []
        for _ in 0..<min(limit, Int(Self.contextLength) - prompt.count) {
            try Task.checkCancellation()
            let status = next.withUnsafeMutableBufferPointer {
                llama_decode(context, llama_batch_get_one($0.baseAddress, Int32($0.count)))
            }
            guard status == 0 else { throw Failure.inferenceFailed }

            let token = llama_sampler_sample(sampler, context, -1)
            if llama_vocab_is_eog(vocabulary, token) {
                return String(decoding: bytes, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            }
            var piece = [CChar](repeating: 0, count: 256)
            let length = llama_token_to_piece(vocabulary, token, &piece, Int32(piece.count), 0, false)
            guard length >= 0 else { throw Failure.inferenceFailed }
            bytes += piece.prefix(Int(length)).map { UInt8(bitPattern: $0) }
            next = [token]
        }
        return nil
    }

    /// Only the template may contain control tokens: what was said is always read as plain text.
    private func tokens(of text: String, isTemplate: Bool, addBOS: Bool = false) throws -> [llama_token] {
        guard let model else { throw Failure.inferenceFailed }
        let length = Int32(text.utf8.count)
        var tokens = [llama_token](repeating: 0, count: Int(length) + 2)
        let count = llama_tokenize(llama_model_get_vocab(model), text, length, &tokens, Int32(tokens.count), addBOS, isTemplate)
        guard count >= 0 else { throw Failure.inferenceFailed }
        return Array(tokens.prefix(Int(count)))
    }

    private static func englishName(of code: String) -> String {
        let language = Locale.Language(identifier: code).languageCode?.identifier ?? code
        return Locale(identifier: "en").localizedString(forLanguageCode: language) ?? code
    }
}
