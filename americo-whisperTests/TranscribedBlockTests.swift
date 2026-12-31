//
//  TranscribedBlockTests.swift
//  americo-whisperTests
//
//  Created by Americo Cot on 31/12/26.
//

import XCTest

final class TranscribedBlockTests: XCTestCase {
    private let sut: [TranscribedBlock] = [
        .init(text: "Hola a tods.", language: "es"),
        .init(text: "Bonjour.", language: "fr"),
    ]

    private func edited(_ text: String) -> [String] {
        TranscribedBlock.blocks(sut, editedInto: text).map { "\($0.language): \($0.text)" }
    }

    func test_blocks_unchangedText_keepsBlocks() {
        XCTAssertEqual(edited(TranscribedBlock.joined(sut)), ["es: Hola a tods.", "fr: Bonjour."])
    }

    func test_blocks_correctionsInBothBlocks_keepLanguages() {
        XCTAssertEqual(edited("Hola a todos. Bonsoir."), ["es: Hola a todos.", "fr: Bonsoir."])
    }

    func test_blocks_deletedBlock_isDropped() {
        XCTAssertEqual(edited("Hola a tods."), ["es: Hola a tods."])
    }

    func test_blocks_allTextReplaced_isNotLost() {
        XCTAssertEqual(TranscribedBlock.blocks(sut, editedInto: "xyz").map(\.text).joined(), "xyz")
    }
}
