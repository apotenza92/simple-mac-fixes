import CoreGraphics

/// The Main and around layout (the standard Middle zone), after John Siracusa's "boat" of Terminal windows: one main window (the
/// hull) in the centre, and the other windows round it. They sit on the hull's corners first
/// (the corner star, at the user's request: corners, not edges), then stick out from its left
/// and right sides between them, further out than the corners (the boat, as in the video), then
/// again on the corners, a step further out each round.
///
/// Engine words: hull = a main window (UI: Main app); satellite = a window round it (UI: Around
/// app).
///
/// Every window keeps a part that no other window of the zone covers: the outer part of each
/// window round the hull, and the middle of the hull's top and bottom edges.
extension WindowLayout {
    public enum StarPlace: Int, CaseIterable, Sendable {
        // The fill order (the user's choice): the corners clockwise from the top right, then
        // the sides, right before left.
        case topRight, bottomRight, bottomLeft, topLeft, right, left

        /// The corner of the window that faces away from the hull.
        var outerCorner: Corner {
            switch self {
            case .topLeft: .topLeft
            case .topRight: .topRight
            case .bottomLeft, .left: .bottomLeft
            case .bottomRight, .right: .bottomRight
            }
        }
    }

    public struct Star: Equatable, Sendable {
        public let hull: CGRect
        /// In the order the places fill: one round of the six places from the start, then again
        /// further out.
        public let satellites: [Slot]
        /// The place of each satellite.
        public let places: [StarPlace]
    }

    /// The places windows go round the hull, in the order they fill: one unbroken round of the
    /// six places in `direction` (the owner's request), clockwise top right, right, bottom right,
    /// bottom left, left, top left. A corner or a side start goes first; top and bottom have no
    /// place, so they begin the round at the next corner in `direction`.
    public static func places(hulls: Int, start: AroundStart = .topRight,
                              direction: AroundDirection = .clockwise) -> [StarPlace] {
        let ring: [StarPlace] = [.topRight, .right, .bottomRight, .bottomLeft, .left, .topLeft]
        let clockwise = direction == .clockwise
        let first: Int = switch start {
        case .topRight: 0
        case .right: 1
        case .bottomRight: 2
        case .bottomLeft: 3
        case .left: 4
        case .topLeft: 5
        case .top: clockwise ? 0 : 5
        case .bottom: clockwise ? 3 : 2
        }
        let turn = clockwise ? 1 : ring.count - 1
        return (0..<ring.count).map { ring[(first + $0 * turn) % ring.count] }
    }

    /// The largest a window round the hull can be, as a share of the hull, so the hull stays the
    /// main window and the star fits. 75%, closer to the windows round the main window in
    /// Siracusa's video (about 75% of its width); 65% before.
    public static let satelliteShare: CGFloat = 0.75
    /// Every Overlap setting is one measure (the owner's request of 4 December 2026: 80% of the
    /// boats and 80% of the oars looked completely different): the share of the area of the
    /// window behind that the window in front hides, so 80% always leaves 20% of it in view. A
    /// window that moves along one edge only (a straight stack of boats) hides that share of the
    /// length; a window that lies over another across and down by the same share each way (an
    /// oar at a boat's corner, a Diagonal zone, a diagonal stack) hides the square of that share,
    /// so each way takes the square root. Before, each way took the whole share, and 80% hid only
    /// 64% of an oar.
    public static func shareEachWay(hiding area: CGFloat) -> CGFloat {
        sqrt(min(max(area, 0), 1))
    }

    /// Oar overlap: how much of a window on a corner of the boat the boat hides: 50%, so 71% of
    /// it lies over the boat each way (the look of the 70% each way that the owner chose on
    /// 2 December 2026, from a drawing on a screenshot; it hid 49%). 90%, 85% and 75% each way were
    /// tried the same day; 50% each way before, from the frames of Siracusa's video. 80% since
    /// 10 December 2026: the owner's own value became the default for a new install.
    public static let overlap: CGFloat = 0.8
    /// Diagonal overlap: how much of each window of a Diagonal zone the next one hides. Its own
    /// value, not the boats' (the owner's choice: 95% each way, so 5% of each window shows past
    /// the next one across and down; now 90% of the area, the same look).
    public static let diagonalOverlap: CGFloat = 0.9
    /// Boat overlap: how much of each boat the boat in front of it hides (the owner's request of
    /// 4 December 2026: the oars had an Overlap and the boats none). 90%, the same as Diagonal
    /// overlap (the owner's request of 6 December 2026: "default overlap of 90 for diagonal
    /// things"; 95% before, from a straight stack). 85% since 22 December 2026: the owner's own
    /// value became the default.
    public static let boatOverlap: CGFloat = 0.85

    /// The step from one boat of a stack to the next, for boats of `size` of which the next boat
    /// hides `overlap` of the area. Every stack is diagonal (the owner's request of 6 December
    /// 2026: the straight stack was removed), so a boat moves across and down by the same share.
    public static func boatStep(for size: CGSize, overlap: CGFloat) -> CGSize {
        let shows = 1 - shareEachWay(hiding: overlap)
        return CGSize(width: (size.width * shows).rounded(), height: (size.height * shows).rounded())
    }

    /// The least step of a boat stack that does not fit its room: a title bar's height.
    public static let leastBoatStep: CGFloat = 28

    /// `step` made smaller when `count` boats of `boat` size do not fit in `inner` with it (the
    /// owner's report of 5 December 2026: on a laptop the boats jumped and did not settle). The
    /// boats keep their size and lie further over one another, down to `leastBoatStep`; only a
    /// stack that does not fit even then gets smaller boats (`stack(count:in:step:stack:)`).
    /// Before, the step stayed and the boats got shorter, and an app that did not take the
    /// shorter size was placed again and again.
    public static func fitting(_ step: CGSize, boat: CGSize, count: Int, in inner: CGRect) -> CGSize {
        guard count > 1 else { return step }
        let steps = CGFloat(count - 1)
        func fit(_ length: CGFloat, room: CGFloat, size: CGFloat) -> CGFloat {
            let most = ((room - size) / steps).rounded(.down)
            return length > most ? max(most, min(length, leastBoatStep)) : length
        }
        return CGSize(width: fit(step.width, room: inner.width, size: boat.width),
                      height: fit(step.height, room: inner.height, size: boat.height))
    }

    /// `hull` is the main window's size and `satellite` the size of every window round it.
    /// `overlap` is how much of a corner window lies over the hull, `aroundShare` the largest a
    /// window round the hull can be as a share of it (UI: Cover and Size), and `step` how far out
    /// each round goes (the zone's spacing). With several hulls, `hull` is the whole stack, and
    /// every window round it goes round the whole stack (the owner's request of 6 December 2026:
    /// the window at the top right went next to the front boat only). The windows at the stack's
    /// top right and bottom left corners moved in by the stack's steps before, to lie over a
    /// boat by the overlap share (an earlier report: in a diagonal stack the overlap looked
    /// smaller than its percentage); that was removed.
    public static func star(hull: CGSize, satellite: CGSize, count: Int, in area: CGRect,
                            gap: CGFloat = margin, places cycle: [StarPlace] = places(hulls: 1),
                            screen: CGSize? = nil, overlap: CGFloat = WindowLayout.overlap,
                            aroundShare: CGFloat = WindowLayout.satelliteShare, step: CGSize = WindowLayout.step) -> Star {
        // Every window keeps its own size (the owner's request of 2 December 2026: "just keep
        // sizes consistent"; T3 Code and Calendar, both Medium, came out at two sizes). Before,
        // a window round the hull was at most `aroundShare` of the hull, and a star that did not
        // fit got smaller, the hull too. `aroundShare` and `screen` are no longer used.
        _ = (aroundShare, screen)
        let inner = area.insetBy(dx: gap, dy: gap)
        let built = build(hull: hull, satellite: satellite, count: count, scale: 1, cycle: cycle,
                          keepHull: true, overlap: CGSize(width: overlap, height: overlap), step: step)
        // A star that does not fit keeps its sizes and slides its windows towards the hull: each
        // window's distance from the hull's middle gets the same share smaller, across and down,
        // until all fit. So a window that was further out stays further out, and shows that part.
        let centre = CGPoint(x: built.hull.midX, y: built.hull.midY)
        var across: CGFloat = 1, down: CGFloat = 1
        for frame in built.satellites {
            let dx = abs(frame.midX - centre.x), dy = abs(frame.midY - centre.y)
            if dx > 0 { across = min(across, max(0, (inner.width - frame.width) / 2 / dx)) }
            if dy > 0 { down = min(down, max(0, (inner.height - frame.height) / 2 / dy)) }
        }
        let star = Built(hull: built.hull, satellites: built.satellites.map { frame in
            frame.offsetBy(dx: (frame.midX - centre.x) * (across - 1), dy: (frame.midY - centre.y) * (down - 1))
        }, places: built.places)
        // Centre the hull on the screen.
        let dx = inner.midX - star.hull.midX
        let dy = inner.midY - star.hull.midY
        func moved(_ rect: CGRect) -> CGRect {
            // On a small screen the star is still larger than the screen: each window round
            // the hull is then pulled back onto it, and shows less of itself (the user's choice).
            keep(CGRect(x: (rect.minX + dx).rounded(), y: (rect.minY + dy).rounded(),
                        width: rect.width.rounded(.down), height: rect.height.rounded(.down)), in: inner)
        }
        let satellites = zip(star.satellites, star.places).map { frame, place -> Slot in
            Slot(frame: moved(frame), freeCorner: place.outerCorner)
        }
        return Star(hull: moved(star.hull), satellites: satellites, places: star.places)
    }

    private struct Built {
        let hull: CGRect
        let satellites: [CGRect]
        let places: [StarPlace]
        var all: [CGRect] { [hull] + satellites }
    }

    /// The smallest share of their size that the windows round the main window get when the star
    /// still does not fit at `smallestShare`.
    static let smallestAroundShare: CGFloat = 0.4

    /// A screen narrower than this is loose (a laptop): there, windows can hide one another.
    static let looseWidth: CGFloat = 1920

    private static func build(hull: CGSize, satellite: CGSize, count: Int, scale: CGFloat,
                              cycle: [StarPlace], keepHull: Bool, overlap: CGSize, step: CGSize,
                              aroundScale: CGFloat = 1) -> Built {
        // On a laptop the hull keeps its size (the user's request: T3 Code bigger). Only the
        // windows round it get smaller, then are pulled onto the screen and can be hidden. On a
        // larger screen the whole star gets smaller, so every window keeps a part in view.
        let hullScale = keepHull ? 1 : scale
        let hullFrame = CGRect(x: 0, y: 0, width: hull.width * hullScale, height: hull.height * hullScale)
        let w = satellite.width * scale * aroundScale
        let h = satellite.height * scale * aroundScale
        // A side window sticks out further than every corner window, in every round, so its
        // outer end shows.
        let rounds = CGFloat(max(0, count - 1) / cycle.count)
        let further = max(96, w * 0.15) + rounds * step.width
        var frames: [CGRect] = []
        var places: [StarPlace] = []
        for index in 0..<count {
            let place = cycle[index % cycle.count]
            let round = CGFloat(index / cycle.count)
            let out = CGSize(width: round * step.width, height: round * step.height)
            let left = hullFrame.minX - w * (1 - overlap.width) - out.width
            let right = hullFrame.maxX - w * overlap.width + out.width
            let top = hullFrame.minY - h * (1 - overlap.height) - out.height
            let bottom = hullFrame.maxY - h * overlap.height + out.height
            let frame: CGRect
            switch place {
            case .topLeft: frame = CGRect(x: left, y: top, width: w, height: h)
            case .topRight: frame = CGRect(x: right, y: top, width: w, height: h)
            case .bottomLeft: frame = CGRect(x: left, y: bottom, width: w, height: h)
            case .bottomRight: frame = CGRect(x: right, y: bottom, width: w, height: h)
            case .left: frame = CGRect(x: left - further, y: hullFrame.midY - h / 2 + out.height, width: w, height: h)
            case .right: frame = CGRect(x: right + further, y: hullFrame.midY - h / 2 + out.height, width: w, height: h)
            }
            frames.append(frame)
            places.append(place)
        }
        return Built(hull: hullFrame, satellites: frames, places: places)
    }

    /// The room for `count` hulls of `size` stacked from top to bottom, each a step down and to
    /// the right from the last.
    public static func stackSize(of size: CGSize, count: Int, step: CGSize = WindowLayout.step) -> CGSize {
        let steps = CGFloat(max(0, count - 1))
        return CGSize(width: size.width + steps * step.width, height: size.height + steps * step.height)
    }

    /// The hulls' places in `block` (the star's hull): one size, each a step down and to the
    /// right from the last (a straight stack was removed at the owner's request of 6 December
    /// 2026). Slot 0 is at the top left; the planner puts the first boat at the top or at the
    /// bottom (`MainAndAround.firstBoat`).
    public static func stack(count: Int, in block: CGRect, step: CGSize = WindowLayout.step) -> [Slot] {
        guard count > 0 else { return [] }
        let steps = CGFloat(count - 1)
        let across = step.width
        // The star can make the block smaller to fit. The steps stay, and the hulls get smaller.
        let size = CGSize(width: max(1, block.width - steps * across), height: max(1, block.height - steps * step.height))
        return (0..<count).map { k in
            let frame = CGRect(x: block.minX + CGFloat(k) * across,
                               y: block.minY + CGFloat(k) * step.height,
                               width: size.width, height: size.height)
            return Slot(frame: frame, freeCorner: .topLeft)
        }
    }

    /// The room for middle `index` (from the left) of `count` middles side by side (Main slots).
    /// One middle has the whole room. Two have half the room's width each, centred at 29% and
    /// 71% of it, between the corner groups, so the two stars hardly overlap. Three have 40% of
    /// the width each, centred at 20%, 50% and 80%: each overlaps the next by a tenth of the room.
    /// Their main windows are at most 30% of the room wide (`threeMiddlesSpacing`), so they do not
    /// overlap.
    public static func middleArea(_ index: Int, of area: CGRect, count: Int = 2) -> CGRect {
        let share: CGFloat, centres: [CGFloat]
        switch count {
        case ...1: return area
        case 2: (share, centres) = (0.5, [0.29, 0.71])
        default: (share, centres) = (0.4, [0.5 - threeMiddlesSpacing, 0.5, 0.5 + threeMiddlesSpacing])
        }
        let width = area.width * share
        let centre = area.minX + area.width * centres[min(max(0, index), centres.count - 1)]
        let x = min(max(area.minX, centre - width / 2), area.maxX - width)
        return CGRect(x: x, y: area.minY, width: width, height: area.height)
    }

    /// The distance between the centres of three middles, as a share of the room.
    public static let threeMiddlesSpacing: CGFloat = 0.3

    /// The order in which `count` middles take hull 1, hull 2 and so on, and the around windows
    /// in turn: with two, the right one first (the user's choice); with three, the centre one,
    /// then the right one, then the left one; with one, that one.
    public static func middleOrder(count: Int) -> [Int] {
        switch count {
        case ...1: [0]
        case 2: [1, 0]
        default: [1, 2, 0]
        }
    }
}
