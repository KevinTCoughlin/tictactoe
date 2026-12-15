//
//  PuzzleTapTargetTests.swift
//  tictactoeTests
//
//  Which taps in the puzzle scene reach a button and which reach the board.
//

import XCTest
@testable import tictactoe

final class PuzzleTapTargetTests: XCTestCase {

    private typealias Node = PuzzleTapTarget.Node

    private func label(_ name: String? = nil, alpha: CGFloat = 1, hidden: Bool = false) -> Node {
        Node(name: name, alpha: alpha, isHidden: hidden)
    }

    func testEmptySpaceGoesToTheBoard() {
        XCTAssertEqual(PuzzleTapTarget(nodesUnderTap: []), .board)
    }

    func testVisibleButtonsTakeTheTap() {
        XCTAssertEqual(PuzzleTapTarget(nodesUnderTap: [label("hintButton")]), .hint)
        XCTAssertEqual(PuzzleTapTarget(nodesUnderTap: [label("resetButton")]), .reset)
        XCTAssertEqual(PuzzleTapTarget(nodesUnderTap: [label("nextPuzzleButton", alpha: 0.4)]), .next)
    }

    func testFeedbackOverTheCentreCellLetsTheMoveThrough() {
        // "Try Again" stays on screen for two seconds over the centre cell.
        XCTAssertEqual(PuzzleTapTarget(nodesUnderTap: [label()]), .board)
        // A placed mark or the faded-out feedback label behind it.
        XCTAssertEqual(PuzzleTapTarget(nodesUnderTap: [label(alpha: 0), label()]), .board)
    }

    func testInvisibleButtonsDoNothing() {
        // "Next" waits at alpha 0 between Hint and Reset until the puzzle is
        // solved; Hint and Reset fade out once it is.
        XCTAssertEqual(PuzzleTapTarget(nodesUnderTap: [label("nextPuzzleButton", alpha: 0)]), .board)
        XCTAssertEqual(PuzzleTapTarget(nodesUnderTap: [label("hintButton", alpha: 0)]), .board)
        XCTAssertEqual(PuzzleTapTarget(nodesUnderTap: [label("resetButton", hidden: true)]), .board)
    }

    func testAVisibleButtonUnderAnInvisibleOneStillWorks() {
        let nodes = [label("nextPuzzleButton", alpha: 0), label("resetButton")]
        XCTAssertEqual(PuzzleTapTarget(nodesUnderTap: nodes), .reset)
    }
}
