//
//  FontMenu.swift
//  americo-whisper
//
//  Created by Americo Cot on 31/12/26.
//

import AppKit
import SwiftUI

/// Chooses the typeface and size of the transcript.
struct FontMenu: View {
    @Binding var family: String
    @Binding var size: Double

    var body: some View {
        Menu("Font", systemImage: "textformat.size") {
            Picker("Typeface", selection: $family) {
                Text("System").tag("")
                ForEach(NSFontManager.shared.availableFontFamilies, id: \.self) { family in
                    Text(family).tag(family)
                }
            }
            Picker("Size", selection: $size) {
                ForEach([11.0, 13, 15, 18, 24, 30, 36], id: \.self) { size in
                    Text("\(Int(size)) pt").tag(size)
                }
            }
        }
        .fixedSize()
    }
}
