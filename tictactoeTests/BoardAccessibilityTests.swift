//
//  BoardAccessibilityTests.swift
//  tictactoeTests
//
//  What VoiceOver says about the board, checked against the on-screen layout
//  and against every reachable position.
//

import CoreGraphics
import XCTest
@testable import tictactoe

final class BoardAccessibilityTests: XCTestCase {

    /// Cell names follow the scene's layout: a cell drawn higher on screen
    /// is in a higher row, and one drawn further right in a column further
    /// right. SpriteKit's y axis points up.
    @MainActor
    func testCellNamesMatchWhereTheCellIsDrawn() {
        let layout = GridLayout(frame: CGRect(x: 0, y: 0, width: 390, height: 844), scaleFactor: 0.85, dimension: 3)
        let rowWords = ["Bottom", "Middle", "Top"]
        let columnWords = ["left", "middle", "right"]
        var names: Set<String> = []
        for index in 0..<9 {
            let name = BoardAccessibility.cellName(index)
            names.insert(name)
            let position = layout.position(for: index)
            // Rank of this cell's y and x among the three distinct values.
            let ys = Set((0..<9).map { layout.position(for: $0).y }).sorted()
            let xs = Set((0..<9).map { layout.position(for: $0).x }).sorted()
            let row = ys.firstIndex(of: position.y)!
            let column = xs.firstIndex(of: position.x)!
            if row == 1 && column == 1 {
                XCTAssertEqual(name, "Center")
            } else {
                XCTAssertTrue(name.hasPrefix(rowWords[row]), "cell \(index) at row \(row) is named \(name)")
                XCTAssertTrue(name.hasSuffix(columnWords[column]), "cell \(index) at column \(column) is named \(name)")
            }
        }
        XCTAssertEqual(names.count, 9, "two cells share a name")

        // The rows the commentary describes, top first, left to right.
        let rows = BoardAccessibility.rowsAsDrawn
        XCTAssertEqual(rows.flatMap { $0 }.sorted(), Array(0..<9))
        for (rowIndex, row) in rows.enumerated() {
            let ys = row.map { layout.position(for: $0).y }
            XCTAssertEqual(Set(ys).count, 1, "row \(row) is not drawn level")
            XCTAssertEqual(row.map { layout.position(for: $0).x }, row.map { layout.position(for: $0).x }.sorted())
            if rowIndex > 0 {
                XCTAssertLessThan(ys[0], layout.position(for: rows[rowIndex - 1][0]).y, "row \(row) is not below the previous one")
            }
            XCTAssertTrue(row.allSatisfy { BoardAccessibility.cellName($0).hasPrefix(["Top", "Middle", "Bottom"][rowIndex]) || $0 == 4 })
        }
        XCTAssertEqual(BoardAccessibility.cellName(-1), "")
        XCTAssertEqual(BoardAccessibility.cellName(9), "")
    }

    /// On every reachable position: each cell's label says what is in it,
    /// a cell is offered as playable exactly when a move there would be
    /// legal, and the announcement after a move names the mover, the cell
    /// and the result or the next player.
    @MainActor
    func testLabelsHintsAndAnnouncementsOnEveryPosition() {
        for position in OraclePosition.allReachable() {
            var board = GameBoard()
            for move in position.moves {
                board.makeMove(at: move)
            }
            for cell in 0..<9 {
                let label = BoardAccessibility.label(forCell: cell, on: board)
                XCTAssertTrue(label.hasPrefix(BoardAccessibility.cellName(cell) + ", "))
                XCTAssertTrue(label.hasSuffix(position.cells[cell]?.symbol ?? "empty"), label)

                var copy = board
                let legal = copy.makeMove(at: cell)
                XCTAssertEqual(BoardAccessibility.isPlayable(cell: cell, on: board, acceptsMoves: true), legal)
                XCTAssertFalse(BoardAccessibility.isPlayable(cell: cell, on: board, acceptsMoves: false))
                if legal {
                    XCTAssertEqual(
                        BoardAccessibility.hint(forCell: cell, on: board, acceptsMoves: true),
                        "Double-tap to place \(position.toMove.symbol)"
                    )
                }
            }

            guard let last = position.moves.last else { continue }
            let mover = position.cells[last]!
            let text = BoardAccessibility.announcement(afterMoveAt: last, by: mover, on: board)
            XCTAssertTrue(text.hasPrefix("\(mover.symbol), \(BoardAccessibility.cellName(last))."), text)
            if let winner = position.winner {
                XCTAssertTrue(text.hasSuffix("\(winner.symbol) wins."), text)
            } else if position.isFull {
                XCTAssertTrue(text.hasSuffix("Draw."), text)
            } else {
                XCTAssertTrue(text.hasSuffix("\(position.toMove.symbol) to move."), text)
            }
        }
    }
}
