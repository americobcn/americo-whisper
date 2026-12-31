//
//  ContentView.swift
//  americo-whisper
//
//  Created by Americo Cot on 22/2/26.
//

import AVFoundation
import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @State private var recorder = AudioRecorder()
    @State private var systemCapture = SystemAudioCapture()
    @State private var audioSource: AudioSource = .systemAudio
    @State private var availableSources: [AudioSource] = [.systemAudio]
    @Bindable var coordinator: AppCoordinator
    @State private var transcription: TextDocument = TextDocument()
    @State private var isTranscribing = false
    @State private var isLoadingModel = false
    @State private var engine: TranscriptionEngine?
    @State private var translator = TranscriptTranslator()
    @State private var showsTranslation = false
    @State private var needsDownload = false
    @State private var downloadProgress: Double?
    @State private var downloadTask: Task<Void, Never>?
    @State private var currentFileName: String?
    @State private var errorMessage: String?
    @State private var isDraggingOver = false
    @State private var selectedLanguage: TranscriptionLanguage = .autoDetect
    @State private var selectedModel: ModelInfo?
    @State private var isSaveHovered = false
    @State private var isCancelHovered = false
    @State private var recordingTask: Task<Void, Never>?
    @State private var transcriptionTask: Task<Void, Never>?

    private var isRecording: Bool { recorder.isRecording || systemCapture.isCapturing }
    private var isBusy: Bool { isTranscribing || isLoadingModel || downloadTask != nil }

    var body: some View {
        VStack(spacing: 20) {
            LanguageModelToolbar(
                selectedLanguage: $selectedLanguage,
                selectedModel: $selectedModel,
                onSetDefaultModel: { ModelManager.shared.setDefaultModel($0) },
                availableSources: availableSources,
                selectedSource: $audioSource,
                isRecording: isRecording,
                isTranscribing: isBusy
            )

            if needsDownload, let selectedModel {
                let missing = ModelManager.shared.missingFiles(for: selectedModel)
                ModelDownloadView(
                    names: missing.names,
                    bytes: missing.bytes,
                    folderPath: ModelManager.shared.modelsFolderPath ?? "",
                    progress: downloadProgress,
                    onDownload: downloadModel,
                    onCancel: { downloadTask?.cancel() },
                    onChangeFolder: selectModelsFolder
                )
            }

            AudioDropZone(isDraggingOver: $isDraggingOver, onFileDropped: handleDroppedFile)
            
            Divider()
                .frame(width: 200)
            
            RecordingControls(
                isRecording: isRecording,
                isTranscribing: isBusy,
                onToggle: toggleRecording
            )

            if let errorMessage {
                Text(errorMessage)
                    .foregroundStyle(.red)
                    .font(.callout)
            }

            if isLoadingModel {
                HStack {
                    ProgressView()
                    Text("Loading model… The first time can take a few minutes.")
                }
            }

            if isTranscribing {
                HStack {
                    ProgressView()
                    if let fileName = currentFileName {
                        Text("Transcribing \(fileName)...")
                    } else {
                        Text("Transcribing...")
                    }
                }
            }
            
            Spacer()

            TranscriptionOutputView(
                transcription: $transcription.text,
                translator: translator,
                showsTranslation: $showsTranslation,
                canEdit: !isBusy && recordingTask == nil,
                canTranslate: engine != nil && !isBusy && recordingTask == nil,
                onTranslate: translate
            )
        }
        .onChange(of: transcription.text) {
            translator.reset() // a translation of the previous text is stale
        }
        .onChange(of: translator.text) { _, newText in
            showsTranslation = !newText.isEmpty
        }
        .padding()
        .frame(minWidth: 500, minHeight: 550)
        .onAppear(perform: loadModels)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
            ModelManager.shared.stopAccessingFolder()
        }
        .onChange(of: coordinator.shouldOpenFilePicker) { _, newValue in
            if newValue {
                coordinator.shouldOpenFilePicker = false
                browseFiles()
            }
        }
        .onChange(of: coordinator.shouldStartRecording) { _, newValue in
            if newValue {
                coordinator.shouldStartRecording = false
                toggleRecording()
            }
        }
        .onChange(of: coordinator.shouldReloadModel) { _, newValue in
            if newValue {
                coordinator.shouldReloadModel = false
                reloadCurrentModel()
            }
        }
        .onChange(of: coordinator.shouldSelectModelsFolder) { _, newValue in
            if newValue {
                coordinator.shouldSelectModelsFolder = false
                selectModelsFolder()
            }
        }
        .onChange(of: coordinator.shouldSaveTextToFile) { _, newValue in
            if newValue {
                coordinator.shouldSaveTextToFile = false
                saveText()
            }   
        }
        .onChange(of: selectedModel) { _, newModel in
            if let newModel { loadModel(newModel) }
        }

        Divider()

        HStack(spacing: 8) {
            if isTranscribing && currentFileName != nil {
                Button("Cancel", action: cancelTranscription)
                    .frame(width: 80, height: 40)
                    .buttonStyle(.borderless)
                    .foregroundStyle(isCancelHovered ? Color.red : Color.white)
                    .background(isCancelHovered ? Color.red.opacity(0.1) : Color.clear)
                    .clipShape(.rect(cornerRadius: 8))
                    .onHover { isCancelHovered = $0 }
            }
            Button("Save Transcription", action: saveText)
                .frame(width: 100, height: 40)
                .buttonStyle(.borderless)
                .foregroundStyle(isSaveHovered ? Color.blue : Color.white)
                .background(isSaveHovered ? Color.blue.opacity(0.1) : Color.clear)
                .clipShape(.rect(cornerRadius: 8))
                .onHover { isSaveHovered = $0 }
        }
        
    }

    
    private func cancelTranscription() {
        transcriptionTask?.cancel()
        transcriptionTask = nil
    }

    private func translate(to target: TranslationLanguage) {
        guard let engine, let modelURL = ModelManager.shared.url(for: .translateGemma) else { return }
        translator.translate(transcription.text, from: engine, to: target, modelURL: modelURL)
    }

    /// Saves the text on screen: the transcription or its translation.
    private func saveText() {
        let text = showsTranslation ? translator.text : transcription.text
        guard !text.isEmpty else { return }
        let savePanel = NSSavePanel()
        savePanel.title = "Save Transcription"
        savePanel.message = "Choose a location to save the transcription."
        savePanel.prompt = "Save"
        savePanel.nameFieldLabel = "File name:"
        savePanel.canCreateDirectories = true
        savePanel.isExtensionHidden = false
        savePanel.allowedContentTypes = [.plainText]
        let fileName = "\(currentFileName ?? "")_\(Date.now.timeIntervalSince1970)"
        savePanel.nameFieldStringValue = "\(fileName).txt"
        let resp = savePanel.runModal()
        if resp == .OK, let url = savePanel.url {
            do {
                try text.write(to: url, atomically: true, encoding: .utf8)
            } catch {
                let alert = NSAlert(error: error)
                alert.runModal()
            }
        }
    }

 private func loadModels() {
        ModelManager.shared.resolveBookmark()

        let devices = AudioSource.enumerateInputDevices()
        availableSources = [.systemAudio] + devices

        guard ModelManager.shared.isModelsFolderConfigured else {
            selectModelsFolder()
            return
        }

        let model = selectedModel ?? ModelManager.shared.getDefaultModel()
        if model == selectedModel {
            loadModel(model)
        } else {
            selectedModel = model // onChange loads it
        }
    }

    func selectModelsFolder() {
        guard !isBusy, !isRecording else { return }
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true
        panel.message = "Choose where to save the transcription models"
        panel.prompt = "Select"

        if panel.runModal() == .OK, let url = panel.url {
            ModelManager.shared.saveFolderBookmark(url: url)
            loadModels()
        } else if !ModelManager.shared.isModelsFolderConfigured {
            errorMessage = "Please select a models folder to continue"
        }
    }

    private func loadModel(_ model: ModelInfo) {
        guard !isBusy, recordingTask == nil else { return }

        engine = nil
        errorMessage = nil
        needsDownload = !ModelManager.shared.isDownloaded(model)
        guard !needsDownload,
              let directory = ModelManager.shared.directory(for: model),
              let whisperModel = ModelManager.shared.url(for: .whisper) else { return }

        isLoadingModel = true
        Task {
            do {
                engine = try await TranscriptionEngine(
                    model: model.cohereModel,
                    directory: directory,
                    whisperModel: whisperModel
                )
            } catch let error as WhisperError {
                errorMessage = error.localizedDescription
            } catch {
                errorMessage = "Failed to load \(model.name): \(error.localizedDescription)"
                ModelManager.shared.invalidate(model)
                needsDownload = true // downloading again replaces missing or damaged files
            }
            isLoadingModel = false
        }
    }

    private func reloadCurrentModel() {
        if let selectedModel { loadModel(selectedModel) }
    }

    private func downloadModel() {
        guard downloadTask == nil, let model = selectedModel else { return }
        errorMessage = nil
        downloadProgress = 0

        downloadTask = Task {
            var failure: (any Error)?
            do {
                try await ModelManager.shared.download(model) { fraction in
                    Task { @MainActor in
                        // Updates can arrive out of order, or after the download has ended.
                        if let current = downloadProgress { downloadProgress = max(current, fraction) }
                    }
                }
            } catch {
                failure = error
            }

            downloadTask = nil
            downloadProgress = nil
            if let failure {
                if !Task.isCancelled { errorMessage = "Download failed: \(failure.localizedDescription)" }
            } else {
                loadModel(model)
            }
        }
    }

    private func toggleRecording() {
        if isRecording {
            stopCapture() // `record` transcribes what is left
            return
        }

        guard !isBusy, recordingTask == nil else { return }
        guard let engine else {
            errorMessage = "Please download a model first."
            return
        }

        transcription.text = ""
        translator.reset()
        errorMessage = nil
        currentFileName = nil
        recordingTask = Task {
            await record(with: engine)
            recordingTask = nil
        }
    }

    private func stopCapture() {
        isTranscribing = true
        recorder.stopRecording()
        if systemCapture.isCapturing { systemCapture.stopCapturing() }
    }

    /// Captures and transcribes until the user stops recording, one block at a time.
    private func record(with engine: TranscriptionEngine) async {
        do {
            await engine.start()
            let drain: () -> [Float]
            switch audioSource {
            case .systemAudio:
                try await systemCapture.startCapturing()
                drain = systemCapture.drainSamples
            case .inputDevice(let uid, _):
                try await recorder.startRecording(deviceUID: uid)
                drain = recorder.drainSamples
            }

            while isRecording {
                try await Task.sleep(for: .seconds(1))
                let text = try await engine.process(drain(), language: selectedLanguage.whisperCode)
                if text != transcription.text { transcription.text = text }
            }

            _ = try await engine.process(drain(), language: selectedLanguage.whisperCode)
            transcription.text = try await engine.finish(language: selectedLanguage.whisperCode)
            if transcription.text.isEmpty { errorMessage = "No speech detected." }
        } catch {
            stopCapture()
            errorMessage = error.localizedDescription
        }
        isTranscribing = false
    }

    func browseFiles() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.allowedContentTypes = [.audio]

        if panel.runModal() == .OK, let url = panel.url {
            handleDroppedFile(url: url)
        }
    }

    private func handleDroppedFile(url: URL) {
        guard !isBusy, recordingTask == nil else { return }
        guard let engine else {
            errorMessage = "Please download a model first."
            return
        }

        guard AudioFileReader.isSupported(url: url) else {
            errorMessage = "Unsupported file format. Please use WAV, MP3, M4A, FLAC, or AAC."
            return
        }

        transcription.text = ""
        translator.reset()
        errorMessage = nil
        currentFileName = url.deletingPathExtension().lastPathComponent
        isTranscribing = true

        let language = selectedLanguage.whisperCode

        transcriptionTask = Task.detached(priority: .userInitiated) {
            do {
                await engine.start()
                try await AudioFileReader.loadAudioInChunks(from: url) { chunk in
                    let text = try await engine.process(chunk, language: language)
                    await MainActor.run {
                        self.transcription.text = text
                    }
                }

                let fullText = try await engine.finish(language: language)
                await MainActor.run {
                    self.transcription.text = fullText
                    if fullText.isEmpty { self.errorMessage = "No speech detected." }
                    self.isTranscribing = false
                    self.transcriptionTask = nil
                }
            } catch is CancellationError {
                await MainActor.run {
                    self.isTranscribing = false
                    self.transcriptionTask = nil
                }
            } catch {
                await MainActor.run {
                    self.errorMessage = error.localizedDescription
                    self.isTranscribing = false
                    self.transcriptionTask = nil
                }
            }
        }
    }
}
