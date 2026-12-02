import CoreGraphics
import Foundation

// The words the Zones window shows, in plain language: no engine names (hull, satellite,
// category, bundle). One word for one item, as in the design's naming table. The owner named the
// Main and around layout Boat and oars (after Siracusa's boat): a main window is a boat, a window
// round it an oar ("Boat 1", "Oar 1").

extension AppRole {
    /// The heading of the column.
    public var title: String {
        switch self {
        case .main: "Boats"
        case .around: "Oars"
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
        case .extraSmall: "Extra small"
        case .small: "Small"
        case .medium: "Medium"
        case .large: "Large"
        case .extraLarge: "Extra large"
        case .tall: "Tall"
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
        case .mainAndAround: "Boat and oars"
        }
    }

    /// The name under a layout's tile in the Zones window, short enough for a tile.
    public var shortTitle: String {
        switch self {
        case .diagonal: "Diagonal"
        case .mainAndAround: "Boat + oars"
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

extension ScreenKind {
    /// The name in the display menu of the Zones window, with the displays that the kind covers.
    public var title: String {
        switch self {
        case .laptop: "Laptop (smaller than 1920 × 1080)"
        case .large: "Large screen (1920 × 1080 or larger)"
        case .veryWide: "Very wide screen (21:9 or wider)"
        }
    }

    /// The short name, for a sentence.
    public var shortTitle: String {
        switch self {
        case .laptop: "a laptop"
        case .large: "a large screen"
        case .veryWide: "a very wide screen"
        }
    }

    /// The screen that the preview shows for the kind.
    public var previewScreen: ZonePreviewScreen {
        switch self {
        case .laptop: .laptop
        case .large: .largeScreen
        case .veryWide: .veryWideScreen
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
}

extension BoatStack {
    public var title: String {
        switch self {
        case .straightDown: "Straight"
        case .diagonal: "Diagonal"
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
