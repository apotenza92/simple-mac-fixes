import CoreGraphics

/// A picture of a setup for Settings: sample windows placed by the real planner on a sample
/// screen, one block for each zone. Pure, so a test can check it without any drawing.
public struct ZoneSample: Sendable, Equatable {
    /// One zone's sample windows.
    public struct Block: Sendable, Equatable {
        public let zone: Zone
        /// The windows, back to front, so the last one is in front.
        public let windows: [CGRect]
        /// The room round all the windows of the zone.
        public var bounds: CGRect { windows.dropFirst().reduce(windows[0]) { $0.union($1) } }
    }

    /// The sample screen's usable area. Its origin is zero.
    public let screen: CGRect
    /// The zones that have windows, in the setup's order (back to front).
    public let blocks: [Block]

    /// The usable part of the user's 2560 × 1440 screen: the plan is the one that screen gets.
    public static let sampleScreen = CGRect(origin: .zero, size: AppProfiles.referenceArea)
    /// The space from the screen's edges to the sample windows, as with a small maximize gap.
    public static let sampleGap: CGFloat = 16

    /// The sample windows are this share of their usual size, so a small picture shows each zone
    /// and its name instead of windows piled on one another. The planner places them by the same rules.
    public static let sampleWindowScale: CGFloat = 0.55

    /// Three sample windows in each zone of places, a main window and three round it in a Main
    /// and around zone. Every window has the zone's own size for other apps, or a shape's size
    /// in a Main and around zone, both at `sampleWindowScale`. The planner runs once, with no Accessibility calls.
    public static func make(setup: ArrangeSetup, screen: CGRect = sampleScreen) -> ZoneSample {
        let setup = setup.normalized()
        var entries: [PlanEntry] = []
        func small(_ size: CGSize) -> CGSize {
            CGSize(width: size.width * sampleWindowScale, height: size.height * sampleWindowScale)
        }
        var mainIDs = Set<Int>()
        for zone in setup.zones {
            if zone.isMainAndAround {
                let main = small(AppShape.document.rule.size(on: screen.size))
                let around = small(AppShape.threePanes.rule.size(on: screen.size))
                for position in 0..<4 {
                    let id = entries.count
                    let app = PlanApp(zone: zone.id, size: position == 0 ? main : around,
                                      isHull: position == 0, mainRank: position == 0 ? 0 : nil)
                    entries.append(PlanEntry(id: id, frame: .zero, depth: position, app: app))
                    if position == 0 { mainIDs.insert(id) }
                }
            } else {
                for position in 0..<3 {
                    let id = entries.count
                    let app = PlanApp(zone: zone.id, size: small(zone.otherAppsSize.size))
                    entries.append(PlanEntry(id: id, frame: .zero, depth: position, app: app))
                }
            }
        }
        let plan = ArrangePlanner.plan(entries: entries, area: screen, gap: sampleGap, screen: screen.size, setup: setup)
        var blocks: [Block] = []
        for zone in setup.zones {
            // Back to front: the main window last, the others by depth (the first entry in front).
            let targets = plan.targets.filter { $0.zone == zone.id }
            let ordered = targets.sorted {
                (mainIDs.contains($0.id) ? 1 : 0, -$0.id) < (mainIDs.contains($1.id) ? 1 : 0, -$1.id)
            }
            guard !ordered.isEmpty else { continue }
            blocks.append(Block(zone: zone, windows: ordered.map(\.trimmed)))
        }
        return ZoneSample(screen: screen, blocks: blocks)
    }
}
