import CoreGraphics

/// The real Dock's measurements at rest (no icon magnified), in points.
///
/// Measured on the macOS 27 Dock at every icon size from 16 to 60 in steps of 2:
/// - an item is its icon + 2 points wide, + 4 from icon size 48;
/// - a separator is 0.45 of an item, at every size and when shrunk;
/// - the glass is the frame of the Dock's list along the Dock and of its items across it,
///   12 points taller than an item is wide (16 from icon size 48);
/// - the padding from the glass's end to the first item is 0.05 of an item + 5 (also when
///   shrunk), though from icon size 30 to 47 the Dock uses a smaller one that it reports;
/// - a Dock longer than its screen less 3 % of the screen at each end (rounded: 45 points on a
///   1512-point screen, 58 on a 1920-point one) shrinks its items to fit, keeping the item's
///   pad and the glass's extra height, with 7.83 points of end padding (7.84 and 7.82 measured);
/// - the items end 5 points from the screen's edge; the icon is centred in its item; the
///   running dot is 3.5 points wide with its centre 0.75 points past the icon's edge
///   nearest the screen's edge.
struct DockMirrorGeometry: Equatable {
    /// Along the Dock: the width of an item on a bottom Dock.
    var itemExtent: CGFloat
    var separatorExtent: CGFloat
    /// From the glass's end to the first item, and from the last item to the other end.
    var padding: CGFloat
    /// Across the Dock: the height of the glass and of an item on a bottom Dock.
    var thickness: CGFloat
    /// From the screen's edge to the glass.
    var edgeGap: CGFloat
    var iconSize: CGFloat

    static let dotDiameter: CGFloat = 3.5
    static let dotPastIcon: CGFloat = 0.75
    static let separatorShare: CGFloat = 0.45
    /// The Dock stays this far from each end of a screen `length` long, shrinking to fit.
    static func screenMargin(_ length: CGFloat) -> CGFloat { (length * 0.03).rounded() }
    static let shrunkPadding: CGFloat = 7.83

    /// An item's width less its icon's.
    var itemPad: CGFloat { itemExtent - iconSize }

    /// The corner radius of the glass: about 16 for a glass 45.5 points thick, traced on screen.
    var cornerRadius: CGFloat { (thickness * 0.35).rounded() }

    static func pad(forTileSize tile: CGFloat) -> CGFloat { tile >= 48 ? 4 : 2 }
    static func extraThickness(forTileSize tile: CGFloat) -> CGFloat { tile >= 48 ? 16 : 12 }
    static func padding(forItem item: CGFloat) -> CGFloat { 0.05 * item + 5 }

    /// The Dock at `tile` with nothing shrunk, as the Dock lays it out on a screen wide enough.
    static func model(tile: CGFloat) -> DockMirrorGeometry {
        let item = tile + pad(forTileSize: tile)
        return DockMirrorGeometry(itemExtent: item, separatorExtent: item * separatorShare, padding: padding(forItem: item),
                                  thickness: item + extraThickness(forTileSize: tile), edgeGap: 5, iconSize: tile)
    }

    /// The same Dock with items `item` wide, as it shrinks to fit a screen.
    func shrunk(toItem item: CGFloat) -> DockMirrorGeometry {
        DockMirrorGeometry(itemExtent: item, separatorExtent: item * Self.separatorShare,
                           padding: Self.shrunkPadding, thickness: item + (thickness - itemExtent),
                           edgeGap: edgeGap, iconSize: item - itemPad)
    }

    /// The real Dock's own measurements, or nil while an icon is magnified (the items then
    /// differ in size) or the Dock has no items. A Dock shrunk to fit its screen gives its
    /// full size instead, since another screen can be wide enough for it.
    static func measure(_ snapshot: DockMirrorSnapshot) -> DockMirrorGeometry? {
        let vertical = snapshot.settings.edge != "bottom"
        func along(_ rect: CGRect) -> CGFloat { vertical ? rect.height : rect.width }
        func across(_ rect: CGRect) -> CGFloat { vertical ? rect.width : rect.height }
        let icons = snapshot.items.filter { $0.kind != .separator }
        guard let first = snapshot.items.first, let extent = icons.first.map({ along($0.frame) }),
              icons.allSatisfy({ abs(along($0.frame) - extent) < 0.6 }) else { return nil }
        let tile = snapshot.settings.tileSize
        let pad = pad(forTileSize: tile)
        // Shrunk: narrower than its icon size allows.
        if extent < tile + pad - 0.5 { return model(tile: tile) }
        let separator = snapshot.items.first { $0.kind == .separator }.map { along($0.frame) }
        let padding = vertical ? first.frame.minY - snapshot.listFrame.minY : first.frame.minX - snapshot.listFrame.minX
        return DockMirrorGeometry(itemExtent: extent, separatorExtent: separator ?? extent * separatorShare,
                                  padding: max(0, padding), thickness: across(first.frame), edgeGap: 5,
                                  iconSize: extent - pad)
    }

    /// The measurements worked out from the Dock's icon size alone, for a Dock first seen
    /// while magnified.
    static func fallback(for settings: DockMirrorSettings) -> DockMirrorGeometry { model(tile: settings.tileSize) }
}

/// Where everything of a Dock copy goes on one screen. Pure, so tests can check it.
struct DockMirrorLayout: Equatable {
    struct Slot: Equatable {
        /// The item's room along the Dock, as thick as the glass; grows with magnification.
        var frame: CGRect
        /// The icon, grown away from the screen's edge when magnified.
        var icon: CGRect
        /// The running dot's centre.
        var dot: CGPoint
    }

    /// Top-left screen coordinates, like everything here.
    var glass: CGRect
    var slots: [Slot]
    var cornerRadius: CGFloat

    /// How much of the way to its magnified size an icon grows, by its distance from the
    /// pointer in items at rest, every 0.05 of an item. Measured from the real Dock's item
    /// frames as the pointer swept along it at icon sizes 32, 48 and 64, the same at each
    /// size: cos(π/2 · d/3) up to 2.5 items (0.866 at 1, 0.707 at 1.5, 0.5 at 2), then a
    /// tail that reaches 0 at 3.5. Widths from it are within 1.2 points of the Dock's.
    static let growth: [CGFloat] = [
        1.0, 0.9996, 0.9985, 0.9969, 0.9946, 0.9918, 0.9879, 0.9834, 0.978, 0.9723, 0.966, 0.9597, 0.9509, 0.9426,
        0.933, 0.9232, 0.9131, 0.9029, 0.8914, 0.8792, 0.8654, 0.8522, 0.8376, 0.8242, 0.8088, 0.795, 0.7771,
        0.7608, 0.7425, 0.7258, 0.7067, 0.6907, 0.6687, 0.6499, 0.6282, 0.6078, 0.5873, 0.5669, 0.5454, 0.5233,
        0.4994, 0.4767, 0.4518, 0.4304, 0.4066, 0.3847, 0.3585, 0.3341, 0.3083, 0.2837, 0.2582, 0.2358, 0.211,
        0.1882, 0.1664, 0.1462, 0.1285, 0.111, 0.0957, 0.0804, 0.0666, 0.0532, 0.0417, 0.0325, 0.0242, 0.017,
        0.011, 0.006, 0.0027, 0.0007, 0.0,
    ]

    /// A separator grows to this share of the magnified icon size (measured 0.466 to 0.471).
    static let separatorGrowth: CGFloat = 0.4675

    static func growth(atDistance items: CGFloat) -> CGFloat {
        let place = abs(items) * 20
        let index = Int(place)
        guard index < growth.count - 1 else { return 0 }
        return growth[index] + (growth[index + 1] - growth[index]) * (place - CGFloat(index))
    }

    /// The copy of the Dock for `screen`.
    /// - Parameters:
    ///   - pointer: the pointer's place along the Dock (x on a bottom Dock), when it is on
    ///     the copy.
    ///   - largeSize: the magnified icon size, or nil when magnification is off.
    ///   - easing: 0 at rest to 1 fully magnified, so magnification eases in and out.
    static func make(kinds: [DockMirrorItem.Kind], geometry rest: DockMirrorGeometry, edge: String, screen: CGRect,
                     pointer: CGFloat?, largeSize: CGFloat?, easing: CGFloat) -> DockMirrorLayout {
        let vertical = edge != "bottom"
        let screenLength = vertical ? screen.height : screen.width
        let room = screenLength - 2 * DockMirrorGeometry.screenMargin(screenLength)
        // A Dock longer than this screen shrinks its items to fit, as the real one does:
        // items × i + separators × 0.45 i + 2 × 7.83 = room.
        var geometry = rest
        if length(kinds, rest) > room + 0.01 {
            let separators = CGFloat(kinds.filter { $0 == .separator }.count)
            let items = CGFloat(kinds.count) - separators
            let item = (room - 2 * DockMirrorGeometry.shrunkPadding) / (items + separators * DockMirrorGeometry.separatorShare)
            geometry = rest.shrunk(toItem: item)
        }
        let restStart = (vertical ? screen.midY : screen.midX) - length(kinds, geometry) / 2
        let restEnd = restStart + length(kinds, geometry)

        // Rest places along the Dock, in screen coordinates.
        var restStarts: [CGFloat] = []
        var position = restStart + geometry.padding
        for kind in kinds {
            restStarts.append(position)
            position += extent(of: kind, geometry)
        }

        // Each item's size, grown by its distance from the pointer.
        let ease = min(max(easing, 0), 1)
        let magnifies = pointer != nil && largeSize.map { $0 > geometry.iconSize } == true && ease > 0
        let iconSizes: [CGFloat] = kinds.indices.map { index in
            guard magnifies, let pointer, let largeSize else { return geometry.iconSize }
            let centre = restStarts[index] + extent(of: kinds[index], geometry) / 2
            let grow = growth(atDistance: (centre - pointer) / geometry.itemExtent) * ease
            return geometry.iconSize + (largeSize - geometry.iconSize) * grow
        }
        let extents: [CGFloat] = kinds.indices.map { index in
            if kinds[index] == .separator {
                guard magnifies, let largeSize else { return geometry.separatorExtent }
                let grow = (iconSizes[index] - geometry.iconSize) / max(largeSize - geometry.iconSize, 0.001)
                return geometry.separatorExtent + (largeSize * separatorGrowth - geometry.separatorExtent) * grow
            }
            return iconSizes[index] + geometry.itemPad
        }
        let total = extents.reduce(geometry.padding * 2, +)

        // The point of the Dock under the pointer stays under it as the items grow; in the
        // padding at either end, that end of the glass stays where it is. The glass can run
        // past the screen's edge, as the real one does.
        var glassStart = restStart
        if magnifies, let pointer, let first = restStarts.first, let last = restStarts.last, let lastKind = kinds.last {
            if pointer < first {
                glassStart = restStart
            } else if pointer >= last + extent(of: lastKind, geometry) {
                glassStart = restEnd - total
            } else if let anchor = restStarts.lastIndex(where: { $0 <= pointer }) {
                let fraction = (pointer - restStarts[anchor]) / extent(of: kinds[anchor], geometry)
                glassStart = pointer - geometry.padding - extents[..<anchor].reduce(0, +) - fraction * extents[anchor]
            }
        }

        // Across the Dock: the glass sits `edgeGap` from the screen's edge.
        let outer: CGFloat // the glass's edge nearest the screen's edge
        switch edge {
        case "left": outer = screen.minX + geometry.edgeGap
        case "right": outer = screen.maxX - geometry.edgeGap
        default: outer = screen.maxY - geometry.edgeGap
        }
        let inset = (geometry.thickness - geometry.iconSize) / 2
        func rect(along start: CGFloat, length: CGFloat, fromEdge offset: CGFloat, depth: CGFloat) -> CGRect {
            switch edge {
            case "left": CGRect(x: outer + offset, y: start, width: depth, height: length)
            case "right": CGRect(x: outer - offset - depth, y: start, width: depth, height: length)
            default: CGRect(x: start, y: outer - offset - depth, width: length, height: depth)
            }
        }
        func point(along value: CGFloat, fromEdge offset: CGFloat) -> CGPoint {
            switch edge {
            case "left": CGPoint(x: outer + offset, y: value)
            case "right": CGPoint(x: outer - offset, y: value)
            default: CGPoint(x: value, y: outer - offset)
            }
        }

        var slots: [Slot] = []
        position = glassStart + geometry.padding
        for index in kinds.indices {
            let itemExtent = extents[index]
            let iconSize = iconSizes[index]
            let centre = position + itemExtent / 2
            slots.append(Slot(
                frame: rect(along: position, length: itemExtent, fromEdge: 0, depth: geometry.thickness),
                icon: rect(along: centre - iconSize / 2, length: iconSize, fromEdge: inset, depth: iconSize),
                dot: point(along: centre, fromEdge: inset - DockMirrorGeometry.dotPastIcon)))
            position += itemExtent
        }
        return DockMirrorLayout(glass: rect(along: glassStart, length: total, fromEdge: 0, depth: geometry.thickness),
                                slots: slots, cornerRadius: geometry.cornerRadius)
    }

    private static func extent(of kind: DockMirrorItem.Kind, _ geometry: DockMirrorGeometry) -> CGFloat {
        kind == .separator ? geometry.separatorExtent : geometry.itemExtent
    }

    private static func length(_ kinds: [DockMirrorItem.Kind], _ geometry: DockMirrorGeometry) -> CGFloat {
        kinds.reduce(geometry.padding * 2) { $0 + extent(of: $1, geometry) }
    }

    /// The index of the item under `point`, if any; separators count as no item.
    func item(at point: CGPoint, kinds: [DockMirrorItem.Kind]) -> Int? {
        slots.indices.first { slots[$0].frame.union(slots[$0].icon).contains(point) && kinds[$0] != .separator }
    }

    /// Where the pointer keeps the Dock awake: the glass and every icon above it.
    var activeArea: CGRect { slots.reduce(glass) { $0.union($1.icon) } }
}
