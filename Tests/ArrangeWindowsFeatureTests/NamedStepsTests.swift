import XCTest
@testable import ArrangeWindowsFeature

/// The named steps of the sliders for Cover and Size in the Zones window.
final class NamedStepsTests: XCTestCase {
    func testTheDefaultsAreSteps() {
        let defaults = MainAndAround()
        XCTAssertTrue(NamedSteps.cover.steps.contains { $0.value == defaults.overlap })
        XCTAssertTrue(NamedSteps.aroundSize.steps.contains { $0.value == defaults.aroundShare })
        XCTAssertEqual(NamedSteps.cover.name(for: defaults.overlap), "Most")
        XCTAssertEqual(NamedSteps.aroundSize.name(for: defaults.aroundShare), "Medium")
    }

    func testTheFallbackIsTheDefault() {
        let defaults = MainAndAround()
        XCTAssertEqual(NamedSteps.cover.steps[NamedSteps.cover.fallback].value, defaults.overlap)
        XCTAssertEqual(NamedSteps.aroundSize.steps[NamedSteps.aroundSize.fallback].value, defaults.aroundShare)
    }

    func testEveryStepIsInsideItsRange() {
        for step in NamedSteps.cover.steps {
            XCTAssertTrue(MainAndAround.overlapRange.contains(step.value), step.name)
        }
        for step in NamedSteps.aroundSize.steps {
            XCTAssertTrue(MainAndAround.aroundShareRange.contains(step.value), step.name)
        }
    }

    func testTheStepsGoUpAndTheEndsAreTheEndsOfTheRange() {
        for (steps, range) in [(NamedSteps.cover, MainAndAround.overlapRange),
                               (NamedSteps.aroundSize, MainAndAround.aroundShareRange)] {
            XCTAssertEqual(steps.steps.count, 5)
            let values = steps.steps.map(\.value)
            XCTAssertEqual(values, values.sorted())
            XCTAssertEqual(Set(values).count, values.count)
            XCTAssertEqual(values.first, range.lowerBound)
            XCTAssertEqual(values.last, range.upperBound)
        }
    }

    func testTheSizeStepsHaveTheNamesOfTheAppSizes() {
        XCTAssertEqual(NamedSteps.aroundSize.steps.map(\.name),
                       ["Extra small", "Small", "Medium", "Large", "Extra large"])
        XCTAssertEqual(NamedSteps.cover.steps.map(\.name), ["Little", "Some", "Half", "Most", "Nearly all"])
    }

    func testAValueBetweenStepsShowsTheNearestStep() {
        let cover = NamedSteps.cover
        XCTAssertEqual(cover.nearestIndex(to: 0.4), 0)
        XCTAssertEqual(cover.nearestIndex(to: 0.62), 3)
        XCTAssertEqual(cover.nearestIndex(to: 0.58), 2)
        XCTAssertEqual(cover.nearestIndex(to: 0.85), 4)
        XCTAssertEqual(cover.nearestIndex(to: 0.78), 3)
        let size = NamedSteps.aroundSize
        XCTAssertEqual(size.nearestIndex(to: 0.66), 2)
        XCTAssertEqual(size.nearestIndex(to: 0.7), 3)
        XCTAssertEqual(size.nearestIndex(to: 0.44), 0)
        XCTAssertEqual(size.name(for: 0.79), "Extra large")
    }

    func testAValueOutsideTheRangeShowsTheEndStep() {
        XCTAssertEqual(NamedSteps.cover.nearestIndex(to: 0), 0)
        XCTAssertEqual(NamedSteps.cover.nearestIndex(to: 5), 4)
    }

    func testAValueThatIsNotANumberShowsTheDefault() {
        XCTAssertEqual(NamedSteps.cover.nearestIndex(to: .nan), NamedSteps.cover.fallback)
        XCTAssertEqual(NamedSteps.aroundSize.nearestIndex(to: .infinity), NamedSteps.aroundSize.fallback)
    }

    func testEachStepIsItsOwnNearestStep() {
        for steps in [NamedSteps.cover, NamedSteps.aroundSize] {
            for (index, step) in steps.steps.enumerated() {
                XCTAssertEqual(steps.nearestIndex(to: step.value), index)
            }
        }
    }

    /// A step that the slider stores goes through the model unchanged.
    func testAStepGoesThroughTheModel() {
        var model = ZoneEditorModel(setup: .standard, selectedID: "middle")
        let step = NamedSteps.cover.steps[1]
        model.setCover(step.value, for: "middle")
        guard case .mainAndAround(let values) = model.selectedZone.layout else { return XCTFail("not Main and around") }
        XCTAssertEqual(values.overlap, step.value)
        XCTAssertEqual(NamedSteps.cover.name(for: values.overlap), step.name)
    }
}
