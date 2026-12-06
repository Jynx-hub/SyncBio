import Foundation
import Testing
@testable import BreathCore

@Suite struct ScanCursorTests {
    @Test func stepsEveryDwellAndWrapsAround() {
        var cursor = ScanCursor(count: 4, dwell: 5, now: 0)
        var lit: [Int] = []
        for t in [0, 4.99, 5, 19.99, 20] {
            cursor.advance(to: t, hold: false)
            lit.append(cursor.lit)
        }
        #expect(lit == [0, 0, 1, 3, 0])
        #expect(cursor.steps == 4)
    }

    @Test func holdingFreezesTheHighlight() {
        var cursor = ScanCursor(count: 4, dwell: 5, now: 0)
        cursor.advance(to: 3, hold: false)
        cursor.advance(to: 9, hold: true)
        #expect(cursor.lit == 0, "held from 3 s")
        #expect(cursor.stepRemaining(at: 9) == 2, "the rest of its dwell waits for the hold to end")
        cursor.advance(to: 10, hold: false)
        #expect(cursor.lit == 0, "3 s lit before the hold, 1 s after")
        cursor.advance(to: 11, hold: false)
        #expect(cursor.lit == 1)
        #expect(cursor.option(at: 4) == 0, "lit through the hold")
        #expect(cursor.option(at: 11) == 1)
    }

    @Test func aLookupOnAStepPicksTheNewlyLitOption() {
        var cursor = ScanCursor(count: 4, dwell: 5, now: 0)
        cursor.advance(to: 12, hold: false)
        #expect(cursor.option(at: 5.0) == 1)
        #expect(cursor.option(at: 4.999) == 0)
        #expect(cursor.option(at: 10) == 2)
    }

    @Test func aLookupFromBeforeTheOptionsShowedPicksNothing() {
        let cursor = ScanCursor(count: 4, dwell: 5, now: 10)
        #expect(cursor.option(at: 9.9) == nil)
        #expect(cursor.option(at: 10) == 0)
    }

    @Test func lookupsPastTheLastUpdateAreWorkedOut() {
        var cursor = ScanCursor(count: 3, dwell: 2, now: 0)
        cursor.advance(to: 1, hold: false)
        #expect(cursor.option(at: 2.5) == 1, "not stale at 0")
        #expect(cursor.option(at: 6.5) == 0, "wrapped")
        cursor.advance(to: 7, hold: false)
        #expect(cursor.option(at: 6.5) == 0, "the same once the clock gets there")
    }

    @Test func pagingWaitsForWholeCycles() {
        var cursor = ScanCursor(count: 4, dwell: 5, now: 0)
        #expect(cursor.remaining(untilSteps: 8, at: 0) == 40)
        cursor.advance(to: 12, hold: false)
        #expect(cursor.remaining(untilSteps: 8, at: 12) == 28)
        cursor.advance(to: 40, hold: false)
        #expect(cursor.remaining(untilSteps: 8, at: 40) == 0)
    }
}
