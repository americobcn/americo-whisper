//
//  TranscriptionOutputView.swift
//  americo-whisper
//
//  Created by Americo Cot on 08/03/26.
//

import SwiftUI

struct TranscriptionOutputView: View {
    let transcription: String
    let translator: TranscriptTranslator
    @Binding var showsTranslation: Bool
    /// Whether the transcript is finished.
    let canTranslate: Bool
    let onTranslate: (TranslationLanguage) -> Void
    @State private var targets: [TranslationLanguage] = []

    private var text: String { showsTranslation ? translator.text : transcription }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !transcription.isEmpty {
                HStack {
                    if let target = translator.target, !translator.text.isEmpty {
                        Picker("Text", selection: $showsTranslation) {
                            Text("Transcription").tag(false)
                            Text(target.name).tag(true)
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .fixedSize()
                    } else {
                        Text("Transcription")
                            .font(.headline)
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    if translator.isTranslating {
                        ProgressView()
                            .controlSize(.small)
                        Text("Translating…")
                    }
                    Menu("Translate to", systemImage: "globe") {
                        ForEach(targets) { target in
                            Button(target.name) { onTranslate(target) }
                        }
                    }
                    .fixedSize()
                    .disabled(!canTranslate || translator.isTranslating)
                }
            }

            if let errorMessage = translator.errorMessage {
                Text(errorMessage)
                    .foregroundStyle(.red)
                    .font(.callout)
            }

            ScrollView {
                Text(text.isEmpty ? "Transcription will appear here..." : text)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
                    .foregroundStyle(text.isEmpty ? .tertiary : .primary)
                    .textSelection(.enabled)
                    .font(.body)
            }
            .frame(maxHeight: .infinity)
            .background(Color.gray.opacity(0.1))
            .clipShape(.rect(cornerRadius: 8))
            .shadow(radius: 10)
        }
        .task { targets = await TranslationLanguage.targets() }
    }
}
