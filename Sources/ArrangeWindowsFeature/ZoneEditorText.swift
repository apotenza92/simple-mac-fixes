import CoreGraphics
import Foundation

// The words the Zones window shows, in plain language: no engine names (hull, satellite,
// category, bundle). One word for one item, as in the design's naming table. The person sees the
// Main and around layout as Centre and around (the owner's choice of 9 December 2026, in place of
// Boat and oars): a main window is a centre window, a window round it is around ("Centre 1",
// "Around 1.1").

extension AppRole {
    /// The heading of the column.
    public var title: String {
        switch self {
        case .main: "Centre"
        case .around: "Around"
        }
    }
}

extension ZoneAnchor {
    /// The place, for a label that says it (the grid's help text).
    public var title: String {
        switch self {
        case .topLeft: "Top left"
        case .top: "Top"
        case .topRight: "Top right"
        case .left: "Left"
        case .middle: "Middle"
        case .right: "Right"
        case .bottomLeft: "Bottom left"
        case .bottom: "Bottom"
        case .bottomRight: "Bottom right"
        }
    }

    /// The nine places in the order of the grid: row by row from the top left.
    public static let gridOrder: [ZoneAnchor] = [
        .topLeft, .top, .topRight, .left, .middle, .right, .bottomLeft, .bottom, .bottomRight,
    ]
}

extension ZoneRoom {
    public var title: String {
        switch self {
        case .wholeScreen: "Whole screen"
        case .leftHalf: "Left half"
        case .rightHalf: "Right half"
        case .topHalf: "Top half"
        case .bottomHalf: "Bottom half"
        }
    }
}

extension ZoneSpacing {
    public var title: String {
        switch self {
        case .close: "Close"
        case .normal: "Normal"
        case .wide: "Wide"
        }
    }
}

extension ZoneWindowSize {
    /// The name in the size menu of an app's row.
    public var title: String {
        switch self {
        case .xxSmall: "XX Small"
        case .extraSmall: "X Small"
        case .small: "Small"
        case .medium: "Medium"
        case .large: "Large"
        case .extraLarge: "X Large"
        case .xxLarge: "XX Large"
        }
    }
}

/// The layouts that the person can choose (the owner's request: two, Diagonal and Main and
/// around). A zone's `ZoneLayout` holds the values of Main and around, so the tiles work on this
/// plain list. Diagonal is Steps into the corner at a corner place; Diamond is not offered.
public enum ZoneLayoutKind: String, CaseIterable, Sendable {
    case diagonal, mainAndAround

    public var title: String {
        switch self {
        case .diagonal: "Diagonal"
        case .mainAndAround: "Centre and around"
        }
    }

    /// The name under a layout's tile in the Zones window, short enough for a tile.
    public var shortTitle: String {
        switch self {
        case .diagonal: "Diagonal"
        case .mainAndAround: "Centre + around"
        }
    }
}

extension ZoneLayout {
    public var kind: ZoneLayoutKind {
        switch self {
        case .cornerSteps, .diamond, .diagonal: .diagonal
        case .mainAndAround: .mainAndAround
        }
    }
}

/// The screens that the preview can show. The picture is drawn from the real planner, so each
/// shows how the zones come out on a screen of that size.
public enum ZonePreviewScreen: String, CaseIterable, Sendable {
    case thisScreen, laptop, largeScreen, veryWideScreen

    public var title: String {
        switch self {
        case .thisScreen: "This screen"
        case .laptop: "Laptop"
        case .largeScreen: "Large screen"
        case .veryWideScreen: "Very wide screen"
        }
    }

    /// The usable area of the screen, with its origin at zero. `thisScreen` takes the size that
    /// the caller reads from the main screen, and falls back to the large screen.
    public func area(thisScreen: CGSize?) -> CGRect {
        let size: CGSize = switch self {
        case .thisScreen: thisScreen ?? AppProfiles.referenceArea
        case .laptop: AppProfiles.compactArea
        case .largeScreen: AppProfiles.referenceArea
        case .veryWideScreen: CGSize(width: 3440, height: 1336)
        }
        return CGRect(origin: .zero, size: size)
    }
}

extension AroundStart {
    public var title: String {
        switch self {
        case .topLeft: "Top left"
        case .top: "Top"
        case .topRight: "Top right"
        case .left: "Left"
        case .right: "Right"
        case .bottomLeft: "Bottom left"
        case .bottom: "Bottom"
        case .bottomRight: "Bottom right"
        }
    }
}

extension FirstPlace {
    public var title: String {
        switch self {
        case .top: "First at the top"
        case .bottom: "First at the bottom"
        }
    }

    /// The name beside "First window" in the Zones tab.
    public var shortTitle: String {
        switch self {
        case .top: "At the top"
        case .bottom: "At the bottom"
        }
    }
}

extension AroundDirection {
    public var title: String {
        switch self {
        case .clockwise: "Clockwise"
        case .anticlockwise: "Anticlockwise"
        }
    }
}
