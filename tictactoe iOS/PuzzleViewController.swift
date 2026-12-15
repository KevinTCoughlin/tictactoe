//
//  PuzzleViewController.swift
//  tictactoe iOS
//
//  Created by GitHub Copilot on 11/24/25.
//

import UIKit
import SpriteKit

/// View controller for the puzzle mode.
///
/// This controller presents the puzzle scene and manages puzzle-related UI.
final class PuzzleViewController: UIViewController {
    
    // MARK: - Properties
    
    /// The puzzle scene
    private var puzzleScene: PuzzleScene?

    /// The puzzle on screen, and the day it is the daily puzzle for
    private var servedPuzzle: ServedPuzzle?
    
    /// The SpriteKit view
    private var skView: SKView? {
        view as? SKView
    }
    
    /// Close button to return to main menu
    private lazy var closeButton: UIButton = {
        var config = UIButton.Configuration.plain()
        config.image = UIImage(systemName: "xmark.circle.fill")
        config.preferredSymbolConfigurationForImage = UIImage.SymbolConfiguration(pointSize: 30, weight: .medium)
        config.baseForegroundColor = .secondaryLabel
        
        let button = UIButton(configuration: config, primaryAction: UIAction { [weak self] _ in
            self?.dismiss(animated: true)
        })
        
        button.translatesAutoresizingMaskIntoConstraints = false
        button.accessibilityLabel = "Close puzzles"
        return button
    }()
    
    /// Stats button to view progress
    private lazy var statsButton: UIButton = {
        var config = UIButton.Configuration.plain()
        config.image = UIImage(systemName: "chart.bar.fill")
        config.preferredSymbolConfigurationForImage = UIImage.SymbolConfiguration(pointSize: 26, weight: .medium)
        config.baseForegroundColor = .secondaryLabel
        
        let button = UIButton(configuration: config, primaryAction: UIAction { [weak self] _ in
            self?.showStats()
        })
        
        button.translatesAutoresizingMaskIntoConstraints = false
        button.accessibilityLabel = "Puzzle statistics"
        return button
    }()
    
    // MARK: - Lifecycle
    
    override func loadView() {
        // Create SKView
        let skView = SKView(frame: .zero)
        self.view = skView
    }
    
    override func viewDidLoad() {
        super.viewDidLoad()
        setupPuzzleScene()
        setupUI()
        loadPuzzle()
    }
    
    // MARK: - Setup
    
    private func setupPuzzleScene() {
        guard let skView = skView else { return }
        
        // Create puzzle scene
        let sceneSize = determineSceneSize(for: skView)
        let scene = PuzzleScene(size: sceneSize)
        scene.scaleMode = .aspectFill
        
        // Set callbacks
        scene.onPuzzleCompleted = { [weak self] puzzle, solved, time in
            self?.handlePuzzleCompleted(puzzle: puzzle, solved: solved, time: time)
        }
        
        scene.onNextPuzzle = { [weak self] in
            self?.loadNextPuzzle()
        }
        
        // Present scene
        skView.presentScene(scene)
        skView.ignoresSiblingOrder = true
        
        #if DEBUG
        skView.showsFPS = true
        skView.showsNodeCount = true
        #endif
        
        self.puzzleScene = scene
    }
    
    private func setupUI() {
        view.addSubview(closeButton)
        view.addSubview(statsButton)
        
        NSLayoutConstraint.activate([
            closeButton.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 16),
            closeButton.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 16),
            
            statsButton.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 16),
            statsButton.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -16)
        ])
    }
    
    private func determineSceneSize(for skView: SKView) -> CGSize {
        if let windowScene = view.window?.windowScene {
            return windowScene.screen.bounds.size
        }
        return skView.bounds.size
    }
    
    // MARK: - Puzzle Management
    
    /// Shows today's daily puzzle until it is solved, then practice puzzles.
    private func loadPuzzle() {
        let served = PuzzleManager.shared.nextPuzzle()
        servedPuzzle = served
        puzzleScene?.presentPuzzle(served.puzzle, isDaily: served.isDaily)
    }
    
    private func loadNextPuzzle() {
        loadPuzzle()
    }
    
    private func handlePuzzleCompleted(puzzle: GamePuzzle, solved: Bool, time: TimeInterval) {
        // A daily puzzle counts for the day it was served for, even if
        // midnight passes before it is solved.
        let dailyDay = servedPuzzle?.puzzle.id == puzzle.id ? servedPuzzle?.dailyDay : nil

        // Record completion
        Task { @MainActor in
            let streakOutcome = PuzzleManager.shared.recordPuzzleCompletion(
                puzzle: puzzle,
                solved: solved,
                timeInSeconds: time,
                dailyPuzzleDay: dailyDay
            )

            if streakOutcome == .counted {
                PuzzleNotificationManager.shared.handleDailyPuzzleCompleted()
            }
            
            // Show brief celebration
            if solved {
                showCompletionMessage(puzzle: puzzle, time: time, streakOutcome: streakOutcome)
            }
        }
    }
    
    // MARK: - UI Actions
    
    private func showStats() {
        let manager = PuzzleManager.shared
        let stats = manager.getSummaryStatistics()
        let dailyStatus = manager.isDailyPuzzleCompleted ? "Solved ✅" : "Not solved yet"
        
        let alert = UIAlertController(
            title: "Puzzle Statistics",
            message: """
            Difficulty: \(stats.currentDifficulty.rawValue.capitalized)
            
            Total Solved: \(stats.totalSolved) / \(stats.totalAttempts)
            Success Rate: \(String(format: "%.1f", stats.successRate))%
            
            Today's Daily Puzzle: \(dailyStatus)
            Current Streak: \(stats.currentStreak) 🔥
            Longest Streak: \(stats.longestStreak)
            
            Total Points: \(stats.totalPoints) ⭐️
            """,
            preferredStyle: .alert
        )
        
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
    }
    
    private func showCompletionMessage(
        puzzle: GamePuzzle,
        time: TimeInterval,
        streakOutcome: DailyStreak.Outcome?
    ) {
        let points = puzzle.difficulty.points
        var message = """
        Time: \(String(format: "%.1f", time))s
        Points: +\(points) ⭐️
        """

        switch streakOutcome {
        case .counted:
            let streak = PuzzleManager.shared.currentStreak
            message += "\nDaily streak: \(streak) \(streak == 1 ? "day" : "days") 🔥"
        case .tooLate:
            message += "\nThis daily puzzle has expired, so it doesn't count toward your streak."
        case .alreadyCounted, .clockBehind, nil:
            break
        }
        
        let alert = UIAlertController(
            title: "Puzzle Complete! ✨",
            message: message,
            preferredStyle: .alert
        )
        
        alert.addAction(UIAlertAction(title: "Nice!", style: .default))
        present(alert, animated: true)
    }
    
    // MARK: - Interface Configuration
    
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask {
        UIDevice.current.userInterfaceIdiom == .phone ? .allButUpsideDown : .all
    }
    
    override var prefersStatusBarHidden: Bool {
        true
    }
    
    override var prefersHomeIndicatorAutoHidden: Bool {
        true
    }
}
