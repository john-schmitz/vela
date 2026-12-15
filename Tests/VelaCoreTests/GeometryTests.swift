import CoreGraphics
import Foundation
import Testing
import VelaCore

@Suite("Geometry")
struct GeometryTests {
    private let current = AXFrame(x: 100, y: 100, width: 800, height: 600)
    private let mainVisible = AXFrame(x: 0, y: 25, width: 1512, height: 932)

    private func expectContiguousHorizontally(_ frames: [AXFrame], across visible: AXFrame) {
        #expect(frames.first?.minX == visible.minX)
        #expect(frames.last?.maxX == visible.maxX)
        for (left, right) in zip(frames, frames.dropFirst()) {
            #expect(left.maxX == right.minX)
        }
        for frame in frames {
            #expect(frame.minY == visible.minY)
            #expect(frame.height == visible.height)
        }
    }

    private func expectContiguousVertically(_ frames: [AXFrame], across visible: AXFrame) {
        #expect(frames.first?.minY == visible.minY)
        #expect(frames.last?.maxY == visible.maxY)
        for (upper, lower) in zip(frames, frames.dropFirst()) {
            #expect(upper.maxY == lower.minY)
        }
        for frame in frames {
            #expect(frame.minX == visible.minX)
            #expect(frame.width == visible.width)
        }
    }

    // MARK: - Cocoa to AX

    @Test func cocoaFlipPrimaryDisplayAndVisibleFrame() {
        let primaryHeight: CGFloat = 982
        let full = AXFrame(cocoa: CGRect(x: 0, y: 0, width: 1512, height: 982), primaryHeight: primaryHeight)
        #expect(full == AXFrame(x: 0, y: 0, width: 1512, height: 982))

        let visible = AXFrame(cocoa: CGRect(x: 0, y: 25, width: 1512, height: 932), primaryHeight: primaryHeight)
        #expect(visible == AXFrame(x: 0, y: 25, width: 1512, height: 932))
        #expect(visible.rect == CGRect(x: 0, y: 25, width: 1512, height: 932))
        #expect(AXFrame(visible.rect) == visible)
    }

    @Test func cocoaFlipSecondaryDisplaysLeftRightAboveAndBelow() {
        let primaryHeight: CGFloat = 982

        let right = AXFrame(cocoa: CGRect(x: 1512, y: 0, width: 1920, height: 1080), primaryHeight: primaryHeight)
        #expect(right == AXFrame(x: 1512, y: 982 - 1080, width: 1920, height: 1080))

        let left = AXFrame(cocoa: CGRect(x: -1680, y: 0, width: 1680, height: 1050), primaryHeight: primaryHeight)
        #expect(left == AXFrame(x: -1680, y: 982 - 1050, width: 1680, height: 1050))

        let above = AXFrame(cocoa: CGRect(x: 0, y: 982, width: 1200, height: 800), primaryHeight: primaryHeight)
        #expect(above == AXFrame(x: 0, y: -800, width: 1200, height: 800))
        #expect(above.maxY == 0)

        let below = AXFrame(cocoa: CGRect(x: 0, y: -800, width: 1200, height: 800), primaryHeight: primaryHeight)
        #expect(below == AXFrame(x: 0, y: 982, width: 1200, height: 800))
        #expect(below.minY == 982)

        let leftVisible = AXFrame(cocoa: CGRect(x: -1680, y: 0, width: 1680, height: 1025), primaryHeight: primaryHeight)
        #expect(leftVisible == AXFrame(x: -1680, y: 982 - 1025, width: 1680, height: 1025))
    }

    // MARK: - DisplayLayout

    @Test func layoutSortsByMinXThenMinYThenID() {
        let displays = [
            DisplaySnapshot(id: DisplayID(3), bounds: AXFrame(x: 0, y: 0, width: 100, height: 100), visible: AXFrame(x: 0, y: 0, width: 100, height: 100)),
            DisplaySnapshot(id: DisplayID(1), bounds: AXFrame(x: 0, y: 0, width: 100, height: 100), visible: AXFrame(x: 0, y: 0, width: 100, height: 100)),
            DisplaySnapshot(id: DisplayID(2), bounds: AXFrame(x: -100, y: 0, width: 100, height: 100), visible: AXFrame(x: -100, y: 0, width: 100, height: 100)),
            DisplaySnapshot(id: DisplayID(4), bounds: AXFrame(x: 0, y: -50, width: 100, height: 100), visible: AXFrame(x: 0, y: -50, width: 100, height: 100))
        ]
        let layout = DisplayLayout(displays)
        #expect(layout.displays.map(\.id) == [DisplayID(2), DisplayID(4), DisplayID(1), DisplayID(3)])
        #expect(layout.display(id: DisplayID(4))?.bounds.minY == -50)
        #expect(layout.display(id: DisplayID(99)) == nil)
        #expect(DisplayLayout([]).displays.isEmpty)
    }

    @Test func layoutContainingAndDisplayAt() {
        let layout = Fixture.twoDisplayLayout
        #expect(layout.containing(CGPoint(x: 100, y: 100))?.id == DisplayID(1))
        #expect(layout.containing(CGPoint(x: 2000, y: 500))?.id == DisplayID(3))
        #expect(layout.containing(CGPoint(x: 1512, y: 500))?.id == DisplayID(3))
        #expect(layout.containing(CGPoint(x: -50, y: 100)) == nil)
        #expect(layout.containing(CGPoint(x: 4000, y: 100)) == nil)

        #expect(layout.display(at: CGPoint(x: 100, y: 100))?.id == DisplayID(1))
        #expect(layout.display(at: CGPoint(x: 1512, y: 500))?.id == DisplayID(3))
        #expect(layout.display(at: CGPoint(x: -50, y: 100))?.id == DisplayID(1))
        #expect(layout.display(at: CGPoint(x: 4000, y: 100))?.id == DisplayID(3))
        #expect(layout.display(at: CGPoint(x: 1600, y: -30))?.id == DisplayID(3))
    }

    @Test func layoutDisplayAtTieResolvesByLayoutOrder() {
        let left = DisplaySnapshot(id: DisplayID(10), bounds: AXFrame(x: 0, y: 0, width: 100, height: 100), visible: AXFrame(x: 0, y: 0, width: 100, height: 100))
        let right = DisplaySnapshot(id: DisplayID(20), bounds: AXFrame(x: 200, y: 0, width: 100, height: 100), visible: AXFrame(x: 200, y: 0, width: 100, height: 100))
        let layout = DisplayLayout([right, left])
        #expect(layout.display(at: CGPoint(x: 150, y: 50))?.id == DisplayID(10))
        #expect(layout.display(at: CGPoint(x: 160, y: 50))?.id == DisplayID(20))
        #expect(DisplayLayout([]).display(at: .zero) == nil)
        #expect(DisplayLayout([]).containing(.zero) == nil)
    }

    @Test func layoutDisplayForWindowUsesLargestPositiveIntersection() {
        let layout = Fixture.twoDisplayLayout
        let mostlyRight = AXFrame(x: 1400, y: 100, width: 400, height: 300)
        #expect(layout.display(forWindow: mostlyRight)?.id == DisplayID(3))

        let splitEvenly = AXFrame(x: 1412, y: 100, width: 200, height: 100)
        #expect(layout.display(forWindow: splitEvenly)?.id == DisplayID(1))

        let offscreen = AXFrame(x: 5000, y: 5000, width: 100, height: 100)
        #expect(layout.display(forWindow: offscreen) == nil)

        let touchingOnly = AXFrame(x: -100, y: 100, width: 100, height: 100)
        #expect(layout.display(forWindow: touchingOnly) == nil)

        let farLeftTouchingPrimariesEdge = AXFrame(x: -300, y: 100, width: 300, height: 100)
        #expect(layout.display(forWindow: farLeftTouchingPrimariesEdge) == nil)

        #expect(Fixture.twoDisplayLayout.display(forWindow: AXFrame(x: 1412, y: 900, width: 100, height: 100))?.id == DisplayID(1))
    }

    @Test func layoutNeighborWrapsAndNeedsTwoDisplays() {
        let layout = Fixture.threeDisplayLayout
        #expect(layout.displays.map(\.id) == [DisplayID(2), DisplayID(1), DisplayID(3)])
        #expect(layout.neighbor(of: DisplayID(1), step: .next)?.id == DisplayID(3))
        #expect(layout.neighbor(of: DisplayID(1), step: .previous)?.id == DisplayID(2))
        #expect(layout.neighbor(of: DisplayID(3), step: .next)?.id == DisplayID(2))
        #expect(layout.neighbor(of: DisplayID(2), step: .previous)?.id == DisplayID(3))
        #expect(layout.neighbor(of: DisplayID(99), step: .next) == nil)
        #expect(Fixture.layout.neighbor(of: DisplayID(1), step: .next) == nil)
        #expect(DisplayLayout([]).neighbor(of: DisplayID(1), step: .next) == nil)
    }

    @Test func layoutPreferredFallsBackFromWindowToPointerToFirst() {
        let three = Fixture.threeDisplayLayout
        let onRight = AXFrame(x: 2000, y: 100, width: 400, height: 300)
        #expect(three.preferred(forWindow: onRight, pointer: CGPoint(x: 700, y: 500))?.id == DisplayID(3))

        let offscreen = AXFrame(x: -5000, y: -5000, width: 100, height: 100)
        #expect(three.preferred(forWindow: offscreen, pointer: CGPoint(x: -1000, y: 100))?.id == DisplayID(2))

        #expect(three.preferred(forWindow: nil, pointer: CGPoint(x: 2500, y: 300))?.id == DisplayID(3))
        #expect(three.preferred(forWindow: offscreen, pointer: CGPoint(x: 700, y: 500))?.id == DisplayID(1))

        let one = DisplayLayout([Fixture.mainDisplay])
        #expect(one.preferred(forWindow: nil, pointer: CGPoint(x: -9000, y: -9000))?.id == DisplayID(1))
        #expect(DisplayLayout([]).preferred(forWindow: nil, pointer: .zero) == nil)
        #expect(DisplayLayout([]).preferred(forWindow: onRight, pointer: .zero) == nil)
    }

    // MARK: - Fractional frames

    @Test(arguments: [CGFloat(1441), 1511, 1921])
    func fractionalPartitionsAreGapFreeOnOddWidths(width: CGFloat) throws {
        let visible = AXFrame(x: 0, y: 25, width: width, height: 1007)
        let height = visible.height

        let horizontalThirds = try [
            #require(Geometry.resolve(.fractional(FractionalFrame(x: 0, y: 0, width: 1.0 / 3.0, height: 1)), current: current, visible: visible)),
            #require(Geometry.resolve(.fractional(FractionalFrame(x: 1.0 / 3.0, y: 0, width: 1.0 / 3.0, height: 1)), current: current, visible: visible)),
            #require(Geometry.resolve(.fractional(FractionalFrame(x: 2.0 / 3.0, y: 0, width: 1.0 / 3.0, height: 1)), current: current, visible: visible))
        ]
        expectContiguousHorizontally(horizontalThirds, across: visible)
        pointwiseEqual(horizontalThirds.map(\.width).reduce(0, +), width)

        let verticalThirds = try [
            #require(Geometry.resolve(.fractional(FractionalFrame(x: 0, y: 0, width: 1, height: 1.0 / 3.0)), current: current, visible: visible)),
            #require(Geometry.resolve(.fractional(FractionalFrame(x: 0, y: 1.0 / 3.0, width: 1, height: 1.0 / 3.0)), current: current, visible: visible)),
            #require(Geometry.resolve(.fractional(FractionalFrame(x: 0, y: 2.0 / 3.0, width: 1, height: 1.0 / 3.0)), current: current, visible: visible))
        ]
        expectContiguousVertically(verticalThirds, across: visible)
        pointwiseEqual(verticalThirds.map(\.height).reduce(0, +), height)

        let halves = try [
            #require(Geometry.resolve(.fractional(FractionalFrame(x: 0, y: 0, width: 0.5, height: 1)), current: current, visible: visible)),
            #require(Geometry.resolve(.fractional(FractionalFrame(x: 0.5, y: 0, width: 0.5, height: 1)), current: current, visible: visible))
        ]
        expectContiguousHorizontally(halves, across: visible)

        let verticalHalves = try [
            #require(Geometry.resolve(.fractional(FractionalFrame(x: 0, y: 0, width: 1, height: 0.5)), current: current, visible: visible)),
            #require(Geometry.resolve(.fractional(FractionalFrame(x: 0, y: 0.5, width: 1, height: 0.5)), current: current, visible: visible))
        ]
        expectContiguousVertically(verticalHalves, across: visible)

        let fourthStarts: [CGFloat] = [0, 0.25, 0.5, 0.75]
        let fourths = try fourthStarts.map { start in
            try #require(
                Geometry.resolve(
                    .fractional(FractionalFrame(x: start, y: 0, width: 0.25, height: 1)),
                    current: current,
                    visible: visible
                )
            )
        }
        expectContiguousHorizontally(fourths, across: visible)

        let twoThirds = try [
            #require(Geometry.resolve(.fractional(FractionalFrame(x: 0, y: 0, width: 2.0 / 3.0, height: 1)), current: current, visible: visible)),
            #require(Geometry.resolve(.fractional(FractionalFrame(x: 1.0 / 6.0, y: 0, width: 2.0 / 3.0, height: 1)), current: current, visible: visible)),
            #require(Geometry.resolve(.fractional(FractionalFrame(x: 1.0 / 3.0, y: 0, width: 2.0 / 3.0, height: 1)), current: current, visible: visible))
        ]
        #expect(horizontalThirds[2].minX == twoThirds[0].maxX)
        #expect(horizontalThirds[0].maxX == twoThirds[2].minX)
        #expect(twoThirds[0].minX == visible.minX)
        #expect(twoThirds[2].maxX == visible.maxX)
        #expect(twoThirds[1].width == twoThirds[0].width)
        #expect(twoThirds[1].maxX <= visible.maxX)
        #expect(twoThirds[1].minX >= visible.minX)

        let columnStarts: [CGFloat] = [0, 1.0 / 3.0, 2.0 / 3.0]
        let topRow = try columnStarts.map { start in
            try #require(
                Geometry.resolve(
                    .fractional(FractionalFrame(x: start, y: 0, width: 1.0 / 3.0, height: 0.5)),
                    current: current,
                    visible: visible
                )
            )
        }
        let bottomRow = try columnStarts.map { start in
            try #require(
                Geometry.resolve(
                    .fractional(FractionalFrame(x: start, y: 0.5, width: 1.0 / 3.0, height: 0.5)),
                    current: current,
                    visible: visible
                )
            )
        }
        #expect(topRow.first?.minX == visible.minX)
        #expect(topRow.last?.maxX == visible.maxX)
        #expect(bottomRow.first?.minX == visible.minX)
        #expect(bottomRow.last?.maxX == visible.maxX)
        for (left, right) in zip(topRow, topRow.dropFirst()) {
            #expect(left.maxX == right.minX)
        }
        for (left, right) in zip(bottomRow, bottomRow.dropFirst()) {
            #expect(left.maxX == right.minX)
        }
        for (top, bottom) in zip(topRow, bottomRow) {
            #expect(top.minY == visible.minY)
            #expect(top.maxY == bottom.minY)
            #expect(top.minX == bottom.minX)
            #expect(top.width == bottom.width)
        }
        #expect(topRow.allSatisfy { $0.height == topRow[0].height })
        #expect(bottomRow.allSatisfy { $0.height == bottomRow[0].height })
        #expect(bottomRow.last?.maxY == visible.maxY)
        #expect(topRow[0].maxY == verticalHalves[0].maxY)
        #expect(bottomRow[0].minY == verticalHalves[1].minY)
    }

    @Test func fractionalThirdsOn1511HaveExactSharedEdges() {
        let visible = AXFrame(x: 0, y: 25, width: 1511, height: 932)
        let first = Geometry.fractional(FractionalFrame(x: 0, y: 0, width: 1.0 / 3.0, height: 1), in: visible)
        let center = Geometry.fractional(FractionalFrame(x: 1.0 / 3.0, y: 0, width: 1.0 / 3.0, height: 1), in: visible)
        let last = Geometry.fractional(FractionalFrame(x: 2.0 / 3.0, y: 0, width: 1.0 / 3.0, height: 1), in: visible)
        #expect(first == AXFrame(x: 0, y: 25, width: 504, height: 932))
        #expect(center == AXFrame(x: 504, y: 25, width: 503, height: 932))
        #expect(last == AXFrame(x: 1007, y: 25, width: 504, height: 932))
        #expect(first.maxX == center.minX)
        #expect(center.maxX == last.minX)
    }

    @Test(arguments: [CGFloat(901), 1051, 1441])
    func fractionalVerticalPartitionsAreGapFreeOnOddHeights(height: CGFloat) throws {
        let visible = AXFrame(x: 10, y: 25, width: 1000, height: height)
        let thirds = try [
            #require(Geometry.resolve(.fractional(FractionalFrame(x: 0, y: 0, width: 1, height: 1.0 / 3.0)), current: current, visible: visible)),
            #require(Geometry.resolve(.fractional(FractionalFrame(x: 0, y: 1.0 / 3.0, width: 1, height: 1.0 / 3.0)), current: current, visible: visible)),
            #require(Geometry.resolve(.fractional(FractionalFrame(x: 0, y: 2.0 / 3.0, width: 1, height: 1.0 / 3.0)), current: current, visible: visible))
        ]
        expectContiguousVertically(thirds, across: visible)

        let halves = try [
            #require(Geometry.resolve(.fractional(FractionalFrame(x: 0, y: 0, width: 1, height: 0.5)), current: current, visible: visible)),
            #require(Geometry.resolve(.fractional(FractionalFrame(x: 0, y: 0.5, width: 1, height: 0.5)), current: current, visible: visible))
        ]
        expectContiguousVertically(halves, across: visible)

        let quarters = try [
            #require(Geometry.resolve(.fractional(FractionalFrame(x: 0, y: 0, width: 0.5, height: 0.5)), current: current, visible: visible)),
            #require(Geometry.resolve(.fractional(FractionalFrame(x: 0, y: 0.5, width: 0.5, height: 0.5)), current: current, visible: visible))
        ]
        #expect(quarters[0].maxY == quarters[1].minY)
        #expect(quarters[1].maxY == visible.maxY)
    }

    @Test func halfBuildsAnchoredFractionalFrames() {
        let visible = mainVisible
        #expect(Geometry.half(.left, fraction: 0.5, in: visible) == AXFrame(x: 0, y: 25, width: 756, height: 932))
        #expect(Geometry.half(.right, fraction: 0.5, in: visible) == AXFrame(x: 756, y: 25, width: 756, height: 932))
        #expect(Geometry.half(.top, fraction: 0.5, in: visible) == AXFrame(x: 0, y: 25, width: 1512, height: 466))
        #expect(Geometry.half(.bottom, fraction: 0.5, in: visible) == AXFrame(x: 0, y: 491, width: 1512, height: 466))

        #expect(Geometry.half(.left, fraction: 2.0 / 3.0, in: visible) == AXFrame(x: 0, y: 25, width: 1008, height: 932))
        #expect(Geometry.half(.left, fraction: 1.0 / 3.0, in: visible) == AXFrame(x: 0, y: 25, width: 504, height: 932))
        let rightTwoThirds = Geometry.half(.right, fraction: 2.0 / 3.0, in: visible)
        #expect(rightTwoThirds == AXFrame(x: 504, y: 25, width: 1008, height: 932))
        #expect(rightTwoThirds.maxX == visible.maxX)
        let rightOneThird = Geometry.half(.right, fraction: 1.0 / 3.0, in: visible)
        #expect(rightOneThird == AXFrame(x: 1008, y: 25, width: 504, height: 932))
        #expect(rightOneThird.maxX == visible.maxX)

        let topOneThird = Geometry.half(.top, fraction: 1.0 / 3.0, in: visible)
        #expect(topOneThird == AXFrame(x: 0, y: 25, width: 1512, height: 311))
        let bottomOneThird = Geometry.half(.bottom, fraction: 1.0 / 3.0, in: visible)
        #expect(bottomOneThird == AXFrame(x: 0, y: 646, width: 1512, height: 311))
        #expect(bottomOneThird.maxY == visible.maxY)
    }

    // MARK: - Inset and centering

    @Test func almostMaximizeInsetAndTinyVisibleFrame() throws {
        #expect(Geometry.almostMaximizeGap == 24)
        let normal = try #require(Geometry.resolve(.inset(24), current: current, visible: mainVisible))
        #expect(normal == AXFrame(x: 24, y: 49, width: 1464, height: 884))

        let tiny = AXFrame(x: 0, y: 0, width: 30, height: 20)
        let tinyResult = try #require(Geometry.resolve(.inset(24), current: current, visible: tiny))
        #expect(tinyResult == AXFrame(x: 10, y: 10, width: 10, height: 0))

        let short = AXFrame(x: 0, y: 0, width: 40, height: 100)
        let shortResult = try #require(Geometry.resolve(.inset(24), current: current, visible: short))
        #expect(shortResult == AXFrame(x: 20, y: 20, width: 0, height: 60))

        let negative = try #require(Geometry.resolve(.inset(-12), current: current, visible: mainVisible))
        #expect(negative == mainVisible)
    }

    @Test func centerKeepsSizeAndPinsOversizedWindows() throws {
        let centered = try #require(Geometry.resolve(.centered(.current), current: current, visible: mainVisible))
        #expect(centered == AXFrame(x: 356, y: 191, width: 800, height: 600))

        let oversized = AXFrame(x: -200, y: -300, width: 2000, height: 1200)
        let pinned = try #require(Geometry.resolve(.centered(.current), current: oversized, visible: mainVisible))
        #expect(pinned == AXFrame(x: 0, y: 25, width: 2000, height: 1200))

        let exact = AXFrame(x: 400, y: 400, width: 1512, height: 932)
        let exactResult = try #require(Geometry.resolve(.centered(.current), current: exact, visible: mainVisible))
        #expect(exactResult == AXFrame(x: 0, y: 25, width: 1512, height: 932))

        let wideShort = AXFrame(x: 900, y: 700, width: 1000, height: 100)
        let result = try #require(Geometry.resolve(.centered(.current), current: wideShort, visible: mainVisible))
        #expect(result == AXFrame(x: 256, y: 441, width: 1000, height: 100))
    }

    @Test func reasonableSizeUsesFractionThenCapThenCenters() throws {
        let normal = try #require(
            Geometry.resolve(
                .centered(.fraction(width: 0.6, height: 0.6, capWidth: 1025, capHeight: 900)),
                current: current,
                visible: mainVisible
            )
        )
        #expect(normal == AXFrame(x: 303, y: 212, width: 907, height: 559))

        let largeVisible = AXFrame(x: 0, y: 0, width: 3440, height: 1440)
        let capped = try #require(
            Geometry.resolve(
                .centered(.fraction(width: 0.6, height: 0.6, capWidth: 1025, capHeight: 900)),
                current: current,
                visible: largeVisible
            )
        )
        #expect(capped == AXFrame(x: 1208, y: 288, width: 1025, height: 864))

        let smallVisible = AXFrame(x: 0, y: 0, width: 800, height: 600)
        let small = try #require(
            Geometry.resolve(
                .centered(.fraction(width: 0.6, height: 0.6, capWidth: 1025, capHeight: 900)),
                current: current,
                visible: smallVisible
            )
        )
        #expect(small == AXFrame(x: 160, y: 120, width: 480, height: 360))
    }

    // MARK: - Maximize height and width

    @Test func maximizeHeightAndWidthTouchOnlyTheirAxis() throws {
        let offscreen = AXFrame(x: -300, y: 400, width: 500, height: 200)
        let heightFrame = try #require(Geometry.resolve(.maximizeHeight, current: offscreen, visible: mainVisible))
        #expect(heightFrame == AXFrame(x: -300, y: 25, width: 500, height: 932))

        let widthFrame = try #require(Geometry.resolve(.maximizeWidth, current: offscreen, visible: mainVisible))
        #expect(widthFrame == AXFrame(x: 0, y: 400, width: 1512, height: 200))
    }

    // MARK: - Grow

    @Test func growLargerAndSmallerCenterOnCurrentCenter() throws {
        let larger = try #require(Geometry.resolve(.grow(fraction: 0.1), current: current, visible: mainVisible))
        #expect(larger == AXFrame(x: 25, y: 54, width: 951, height: 693))

        let smaller = try #require(Geometry.resolve(.grow(fraction: -0.1), current: current, visible: mainVisible))
        #expect(smaller == AXFrame(x: 176, y: 147, width: 649, height: 507))
    }

    @Test func growClampsToVisibleFrameAndMinimumSize() throws {
        let nearEdge = AXFrame(x: 1200, y: 25, width: 300, height: 300)
        let clamped = try #require(Geometry.resolve(.grow(fraction: 0.1), current: nearEdge, visible: mainVisible))
        #expect(clamped == AXFrame(x: 1061, y: 25, width: 451, height: 393))

        let tiny = AXFrame(x: 10, y: 30, width: 50, height: 50)
        let minSize = try #require(Geometry.resolve(.grow(fraction: -0.1), current: tiny, visible: mainVisible))
        #expect(minSize == AXFrame(x: 0, y: 25, width: 200, height: 150))

        let big = AXFrame(x: 100, y: 100, width: 1500, height: 900)
        let maxSize = try #require(Geometry.resolve(.grow(fraction: 0.1), current: big, visible: mainVisible))
        #expect(maxSize == AXFrame(x: 0, y: 25, width: 1512, height: 932))

        let tinyVisible = AXFrame(x: 0, y: 0, width: 150, height: 100)
        let tinyResult = try #require(
            Geometry.resolve(.grow(fraction: 0.1), current: AXFrame(x: 10, y: 10, width: 100, height: 80), visible: tinyVisible)
        )
        #expect(tinyResult == AXFrame(x: 0, y: 0, width: 150, height: 100))
    }

    // MARK: - Push

    @Test func pushAlignsEdgesKeepsSizeAndClampsOrigin() throws {
        let normalCurrent = AXFrame(x: 100, y: 100, width: 400, height: 300)
        #expect(try #require(Geometry.resolve(.push(.top), current: normalCurrent, visible: mainVisible)) == AXFrame(x: 100, y: 25, width: 400, height: 300))
        #expect(try #require(Geometry.resolve(.push(.bottom), current: normalCurrent, visible: mainVisible)) == AXFrame(x: 100, y: 657, width: 400, height: 300))
        #expect(try #require(Geometry.resolve(.push(.left), current: normalCurrent, visible: mainVisible)) == AXFrame(x: 0, y: 100, width: 400, height: 300))
        #expect(try #require(Geometry.resolve(.push(.right), current: normalCurrent, visible: mainVisible)) == AXFrame(x: 1112, y: 100, width: 400, height: 300))

        let offscreen = AXFrame(x: -200, y: 100, width: 400, height: 300)
        #expect(try #require(Geometry.resolve(.push(.top), current: offscreen, visible: mainVisible)) == AXFrame(x: 0, y: 25, width: 400, height: 300))

        let low = AXFrame(x: 100, y: 900, width: 400, height: 300)
        #expect(try #require(Geometry.resolve(.push(.left), current: low, visible: mainVisible)) == AXFrame(x: 0, y: 657, width: 400, height: 300))

        let oversized = AXFrame(x: 100, y: 100, width: 2000, height: 1200)
        for edge in [Edge.top, .bottom, .left, .right] {
            let result = try #require(Geometry.resolve(.push(edge), current: oversized, visible: mainVisible))
            #expect(result == AXFrame(x: 0, y: 25, width: 2000, height: 1200))
        }
    }

    // MARK: - Size and position

    @Test func sizeAndPositionAreExactWithoutClamping() throws {
        let sized = try #require(Geometry.resolve(.size(width: 1920, height: 1080), current: current, visible: mainVisible))
        #expect(sized == AXFrame(x: 100, y: 100, width: 1920, height: 1080))

        let positioned = try #require(Geometry.resolve(.position(x: -100, y: 50), current: current, visible: mainVisible))
        #expect(positioned == AXFrame(x: -100, y: 50, width: 800, height: 600))

        let huge = try #require(Geometry.resolve(.size(width: 5000, height: 4000), current: current, visible: mainVisible))
        #expect(huge == AXFrame(x: 100, y: 100, width: 5000, height: 4000))
    }

    // MARK: - Custom frames

    @Test func customFrameResolvesFractionsOffsetsAndPixels() throws {
        let corner = CustomFrame(
            x: .fraction(1.0, offset: -424),
            y: .fraction(0, offset: 24),
            width: .pixels(400),
            height: .pixels(600)
        )
        #expect(corner.resolve(in: mainVisible) == AXFrame(x: 1088, y: 49, width: 400, height: 600))

        let mixed = CustomFrame(
            x: .pixels(100),
            y: .pixels(50),
            width: .fraction(0.5, offset: -10),
            height: .fraction(0.5, offset: 0)
        )
        #expect(mixed.resolve(in: mainVisible) == AXFrame(x: 100, y: 75, width: 746, height: 466))

        let oddVisible = AXFrame(x: 0, y: 25, width: 1511, height: 932)
        let odd = CustomFrame(
            x: .fraction(1.0 / 3.0, offset: 10),
            y: .fraction(0, offset: 0),
            width: .fraction(1.0 / 3.0, offset: 0),
            height: .pixels(100)
        )
        #expect(odd.resolve(in: oddVisible) == AXFrame(x: 514, y: 25, width: 504, height: 100))

        let negativeVisible = AXFrame(x: -1680, y: 25, width: 1680, height: 1025)
        let centeredFraction = CustomFrame(
            x: .fraction(0.5, offset: 0),
            y: .fraction(0.5, offset: 0),
            width: .pixels(100),
            height: .pixels(100)
        )
        #expect(centeredFraction.resolve(in: negativeVisible) == AXFrame(x: -840, y: 538, width: 100, height: 100))
    }

    @Test func customFrameRejectsNonPositiveSizesAndGeometryPropagatesNil() throws {
        let zeroPixels = CustomFrame(x: .fraction(0, offset: 0), y: .fraction(0, offset: 0), width: .pixels(0), height: .pixels(100))
        #expect(zeroPixels.resolve(in: mainVisible) == nil)
        let negativePixels = CustomFrame(x: .fraction(0, offset: 0), y: .fraction(0, offset: 0), width: .pixels(-5), height: .pixels(100))
        #expect(negativePixels.resolve(in: mainVisible) == nil)
        let zeroFraction = CustomFrame(x: .fraction(0, offset: 0), y: .fraction(0, offset: 0), width: .fraction(0, offset: 0), height: .pixels(100))
        #expect(zeroFraction.resolve(in: mainVisible) == nil)
        let offsetNegative = CustomFrame(x: .fraction(0, offset: 0), y: .fraction(0, offset: 0), width: .fraction(0.1, offset: -200), height: .pixels(100))
        #expect(offsetNegative.resolve(in: mainVisible) == nil)

        #expect(Geometry.resolve(.custom(zeroPixels), current: current, visible: mainVisible) == nil)
        for rule in [
            FrameRule.fractional(FractionalFrame(x: 0, y: 0, width: 0.5, height: 1)),
            .inset(24),
            .centered(.current),
            .maximizeHeight,
            .maximizeWidth,
            .grow(fraction: 0.1),
            .push(.left),
            .size(width: 10, height: 10),
            .position(x: 0, y: 0)
        ] {
            #expect(Geometry.resolve(rule, current: current, visible: mainVisible) != nil)
        }
    }

    @Test func customFrameRuntimeValidityDependsOnVisibleSize() {
        let frame = CustomFrame(
            x: .pixels(0),
            y: .pixels(0),
            width: .fraction(0.5, offset: -1000),
            height: .pixels(300)
        )
        #expect(frame.resolve(in: AXFrame(x: 0, y: 0, width: 1512, height: 932)) == nil)
        #expect(frame.resolve(in: AXFrame(x: 0, y: 0, width: 3000, height: 932)) == AXFrame(x: 0, y: 0, width: 500, height: 300))
    }

    @Test func customFrameAllowsOffscreenOriginsAndNegativePixels() {
        let leftOffscreen = CustomFrame(
            x: .fraction(0, offset: -500),
            y: .fraction(0, offset: 0),
            width: .pixels(400),
            height: .pixels(300)
        )
        #expect(leftOffscreen.resolve(in: mainVisible) == AXFrame(x: -500, y: 25, width: 400, height: 300))

        let rightOffscreen = CustomFrame(
            x: .fraction(1.0, offset: 50),
            y: .pixels(-10),
            width: .pixels(400),
            height: .pixels(300)
        )
        #expect(rightOffscreen.resolve(in: mainVisible) == AXFrame(x: 1562, y: 15, width: 400, height: 300))
    }

    // MARK: - Display transfer

    @Test func transferNormalizesAndRoundsOnTargetVisibleFrame() {
        let source = AXFrame(x: 0, y: 0, width: 1000, height: 1000)
        let target = AXFrame(x: 2000, y: 0, width: 2000, height: 500)
        let moved = Geometry.transfer(AXFrame(x: 250, y: 100, width: 500, height: 400), source: source, target: target)
        #expect(moved == AXFrame(x: 2500, y: 50, width: 1000, height: 200))

        let rounded = Geometry.transfer(AXFrame(x: 333, y: 111, width: 333, height: 333), source: source, target: target)
        #expect(rounded == AXFrame(x: 2666, y: 56, width: 666, height: 166))
    }

    @Test func transferClampsOutOfBoundsWindows() {
        let source = AXFrame(x: 0, y: 0, width: 1000, height: 1000)
        let target = AXFrame(x: 2000, y: 0, width: 2000, height: 500)

        let fromTopLeft = Geometry.transfer(AXFrame(x: -200, y: -100, width: 600, height: 500), source: source, target: target)
        #expect(fromTopLeft == AXFrame(x: 2000, y: 0, width: 1200, height: 250))

        let fromBottomRight = Geometry.transfer(AXFrame(x: 700, y: 700, width: 600, height: 600), source: source, target: target)
        #expect(fromBottomRight == AXFrame(x: 2800, y: 200, width: 1200, height: 300))

        let oversized = Geometry.transfer(AXFrame(x: 0, y: 0, width: 2000, height: 2000), source: source, target: target)
        #expect(oversized == target)
    }

    // MARK: - Frame matching

    @Test func matchesComparesAllFourEdgesInclusively() {
        let base = AXFrame(x: 100, y: 100, width: 800, height: 600)
        #expect(base.matches(base, tolerance: 0))
        #expect(base.matches(AXFrame(x: 100.5, y: 100, width: 800, height: 600), tolerance: 0.5))
        #expect(!base.matches(AXFrame(x: 100.51, y: 100, width: 800, height: 600), tolerance: 0.5))
        #expect(!base.matches(AXFrame(x: 100, y: 100, width: 801, height: 600), tolerance: 0.5))
        #expect(base.matches(AXFrame(x: 102, y: 102, width: 796, height: 596), tolerance: 2))
        #expect(!base.matches(AXFrame(x: 102.01, y: 100, width: 800, height: 600), tolerance: 2))
        #expect(!base.matches(AXFrame(x: 100, y: 100, width: 800, height: 600.6), tolerance: 0.5))
    }

    @Test func geometryConstantsMatchContract() {
        #expect(Geometry.almostMaximizeGap == 24)
        #expect(Geometry.growStep == 0.1)
        #expect(Geometry.minimumSize == CGSize(width: 200, height: 150))
        #expect(Geometry.reasonableFraction == 0.6)
        #expect(Geometry.reasonableCap == CGSize(width: 1025, height: 900))
        #expect(Geometry.sameFrameTolerance == 0.5)
    }

    @Test func everyBuiltinFractionalSnapStaysInsideVisibleAndQuartersTile() throws {
        let visible = AXFrame(x: 10, y: 25, width: 1441, height: 901)
        let catalog = CommandCatalog()
        var fractionalCount = 0
        for command in catalog.commands {
            guard case .frame(.fractional(let fraction)) = command.action else { continue }
            fractionalCount += 1
            let resolved = try #require(Geometry.resolve(.fractional(fraction), current: current, visible: visible))
            #expect(resolved.minX >= visible.minX, "\(command.id)")
            #expect(resolved.maxX <= visible.maxX, "\(command.id)")
            #expect(resolved.minY >= visible.minY, "\(command.id)")
            #expect(resolved.maxY <= visible.maxY, "\(command.id)")
            #expect(resolved.width > 0, "\(command.id)")
            #expect(resolved.height > 0, "\(command.id)")
        }
        #expect(fractionalCount == 1 + 9 + 7 + 4 + 6)

        func frame(_ id: CommandID) throws -> AXFrame {
            let command = try #require(catalog[id])
            guard case .frame(let rule) = command.action else {
                Issue.record("\(id) is not a frame command")
                return visible
            }
            return try #require(Geometry.resolve(rule, current: current, visible: visible))
        }
        let topLeft = try frame(.topLeftQuarter)
        let topRight = try frame(.topRightQuarter)
        let bottomLeft = try frame(.bottomLeftQuarter)
        let bottomRight = try frame(.bottomRightQuarter)
        #expect(topLeft.maxX == topRight.minX)
        #expect(bottomLeft.maxX == bottomRight.minX)
        #expect(topLeft.maxY == bottomLeft.minY)
        #expect(topRight.maxY == bottomRight.minY)
        #expect(topLeft.minX == visible.minX && topLeft.minY == visible.minY)
        #expect(bottomRight.maxX == visible.maxX && bottomRight.maxY == visible.maxY)
        #expect(topLeft.width + topRight.width == visible.width)
        #expect(topLeft.height + bottomLeft.height == visible.height)

        let sixths = try [CommandID.topLeftSixth, .topCenterSixth, .topRightSixth, .bottomLeftSixth, .bottomCenterSixth, .bottomRightSixth].map(frame)
        #expect(sixths[0].maxX == sixths[1].minX)
        #expect(sixths[1].maxX == sixths[2].minX)
        #expect(sixths[3].maxX == sixths[4].minX)
        #expect(sixths[4].maxX == sixths[5].minX)
        #expect(sixths[0].maxY == sixths[3].minY)
        #expect(sixths[1].maxY == sixths[4].minY)
        #expect(sixths[2].maxY == sixths[5].minY)

        let verticalThirds = try [frame(.topThird), frame(.middleThird), frame(.bottomThird)]
        #expect(verticalThirds[0].maxY == verticalThirds[1].minY)
        #expect(verticalThirds[1].maxY == verticalThirds[2].minY)
        #expect(verticalThirds[0].minY == visible.minY)
        #expect(verticalThirds[2].maxY == visible.maxY)
        #expect(verticalThirds[0].height + verticalThirds[1].height + verticalThirds[2].height == visible.height)

        let horizontalFourths = try [frame(.firstFourth), frame(.secondFourth), frame(.thirdFourth), frame(.lastFourth)]
        for (left, right) in zip(horizontalFourths, horizontalFourths.dropFirst()) {
            #expect(left.maxX == right.minX)
        }
        #expect(horizontalFourths.first?.minX == visible.minX)
        #expect(horizontalFourths.last?.maxX == visible.maxX)
    }

    @Test func axFrameAccessorsAndCenter() {
        let frame = AXFrame(x: 10, y: 20, width: 100, height: 50)
        #expect(frame.minX == 10)
        #expect(frame.maxX == 110)
        #expect(frame.minY == 20)
        #expect(frame.maxY == 70)
        #expect(frame.midX == 60)
        #expect(frame.midY == 45)
        #expect(frame.center == CGPoint(x: 60, y: 45))
        #expect(frame.rect == CGRect(x: 10, y: 20, width: 100, height: 50))
    }

    private func pointwiseEqual(_ lhs: CGFloat, _ rhs: CGFloat) {
        #expect(lhs == rhs)
    }
}
