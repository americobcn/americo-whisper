//
//  WhisperModel.swift
//  americo-whisper
//
//  Created by Americo Cot on 31/12/26.
//

import Foundation

/// The Whisper model that detects languages, transcribes those Cohere lacks and translates speech into
/// English. The smaller "turbo" model cannot translate.
nonisolated enum WhisperModel {
    static let name = "Whisper large-v3"
    static let fileName = "ggml-large-v3-q5_0.bin"
    static let bytes: Int64 = 1_081_140_203
    private static let url = URL(string: "https://huggingface.co/ggerganov/whisper.cpp/resolve/main/\(fileName)")!
    private static let partBytes: Int64 = 32_000_000

    /// Downloads the model part by part, continuing after the last part a cancelled download saved.
    @concurrent
    static func download(to destination: URL, onProgress: @Sendable (Double) -> Void) async throws {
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
            let end = min(offset + partBytes, bytes)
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
