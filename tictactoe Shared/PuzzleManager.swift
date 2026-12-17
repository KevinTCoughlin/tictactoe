//
//  PuzzleManager.swift
//  tictactoe Shared
//
//  Created by GitHub Copilot on 11/24/25.
//

import Foundation
import Combine

/// Central manager for the puzzle system.
///
/// This manager coordinates:
/// - Puzzle generation and selection
/// - User profile and progress tracking
/// - Statistics and analytics
/// - Persistence of user data
/// - Data collection for ML training
@MainActor
final class PuzzleManager: ObservableObject {
    
    // MARK: - Singleton
    
    static let shared = PuzzleManager()
    
    // MARK: - Published Properties
    
    /// User's puzzle profile
    @Published private(set) var userProfile: UserPuzzleProfile
    
    /// Current daily puzzle
    @Published private(set) var dailyPuzzle: GamePuzzle?

    /// Local calendar day `dailyPuzzle` was served for
    @Published private(set) var dailyPuzzleDay: PuzzleDay?
    
    // MARK: - Properties
    
    /// Puzzle generator
    private let generator = PuzzleGenerator()

    /// Where profile and attempt data are saved
    private let defaults: UserDefaults

    /// Source of the current time and time zone
    private let clock: PuzzleClock
    
    /// Puzzle attempts for ML training, oldest first. Saved after every
    /// attempt and capped at `maxStoredAttempts`.
    private var attemptHistory: [PuzzleAttempt] = []
    
    /// The most attempts kept. Beyond it the oldest are dropped, which keeps
    /// the saved history to roughly 100 KB of UserDefaults.
    static let maxStoredAttempts = 500
    
    // MARK: - UserDefaults Keys
    
    private enum Keys {
        static let userProfile = "puzzle_user_profile"
        static let attemptHistory = "puzzle_attempt_history"
        /// No longer written. The day now lives in the user profile.
        static let legacyLastDailyPuzzleDate = "puzzle_last_daily_date"
    }
    
    // MARK: - Initialization
    
    /// Creates a manager. The app uses `shared`. Tests pass their own
    /// defaults and clock.
    init(defaults: UserDefaults = .standard, clock: PuzzleClock = .system) {
        self.defaults = defaults
        self.clock = clock

        // Load user profile
        if let data = defaults.data(forKey: Keys.userProfile),
           let profile = Self.decodeProfile(from: data) {
            self.userProfile = profile
        } else {
            self.userProfile = UserPuzzleProfile()
        }
        
        // Load attempt history. Builds before the cap kept every attempt
        // once they had saved 100, so trim a longer history and save it back.
        if let data = defaults.data(forKey: Keys.attemptHistory),
           let attempts = try? JSONDecoder().decode([PuzzleAttempt].self, from: data) {
            self.attemptHistory = attempts
            if attempts.count > Self.maxStoredAttempts {
                trimAttemptHistory()
                saveAttemptHistory()
            }
        }
    }
    
    /// Decodes a saved profile, or returns nil if it is damaged, including
    /// one that decodes but could not have been saved by the app.
    static func decodeProfile(from data: Data) -> UserPuzzleProfile? {
        guard let profile = try? JSONDecoder().decode(UserPuzzleProfile.self, from: data),
              profile.isPlausible else { return nil }
        return profile
    }

    // MARK: - Puzzle Generation
    
    /// Generates a puzzle appropriate for the user's current level.
    func generatePuzzle(type: PuzzleType? = nil) -> GamePuzzle {
        generator.generatePuzzle(for: userProfile, type: type)
    }
    
    /// Gets the daily puzzle for today (the user's local calendar day).
    func getDailyPuzzle() -> GamePuzzle {
        let day = clock.today
        let puzzle = generator.generateDailyPuzzle(for: day)
        dailyPuzzle = puzzle
        dailyPuzzleDay = day
        return puzzle
    }

    /// The puzzle that puzzle mode should show next: today's daily puzzle
    /// until it is solved, then practice puzzles for the user's level.
    ///
    /// Reads the clock on every call, so after midnight the next puzzle is
    /// the new day's daily.
    func nextPuzzle() -> ServedPuzzle {
        guard isDailyPuzzleCompleted else {
            let puzzle = getDailyPuzzle()
            return ServedPuzzle(puzzle: puzzle, dailyDay: dailyPuzzleDay)
        }
        return ServedPuzzle(puzzle: generatePuzzle(), dailyDay: nil)
    }
    
    // MARK: - Progress Tracking
    
    /// Records a puzzle attempt and updates user profile.
    ///
    /// - Parameters:
    ///   - puzzle: The puzzle that was played
    ///   - solved: Whether it was solved
    ///   - timeInSeconds: Time taken
    ///   - dailyPuzzleDay: The day the puzzle was served for as a daily
    ///     puzzle, or nil for a practice puzzle. Only a solved daily puzzle
    ///     affects the streak, even if a practice puzzle is the same one.
    /// - Returns: What happened to the streak, or nil if it wasn't a solved
    ///   daily puzzle
    @discardableResult
    func recordPuzzleCompletion(
        puzzle: GamePuzzle,
        solved: Bool,
        timeInSeconds: TimeInterval,
        dailyPuzzleDay: PuzzleDay? = nil
    ) -> DailyStreak.Outcome? {
        userProfile.recordPuzzleAttempt(
            puzzle: puzzle,
            solved: solved,
            timeInSeconds: timeInSeconds
        )

        var outcome: DailyStreak.Outcome?
        if solved,
           let day = dailyPuzzleDay,
           generator.generateDailyPuzzle(for: day).id == puzzle.id {
            let now = clock.now()
            outcome = userProfile.recordDailySolve(of: day, on: clock.day(of: now), at: now)
        }
        
        saveUserProfile()
        return outcome
    }
    
    /// Records a puzzle attempt for ML training data and saves the history,
    /// dropping the oldest attempts beyond `maxStoredAttempts`.
    func recordAttempt(_ attempt: PuzzleAttempt) {
        attemptHistory.append(attempt)
        trimAttemptHistory()
        saveAttemptHistory()
    }

    /// Keeps the newest `maxStoredAttempts` attempts.
    private func trimAttemptHistory() {
        let excess = attemptHistory.count - Self.maxStoredAttempts
        if excess > 0 {
            attemptHistory.removeFirst(excess)
        }
    }
    
    // MARK: - Daily Puzzle State

    /// Whether today's daily puzzle has been solved. Also true while the
    /// clock is set before the last solved day, so there is nothing to earn.
    var isDailyPuzzleCompleted: Bool {
        userProfile.dailyStreak.isSolved(on: clock.today)
    }

    /// The daily streak as of today: 0 once a day has been missed.
    var currentStreak: Int {
        userProfile.dailyStreak.currentStreak(on: clock.today)
    }
    
    // MARK: - Persistence
    
    private func saveUserProfile() {
        if let data = try? JSONEncoder().encode(userProfile) {
            defaults.set(data, forKey: Keys.userProfile)
        }
    }
    
    private func saveAttemptHistory() {
        if let data = try? JSONEncoder().encode(attemptHistory) {
            defaults.set(data, forKey: Keys.attemptHistory)
        }
    }
    
    // MARK: - Statistics
    
    /// Gets statistics for a specific puzzle.
    func getStatistics(for puzzleId: String) -> PuzzleStatistics? {
        userProfile.puzzleStats[puzzleId]
    }
    
    /// Exports attempt history for ML training.
    ///
    /// This data can be used to train a Core ML model for personalized
    /// puzzle generation. Export periodically to a backend service or
    /// local file for model training.
    func exportTrainingData() -> Data? {
        try? JSONEncoder().encode(attemptHistory)
    }
    
    /// Gets summary statistics for display.
    func getSummaryStatistics() -> PuzzleSummaryStatistics {
        PuzzleSummaryStatistics(
            totalAttempts: userProfile.totalAttempts,
            totalSolved: userProfile.totalSolved,
            successRate: userProfile.successRate,
            currentStreak: currentStreak,
            longestStreak: userProfile.longestStreak,
            totalPoints: userProfile.totalPoints,
            currentDifficulty: userProfile.currentDifficulty
        )
    }
    
    /// Updates notification preferences.
    func updateNotificationPreferences(hour: Int) {
        guard (0...23).contains(hour) else { return }
        userProfile.preferredNotificationHour = hour
        saveUserProfile()
    }
    
    // MARK: - Testing & Debug
    
    /// Resets all puzzle progress (for testing).
    func resetProgress() {
        userProfile = UserPuzzleProfile()
        attemptHistory = []
        dailyPuzzle = nil
        dailyPuzzleDay = nil
        
        defaults.removeObject(forKey: Keys.userProfile)
        defaults.removeObject(forKey: Keys.attemptHistory)
        defaults.removeObject(forKey: Keys.legacyLastDailyPuzzleDate)
    }
}

// MARK: - PuzzleSummaryStatistics

/// Summary statistics for display in UI.
struct PuzzleSummaryStatistics {
    let totalAttempts: Int
    let totalSolved: Int
    let successRate: Double
    let currentStreak: Int
    let longestStreak: Int
    let totalPoints: Int
    let currentDifficulty: PuzzleDifficulty
}

// MARK: - ServedPuzzle

/// A puzzle chosen for puzzle mode, and the day it is the daily puzzle for.
struct ServedPuzzle {
    let puzzle: GamePuzzle

    /// The local day this is the daily puzzle for, or nil for practice.
    let dailyDay: PuzzleDay?

    var isDaily: Bool {
        dailyDay != nil
    }
}
