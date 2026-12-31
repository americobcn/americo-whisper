//
//  TranslationPieceTests.swift
//  americo-whisperTests
//
//  Created by Americo Cot on 31/12/26.
//

import XCTest

final class TranslationPieceTests: XCTestCase {
    func test_pieces_sentenceSplitAcrossBlocks_isRejoined() {
        let sut = TranslationPiece.pieces(from: [
            .init(text: "Hola. Me gusta", source: "es"),
            .init(text: "el café.", source: "es"),
        ])
        XCTAssertEqual(sut, [
            .init(text: "Hola.", source: "es"),
            .init(text: "Me gusta el café.", source: "es"),
        ])
    }

    func test_pieces_severalLanguages_keepsOrderAndSources() {
        let sut = TranslationPiece.pieces(from: [
            .init(text: "Hola.", source: "es"),
            .init(text: "Already done. Twice.", source: nil),
            .init(text: "Bonjour.", source: "fr"),
        ])
        XCTAssertEqual(sut.map(\.source), ["es", nil, "fr"])
        XCTAssertEqual(sut.map(\.text), ["Hola.", "Already done. Twice.", "Bonjour."])
    }
}
