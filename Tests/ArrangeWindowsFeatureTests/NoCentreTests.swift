import XCTest
@testable import ArrangeWindowsFeature

/// A Centre and around zone whose windows are all listed as around: the centre stays empty, and
/// each window goes where it would go round a real centre window of the same size (the owner's
/// request of 9 December 2026).
final class NoCentreTests: XCTestCase {
    func testWindowsAroundAnEmptyCentreTakeTheirUsualPlaces() {
        let screens: [(CGRect, CGSize)] = [
            (CGRect(x: 0, y: 0, width: 2560, height: 1336), CGSize(width: 1050, height: 763)),
            (CGRect(x: 0, y: 0, width: 3440, height: 1336), CGSize(width: 600, height: 450)),
            (CGRect(x: 0, y: 0, width: 1470, height: 890), CGSize(width: 588, height: 470)),
        ]
        for (area, size) in screens {
            for count in 1...4 {
                let around = (0..<count).map { PlanApp(zone: "middle", size: size, rank: $0, neverHull: true) }
                // The same windows round a centre window of their size, the window in front.
                let withCentre = [PlanApp(zone: "middle", size: size, rank: nil)]
                    + (0..<count).map { PlanApp(zone: "middle", size: size, rank: $0, neverHull: true) }
                let empty = frames(around, area: area)
                let real = frames(withCentre, area: area)
                XCTAssertTrue(empty.main.isEmpty, "no window takes the centre")
                XCTAssertEqual(empty.around, Array(real.around), "\(count) windows on \(area.size)")
            }
        }
    }

    private func frames(_ apps: [PlanApp], area: CGRect) -> (main: [CGRect], around: [CGRect]) {
        let entries = apps.enumerated().map { index, app in
            PlanEntry(id: index, frame: CGRect(x: 100 * index, y: 100, width: 800, height: 600),
                      depth: index, app: app)
        }
        let plan = ArrangePlanner.plan(entries: entries, area: area, gap: 8, setup: .standard)
        // Around windows in the order of their list, so the two plans compare place by place.
        let targets = plan.targets.sorted { (apps[$0.id].rank ?? -1) < (apps[$1.id].rank ?? -1) }
        return (targets.filter { $0.role == .main }.map(\.frame),
                targets.filter { $0.role == .around }.map(\.frame))
    }
}
