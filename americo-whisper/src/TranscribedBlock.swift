//
//  TranscribedBlock.swift
//  americo-whisper
//
//  Created by Americo Cot on 31/12/26.
//

import Foundation

/// The transcript of one stretch of speech in a single language.
nonisolated struct TranscribedBlock {
    let text: String
    /// Whisper's code for the language, such as "ca".
    let language: String

    /// The whole transcript as one text.
    static func joined(_ blocks: [TranscribedBlock]) -> String {
        blocks.enumerated().reduce(into: "") { text, item in
            text += separator(before: item.offset, in: blocks) + item.element.text
        }
    }

    /// Carries the user's corrections of the joined text back into the blocks, so each part keeps its
    /// language. Inserted text takes the language of what precedes it.
    // shortcut: a character diff, slow if a long transcript is mostly rewritten; diff by words then.
    static func blocks(_ blocks: [TranscribedBlock], editedInto edited: String) -> [TranscribedBlock] {
        guard !blocks.isEmpty else { return [] }
        var characters = blocks.indices.flatMap { index in
            (separator(before: index, in: blocks) + blocks[index].text).map { (value: $0, block: index) }
        }
        for change in Array(edited).difference(from: characters.map(\.value)) {
            switch change {
            case .remove(let offset, _, _):
                characters.remove(at: offset)
            case .insert(let offset, let value, _):
                let block = offset > 0 ? characters[offset - 1].block : characters.first?.block ?? 0
                characters.insert((value, block), at: offset)
            }
        }

        return blocks.indices.compactMap { index in
            let text = String(characters.filter { $0.block == index }.map(\.value))
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return text.isEmpty ? nil : TranscribedBlock(text: text, language: blocks[index].language)
        }
    }

    private static func separator(before index: Int, in blocks: [TranscribedBlock]) -> String {
        index == 0 || ["zh", "ja", "yue"].contains(blocks[index].language) ? "" : " "
    }
}
