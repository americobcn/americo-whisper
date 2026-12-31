//
//  ModelFile.swift
//  americo-whisper
//
//  Created by Americo Cot on 31/12/26.
//

import Foundation

/// A single-file model in the models folder, and its resumable download.
nonisolated struct ModelFile {
    let name: String
    let fileName: String
    let bytes: Int64
    private let url: URL
    private static let partBytes: Int64 = 32_000_000

    /// Detects languages and transcribes those Cohere lacks.
    static let whisper = ModelFile(
        name: "Whisper large-v3",
        fileName: "ggml-large-v3-q5_0.bin",
        bytes: 1_081_140_203,
        url: URL(string: "https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-large-v3-q5_0.bin")!
    )

    /// Translates the transcript. Google's repository requires signing in, so this is a community conversion.
    static let translateGemma = ModelFile(
        name: "TranslateGemma 4B",
        fileName: "translategemma-4b-it.Q4_K_M.gguf",
        bytes: 2_489_909_760,
        url: URL(string: "https://huggingface.co/mradermacher/translategemma-4b-it-GGUF/resolve/d37868f759d2f817a43d28dd80cf9f982ffa62fd/translategemma-4b-it.Q4_K_M.gguf")!
    )

    /// Downloads the file part by part, continuing after the last part a cancelled download saved.
    @concurrent
    func download(to destination: URL, onProgress: @Sendable (Double) -> Void) async throws {
        let partial = destination.appendingPathExtension("partial")
        if !FileManager.default.fileExists(atPath: partial.path) {
            try Data().write(to: partial)
        }
        let file = try FileHandle(forWritingTo: partial)
        defer { try? file.close() }

        var offset = Int64(try file.seekToEnd())
        if offset > bytes {
            try file.truncate(atOffset: 0)
            offset = 0
        }
        while offset < bytes {
            let end = min(offset + Self.partBytes, bytes)
            var request = URLRequest(url: url)
            request.setValue("bytes=\(offset)-\(end - 1)", forHTTPHeaderField: "Range")
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let response = response as? HTTPURLResponse, response.statusCode == 206,
                  response.value(forHTTPHeaderField: "Content-Range")?.hasSuffix("/\(bytes)") == true,
                  Int64(data.count) == end - offset else {
                throw URLError(.badServerResponse)
            }
            try file.write(contentsOf: data)
            offset = end
            onProgress(Double(offset) / Double(bytes))
        }
        try FileManager.default.moveItem(at: partial, to: destination)
    }
}
