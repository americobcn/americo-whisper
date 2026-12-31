//
//  AudioRecorder.swift
//  americo-whisper
//
//  Created by Americo Cot on 22/2/26.
//

@preconcurrency import AVFoundation
import CoreAudio
import os

@MainActor @Observable
class AudioRecorder: NSObject {
    var isRecording = false

    private var audioEngine: AVAudioEngine?
    private let audioBuffer = OSAllocatedUnfairLock<[Float]>(initialState: [])
    private let targetFormat = AVAudioFormat(
        commonFormat: .pcmFormatFloat32,
        sampleRate: 16000,
        channels: 1,
        interleaved: false
    )!

    func startRecording(deviceUID: String? = nil) async throws {
        let granted = await AVCaptureDevice.requestAccess(for: .audio)
        guard granted else { throw RecordingError.microphoneAccessDenied }
        audioBuffer.withLock { $0 = [] }
        try setupAudioEngine(deviceUID: deviceUID)
    }

    private func setupAudioEngine(deviceUID: String? = nil) throws {
        let engine = AVAudioEngine()
        audioEngine = engine

        if let uid = deviceUID {
            setInputDevice(uid: uid, on: engine)
        }

        let inputNode = engine.inputNode
        let hwFormat = inputNode.outputFormat(forBus: 0)

        guard let converter = AVAudioConverter(from: hwFormat, to: targetFormat) else {
            throw RecordingError.unsupportedInputFormat
        }

        let targetFmt = self.targetFormat
        let audioBuffer = self.audioBuffer

        inputNode.installTap(onBus: 0, bufferSize: 4096, format: hwFormat) { @Sendable buffer, _ in
            let frameCapacity = AVAudioFrameCount(
                Double(buffer.frameLength) * targetFmt.sampleRate / hwFormat.sampleRate
            ) + 256

            guard let outputBuffer = AVAudioPCMBuffer(
                pcmFormat: targetFmt,
                frameCapacity: frameCapacity
            ) else { return }

            var error: NSError?
            var hasProvided = false
            converter.convert(to: outputBuffer, error: &error) { _, outStatus in
                if hasProvided {
                    outStatus.pointee = .noDataNow
                    return nil
                }
                hasProvided = true
                outStatus.pointee = .haveData
                return buffer
            }

            guard let channelData = outputBuffer.floatChannelData,
                  outputBuffer.frameLength > 0 else { return }
            let samples = Array(UnsafeBufferPointer(start: channelData[0], count: Int(outputBuffer.frameLength)))
            audioBuffer.withLock { $0.append(contentsOf: samples) }
        }

        engine.prepare()

        try engine.start()
        isRecording = true
    }

    private func setInputDevice(uid: String, on engine: AVAudioEngine) {
        var cfUID = uid as CFString
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDeviceForUID,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var deviceID = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        withUnsafeMutablePointer(to: &cfUID) { cfUIDPtr in
            _ = AudioObjectGetPropertyData(
                AudioObjectID(kAudioObjectSystemObject),
                &address, UInt32(MemoryLayout<CFString>.size), cfUIDPtr,
                &size, &deviceID
            )
        }
        guard deviceID != 0, let audioUnit = engine.inputNode.audioUnit else { return }
        AudioUnitSetProperty(
            audioUnit,
            kAudioOutputUnitProperty_CurrentDevice,
            kAudioUnitScope_Global, 0,
            &deviceID, UInt32(MemoryLayout<AudioDeviceID>.size)
        )
    }

    func drainSamples() -> [Float] {
        audioBuffer.withLock { buf in
            defer { buf = [] }
            return buf
        }
    }

    /// Samples captured so far stay available through `drainSamples()`.
    func stopRecording() {
        audioEngine?.inputNode.removeTap(onBus: 0)
        audioEngine?.stop()
        audioEngine = nil
        isRecording = false
    }

    enum RecordingError: LocalizedError {
        case microphoneAccessDenied
        case unsupportedInputFormat

        var errorDescription: String? {
            switch self {
            case .microphoneAccessDenied:
                "Microphone access denied. Allow it in System Settings > Privacy & Security > Microphone."
            case .unsupportedInputFormat:
                "The selected microphone's audio format is not supported."
            }
        }
    }
}
