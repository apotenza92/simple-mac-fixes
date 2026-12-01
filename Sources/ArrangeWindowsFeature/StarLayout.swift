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
    /// How much of a window on a corner lies over the hull, across and down.
    /// Half of each lies over the hull (the owner's choice after the frames of Siracusa's video,
    /// where 10–35% lies over it, on a 6K screen; 70% before, chosen when 40% stuck out too far
    /// on a 2560 screen).
    public static let overlap: CGFloat = 0.5

    /// `hull` is the main window's size and `satellite` the size of every window round it.
    /// `overlap` is how much of a corner window lies over the hull, `aroundShare` the largest a
    /// window round the hull can be as a share of it (UI: Cover and Size), and `step` how far out
    /// each round goes (the zone's spacing).
    public static func star(hull: CGSize, satellite: CGSize, count: Int, in area: CGRect,
                            gap: CGFloat = margin, places cycle: [StarPlace] = places(hulls: 1),
                            screen: CGSize? = nil, overlap: CGFloat = WindowLayout.overlap,
                            aroundShare: CGFloat = WindowLayout.satelliteShare, step: CGSize = WindowLayout.step) -> Star {
        // Shapes count against the whole screen, also for one of several middles (Main slots).
        let shapeWidth = shapeWidth(of: screen ?? area.size)
        let inner = area.insetBy(dx: gap, dy: gap)
        // Smaller than the hull, in the shape the sliding scale gives its width. When the height
        // must be smaller still, the width gets smaller with it, so the shape stays on the scale.
        var satelliteWidth = min(satellite.width, hull.width * aroundShare)
        var satelliteHeight = satelliteWidth / aspectRatio(forWidth: satelliteWidth, screenWidth: shapeWidth)
        let tallest = min(satellite.height, hull.height * aroundShare)
        if satelliteHeight > tallest {
            satelliteHeight = tallest
            satelliteWidth = tallest * aspectRatio(forWidth: satelliteWidth, screenWidth: shapeWidth)
        }
        let satellite = CGSize(width: satelliteWidth, height: satelliteHeight)
        // The hull stays in the centre (the user's request: on a laptop, Finder at the top right
        // pulled T3 Code to the left). Build the star at full size, then make the windows round
        // the hull smaller, down to `smallestShare`, until they fit round it.
        func reach(_ star: Built) -> CGSize {
            let bounds = star.all.reduce(CGRect.null) { $0.union($1) }
            return CGSize(width: 2 * max(star.hull.midX - bounds.minX, bounds.maxX - star.hull.midX),
                          height: 2 * max(star.hull.midY - bounds.minY, bounds.maxY - star.hull.midY))
        }
        var scale: CGFloat = 1
        let keepHull = (screen ?? area.size).width < looseWidth
        let overlap = CGSize(width: overlap, height: overlap)
        var star = build(hull: hull, satellite: satellite, count: count, scale: scale, cycle: cycle,
                         keepHull: keepHull, overlap: overlap, step: step)
        for _ in 0..<20 {
            let size = reach(star)
            let fit = min(inner.width / size.width, inner.height / size.height)
            guard fit < 1, scale > smallestShare else { break }
            scale = max(smallestShare, scale * fit * 0.995)
            star = build(hull: hull, satellite: satellite, count: count, scale: scale, cycle: cycle,
                         keepHull: keepHull, overlap: overlap, step: step)
        }
        // Still too large (large windows round the main window, or a small screen): only the
        // windows round the main window get smaller again, down to `smallestAroundShare`, so they
        // stay round it rather than being pulled in over it (the owner's report: with extra large
        // apps round it, Main and around looked nothing like itself).
        var aroundScale: CGFloat = 1
        for _ in 0..<20 {
            let size = reach(star)
            let fit = min(inner.width / size.width, inner.height / size.height)
            guard fit < 1, aroundScale > smallestAroundShare else { break }
            aroundScale = max(smallestAroundShare, aroundScale * fit * 0.995)
            star = build(hull: hull, satellite: satellite, count: count, scale: scale, cycle: cycle,
                         keepHull: keepHull, overlap: overlap, step: step, aroundScale: aroundScale)
        }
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

    /// The room for `count` hulls of `size` stacked from top to bottom, each a step down from
    /// the last.
    public static func stackSize(of size: CGSize, count: Int, step: CGSize = WindowLayout.step,
                                 stack: BoatStack = .straightDown) -> CGSize {
        let steps = CGFloat(max(0, count - 1))
        let across = stack == .diagonal ? steps * step.width : 0
        return CGSize(width: size.width + across, height: size.height + steps * step.height)
    }

    /// The hulls' places in `block` (the star's hull): one size, straight down from one another a
    /// step at a time (the user's choice over a diagonal). The arranger puts the hull at the back
    /// at the top and each one further in front a step lower, so every hull shows its top strip.
    public static func stack(count: Int, in block: CGRect, step: CGSize = WindowLayout.step,
                             stack: BoatStack = .straightDown) -> [Slot] {
        guard count > 0 else { return [] }
        let steps = CGFloat(count - 1)
        let across = stack == .diagonal ? step.width : 0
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
