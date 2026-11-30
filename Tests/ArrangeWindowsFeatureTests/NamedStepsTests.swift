import XCTest
@testable import ArrangeWindowsFeature

/// The steps of the sliders for Overlap (Cover) and Size in the Zones window.
final class NamedStepsTests: XCTestCase {
    func testTheDefaultsAreSteps() {
        let defaults = MainAndAround()
        XCTAssertTrue(NamedSteps.cover.steps.contains { $0.value == defaults.overlap })
        XCTAssertTrue(NamedSteps.aroundSize.steps.contains { $0.value == defaults.aroundShare })
        XCTAssertEqual(NamedSteps.cover.name(for: defaults.overlap), "70%")
        XCTAssertEqual(NamedSteps.aroundSize.name(for: defaults.aroundShare), "65%")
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
            let values = steps.steps.map(\.value)
            XCTAssertEqual(values, values.sorted())
            XCTAssertEqual(Set(values).count, values.count)
            XCTAssertEqual(values.first, range.lowerBound)
            XCTAssertEqual(values.last, range.upperBound)
        }
    }

    func testTheStepsAreEvery5PercentAndNamedByTheirPercentage() {
        XCTAssertEqual(NamedSteps.aroundSize.steps.map(\.name),
                       ["40%", "45%", "50%", "55%", "60%", "65%", "70%", "75%", "80%"])
        XCTAssertEqual(NamedSteps.cover.steps.count, 11)
        XCTAssertEqual(NamedSteps.cover.steps.map(\.value).last, 0.9)
    }

    func testAValueBetweenStepsShowsTheNearestStep() {
        let cover = NamedSteps.cover
        XCTAssertEqual(cover.name(for: 0.4), "40%")
        XCTAssertEqual(cover.name(for: 0.62), "60%")
        XCTAssertEqual(cover.name(for: 0.68), "70%")
        XCTAssertEqual(cover.name(for: 0.88), "90%")
        let size = NamedSteps.aroundSize
        XCTAssertEqual(size.name(for: 0.66), "65%")
        XCTAssertEqual(size.name(for: 0.79), "80%")
    }

    func testAValueOutsideTheRangeShowsTheEndStep() {
        XCTAssertEqual(NamedSteps.cover.nearestIndex(to: 0), 0)
        XCTAssertEqual(NamedSteps.cover.nearestIndex(to: 5), NamedSteps.cover.steps.count - 1)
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
