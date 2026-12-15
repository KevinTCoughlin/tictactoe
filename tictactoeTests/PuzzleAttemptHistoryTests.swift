//
//  PuzzleAttemptHistoryTests.swift
//  tictactoeTests
//
//  The saved puzzle attempt history: every attempt is kept across launches,
//  up to a cap, and the oldest are dropped beyond it.
//

import XCTest
@testable import tictactoe

final class PuzzleAttemptHistoryTests: XCTestCase {

    private func makeDefaults() -> UserDefaults {
        let suiteName = "PuzzleAttemptHistoryTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        addTeardownBlock { defaults.removePersistentDomain(forName: suiteName) }
        return defaults
    }

    private func makeAttempts(_ count: Int, from start: Int = 0) -> [PuzzleAttempt] {
        (start..<start + count).map { index in
            var attempt = PuzzleAttempt(
                puzzleId: "puzzle-\(index)",
                userDifficulty: .beginner,
                deviceInfo: "test"
            )
            attempt.recordMove(index % 9)
            attempt.complete(solved: index.isMultiple(of: 2))
            return attempt
        }
    }

    /// The puzzle ids in the history a manager would export.
    @MainActor
    private func exportedPuzzleIds(_ manager: PuzzleManager) throws -> [String] {
        let data = try XCTUnwrap(manager.exportTrainingData())
        return try JSONDecoder().decode([PuzzleAttempt].self, from: data).map(\.puzzleId)
    }

    /// The puzzle ids saved in the defaults.
    private func savedPuzzleIds(_ defaults: UserDefaults) throws -> [String] {
        let data = try XCTUnwrap(defaults.data(forKey: "puzzle_attempt_history"))
        return try JSONDecoder().decode([PuzzleAttempt].self, from: data).map(\.puzzleId)
    }

    @MainActor
    func testAttemptsSurviveRelaunchBelowTheCap() throws {
        let defaults = makeDefaults()
        let manager = PuzzleManager(defaults: defaults)
        let attempts = makeAttempts(3)
        attempts.forEach(manager.recordAttempt)

        let relaunched = PuzzleManager(defaults: defaults)
        XCTAssertEqual(try exportedPuzzleIds(relaunched), attempts.map(\.puzzleId))
    }

    @MainActor
    func testHistoryKeepsTheNewestAttemptsUpToTheCap() throws {
        let cap = PuzzleManager.maxStoredAttempts
        let defaults = makeDefaults()
        let manager = PuzzleManager(defaults: defaults)
        let attempts = makeAttempts(cap + 25)
        attempts.forEach(manager.recordAttempt)

        let newest = Array(attempts.suffix(cap).map(\.puzzleId))
        XCTAssertEqual(try exportedPuzzleIds(manager), newest)
        XCTAssertEqual(try savedPuzzleIds(defaults), newest)
        XCTAssertEqual(try exportedPuzzleIds(PuzzleManager(defaults: defaults)), newest)
    }

    @MainActor
    func testOversizedSavedHistoryIsTrimmedOnLoad() throws {
        // Builds before the cap kept every attempt once they had saved 100.
        let cap = PuzzleManager.maxStoredAttempts
        let defaults = makeDefaults()
        let attempts = makeAttempts(cap + 40)
        defaults.set(try JSONEncoder().encode(attempts), forKey: "puzzle_attempt_history")

        let manager = PuzzleManager(defaults: defaults)
        let newest = Array(attempts.suffix(cap).map(\.puzzleId))
        XCTAssertEqual(try exportedPuzzleIds(manager), newest)
        XCTAssertEqual(try savedPuzzleIds(defaults), newest)

        // The next attempt pushes out the oldest one left.
        let next = makeAttempts(1, from: cap + 40)[0]
        manager.recordAttempt(next)
        XCTAssertEqual(try savedPuzzleIds(defaults), Array(newest.dropFirst()) + [next.puzzleId])
    }

    @MainActor
    func testSmallSavedHistoryLoadsAndGrows() throws {
        let defaults = makeDefaults()
        let saved = makeAttempts(10)
        defaults.set(try JSONEncoder().encode(saved), forKey: "puzzle_attempt_history")

        let manager = PuzzleManager(defaults: defaults)
        XCTAssertEqual(try exportedPuzzleIds(manager), saved.map(\.puzzleId))

        let next = makeAttempts(1, from: 10)[0]
        manager.recordAttempt(next)
        XCTAssertEqual(try savedPuzzleIds(defaults), (saved + [next]).map(\.puzzleId))
    }

    @MainActor
    func testResetClearsTheSavedHistory() throws {
        let defaults = makeDefaults()
        let manager = PuzzleManager(defaults: defaults)
        makeAttempts(5).forEach(manager.recordAttempt)
        manager.resetProgress()

        XCTAssertNil(defaults.data(forKey: "puzzle_attempt_history"))
        XCTAssertEqual(try exportedPuzzleIds(PuzzleManager(defaults: defaults)), [])
    }
}
