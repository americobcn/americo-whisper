//
//  ModelDownloadView.swift
//  americo-whisper
//
//  Created by Americo Cot on 31/12/26.
//

import SwiftUI

struct ModelDownloadView: View {
    /// The models to download and their total size.
    let names: String
    let bytes: Int64
    let folderPath: String
    /// `nil` while nothing is downloading.
    let progress: Double?
    let onDownload: () -> Void
    let onCancel: () -> Void
    let onChangeFolder: () -> Void

    var body: some View {
        VStack(spacing: 8) {
            if let progress {
                ProgressView(value: progress) {
                    Text("Downloading \(names)…")
                } currentValueLabel: {
                    Text(progress, format: .percent.precision(.fractionLength(0)))
                }
                Button("Cancel", action: onCancel)
            } else {
                Text("Not downloaded yet: \(names)")
                Text("It will be saved in \(folderPath)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                HStack {
                    Button("Change Folder…", action: onChangeFolder)
                    Button("Download (\(bytes, format: .byteCount(style: .file)))", action: onDownload)
                        .buttonStyle(.borderedProminent)
                }
            }
        }
        .frame(maxWidth: 400)
    }
}
