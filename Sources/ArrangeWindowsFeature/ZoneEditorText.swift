import CoreGraphics
import Foundation

// The words the Zones window shows, in plain language: no engine names (hull, satellite,
// category, bundle). One word for one item, as in the design's naming table.

extension AppKind {
    /// The name in the list of kinds that a zone takes.
    public var title: String {
        switch self {
        case .browsers: "Web browsers"
        case .reading: "Reading, music and video"
        case .planning: "Mail, notes, files and plans"
        case .chat: "Chat and calls"
        case .work: "Large work apps"
        case .other: "Every other app"
        }
    }

    /// The name in a sentence about the apps of this kind: "… go to Middle."
    public var groupName: String {
        switch self {
        case .browsers: "Web browsers"
        case .reading: "Reading, music and video apps"
        case .planning: "Mail, notes, files and plans apps"
        case .chat: "Chat and calls apps"
        case .work: "Large work apps"
        case .other: "All other apps"
        }
    }
}

extension AppShape {
    /// The name in the size menu of a listed app.
    public var title: String {
        switch self {
        case .tallList: "Tall and narrow"
        case .threePanes: "Wide, with sidebars"
        case .chat: "Chat"
        case .player: "Music and video"
        case .browser: "Web page"
        case .document: "Large document"
        }
    }
}

extension AppRole {
    public var title: String {
        switch self {
        case .main: "Main"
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
    public var title: String {
        switch self {
        case .extraSmall: "Extra small"
        case .small: "Small"
        case .medium: "Medium"
        case .large: "Large"
        case .extraLarge: "Extra large"
        }
    }
}

/// The choices in the Layout menu. A zone's `ZoneLayout` holds the values of Main and around,
/// so the menu works on this plain list.
public enum ZoneLayoutKind: String, CaseIterable, Sendable {
    case cornerSteps, diamond, diagonal, mainAndAround

    public var title: String {
        switch self {
        case .cornerSteps: "Steps into the corner"
        case .diamond: "Diamond"
        case .diagonal: "Diagonal"
        case .mainAndAround: "Main and around"
        }
    }

    /// One line that says what the person will see.
    public var detail: String {
        switch self {
        case .cornerSteps: "Each window touches the corner. Each next one sits a step further along both edges."
        case .diamond: "Windows sit round a diamond, so each one has a part that shows."
        case .diagonal: "Each window sits a step down and to the right of the one before."
        case .mainAndAround: "Main apps stack in the centre. Other apps sit on their corners and sides."
        }
    }

    /// Steps into the corner needs a corner place.
    public func isAvailable(at anchor: ZoneAnchor) -> Bool {
        self != .cornerSteps || anchor.corner != nil
    }
}

extension ZoneLayout {
    public var kind: ZoneLayoutKind {
        switch self {
        case .cornerSteps: .cornerSteps
        case .diamond: .diamond
        case .diagonal: .diagonal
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
