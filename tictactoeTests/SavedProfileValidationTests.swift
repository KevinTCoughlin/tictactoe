//
//  SavedProfileValidationTests.swift
//  tictactoeTests
//
//  Saved profiles that decode but could not have come from the app, found by
//  fuzzing the profile and attempt-history loaders, and the solver's choice
//  in a lost position.
//

import XCTest
@testable import tictactoe

final class SavedProfileValidationTests: XCTestCase {

    private let suite = "SavedProfileValidationTests"

    /// A profile as the app saves it after a few solves.
    @MainActor
    private func savedProfileJSON() throws -> String {
        var profile = UserPuzzleProfile()
        let library = PuzzleGenerator()
        let day = PuzzleDay(year: 2026, month: 3, day: 1)
        let puzzle = library.generateDailyPuzzle(for: day)
        profile.recordPuzzleAttempt(puzzle: puzzle, solved: true, timeInSeconds: 4)
        profile.recordDailySolve(of: day, on: day, at: Date(timeIntervalSince1970: 1_772_366_400))
        return try XCTUnwrap(String(bytes: JSONEncoder().encode(profile), encoding: .utf8))
    }

    /// Replaces the integer value of `key` in a flat JSON object.
    private func setting(_ key: String, to value: Int, in json: String) -> String {
        guard let range = json.range(of: "\"\(key)\":-?[0-9]+", options: .regularExpression) else {
            XCTFail("no \(key) in \(json)")
            return json
        }
        return json.replacingCharacters(in: range, with: "\"\(key)\":\(value)")
    }

    /// A count at `Int.max` trapped on the next `+= 1`, crashing the first
    /// puzzle played after launch. Negative counts, a current streak longer
    /// than the longest one and an hour outside the day are equally damaged.
    /// Each now loads a fresh profile.
    @MainActor
    func testImplausibleSavedProfilesLoadAFreshProfile() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let good = try savedProfileJSON()
        XCTAssertNotNil(PuzzleManager.decodeProfile(from: Data(good.utf8)))

        let damaged: [(String, Int)] = [
            ("totalAttempts", Int.max), ("totalSolved", Int.max), ("totalPoints", Int.max),
            ("levelAttempts", Int.max), ("levelSolves", Int.max),
            ("totalAttempts", -1), ("longestStreak", -5), ("currentStreak", 9),
            ("preferredNotificationHour", 24), ("preferredNotificationHour", -1)
        ]
        let clock = PuzzleClock(
            now: { Date(timeIntervalSince1970: 1_772_380_800) },
            timeZone: { TimeZone(identifier: "UTC")! }
        )
        for (key, value) in damaged {
            let json = setting(key, to: value, in: good)
            XCTAssertNil(PuzzleManager.decodeProfile(from: Data(json.utf8)), "\(key) = \(value) accepted")

            defaults.removePersistentDomain(forName: suite)
            defaults.set(Data(json.utf8), forKey: "puzzle_user_profile")
            let manager = PuzzleManager(defaults: defaults, clock: clock)
            XCTAssertEqual(manager.userProfile.totalAttempts, 0, "\(key) = \(value)")
            let served = manager.nextPuzzle()
            manager.recordPuzzleCompletion(
                puzzle: served.puzzle,
                solved: true,
                timeInSeconds: 3,
                dailyPuzzleDay: served.dailyDay
            )
            XCTAssertEqual(manager.userProfile.totalAttempts, 1)
            XCTAssertTrue((0...23).contains(manager.userProfile.preferredNotificationHour))
        }

        // Large counts still load, and keep loading after more play.
        var big = setting("totalAttempts", to: Int(Int32.max) + 5, in: good)
        big = setting("totalSolved", to: 900_000, in: big)
        var profile = try XCTUnwrap(PuzzleManager.decodeProfile(from: Data(big.utf8)))
        XCTAssertEqual(profile.totalAttempts, Int(Int32.max) + 5)
        profile.recordPuzzleAttempt(puzzle: PuzzleGenerator().generateDailyPuzzle(for: PuzzleDay(year: 2026, month: 3, day: 2)),
                                    solved: true, timeInSeconds: 2)
        XCTAssertNotNil(PuzzleManager.decodeProfile(from: try JSONEncoder().encode(profile)))
    }

    /// A per-puzzle count at `Int.max` trapped in the same way.
    @MainActor
    func testImplausiblePuzzleStatisticsAreRejected() throws {
        let good = try savedProfileJSON()
        let damaged = good.replacingOccurrences(
            of: #""attempts":1"#,
            with: #""attempts":\#(Int.max)"#
        )
        XCTAssertNotEqual(damaged, good)
        XCTAssertNil(PuzzleManager.decodeProfile(from: Data(damaged.utf8)))
    }

    /// With two threats against it, every move loses at once, and the solver
    /// used to call every empty cell optimal, so medium and hard sometimes
    /// played a cell far from either threat. They now block one of them.
    @MainActor
    func testLostPositionStillBlocksAThreat() {
        // X on 0, 4 and 2, O on 3 and 5.
        var board = GameBoard()
        for move in [0, 3, 4, 5, 2] {
            XCTAssertTrue(board.makeMove(at: move))
        }
        // O to move; X threatens 1, 6 and 8, so only 7 fails to block.
        XCTAssertEqual(Set(TicTacToeSolver.winningMoves(for: board.settingCurrentPlayer(.x))), [1, 6, 8])
        XCTAssertEqual(Set(TicTacToeSolver.optimalMoves(for: board)), [1, 6, 8])
    }
}
