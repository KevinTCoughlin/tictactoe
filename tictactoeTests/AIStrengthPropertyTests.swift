//
//  AIStrengthPropertyTests.swift
//  tictactoeTests
//
//  Exhaustive checks of the offline AI's tactics and of its difficulty
//  ladder, and randomized checks of turn order, over every position that can
//  occur in a game. The oracle (`OraclePosition`) lives in
//  GameRulesPropertyTests.swift.
//

import XCTest
@testable import tictactoe

final class AIStrengthPropertyTests: XCTestCase {

    private static let strengths: [(name: String, strength: TicTacToeSolver.Strength)] = [
        ("easy", .casual),
        ("medium", .strong(blunderChance: 0.2)),
        ("hard", .perfect)
    ]

    /// Replays the oracle's moves on a `GameBoard`.
    @MainActor
    private func board(for position: OraclePosition) -> GameBoard? {
        var board = GameBoard()
        for move in position.moves where !board.makeMove(at: move) {
            return nil
        }
        return board
    }

    /// Cells where `player` would complete a line at once.
    private func winningCells(for player: Player, in position: OraclePosition) -> Set<Int> {
        Set(position.empty.filter { cell in
            var next = position
            next.cells[cell] = player
            return next.winner == player
        })
    }

    // MARK: - Tactics

    /// On every open position each difficulty takes a win when it has one,
    /// and otherwise blocks the opponent's winning cell.
    @MainActor
    func testEveryDifficultyTakesAWinAndBlocksALoss() {
        var generator = SeededGenerator(seed: 0xB10C)
        var wins = 0, blocks = 0, doubleThreats = 0
        for position in OraclePosition.allReachable() where !position.isOver {
            guard let board = board(for: position) else { return XCTFail("unreachable \(position.cells)") }
            let mover = position.toMove
            let ownWins = winningCells(for: mover, in: position)
            let threats = winningCells(for: mover.opponent, in: position)
            if !ownWins.isEmpty {
                wins += 1
            } else if !threats.isEmpty {
                blocks += 1
                if threats.count > 1 { doubleThreats += 1 }
            }
            for (name, strength) in Self.strengths {
                for _ in 0..<8 {
                    guard let move = TicTacToeSolver.move(for: board, strength: strength, using: &generator) else {
                        return XCTFail("\(name) found no move on \(board)")
                    }
                    if !ownWins.isEmpty {
                        XCTAssertTrue(ownWins.contains(move), "\(name) missed a win at \(ownWins.sorted()) on \(board), played \(move)")
                    } else if !threats.isEmpty {
                        XCTAssertTrue(threats.contains(move), "\(name) did not block \(threats.sorted()) on \(board), played \(move)")
                    }
                }
            }
        }
        // Sanity: the loop met plenty of each case.
        XCTAssertGreaterThan(wins, 1_000)
        XCTAssertGreaterThan(blocks, 500)
        XCTAssertGreaterThan(doubleThreats, 50)
    }

    // MARK: - Difficulty ladder

    /// Every move a strength can choose on `board`. The perfect moves come
    /// from the solver (checked in GameRulesPropertyTests); the casual ones
    /// are found by sampling: the heuristic picks uniformly among at most nine
    /// cells, so 200 draws miss one with probability below 1e-9. The medium
    /// AI plays one or the other (see `testMediumMixesPerfectAndCasualMoves`).
    @MainActor
    private func support(
        of strength: TicTacToeSolver.Strength,
        on board: GameBoard,
        using generator: inout SeededGenerator
    ) -> Set<Int> {
        switch strength {
        case .perfect:
            return Set(TicTacToeSolver.optimalMoves(for: board))
        case .strong:
            return support(of: .casual, on: board, using: &generator)
                .union(TicTacToeSolver.optimalMoves(for: board))
        case .casual:
            var moves: Set<Int> = []
            for _ in 0..<200 {
                if let move = TicTacToeSolver.move(for: board, strength: .casual, using: &generator) {
                    moves.insert(move)
                }
            }
            return moves
        }
    }

    /// Whether a human playing `human` can force a win, and whether any line
    /// wins at all, against an AI that may play any move in its support.
    @MainActor
    private func reach(
        human: Player,
        strength: TicTacToeSolver.Strength
    ) -> (forced: Bool, possible: Bool) {
        var generator = SeededGenerator(seed: 0x1ADD)
        var supports: [OraclePosition: Set<Int>] = [:]
        var forcedMemo: [OraclePosition: Bool] = [:]
        var possibleMemo: [OraclePosition: Bool] = [:]

        func aiMoves(_ position: OraclePosition) -> Set<Int> {
            if let known = supports[position] { return known }
            guard let board = board(for: position) else {
                XCTFail("unreachable \(position.cells)")
                return []
            }
            let moves = support(of: strength, on: board, using: &generator)
            XCTAssertFalse(moves.isEmpty)
            supports[position] = moves
            return moves
        }

        // AND-OR search: the human picks a move, the AI may answer with any move.
        func forced(_ position: OraclePosition) -> Bool {
            if let known = forcedMemo[position] { return known }
            let result: Bool
            if position.isOver {
                result = position.winner == human
            } else if position.toMove == human {
                result = position.empty.contains { forced(position.playing($0)) }
            } else {
                result = aiMoves(position).allSatisfy { forced(position.playing($0)) }
            }
            forcedMemo[position] = result
            return result
        }

        // OR-OR search: some human line and some AI choice end in a human win.
        func possible(_ position: OraclePosition) -> Bool {
            if let known = possibleMemo[position] { return known }
            let result: Bool
            if position.isOver {
                result = position.winner == human
            } else if position.toMove == human {
                result = position.empty.contains { possible(position.playing($0)) }
            } else {
                result = aiMoves(position).contains { possible(position.playing($0)) }
            }
            possibleMemo[position] = result
            return result
        }

        return (forced(OraclePosition()), possible(OraclePosition()))
    }

    /// Easy can be beaten by force, medium can be beaten but not by force,
    /// and hard can never be beaten, from either side of the board.
    @MainActor
    func testDifficultiesAreStrictlyOrdered() {
        let easyAsO = reach(human: .x, strength: .casual)
        XCTAssertTrue(easyAsO.forced, "a human moving first should be able to force a win against easy")

        for human in [Player.x, Player.o] {
            let medium = reach(human: human, strength: .strong(blunderChance: 0.2))
            XCTAssertTrue(medium.possible, "medium never blunders a game to \(human.symbol)")
            XCTAssertFalse(medium.forced, "medium can be beaten by force as \(human.symbol)")

            let hard = reach(human: human, strength: .perfect)
            XCTAssertFalse(hard.possible, "hard lost a game to \(human.symbol)")
        }
    }

    /// The medium AI's moves are always either a perfect move or the casual
    /// heuristic's move, and it sometimes plays each kind.
    @MainActor
    func testMediumMixesPerfectAndCasualMoves() {
        var generator = SeededGenerator(seed: 0x3D1)
        var casualOnly = 0, optimalOnly = 0
        for position in OraclePosition.allReachable() where !position.isOver {
            guard let board = board(for: position) else { return XCTFail("unreachable") }
            let optimal = Set(TicTacToeSolver.optimalMoves(for: board))
            let casual = support(of: .casual, on: board, using: &generator)
            for _ in 0..<20 {
                guard let move = TicTacToeSolver.move(
                    for: board,
                    strength: .strong(blunderChance: 0.2),
                    using: &generator
                ) else { return XCTFail("no move on \(board)") }
                XCTAssertTrue(optimal.contains(move) || casual.contains(move), "\(board) medium played \(move)")
                if casual.contains(move) && !optimal.contains(move) { casualOnly += 1 }
                if optimal.contains(move) && !casual.contains(move) { optimalOnly += 1 }
            }
        }
        XCTAssertGreaterThan(casualOnly, 0, "medium never blundered")
        XCTAssertGreaterThan(optimalOnly, casualOnly, "medium blundered more often than it played well")
    }

    // MARK: - Turn order

    /// Random taps, legal and illegal, on random games: X always moves first,
    /// turns alternate after every legal move, an illegal move changes
    /// nothing, and a reset starts again with X.
    @MainActor
    func testTurnsAlternateAndIllegalMovesChangeNothing() {
        var generator = SeededGenerator(seed: 0x7084)
        for _ in 0..<5_000 {
            var board = GameBoard()
            var model = OraclePosition()
            XCTAssertEqual(board.currentPlayer, .x)
            for _ in 0..<Int.random(in: 1...30, using: &generator) {
                let cell = Int.random(in: -2...10, using: &generator)
                let legal = (0..<9).contains(cell) && model.cells[cell] == nil && !model.isOver
                let before = board
                let mover = board.currentPlayer
                XCTAssertEqual(board.makeMove(at: cell), legal, "\(before) cell \(cell)")
                if legal {
                    model = model.playing(cell)
                    XCTAssertEqual(board.player(at: cell), mover)
                    XCTAssertEqual(board.lastPlayer, mover)
                    XCTAssertEqual(board.currentPlayer, mover.opponent)
                } else {
                    XCTAssertTrue(board.hasSamePosition(as: before))
                    XCTAssertEqual(board.lastPlayer, before.lastPlayer)
                }
                let xCount = model.cells.filter { $0 == .x }.count
                let oCount = model.cells.filter { $0 == .o }.count
                XCTAssertTrue(xCount == oCount || xCount == oCount + 1)
                XCTAssertEqual(board.currentPlayer, xCount == oCount ? .x : .o)
                XCTAssertEqual(board.winner, model.winner)
            }
            board.reset()
            XCTAssertTrue(board.hasSamePosition(as: GameBoard()))
            XCTAssertEqual(board.moveCount, 0)
        }
    }
}
