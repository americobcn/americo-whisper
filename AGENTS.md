# AGENTS.md

This file provides guidance to AI agents when working with code in this repository.

## Project Overview

macOS SwiftUI app that transcribes audio on device with two engines: Cohere Transcribe 2 (Core ML, through the FluidAudio Swift package) for its 14 languages, and Whisper (whisper.cpp) for all others. Supports live microphone recording, system audio capture, and audio file loading, with language selection or auto-detect, model download, and translation of the finished transcript with TranslateGemma 4B (llama.cpp).

- **Target**: macOS 15.6+, Xcode 26.2+, Swift 5.0+
- **Bundle ID**: `com.americobcn.americo-whisper`

## Required Skills

Always load these skills before writing code in this project:

- **swiftui-pro** — for all SwiftUI code
- **swift-concurrency-pro** — for all async/await, actors, `@MainActor`, and `Sendable` work

## Build Commands

```bash
# Build (Debug)
xcodebuild -project americo-whisper.xcodeproj -scheme americo-whisper -configuration Debug build

# Build (Release)
xcodebuild -project americo-whisper.xcodeproj -scheme americo-whisper -configuration Release build

# Static analysis
xcodebuild -project americo-whisper.xcodeproj -scheme americo-whisper analyze

# SwiftLint (if installed)
swiftlint lint
```

## Test Commands

```bash
# Run all tests
xcodebuild -project americo-whisper.xcodeproj -scheme americo-whisper -destination 'platform=macOS' test

# Run a single test class
xcodebuild -project americo-whisper.xcodeproj -scheme americo-whisper -destination 'platform=macOS' -only-testing:americo-whisperTests/TestClassName test

# Run a single test method
xcodebuild -project americo-whisper.xcodeproj -scheme americo-whisper -destination 'platform=macOS' -only-testing:americo-whisperTests/TestClassName/testMethodName test
```

## Architecture

### Source Layout

```
americo-whisper/
├── src/          # Non-view logic (models, state, audio)
└── views/        # SwiftUI views
```

### Data Flow

1. User selects an `AudioSource` (mic input device or system audio) or loads a file
2. **Mic/device**: `AudioRecorder` uses `AVAudioEngine`; **system audio**: `SystemAudioCapture` uses `ScreenCaptureKit`; **file**: `AudioFileReader`
3. All paths produce `[Float]` samples at 16kHz mono
4. Samples go to `TranscriptionEngine`, which cuts them into blocks with `SpeechChunker`, detects each block's language with Whisper (unless the user chose one), and transcribes it with Cohere or Whisper
5. The full text so far is returned as `String` and displayed in `ContentView`
6. When the user picks a target language, `TranscriptTranslator` translates the engine's `blocks`

### Key Components

- **`TranscriptionEngine.swift`** — `actor` that owns both loaded models and the current recording's text and word timings (`words`, absolute times). The only caller of either model. Call `start()`, `process(_:language:)` with contiguous 16 kHz blocks, then `finish(language:)`; await each call before the next. It skips silent blocks and splits and retries a block that ran out of output tokens or has speech without words.
- **`SpeechChunker.swift`** — Cuts the stream into blocks of 8–20 s at the quietest point and keeps each block's offset. Do not lengthen the blocks: with several languages in one 35 s window the model silently skips whole sentences.
- **`WhisperState.swift`** — Wraps the whisper.cpp context: language detection and transcription. Not thread-safe; only `TranscriptionEngine` uses it.
- **`ModelFile.swift`** — The single-file models, Whisper (large-v3, about 3.1 GB, plus an optional `ggml-large-v3-encoder.mlmodelc` next to it, which whisper.cpp uses for the encoder and the app does not download) and TranslateGemma 4B IT (Q4_K_M GGUF, about 2.5 GB), and their resumable download. Do not swap Whisper for "small", which mistakes Catalan and Galician for Spanish.
- **`Packages/GemmaTranslator`** — Local package with the `actor` that runs TranslateGemma on llama.cpp. Builds the model's chat template by hand, tokenizes the transcript without control tokens, and splits text that is too long.
- **`TranscriptTranslator.swift`** — `@Observable` class that translates a finished transcript sentence by sentence with `GemmaTranslator`, which loads on the first translation.
- **`AudioRecorder.swift`** — `@MainActor @Observable` class using `AVAudioEngine` for live mic/device capture. The audio thread writes 16kHz mono samples to a locked buffer; read them with `drainSamples()`.
- **`SystemAudioCapture.swift`** — `@MainActor @Observable` class using `ScreenCaptureKit` to capture system audio. Requires Screen Recording permission. Uses a locked buffer, read with `drainSamples()`, for access from the SCStream callback thread. Also registers a no-op screen output to silence internal SCStream errors.
- **`AudioSource.swift`** — `enum AudioSource` unifying `.systemAudio` and `.inputDevice(uid:name:)`. Used to drive input source selection in the UI; `enumerateInputDevices()` queries `AVCaptureDevice`.
- **`AudioFileReader.swift`** — Static utilities for loading and converting audio files to 16kHz mono Float32. `loadAudioInChunks` is the primary path for file transcription (streams 30s chunks); `readAudioFile` loads the whole file at once.
- **`ModelManager.swift`** — Singleton; downloads models into a user-selected folder (resumable, marked with `.download-complete` when finished), and persists the folder via security-scoped bookmark and the default model in `UserDefaults`.
- **`ModelInfo.swift`** — `enum` of the two models on offer: 2.0 (about 4.3 GB) and 2.0 Nano (about 0.5 GB).
- **`TranscriptionLanguage.swift`** — Whisper's languages, which include Cohere's 14, plus auto-detect.
- **`TranslationLanguage.swift`** — The languages offered as translation targets.
- **`AppCoordinator.swift`** — `@Observable` signal object; holds Bool trigger flags (`shouldOpenFilePicker`, `shouldStartRecording`, etc.) that `ContentView` observes via `onChange` to bridge menu commands to view actions.

### whisper.framework

Prebuilt whisper.cpp, checked into the repo and embedded in the app. `WhisperState` sets `GGML_METAL_NO_RESIDENCY`; without it the app crashes when it quits with a model loaded.

### llama.swift

The official llama.cpp XCFramework, pinned to an exact version by `Packages/GemmaTranslator`. It carries its own ggml, with headers that clash with those of `whisper.framework`, so only that package imports it, with `internal import`; `TranslationModelTests` runs both in one process, so run it after updating either.

### FluidAudio

Added with Swift Package Manager, pinned to an exact version because its Cohere support is marked beta. Re-check transcripts of mixed-language audio before updating it. It provides the log-Mel front end (vDSP), Core ML inference (`CoherePipeline`), word timings, and the Hugging Face downloader (`ModelHub`).

Models run on the CPU and Neural Engine, and word timings on the GPU. The first load compiles for the Neural Engine and can take minutes. Weights are never bundled in the app.

## Code Style

### File Header

```swift
//
//  FileName.swift
//  americo-whisper
//
//  Created by Americo Cot on DD/MM/YY.
//
```

### Imports

Apple frameworks first, alphabetically, one per line.

### Concurrency

Prefer Swift Concurrency (`async/await`, `@MainActor`, `Task`) over `DispatchQueue`. Audio APIs may still require `DispatchQueue` for AVAudioEngine callbacks.

- Use `Task.detached(priority: .userInitiated)` for transcription work
- Use `await MainActor.run {}` for UI updates from background tasks
- Use `[weak self]` in closures; clean up resources in `deinit`

### SwiftUI State

- `@StateObject` for view-owned `ObservableObject` instances
- `@Observable` + `@Bindable` for newer coordinator-style classes
- `@Published` on all `ObservableObject` properties that drive UI

### Menu Commands (defined in `americo_whisperApp.swift`)

| Action               | Shortcut |
| -------------------- | -------- |
| Open Audio File      | ⌘O       |
| Select Models Folder | ⌘⇧O      |
| Start/Stop Recording | ⌘R       |
| Reload Model         | ⌘⇧M      |

## Testing Conventions

- Test files: `americo-whisperTests/`
- The test target has no host app; to test another source file, add it to the `americo-whisperTests` target membership
- Class naming: `ClassNameTests`
- Method naming: `test_methodName_condition_expectedResult`
- Use `XCTest`; set up `sut` in `setUp()`, nil in `tearDown()`
