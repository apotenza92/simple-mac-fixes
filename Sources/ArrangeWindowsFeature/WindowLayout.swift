import CoreGraphics

/// Where each window of one zone goes.
///
/// A window always shows a part to click when one of its corners is outside every other
/// window of its zone: then that corner shows whichever of them is in front. Steps into the
/// corner puts every window's corner on the screen's corner, one step apart along the edges,
/// so the windows stay tight in the corner. A diamond puts each window the furthest out in one
/// of four directions, which needs about half the room of a diagonal.
///
/// Every place (a slot) is the size of the largest window of the zone. A smaller window
/// sits against its slot's free corner, so that corner stays free.
public enum WindowLayout {
    /// The space between the windows and the edges of the screen when none is given.
    /// The app passes the gap chosen for maximized windows.
    public static let margin: CGFloat = 8
    /// How far apart the places are: wider than tall, so the free corners are easy to hit.
    public static let step = CGSize(width: 48, height: 32)
    /// The closest places, used when many windows must fit. Still a part to click.
    public static let minimumStep = CGSize(width: 24, height: 16)

    public enum Corner: CaseIterable, Sendable {
        case topLeft, topRight, bottomLeft, bottomRight

        func point(of rect: CGRect) -> CGPoint {
            switch self {
            case .topLeft: CGPoint(x: rect.minX, y: rect.minY)
            case .topRight: CGPoint(x: rect.maxX, y: rect.minY)
            case .bottomLeft: CGPoint(x: rect.minX, y: rect.maxY)
            case .bottomRight: CGPoint(x: rect.maxX, y: rect.maxY)
            }
        }

        /// A point just inside the corner, for testing what covers it.
        func inside(_ rect: CGRect, by inset: CGFloat = 1) -> CGPoint {
            let point = point(of: rect)
            return CGPoint(x: point.x + (self == .topLeft || self == .bottomLeft ? inset : -inset),
                           y: point.y + (self == .topLeft || self == .topRight ? inset : -inset))
        }
    }

    /// One place for a window, with the corner of it that no other place covers.
    public struct Slot: Equatable, Sendable {
        public let frame: CGRect
        public let freeCorner: Corner
    }

    /// The places for `count` windows in screen coordinates with y down. `area` is the zone's
    /// room: the part of the screen that windows can use (without the menu bar and the Dock), or
    /// a share of it. `size` is the largest window of the zone. The anchor puts the block of places
    /// in a corner, along an edge (centred on it) or in the middle of the room. When the places
    /// do not fit, they come closer first, then get smaller.
    /// `.mainAndAround` is not a pattern of places (see `star`); here it gives a diamond.
    public static func slots(count: Int, size: CGSize, anchor: ZoneAnchor, layout: ZoneLayout,
                             spacing: ZoneSpacing = .normal, in area: CGRect,
                             gap: CGFloat = margin, overlap: CGFloat? = nil) -> [Slot] {
        guard count > 0 else { return [] }
        let inner = area.insetBy(dx: gap, dy: gap)
        // Steps into the corner keeps the windows tight in the screen's corner, at the user's
        // request: each window touches the corner with its own corner, and the windows step along
        // the screen's edges from there. Each window's corner on the screen's corner is then
        // outside every other window, whatever their sizes, and all those corners lie in one small
        // area (for chat, the area other zones keep clear: `trim`).
        let stepsCorner: Corner? = if case .cornerSteps = layout { anchor.corner } else { nil }
        let points: [(x: Int, y: Int)]
        if let stepsCorner {
            points = chain(count: count, towards: stepsCorner)
        } else if case .diagonal = layout {
            // At a corner place the steps go along that corner's diagonal, out of the corner.
            switch anchor.corner {
            case .topRight?, .bottomLeft?: points = (0..<count).map { (count - 1 - $0, $0) }
            default: points = diagonal(count: count)
            }
        } else {
            points = diamond(count: count)
        }
        let span = CGFloat(points.map(\.x).max() ?? 0)
        let spanDown = CGFloat(points.map(\.y).max() ?? 0)
        var step = spacing.step
        let minimumStep = spacing.minimumStep
        // With a Diagonal overlap, each window hides that share of the area of the last one: it
        // lies the square root of the share over it, across and down (`shareEachWay`), so the step
        // is the rest of the largest window. With none, the spacing's fixed step.
        if let overlap {
            let shown = 1 - shareEachWay(hiding: overlap)
            step = CGSize(width: max(minimumStep.width, (size.width * shown).rounded()),
                          height: max(minimumStep.height, (size.height * shown).rounded()))
        }
        var width = min(size.width, inner.width)
        var height = min(size.height, inner.height)
        // Windows get no smaller than `smallestShare` of their size. On a small screen the
        // places then run past the screen and are pulled back onto it, so windows overlap more
        // and some can be hidden: usable windows count for more than a part of each in view.
        let smallest = CGSize(width: width * smallestShare, height: height * smallestShare)
        if span > 0 {
            step.width = max(minimumStep.width, min(step.width, (inner.width - width) / span))
            width = max(smallest.width, min(width, inner.width - span * step.width))
        }
        if spanDown > 0 {
            step.height = max(minimumStep.height, min(step.height, (inner.height - height) / spanDown))
            height = max(smallest.height, min(height, inner.height - spanDown * step.height))
        }
        width = width.rounded(.down)
        height = height.rounded(.down)
        let block = CGSize(width: width + span * step.width, height: height + spanDown * step.height)
        let origin = anchor.origin(of: block, in: inner)
        let frames = points.map { point in
            keep(CGRect(x: (origin.x + CGFloat(point.x) * step.width).rounded(),
                        y: (origin.y + CGFloat(point.y) * step.height).rounded(),
                        width: width, height: height), in: inner)
        }
        let centre = CGPoint(x: span / 2, y: spanDown / 2)
        return frames.enumerated().map { index, frame in
            let corner = stepsCorner
                ?? freeCorner(of: index, in: frames, towards: points[index], from: centre)
            return Slot(frame: frame, freeCorner: corner)
        }
    }

    /// The user's sliding scale of window shapes: small windows square, then 4:3, √2 (the
    /// shape of A paper), 3:2 and 16:9 as they get wider. Bands are shares of the screen's
    /// width, so a laptop's windows, a larger share of a smaller screen, are wider in shape and
    /// so shorter.
    /// The width the shape bands count against: an ultrawide counts as the user's 2560 screen
    /// (its extra width is room, not larger shapes: 800-wide chat windows came out square on
    /// 3440 × 1440). The usable areas' own ratio, 2560 × 1336.
    public static func shapeWidth(of screen: CGSize) -> CGFloat {
        min(screen.width, screen.height * 2560 / 1336)
    }

    public static func aspectRatio(forWidth width: CGFloat, screenWidth: CGFloat) -> CGFloat {
        let share = width / max(1, screenWidth)
        switch share {
        case ..<0.28: return 1
        case ..<0.36: return 4.0 / 3.0
        case ..<0.44: return 2.0.squareRoot()
        case ..<0.52: return 3.0 / 2.0
        default: return 16.0 / 9.0
        }
    }

    /// How small a window can get to keep a part of every window in view. Below it, on small
    /// screens, windows overlap more instead (the user's request for laptops).
    public static let smallestShare: CGFloat = 0.75

    /// A frame moved, as little as it can be, to lie on `area`.
    static func keep(_ frame: CGRect, in area: CGRect) -> CGRect {
        CGRect(x: max(area.minX, min(frame.minX, area.maxX - frame.width)),
               y: max(area.minY, min(frame.minY, area.maxY - frame.height)),
               width: min(frame.width, area.width), height: min(frame.height, area.height))
    }

    /// Places in a line across the screen's corner, in steps: each window's corner on the
    /// screen's corner is one step along each edge from the last. Corner points, in steps from
    /// the zone's corner: (0, n-1), (1, n-2) … (n-1, 0).
    static func chain(count: Int, towards corner: Corner) -> [(x: Int, y: Int)] {
        (0..<count).map { k in
            switch corner {
            case .topLeft: (k, count - 1 - k)
            case .topRight, .bottomLeft: (k, k)
            case .bottomRight: (count - 1 - k, k)
            }
        }
    }

    /// Where a window of `size` goes in its slot: against the slot's free corner.
    public static func frame(of size: CGSize, in slot: Slot) -> CGRect {
        let width = min(size.width, slot.frame.width)
        let height = min(size.height, slot.frame.height)
        let x = slot.freeCorner == .topLeft || slot.freeCorner == .bottomLeft
            ? slot.frame.minX : slot.frame.maxX - width
        let y = slot.freeCorner == .topLeft || slot.freeCorner == .topRight
            ? slot.frame.minY : slot.frame.maxY - height
        return CGRect(x: x, y: y, width: width, height: height)
    }

    /// Which window goes to which slot: each window to the place nearest to where it is,
    /// closest pairs first, so arranging again moves nothing. Returns a slot for each window.
    public static func assign(current: [CGRect], sizes: [CGSize], to slots: [Slot]) -> [Int] {
        var pairs: [(window: Int, slot: Int, distance: CGFloat)] = []
        for window in current.indices {
            for slot in slots.indices {
                let target = frame(of: sizes[window], in: slots[slot])
                pairs.append((window, slot, hypot(current[window].minX - target.minX,
                                                  current[window].minY - target.minY)))
            }
        }
        pairs.sort { ($0.distance, $0.window, $0.slot) < ($1.distance, $1.window, $1.slot) }
        var result = Array(repeating: -1, count: current.count)
        var taken = Set<Int>()
        for pair in pairs where result[pair.window] < 0 && !taken.contains(pair.slot) {
            result[pair.window] = pair.slot
            taken.insert(pair.slot)
        }
        return result
    }

    /// Which window goes to which slot, when some apps have a place in their zone's order:
    /// those take the slots in `fillOrder`, first app first (windows of one app keep the order
    /// they are in now along `fillOrder`); the others go to the nearest free slots (`assign`).
    public static func order(ranks: [Int?], current: [CGRect], sizes: [CGSize], slots: [Slot],
                             fillOrder: [Int]) -> [Int] {
        var result = Array(repeating: -1, count: current.count)
        let ranked = current.indices.filter { ranks[$0] != nil }.sorted { a, b in
            if ranks[a]! != ranks[b]! { return ranks[a]! < ranks[b]! }
            let placeA = fillOrder.firstIndex(of: nearest(current[a], sizes[a], slots)) ?? 0
            let placeB = fillOrder.firstIndex(of: nearest(current[b], sizes[b], slots)) ?? 0
            return (placeA, a) < (placeB, b)
        }
        var free = fillOrder
        for window in ranked {
            result[window] = free.removeFirst()
        }
        let others = current.indices.filter { ranks[$0] == nil }
        let otherSlots = free.map { slots[$0] }
        let assignment = assign(current: others.map { current[$0] }, sizes: others.map { sizes[$0] }, to: otherSlots)
        for (position, window) in others.enumerated() {
            result[window] = free[assignment[position]]
        }
        return result
    }

    private static func nearest(_ frame: CGRect, _ size: CGSize, _ slots: [Slot]) -> Int {
        slots.indices.min { a, b in
            let ta = self.frame(of: size, in: slots[a]), tb = self.frame(of: size, in: slots[b])
            return hypot(frame.minX - ta.minX, frame.minY - ta.minY) < hypot(frame.minX - tb.minX, frame.minY - tb.minY)
        } ?? 0
    }

    /// Places in the classic cascade: each a step down and to the right of the last. Needs about
    /// twice the room of a diamond (8 windows: 7 steps each way, against 4).
    static func diagonal(count: Int) -> [(x: Int, y: Int)] {
        (0..<count).map { ($0, $0) }
    }

    /// Places on the edge of a diamond, in steps, spread evenly round it: from the top
    /// clockwise. 4k places fit on a diamond k steps from its middle.
    static func diamond(count: Int) -> [(x: Int, y: Int)] {
        guard count > 1 else { return [(0, 0)] }
        let k = (count + 3) / 4
        var ring: [(x: Int, y: Int)] = []
        for t in 0..<k { ring.append((k + t, t)) }          // top to right
        for t in 0..<k { ring.append((2 * k - t, k + t)) }  // right to bottom
        for t in 0..<k { ring.append((k - t, 2 * k - t)) }  // bottom to left
        for t in 0..<k { ring.append((t, k - t)) }          // left to top
        let used = (0..<count).map { ring[$0 * ring.count / count] }
        // Start at the top-left of what is used, so no room is left empty.
        let minX = used.map(\.x).min() ?? 0
        let minY = used.map(\.y).min() ?? 0
        return used.map { ($0.x - minX, $0.y - minY) }
    }

    /// The corner of a place that no other place covers, preferring the one that faces
    /// away from the diamond's middle.
    private static func freeCorner(of index: Int, in frames: [CGRect], towards point: (x: Int, y: Int),
                                   from centre: CGPoint) -> Corner {
        let right = CGFloat(point.x) >= centre.x
        let below = CGFloat(point.y) > centre.y
        let facing: Corner = below ? (right ? .bottomRight : .bottomLeft) : (right ? .topRight : .topLeft)
        let order = [facing] + Corner.allCases.filter { $0 != facing }
        let others = frames.enumerated().filter { $0.offset != index }.map(\.element)
        return order.first { corner in
            let point = corner.inside(frames[index])
            return !others.contains { $0.contains(point) }
        } ?? facing
    }
}

extension ZoneAnchor {
    /// -1 at the left, 0 in the middle, 1 at the right.
    var across: Int {
        switch self {
        case .topLeft, .left, .bottomLeft: -1
        case .top, .middle, .bottom: 0
        case .topRight, .right, .bottomRight: 1
        }
    }

    /// -1 at the top, 0 in the middle, 1 at the bottom.
    var down: Int {
        switch self {
        case .topLeft, .top, .topRight: -1
        case .left, .middle, .right: 0
        case .bottomLeft, .bottom, .bottomRight: 1
        }
    }

    /// The share of the room, across or down, that a Main and around zone away from the middle
    /// takes at its place. The whole room made the star fill the screen, so a zone at a corner
    /// showed in the middle (the owner's report).
    static let placedStarShare: CGFloat = 2.0 / 3.0

    /// The part of `room` that a Main and around zone at this place builds its star in: the whole
    /// room in the middle; at an edge or a corner, `placedStarShare` of the room along each
    /// direction the place leans to, against those edges.
    func starRoom(in room: CGRect) -> CGRect {
        let width = across == 0 ? room.width : (room.width * Self.placedStarShare).rounded()
        let height = down == 0 ? room.height : (room.height * Self.placedStarShare).rounded()
        return CGRect(origin: origin(of: CGSize(width: width, height: height), in: room),
                      size: CGSize(width: width, height: height))
    }

    /// Where a block of `size` starts in `inner`: against the anchor's edges, centred along the
    /// others.
    func origin(of size: CGSize, in inner: CGRect) -> CGPoint {
        let x = switch across {
        case -1: inner.minX
        case 1: inner.maxX - size.width
        default: inner.midX - size.width / 2
        }
        let y = switch down {
        case -1: inner.minY
        case 1: inner.maxY - size.height
        default: inner.midY - size.height / 2
        }
        return CGPoint(x: x, y: y)
    }
}
