//
//  GridLayoutTests.swift
//  tictactoeTests
//
//  Taps map to the cell under them, on any screen size, including taps on
//  the grid's outer edge.
//

import CoreGraphics
import XCTest
@testable import tictactoe

final class GridLayoutTests: XCTestCase {

    private let frames = [
        CGRect(x: 0, y: 0, width: 390, height: 844),
        CGRect(x: 0, y: 0, width: 1_024, height: 768),
        CGRect(x: -512, y: -384, width: 1_024, height: 768),
        CGRect(x: 0, y: 0, width: 333.3, height: 333.3),
        CGRect(x: 0, y: 0, width: 1, height: 1)
    ]

    /// The cell whose square contains `point`, worked out from the cell
    /// centres rather than the layout's own arithmetic: the nearest centre
    /// on each axis.
    @MainActor
    private func nearestCell(to point: CGPoint, in layout: GridLayout) -> Int {
        (0..<9).min { lhs, rhs in
            let left = layout.position(for: lhs), right = layout.position(for: rhs)
            let leftDistance = max(abs(left.x - point.x), abs(left.y - point.y))
            let rightDistance = max(abs(right.x - point.x), abs(right.y - point.y))
            return leftDistance < rightDistance
        } ?? -1
    }

    @MainActor
    func testEveryCellCentreMapsToItsCell() {
        for frame in frames {
            let layout = GridLayout(frame: frame, scaleFactor: 0.8, dimension: 3)
            for cell in 0..<9 {
                XCTAssertEqual(layout.cellIndex(at: layout.position(for: cell)), cell, "\(frame) cell \(cell)")
            }
        }
    }

    /// A tap on the grid's right or top edge used to land a column or row
    /// past the grid: the right edge of the bottom row became the first cell
    /// of the next row, and the top edge was ignored.
    @MainActor
    func testTapsOnTheOuterEdgeLandInTheEdgeCell() {
        for frame in frames {
            let layout = GridLayout(frame: frame, scaleFactor: 0.8, dimension: 3)
            let origin = layout.gridOrigin
            let far = CGPoint(x: origin.x + layout.gridSize, y: origin.y + layout.gridSize)
            // Corners, and points between the inner grid lines (which
            // belong to either neighbour).
            for step in [0, 1, 3, 5, 7, 9, 11, 12] {
                let along = CGFloat(step) / 12
                let edges = [
                    CGPoint(x: far.x, y: origin.y + along * layout.gridSize),
                    CGPoint(x: origin.x + along * layout.gridSize, y: far.y),
                    CGPoint(x: origin.x, y: origin.y + along * layout.gridSize),
                    CGPoint(x: origin.x + along * layout.gridSize, y: origin.y)
                ]
                for point in edges {
                    XCTAssertEqual(layout.cellIndex(at: point), nearestCell(to: point, in: layout), "\(frame) \(point)")
                }
            }
        }
    }

    /// Random taps inside the grid land in the cell under them, and taps
    /// outside it land nowhere.
    @MainActor
    func testRandomTapsLandInTheCellUnderThem() {
        var generator = SeededGenerator(seed: 0x6121D)
        for frame in frames {
            let layout = GridLayout(frame: frame, scaleFactor: 0.8, dimension: 3)
            let origin = layout.gridOrigin
            let size = layout.gridSize
            for _ in 0..<2_000 {
                let point = CGPoint(
                    x: origin.x + CGFloat.random(in: -0.2...1.2, using: &generator) * size,
                    y: origin.y + CGFloat.random(in: -0.2...1.2, using: &generator) * size
                )
                let inside = (origin.x...origin.x + size).contains(point.x)
                    && (origin.y...origin.y + size).contains(point.y)
                let cell = layout.cellIndex(at: point)
                if inside {
                    XCTAssertEqual(cell, nearestCell(to: point, in: layout), "\(frame) \(point)")
                } else {
                    XCTAssertNil(cell, "\(frame) \(point)")
                }
            }
        }
    }

    /// A zero-sized frame (such as before initial view layout), non-positive
    /// scaleFactor, or non-positive dimension used to divide by zero and trap
    /// in `Int(NaN)` when converting a tap to a cell index.
    @MainActor
    func testDegenerateGridReturnsNilWithoutCrashing() {
        let degenerateLayouts = [
            GridLayout(frame: .zero, scaleFactor: 0.8, dimension: 3),
            GridLayout(frame: CGRect(x: 0, y: 0, width: 0, height: 400), scaleFactor: 0.8, dimension: 3),
            GridLayout(frame: CGRect(x: 0, y: 0, width: 400, height: 0), scaleFactor: 0.8, dimension: 3),
            GridLayout(frame: CGRect(x: 0, y: 0, width: 400, height: 400), scaleFactor: 0, dimension: 3),
            GridLayout(frame: CGRect(x: 0, y: 0, width: 400, height: 400), scaleFactor: -0.5, dimension: 3),
            GridLayout(frame: CGRect(x: 0, y: 0, width: 400, height: 400), scaleFactor: 0.8, dimension: 0)
        ]

        for layout in degenerateLayouts {
            XCTAssertNil(layout.cellIndex(at: layout.gridOrigin), "\(layout)")
            XCTAssertNil(layout.cellIndex(at: .zero), "\(layout)")
        }
    }
}
