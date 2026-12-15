import CoreGraphics
import Foundation
import Testing
import VelaCore

@Suite("History and repeat policy")
struct RepeatHistoryTests {
    @Test func frameHistoryPushPopLastAndCapAtTwenty() {
        var history = FrameHistory()
        let key = Fixture.windowKey
        let otherKey = Fixture.secondWindowKey
        #expect(FrameHistory.limit == 20)
        #expect(history.last(for: key) == nil)
        #expect(history.pop(for: key) == nil)
        #expect(history.frames(for: key).isEmpty)

        let frames = (0..<25).map { AXFrame(x: CGFloat($0), y: 0, width: 100, height: 100) }
        for frame in frames {
            history.push(frame, for: key)
        }
        #expect(history.frames(for: key) == Array(frames.suffix(20)))
        #expect(history.last(for: key) == frames.last)
        #expect(history.frames(for: key).first == frames[5])
        #expect(history.pop(for: key) == frames[24])
        #expect(history.frames(for: key).count == 19)
        #expect(history.last(for: key) == frames[23])

        #expect(history.last(for: otherKey) == nil)
        history.push(frames[0], for: otherKey)
        #expect(history.last(for: otherKey) == frames[0])
        #expect(history.frames(for: key).count == 19)

        for _ in 0..<19 {
            #expect(history.pop(for: key) != nil)
        }
        #expect(history.pop(for: key) == nil)
        #expect(history.frames(for: key).isEmpty)
        #expect(history.last(for: otherKey) == frames[0])
    }

    @Test func frameHistoryEvictsOldestWindowKeysBeyondLimit() {
        var history = FrameHistory()
        let keys = (0..<70).map { index in
            WindowKey(pid: pid_t(100 + index), token: .windowID(UInt32(index + 1)))
        }
        for (index, key) in keys.enumerated() {
            history.push(AXFrame(x: CGFloat(index), y: 0, width: 100, height: 100), for: key)
        }
        #expect(FrameHistory.windowLimit == 64)
        #expect(history.frames(for: keys[0]).isEmpty)
        #expect(history.frames(for: keys[5]).isEmpty)
        #expect(history.frames(for: keys[6]).count == 1)
        #expect(history.last(for: keys[69]) != nil)
    }

    @Test func repeatPolicyConstantsMatchContract() {
        #expect(RepeatPolicy.interval == .seconds(2))
        #expect(RepeatPolicy.frameTolerance == 2)
        let expectedFractions: [CGFloat] = [1.0 / 2.0, 2.0 / 3.0, 1.0 / 3.0]
        #expect(RepeatPolicy.cycleFractions == expectedFractions)
    }

    @Test func repeatPolicyContinuationRequiresSameCommandWindowAndFrame() {
        let t0 = ContinuousClock.now
        let target = Fixture.leftHalfFrame
        let last = RepeatSequence(command: .leftHalf, window: Fixture.windowKey, step: 1, target: target, appliedAt: t0)
        let now = t0.advanced(by: .seconds(1))

        #expect(RepeatPolicy.continuedStep(last, command: .leftHalf, window: Fixture.windowKey, frame: target, now: now) == 1)
        #expect(RepeatPolicy.continuedStep(last, command: .rightHalf, window: Fixture.windowKey, frame: target, now: now) == nil)
        #expect(RepeatPolicy.continuedStep(last, command: .leftHalf, window: Fixture.secondWindowKey, frame: target, now: now) == nil)
        #expect(RepeatPolicy.continuedStep(nil, command: .leftHalf, window: Fixture.windowKey, frame: target, now: now) == nil)
    }

    @Test func repeatPolicyEnforcesExactTwoSecondAndTwoPointBoundaries() {
        let t0 = ContinuousClock.now
        let target = Fixture.leftHalfFrame
        let last = RepeatSequence(command: .leftHalf, window: Fixture.windowKey, step: 2, target: target, appliedAt: t0)

        #expect(RepeatPolicy.continuedStep(last, command: .leftHalf, window: Fixture.windowKey, frame: target, now: t0) == 2)
        #expect(RepeatPolicy.continuedStep(last, command: .leftHalf, window: Fixture.windowKey, frame: target, now: t0.advanced(by: .milliseconds(1999))) == 2)
        #expect(RepeatPolicy.continuedStep(last, command: .leftHalf, window: Fixture.windowKey, frame: target, now: t0.advanced(by: .seconds(2))) == 2)
        #expect(RepeatPolicy.continuedStep(last, command: .leftHalf, window: Fixture.windowKey, frame: target, now: t0.advanced(by: .seconds(2) + .milliseconds(1))) == nil)
        #expect(RepeatPolicy.continuedStep(last, command: .leftHalf, window: Fixture.windowKey, frame: target, now: t0.advanced(by: .milliseconds(-1))) == nil)

        let withinMinusTwo = AXFrame(x: -2, y: 25, width: 758, height: 932)
        let withinPlusTwo = AXFrame(x: 2, y: 27, width: 752, height: 928)
        let beyond = AXFrame(x: 2.01, y: 25, width: 753.99, height: 932)
        #expect(last.target.matches(withinMinusTwo, tolerance: 2))
        #expect(last.target.matches(withinPlusTwo, tolerance: 2))
        #expect(!last.target.matches(beyond, tolerance: 2))

        let now = t0.advanced(by: .seconds(1))
        #expect(RepeatPolicy.continuedStep(last, command: .leftHalf, window: Fixture.windowKey, frame: withinMinusTwo, now: now) == 2)
        #expect(RepeatPolicy.continuedStep(last, command: .leftHalf, window: Fixture.windowKey, frame: withinPlusTwo, now: now) == 2)
        #expect(RepeatPolicy.continuedStep(last, command: .leftHalf, window: Fixture.windowKey, frame: beyond, now: now) == nil)
    }
}
