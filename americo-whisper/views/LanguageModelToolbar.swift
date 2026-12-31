//
//  LanguageModelToolbar.swift
//  americo-whisper
//
//  Created by Americo Cot on 08/03/26.
//

import SwiftUI

struct LanguageModelToolbar: View {
    @Binding var selectedLanguage: TranscriptionLanguage
    @Binding var selectedModel: ModelInfo?
    let onSetDefaultModel: (ModelInfo) -> Void
    let availableSources: [AudioSource]
    @Binding var selectedSource: AudioSource
    let isRecording: Bool
    let isTranscribing: Bool

    var body: some View {
        HStack(spacing: 30) {
            LanguageSectionView(selectedLanguage: $selectedLanguage)
            ModelSectionView(selectedModel: $selectedModel, onSetDefaultModel: onSetDefaultModel)
                .disabled(isRecording || isTranscribing)
            SourceSectionView(availableSources: availableSources, selectedSource: $selectedSource, isRecording: isRecording, isTranscribing: isTranscribing)
        }
    }
}
