//
//  TranscriptionOutputView.swift
//  americo-whisper
//
//  Created by Americo Cot on 08/03/26.
//

import SwiftUI

struct TranscriptionOutputView: View {
    @Binding var transcription: String
    let translator: TranscriptTranslator
    @Binding var showsTranslation: Bool
    /// Whether nothing is writing to the transcript.
    let canEdit: Bool
    /// Whether the transcript is finished.
    let canTranslate: Bool
    let onTranslate: (TranslationLanguage) -> Void

    /// Empty means the system font.
    @AppStorage("transcriptFontFamily") private var fontFamily = ""
    @AppStorage("transcriptFontSize") private var fontSize = 13.0

    private var font: Font {
        fontFamily.isEmpty ? .system(size: fontSize) : .custom(fontFamily, size: fontSize)
    }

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
                    FontMenu(family: $fontFamily, size: $fontSize)

                    Menu("Translate to", systemImage: "globe") {
                        ForEach(TranslationLanguage.targets) { target in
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

            Group {
                if canEdit && !showsTranslation {
                    TextEditor(text: $transcription)
                        .font(font)
                        .scrollContentBackground(.hidden)
                        .padding()
                        .accessibilityLabel("Transcription")
                        .overlay(alignment: .topLeading) {
                            if transcription.isEmpty {
                                Text("Transcription will appear here...")
                                    .foregroundStyle(.tertiary)
                                    .padding()
                                    .padding(.leading, 5) // the editor's own text inset
                                    .allowsHitTesting(false)
                            }
                        }
                } else {
                    ScrollView {
                        Text(text.isEmpty ? "Transcription will appear here..." : text)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding()
                            .foregroundStyle(text.isEmpty ? .tertiary : .primary)
                            .textSelection(.enabled)
                            .font(font)
                    }
                }
            }
            .frame(maxHeight: .infinity)
            .background(Color.gray.opacity(0.1))
            .clipShape(.rect(cornerRadius: 8))
            .shadow(radius: 10)
        }
    }
}
