//
//  ModelManager.swift
//  americo-whisper
//
//  Created by Americo Cot on 22/2/26.
//

import FluidAudio
import Foundation

class ModelManager {
    static let shared = ModelManager()
    
    private let modelsFolderPathKey = "modelsFolderPath"
    private let completeMarker = ".download-complete"
    private let defaultModelKey = "defaultModelName"
    private let modelsFolderBookmarkKey = "modelsFolderBookmark"
    
    private init() {}
    
    var modelsFolderPath: String? {
        get { UserDefaults.standard.string(forKey: modelsFolderPathKey) }
        set { UserDefaults.standard.set(newValue, forKey: modelsFolderPathKey) }
    }
    
    var isModelsFolderConfigured: Bool {
        guard let path = modelsFolderPath else { return false }
        var isDirectory: ObjCBool = false
        return FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory) && isDirectory.boolValue
    }
    
    func getDefaultModel() -> ModelInfo {
        UserDefaults.standard.string(forKey: defaultModelKey).flatMap(ModelInfo.init) ?? .full
    }

    func saveFolderBookmark(url: URL) {
        modelsFolderPath = url.path
        guard let bookmarkData = try? url.bookmarkData(
            options: .withSecurityScope,
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        ) else { return }
        UserDefaults.standard.set(bookmarkData, forKey: modelsFolderBookmarkKey)
    }

    func resolveBookmark() {
        guard let data = UserDefaults.standard.data(forKey: modelsFolderBookmarkKey) else { return }
        var isStale = false
        guard let url = try? URL(
            resolvingBookmarkData: data,
            options: .withSecurityScope,
            relativeTo: nil,
            bookmarkDataIsStale: &isStale
        ) else { return }

        if isStale {
            saveFolderBookmark(url: url)
        }
        if url.startAccessingSecurityScopedResource()  {
            modelsFolderPath = url.path
        }
        
    }

    func stopAccessingFolder() {
        guard let path = modelsFolderPath else { return }
        URL(fileURLWithPath: path).stopAccessingSecurityScopedResource()
    }
    
    func setDefaultModel(_ model: ModelInfo) {
        UserDefaults.standard.set(model.rawValue, forKey: defaultModelKey)
    }

    /// Where the model's files live inside the folder the user chose.
    func directory(for model: ModelInfo) -> URL? {
        guard let modelsFolderPath else { return nil }
        return URL(filePath: modelsFolderPath).appending(path: model.cohereModel.repo.folderName)
    }

    func url(for file: ModelFile) -> URL? {
        modelsFolderPath.map { URL(filePath: $0).appending(path: file.fileName) }
    }

    func isDownloaded(_ model: ModelInfo) -> Bool {
        isCohereDownloaded(model) && missingSharedFiles.isEmpty
    }

    /// What `download(_:onProgress:)` would fetch: the chosen model and the files every model needs.
    func missingFiles(for model: ModelInfo) -> (names: String, bytes: Int64) {
        var missing: [(name: String, bytes: Int64)] = []
        if !isCohereDownloaded(model) { missing.append((model.name, model.downloadBytes)) }
        missing += missingSharedFiles.map { ($0.name, $0.bytes) }
        return (missing.map(\.name).joined(separator: " + "), missing.reduce(0) { $0 + $1.bytes })
    }

    private func isCohereDownloaded(_ model: ModelInfo) -> Bool {
        guard let directory = directory(for: model) else { return false }
        return FileManager.default.fileExists(atPath: directory.appending(path: completeMarker).path)
    }

    private var missingSharedFiles: [ModelFile] {
        [ModelFile.whisper, .translateGemma].filter { file in
            !(url(for: file).map { FileManager.default.fileExists(atPath: $0.path) } ?? false)
        }
    }

    /// Makes the next download check the Cohere files again, for when they fail to load.
    func invalidate(_ model: ModelInfo) {
        guard let directory = directory(for: model) else { return }
        try? FileManager.default.removeItem(at: directory.appending(path: completeMarker))
    }

    /// Downloads what is missing into the chosen folder, resuming whatever a cancelled download left there.
    func download(_ model: ModelInfo, onProgress: @escaping @Sendable (Double) -> Void) async throws {
        guard let modelsFolderPath, let directory = directory(for: model) else {
            throw CocoaError(.fileNoSuchFile)
        }
        let total = Double(max(missingFiles(for: model).bytes, 1))
        var done = Double(isCohereDownloaded(model) ? 0 : model.downloadBytes) / total
        let cohereShare = done

        if !isCohereDownloaded(model) {
            try await ModelHub.download(model.cohereModel.repo, to: URL(filePath: modelsFolderPath)) { progress in
                // FluidAudio reserves the second half of its progress for loading, which is not done here.
                onProgress(min(progress.fractionCompleted * 2, 1) * cohereShare)
            }
            try Data().write(to: directory.appending(path: completeMarker))
        }
        for file in missingSharedFiles {
            guard let destination = url(for: file) else { continue }
            let start = done, share = Double(file.bytes) / total
            try await file.download(to: destination) { fraction in
                onProgress(start + fraction * share)
            }
            done += share
        }
    }
}
