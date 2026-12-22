import CoreGraphics
@testable import ArrangeWindowsFeature

// Golden plans: the targets, free corners, trimmed frames and raise groups that the arranger's
// layout gave for each scenario in `Sample.all` before it moved into `ArrangePlanner`. Recorded
// from the earlier code, then kept as they are. If a size table or a layout rule changes on
// purpose, record these again and say so.
//
// Where these come from: the goldens were recorded from the planner split out of `main`'s code
// (the five-region arranger), and include Excel as a main app (a deliberate change on this
// branch, so the "three hulls" scenarios have it as a hull). The scenarios "both Messenger
// builds in order / out of order" and "corners only" were recorded later, from the planner on
// this branch after the raise-rule fixes; there the two Messenger builds have the ranks 1 and 2
// (both had 1 on `main`). Every plan with two or more windows round a main window was recorded
// again when the round of the around places became one unbroken round in its direction (the
// owner's request): top right, right, bottom right, bottom left, left, top left. They were recorded
// again when the defaults of Overlap and Size became 50% and 75% (70% and 65% before), and
// again when a star that still did not fit made only its around windows smaller
// (`smallestAroundShare`), so they stay round the main window (the owner's report). Keep in
// reach was removed at the owner's request, with the cut frames and the protected corners that
// these plans held: no window is cut any more, and the frames from the layout are unchanged.
// Recorded again when the first main window of a stack went to the top, with each next one a
// step lower behind it (the owner's request; it was at the bottom before). Recorded again when a
// side window that must be larger than its place (Finder's smallest size) grew the same amount up
// and down, so its middle stays level with the main window's (it grew from one corner before).
// The plans with an app of no known shape were recorded again when the size for other apps became
// Medium in every zone (the owner's request; each zone had its own before, Middle Extra large).
// Recorded again when Medium (three panes, player and every other app) became 50% × 66% of the
// screen, halfway to Large (45% × 60% before; the owner's request).
// Recorded again when the five sizes went on one line, with equal steps (`ZoneWindowSize.rule`;
// the owner's request), which changed chat apps, browsers and the three-pane apps a little.
// Recorded again when a browser became Large (Extra large before; the owner found Ardia too big).
// Recorded again when Mail became Large and the large work apps Medium (their own 3:2 rule before).
// Recorded again when every window of a Main and around zone kept its own size (the owner's
// request): no cap on the windows round the main window and no star made smaller to fit.
// Recorded again when the default Overlap became 90% (50% before; the owner's request).
// Recorded again when Mail went back to Medium (the owner's choice).
// Recorded again when the default Overlap became 75% (90% was too much; the owner's choice).
// Recorded again when Finder became Small (the owner's request).
// Recorded again when the default Overlap became 85% (the owner's choice, between 75% and 90%).
// Recorded again when the size for other apps became Small (Medium before; the owner's choice).
// Recorded again when every app with no size that the owner chose took the size for other apps
// (chat apps were Extra small, three-pane apps, players and large work apps Medium).
// Recorded again when the default Overlap went back to 75% (the owner's choice).
// Recorded again when the default Overlap became 70%. A Diagonal zone took the Overlap too for a
// short time; the owner had it removed the same day.
// Recorded again when a Diagonal zone got its own Diagonal overlap, 95% by default (90% first): 5% of each
// window shows past the next one (a fixed step of 48 × 32 before). So these plans are no longer
// the frames of the five old regions.
// Recorded again when the boats got their own Boat overlap, 95% by default: 5% of each boat shows past
// the next one (a fixed step of 48 × 32 before; the owner's request).
// Recorded again when every Overlap became the share of the area of the window behind that the
// window in front hides (`WindowLayout.shareEachWay`; the owner's request): the defaults became 50%
// for the oars (70% each way before, which hid 49%) and 90% for a Diagonal zone (95% each way, which
// hid 90.25%), so the frames moved by a few points.
// Recorded again when a boat stack that does not fit its room took smaller steps, so every boat keeps
// its size, and a smaller boat behind lay against the corner that shows (the owner's report: on a
// laptop the boats jumped and did not settle): a smaller boat behind moved down to show its bottom
// strip, and on 1280 × 775 the front boat got its full height.
// Recorded again when the straight stack of boats was removed and the Boat overlap default became
// 90% (95% before; the owner's request of 6 December 2026): every stack of boats is now diagonal,
// each boat a step down and to the right, and a boat behind shows its bottom right corner.
// Recorded again on 6 December 2026 when a smaller boat behind moved to the top right of its place
// (the owner's report: System Settings sat low, and the boat behind it showed at its top), and when
// the Tall size was removed: a tall list (Reminders) is now Small with its width and height swapped.
// Recorded again the same day when a size on its side got a height in equal steps up to the screen's
// height (`AppProfiles.flippedSize`): Reminders, Small on its side, is shorter and narrower, and the
// windows of its zone moved with it.
// Recorded again the same day when the oars went round the whole stack of boats, not the front boat
// alone (the owner's request): the oars at the top right and the bottom left of a stack moved out.

// Recorded again on 9 December 2026 when each size became a share of the screen with a largest size
// in points, and lost its least width (the owner's request): the plans on screens smaller than
// 2560 × 1336 have smaller windows; the plans on 2560 × 1336 and larger did not change.

// Recorded again on 9 December 2026 when the Automatic choice for other apps was removed (the
// owner's request): an app that no zone lists is an oar, so Word, Excel and Butter Paper, unlisted
// here, are no longer boats by their shape. The window in front can still be the boat of a middle
// with no boat. Recorded again the same day when XX Small and XX Large were added (the owner's
// request): a size on its side goes up in five equal steps from X Small's height to the screen's
// height at XX Large, so Reminders, Small on its side, is a little shorter.
// Recorded again when Finder stopped being special (the owner's request of 9 December 2026):
// a Finder window in front is the main window when no main app is open, as any app's is.

// Recorded again when per-app special cases were removed (the owner's request of 9 December 2026):
// no app has a size, a least width, a shape, a kind or a role of its own, so every app with no
// chosen size is Small, Reminders is no longer on its side, and an unlisted document app is not a
// main window. A learning system will replace these rules.

// Recorded again when windows kept their own size (the owner's request of 9 December 2026:
// "smarter and much more automated"): each window asks for the size that it has, at most X Large,
// and no longer its app's size (Small). The scenarios' windows now have sizes that differ
// (`Scenario.varied`). A window round the main window is matched to the place where it would stand
// at its own size, so arranging again moves nothing.

// Recorded again on 10 December 2026 when the owner's own setup became the default for a new
// install (the owner's request): the standard zones list the owner's apps with their sizes and roles
// (Claude and Outlook are Large centre windows, OpenClaw is Small on its side), the size for other
// apps is Medium, the oars' Overlap is 80% and the corner and edge zones put their first window at
// the top.

// Recorded again on 18 December 2026 for the five larger presets with equal percentage steps in area.

/// A rectangle, as x, y, width and height.
func R(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat) -> CGRect {
    CGRect(x: x, y: y, width: width, height: height)
}

/// A target: the window's id, its region, the frame from the layout, and the corner that stays
/// free.
struct T {
    let id: Int
    let region: LegacyRegion
    let frame: CGRect
    let corner: WindowLayout.Corner

    init(_ id: Int, _ region: LegacyRegion, _ frame: CGRect, _ corner: WindowLayout.Corner) {
        self.id = id
        self.region = region
        self.frame = frame
        self.corner = corner
    }
}

/// A group of windows that is raised, back to front.
struct RG {
    let region: LegacyRegion
    let ids: [Int]

    init(_ region: LegacyRegion, _ ids: [Int]) {
        self.region = region
        self.ids = ids
    }
}

struct Golden {
    let targets: [T]
    let raise: [RG]
}

enum PlannerGolden {
    static let plans: [String: Golden] = [
    "Finder in front 1470x923": Golden(
        targets: [
            T(2, .middle, R(173, 143, 1124, 703), .topLeft),
            T(0, .middle, R(762, 255, 700, 480), .bottomRight),
            T(1, .middle, R(442, 82, 911, 577), .topRight),
        ],
        raise: [RG(.middle, [0, 1, 2])]),
    "Finder in front 2560x1336": Golden(
        targets: [
            T(0, .middle, R(930, 458, 700, 480), .topLeft),
            T(1, .middle, R(1006, 410, 911, 577), .bottomRight),
            T(2, .middle, R(626, 387, 1122, 674), .topRight),
        ],
        raise: [RG(.middle, [1, 2, 0])]),
    "both Messenger builds in order 1470": Golden(
        targets: [
            T(0, .bottomRight, R(792, 386, 670, 487), .bottomRight),
            T(1, .bottomRight, R(758, 411, 670, 487), .bottomRight),
            T(2, .bottomRight, R(724, 436, 670, 487), .bottomRight),
            T(3, .bottomRight, R(690, 461, 670, 487), .bottomRight),
        ],
        raise: []),
    "both Messenger builds in order 2560": Golden(
        targets: [
            T(0, .bottomRight, R(1625, 579, 927, 674), .bottomRight),
            T(1, .bottomRight, R(1577, 614, 927, 674), .bottomRight),
            T(2, .bottomRight, R(1529, 649, 927, 674), .bottomRight),
            T(3, .bottomRight, R(1481, 684, 927, 674), .bottomRight),
        ],
        raise: []),
    "both Messenger builds out of order 1470": Golden(
        targets: [
            T(0, .bottomRight, R(792, 386, 670, 487), .bottomRight),
            T(1, .bottomRight, R(758, 411, 670, 487), .bottomRight),
            T(2, .bottomRight, R(724, 436, 670, 487), .bottomRight),
            T(3, .bottomRight, R(690, 461, 670, 487), .bottomRight),
        ],
        raise: [RG(.bottomRight, [3, 2, 1, 0])]),
    "both Messenger builds out of order 2560": Golden(
        targets: [
            T(0, .bottomRight, R(1625, 579, 927, 674), .bottomRight),
            T(1, .bottomRight, R(1577, 614, 927, 674), .bottomRight),
            T(2, .bottomRight, R(1529, 649, 927, 674), .bottomRight),
            T(3, .bottomRight, R(1481, 684, 927, 674), .bottomRight),
        ],
        raise: [RG(.bottomRight, [3, 2, 1, 0])]),
    "chat in order 1470": Golden(
        targets: [
            T(0, .bottomRight, R(792, 386, 670, 487), .bottomRight),
            T(1, .bottomRight, R(758, 411, 670, 487), .bottomRight),
            T(2, .bottomRight, R(724, 436, 670, 487), .bottomRight),
            T(3, .bottomRight, R(690, 461, 670, 487), .bottomRight),
        ],
        raise: []),
    "chat in order 2560": Golden(
        targets: [
            T(0, .bottomRight, R(1625, 579, 927, 674), .bottomRight),
            T(1, .bottomRight, R(1577, 614, 927, 674), .bottomRight),
            T(2, .bottomRight, R(1529, 649, 927, 674), .bottomRight),
            T(3, .bottomRight, R(1481, 684, 927, 674), .bottomRight),
        ],
        raise: []),
    "chat in reach of the others 2560x1336": Golden(
        targets: [
            T(3, .topLeft, R(87, 38, 1333, 771), .topLeft),
            T(4, .topLeft, R(8, 83, 1544, 868), .topLeft),
            T(6, .bottomLeft, R(8, 470, 1368, 888), .bottomLeft),
            T(0, .bottomRight, R(1625, 614, 927, 674), .bottomRight),
            T(1, .bottomRight, R(1577, 649, 927, 674), .bottomRight),
            T(2, .bottomRight, R(1529, 684, 927, 674), .bottomRight),
            T(8, .middle, R(596, 254, 1368, 888), .topLeft),
            T(5, .middle, R(754, 160, 1368, 888), .topRight),
            T(7, .middle, R(1270, 399, 1077, 599), .bottomRight),
            T(9, .middle, R(623, 443, 1499, 793), .bottomRight),
        ],
        raise: [RG(.middle, [5, 7, 9, 8])]),
    "chat out of order 1470": Golden(
        targets: [
            T(0, .bottomRight, R(690, 461, 670, 487), .bottomRight),
            T(1, .bottomRight, R(724, 436, 670, 487), .bottomRight),
            T(2, .bottomRight, R(758, 411, 670, 487), .bottomRight),
            T(3, .bottomRight, R(792, 386, 670, 487), .bottomRight),
            T(4, .middle, R(74, 93, 1323, 803), .topLeft),
        ],
        raise: [RG(.bottomRight, [0, 1, 2, 3]), RG(.middle, [4])]),
    "chat out of order 2560": Golden(
        targets: [
            T(0, .bottomRight, R(1481, 684, 927, 674), .bottomRight),
            T(1, .bottomRight, R(1529, 649, 927, 674), .bottomRight),
            T(2, .bottomRight, R(1577, 614, 927, 674), .bottomRight),
            T(3, .bottomRight, R(1625, 579, 927, 674), .bottomRight),
            T(4, .middle, R(508, 264, 1544, 868), .topLeft),
        ],
        raise: [RG(.bottomRight, [0, 1, 2, 3]), RG(.middle, [4])]),
    "chat reversed 1470": Golden(
        targets: [
            T(0, .bottomRight, R(690, 461, 670, 487), .bottomRight),
            T(1, .bottomRight, R(724, 436, 670, 487), .bottomRight),
            T(2, .bottomRight, R(758, 411, 670, 487), .bottomRight),
            T(3, .bottomRight, R(792, 386, 670, 487), .bottomRight),
        ],
        raise: [RG(.bottomRight, [0, 1, 2, 3])]),
    "chat reversed 2560": Golden(
        targets: [
            T(0, .bottomRight, R(1481, 684, 927, 674), .bottomRight),
            T(1, .bottomRight, R(1529, 649, 927, 674), .bottomRight),
            T(2, .bottomRight, R(1577, 614, 927, 674), .bottomRight),
            T(3, .bottomRight, R(1625, 579, 927, 674), .bottomRight),
        ],
        raise: [RG(.bottomRight, [0, 1, 2, 3])]),
    "chat some without a place 1470": Golden(
        targets: [
            T(1, .bottomRight, R(758, 461, 670, 487), .bottomRight),
            T(3, .bottomRight, R(792, 436, 670, 487), .bottomRight),
            T(0, .middle, R(385, 255, 700, 480), .topLeft),
            T(2, .middle, R(81, 183, 1122, 674), .topRight),
        ],
        raise: [RG(.bottomRight, [1, 3]), RG(.middle, [2, 0])]),
    "chat some without a place 2560": Golden(
        targets: [
            T(1, .bottomRight, R(1577, 684, 927, 674), .bottomRight),
            T(3, .bottomRight, R(1625, 649, 927, 674), .bottomRight),
            T(0, .middle, R(930, 458, 700, 480), .topLeft),
            T(2, .middle, R(626, 387, 1122, 674), .topRight),
        ],
        raise: [RG(.bottomRight, [1, 3]), RG(.middle, [2, 0])]),
    "corners only 1470": Golden(
        targets: [
            T(4, .topLeft, R(8, 41, 1323, 803), .topLeft),
            T(5, .topRight, R(139, 41, 1323, 803), .topRight),
            T(0, .bottomLeft, R(8, 298, 952, 618), .bottomLeft),
            T(1, .bottomLeft, R(57, 371, 911, 577), .bottomLeft),
            T(2, .bottomRight, R(792, 436, 670, 487), .bottomRight),
            T(3, .bottomRight, R(758, 461, 670, 487), .bottomRight),
        ],
        raise: [RG(.bottomLeft, [1, 0])]),
    "corners only 2560": Golden(
        targets: [
            T(4, .topLeft, R(8, 38, 1544, 868), .topLeft),
            T(5, .topRight, R(797, 38, 1755, 965), .topRight),
            T(0, .bottomLeft, R(8, 424, 1368, 888), .bottomLeft),
            T(1, .bottomLeft, R(78, 781, 911, 577), .bottomLeft),
            T(2, .bottomRight, R(1625, 649, 927, 674), .bottomRight),
            T(3, .bottomRight, R(1577, 684, 927, 674), .bottomRight),
        ],
        raise: [RG(.bottomLeft, [1, 0])]),
    "every region 1080x1820": Golden(
        targets: [
            T(0, .topLeft, R(8, 63, 700, 480), .topLeft),
            T(1, .topLeft, R(55, 33, 911, 577), .topLeft),
            T(2, .topRight, R(100, 33, 972, 590), .topRight),
            T(4, .bottomLeft, R(8, 1293, 699, 454), .bottomLeft),
            T(5, .bottomLeft, R(69, 1217, 972, 590), .bottomLeft),
            T(6, .bottomLeft, R(39, 1376, 589, 401), .bottomLeft),
            T(7, .bottomLeft, R(100, 1480, 492, 357), .bottomLeft),
            T(8, .bottomRight, R(580, 1444, 492, 357), .bottomRight),
            T(9, .bottomRight, R(555, 1462, 492, 357), .bottomRight),
            T(10, .bottomRight, R(530, 1480, 492, 357), .bottomRight),
            T(14, .middle, R(148, 690, 826, 517), .topRight),
            T(11, .middle, R(106, 663, 699, 454), .topLeft),
            T(3, .middle, R(339, 601, 699, 454), .topRight),
            T(12, .middle, R(42, 745, 972, 524), .bottomLeft),
            T(13, .middle, R(8, 640, 972, 590), .bottomLeft),
            T(15, .middle, R(100, 640, 972, 590), .bottomRight),
            T(16, .middle, R(262, 679, 776, 590), .bottomRight),
        ],
        raise: [RG(.bottomLeft, [7, 5, 6, 4]), RG(.middle, [3, 12, 13, 15, 16, 14, 11])]),
    "every region 1280x775": Golden(
        targets: [
            T(0, .topLeft, R(8, 63, 700, 480), .topLeft),
            T(1, .topLeft, R(55, 33, 911, 577), .topLeft),
            T(2, .topRight, R(150, 33, 1122, 674), .topRight),
            T(4, .bottomLeft, R(8, 195, 829, 538), .bottomLeft),
            T(5, .bottomLeft, R(83, 72, 1152, 700), .bottomLeft),
            T(6, .bottomLeft, R(45, 277, 698, 476), .bottomLeft),
            T(7, .bottomLeft, R(120, 368, 583, 424), .bottomLeft),
            T(8, .bottomRight, R(689, 324, 583, 424), .bottomRight),
            T(9, .bottomRight, R(659, 346, 583, 424), .bottomRight),
            T(10, .bottomRight, R(629, 368, 583, 424), .bottomRight),
            T(14, .middle, R(176, 122, 979, 613), .topRight),
            T(11, .middle, R(126, 91, 829, 538), .topLeft),
            T(3, .middle, R(401, 33, 829, 538), .topRight),
            T(12, .middle, R(240, 151, 1032, 524), .bottomRight),
            T(13, .middle, R(8, 103, 1152, 621), .bottomLeft),
            T(15, .middle, R(50, 92, 1152, 700), .bottomLeft),
            T(16, .middle, R(454, 92, 776, 700), .bottomRight),
        ],
        raise: [RG(.bottomLeft, [7, 5, 6, 4]), RG(.middle, [3, 12, 13, 15, 16, 14, 11])]),
    "every region 1470x923": Golden(
        targets: [
            T(0, .topLeft, R(8, 71, 700, 480), .topLeft),
            T(1, .topLeft, R(55, 41, 911, 577), .topLeft),
            T(2, .topRight, R(340, 41, 1122, 674), .topRight),
            T(4, .bottomLeft, R(8, 226, 952, 618), .bottomLeft),
            T(5, .bottomLeft, R(95, 110, 1323, 803), .bottomLeft),
            T(6, .bottomLeft, R(52, 333, 802, 546), .bottomLeft),
            T(7, .bottomLeft, R(139, 461, 670, 487), .bottomLeft),
            T(8, .bottomRight, R(792, 411, 670, 487), .bottomRight),
            T(9, .bottomRight, R(758, 436, 670, 487), .bottomRight),
            T(10, .bottomRight, R(724, 461, 670, 487), .bottomRight),
            T(14, .middle, R(202, 161, 1124, 703), .topRight),
            T(11, .middle, R(144, 125, 952, 618), .topLeft),
            T(3, .middle, R(461, 41, 952, 618), .topRight),
            T(12, .middle, R(430, 233, 1032, 524), .bottomRight),
            T(13, .middle, R(8, 184, 1243, 621), .bottomLeft),
            T(15, .middle, R(90, 145, 1323, 803), .bottomRight),
            T(16, .middle, R(57, 145, 776, 803), .bottomLeft),
        ],
        raise: [RG(.bottomLeft, [7, 5, 6, 4]), RG(.middle, [3, 12, 13, 15, 16, 14, 11])]),
    "every region 1512x944": Golden(
        targets: [
            T(0, .topLeft, R(8, 76, 700, 480), .topLeft),
            T(1, .topLeft, R(55, 46, 911, 577), .topLeft),
            T(2, .topRight, R(382, 46, 1122, 674), .topRight),
            T(4, .bottomLeft, R(8, 236, 979, 636), .bottomLeft),
            T(5, .bottomLeft, R(98, 114, 1361, 826), .bottomLeft),
            T(6, .bottomLeft, R(53, 344, 824, 562), .bottomLeft),
            T(7, .bottomLeft, R(143, 474, 689, 500), .bottomLeft),
            T(8, .bottomRight, R(815, 422, 689, 500), .bottomRight),
            T(9, .bottomRight, R(780, 448, 689, 500), .bottomRight),
            T(10, .bottomRight, R(745, 474, 689, 500), .bottomRight),
            T(14, .middle, R(208, 167, 1156, 723), .topRight),
            T(11, .middle, R(149, 130, 979, 636), .topLeft),
            T(3, .middle, R(475, 46, 979, 636), .topRight),
            T(12, .middle, R(8, 248, 1032, 524), .bottomLeft),
            T(13, .middle, R(261, 200, 1243, 621), .bottomRight),
            T(15, .middle, R(93, 159, 1361, 815), .bottomRight),
            T(16, .middle, R(58, 148, 776, 826), .bottomLeft),
        ],
        raise: [RG(.bottomLeft, [7, 5, 6, 4]), RG(.middle, [3, 12, 13, 15, 16, 14, 11])]),
    "every region 1920x1001": Golden(
        targets: [
            T(0, .topLeft, R(8, 63, 700, 480), .topLeft),
            T(1, .topLeft, R(55, 33, 911, 577), .topLeft),
            T(2, .topRight, R(790, 33, 1122, 674), .topRight),
            T(4, .bottomLeft, R(8, 216, 1162, 754), .bottomLeft),
            T(5, .bottomLeft, R(168, 65, 1566, 937), .bottomLeft),
            T(6, .bottomLeft, R(88, 309, 994, 677), .bottomLeft),
            T(7, .bottomLeft, R(248, 406, 843, 612), .bottomLeft),
            T(8, .bottomRight, R(1069, 344, 843, 612), .bottomRight),
            T(9, .bottomRight, R(1026, 375, 843, 612), .bottomRight),
            T(10, .bottomRight, R(983, 406, 843, 612), .bottomRight),
            T(14, .middle, R(319, 125, 1352, 845), .topRight),
            T(11, .middle, R(250, 82, 1162, 754), .topLeft),
            T(3, .middle, R(629, 33, 1162, 754), .topRight),
            T(12, .middle, R(880, 264, 1032, 524), .bottomRight),
            T(13, .middle, R(548, 397, 1243, 621), .bottomRight),
            T(15, .middle, R(8, 119, 1566, 815), .bottomLeft),
            T(16, .middle, R(129, 106, 776, 912), .bottomLeft),
        ],
        raise: [RG(.bottomLeft, [7, 5, 6, 4]), RG(.middle, [3, 12, 13, 15, 16, 14, 11])]),
    "every region 1920x1055 left of zero": Golden(
        targets: [
            T(0, .topLeft, R(-1912, 63, 700, 480), .topLeft),
            T(1, .topLeft, R(-1865, 33, 911, 577), .topLeft),
            T(2, .topRight, R(-1130, 33, 1122, 674), .topRight),
            T(4, .bottomLeft, R(-1912, 215, 1206, 783), .bottomLeft),
            T(5, .bottomLeft, R(-1743, 82, 1650, 965), .bottomLeft),
            T(6, .bottomLeft, R(-1827, 326, 1023, 697), .bottomLeft),
            T(7, .bottomLeft, R(-1658, 446, 861, 626), .bottomLeft),
            T(8, .bottomRight, R(-869, 382, 861, 626), .bottomRight),
            T(9, .bottomRight, R(-913, 414, 861, 626), .bottomRight),
            T(10, .bottomRight, R(-957, 446, 861, 626), .bottomRight),
            T(14, .middle, R(-1630, 133, 1413, 884), .topRight),
            T(11, .middle, R(-1703, 88, 1206, 783), .topLeft),
            T(3, .middle, R(-1307, 33, 1206, 783), .topRight),
            T(12, .middle, R(-1912, 291, 1032, 524), .bottomLeft),
            T(13, .middle, R(-1251, 243, 1243, 621), .bottomRight),
            T(15, .middle, R(-1751, 257, 1650, 815), .bottomRight),
            T(16, .middle, R(-1819, 160, 776, 912), .bottomLeft),
        ],
        raise: [RG(.bottomLeft, [7, 5, 6, 4]), RG(.middle, [3, 12, 13, 15, 16, 14, 11])]),
    "every region 2560x1336": Golden(
        targets: [
            T(0, .topLeft, R(8, 68, 700, 480), .topLeft),
            T(1, .topLeft, R(55, 38, 911, 577), .topLeft),
            T(2, .topRight, R(1430, 38, 1122, 674), .topRight),
            T(4, .bottomLeft, R(8, 320, 1368, 888), .bottomLeft),
            T(5, .bottomLeft, R(188, 343, 1755, 965), .bottomLeft),
            T(6, .bottomLeft, R(98, 488, 1131, 770), .bottomLeft),
            T(7, .bottomLeft, R(278, 684, 927, 674), .bottomLeft),
            T(8, .bottomRight, R(1625, 614, 927, 674), .bottomRight),
            T(9, .bottomRight, R(1577, 649, 927, 674), .bottomRight),
            T(10, .bottomRight, R(1529, 684, 927, 674), .bottomRight),
            T(14, .middle, R(500, 210, 1645, 1029), .topRight),
            T(11, .middle, R(416, 157, 1368, 888), .topLeft),
            T(3, .middle, R(944, 61, 1368, 888), .topRight),
            T(12, .middle, R(1520, 436, 1032, 524), .bottomRight),
            T(13, .middle, R(1069, 714, 1243, 621), .bottomRight),
            T(15, .middle, R(248, 520, 1665, 815), .bottomLeft),
            T(16, .middle, R(8, 242, 776, 912), .bottomLeft),
        ],
        raise: [RG(.bottomLeft, [7, 5, 6, 4]), RG(.middle, [3, 12, 13, 15, 16, 14, 11])]),
    "every region 2560x1336 gap 0": Golden(
        targets: [
            T(0, .topLeft, R(0, 60, 700, 480), .topLeft),
            T(1, .topLeft, R(47, 30, 911, 577), .topLeft),
            T(2, .topRight, R(1438, 30, 1122, 674), .topRight),
            T(4, .bottomLeft, R(0, 328, 1368, 888), .bottomLeft),
            T(5, .bottomLeft, R(180, 351, 1755, 965), .bottomLeft),
            T(6, .bottomLeft, R(90, 496, 1131, 770), .bottomLeft),
            T(7, .bottomLeft, R(270, 692, 927, 674), .bottomLeft),
            T(8, .bottomRight, R(1633, 622, 927, 674), .bottomRight),
            T(9, .bottomRight, R(1585, 657, 927, 674), .bottomRight),
            T(10, .bottomRight, R(1537, 692, 927, 674), .bottomRight),
            T(14, .middle, R(500, 210, 1645, 1029), .topRight),
            T(11, .middle, R(416, 157, 1368, 888), .topLeft),
            T(3, .middle, R(948, 61, 1368, 888), .topRight),
            T(12, .middle, R(1528, 436, 1032, 524), .bottomRight),
            T(13, .middle, R(1073, 714, 1243, 621), .bottomRight),
            T(15, .middle, R(244, 520, 1665, 815), .bottomLeft),
            T(16, .middle, R(0, 242, 776, 912), .bottomLeft),
        ],
        raise: [RG(.bottomLeft, [7, 5, 6, 4]), RG(.middle, [3, 12, 13, 15, 16, 14, 11])]),
    "every region 2560x1336 gap 32": Golden(
        targets: [
            T(0, .topLeft, R(32, 92, 700, 480), .topLeft),
            T(1, .topLeft, R(79, 62, 911, 577), .topLeft),
            T(2, .topRight, R(1406, 62, 1122, 674), .topRight),
            T(4, .bottomLeft, R(32, 296, 1368, 888), .bottomLeft),
            T(5, .bottomLeft, R(212, 319, 1755, 965), .bottomLeft),
            T(6, .bottomLeft, R(122, 464, 1131, 770), .bottomLeft),
            T(7, .bottomLeft, R(302, 660, 927, 674), .bottomLeft),
            T(8, .bottomRight, R(1601, 590, 927, 674), .bottomRight),
            T(9, .bottomRight, R(1553, 625, 927, 674), .bottomRight),
            T(10, .bottomRight, R(1505, 660, 927, 674), .bottomRight),
            T(14, .middle, R(500, 210, 1645, 1029), .topRight),
            T(11, .middle, R(416, 157, 1368, 888), .topLeft),
            T(3, .middle, R(933, 62, 1368, 888), .topRight),
            T(12, .middle, R(1496, 436, 1032, 524), .bottomRight),
            T(13, .middle, R(1058, 713, 1243, 621), .bottomRight),
            T(15, .middle, R(32, 291, 1665, 815), .bottomLeft),
            T(16, .middle, R(259, 422, 776, 912), .bottomLeft),
        ],
        raise: [RG(.bottomLeft, [7, 5, 6, 4]), RG(.middle, [3, 12, 13, 15, 16, 14, 11])]),
    "every region 3008x1592": Golden(
        targets: [
            T(0, .topLeft, R(8, 63, 700, 480), .topLeft),
            T(1, .topLeft, R(55, 33, 911, 577), .topLeft),
            T(2, .topRight, R(1878, 33, 1122, 674), .topRight),
            T(4, .bottomLeft, R(8, 571, 1368, 888), .bottomLeft),
            T(5, .bottomLeft, R(188, 594, 1755, 965), .bottomLeft),
            T(6, .bottomLeft, R(98, 739, 1131, 770), .bottomLeft),
            T(7, .bottomLeft, R(278, 935, 927, 674), .bottomLeft),
            T(8, .bottomRight, R(2073, 865, 927, 674), .bottomRight),
            T(9, .bottomRight, R(2025, 900, 927, 674), .bottomRight),
            T(10, .bottomRight, R(1977, 935, 927, 674), .bottomRight),
            T(14, .middle, R(724, 333, 1645, 1029), .topRight),
            T(11, .middle, R(640, 280, 1368, 888), .topLeft),
            T(3, .middle, R(1176, 184, 1368, 888), .topRight),
            T(12, .middle, R(1762, 559, 1032, 524), .bottomRight),
            T(13, .middle, R(1301, 837, 1243, 621), .bottomRight),
            T(15, .middle, R(214, 414, 1665, 815), .bottomLeft),
            T(16, .middle, R(464, 546, 776, 912), .bottomLeft),
        ],
        raise: [RG(.bottomLeft, [7, 5, 6, 4]), RG(.middle, [3, 12, 13, 15, 16, 14, 11])]),
    "every region 3840x2060": Golden(
        targets: [
            T(0, .topLeft, R(8, 63, 700, 480), .topLeft),
            T(1, .topLeft, R(55, 33, 911, 577), .topLeft),
            T(2, .topRight, R(2710, 33, 1122, 674), .topRight),
            T(4, .bottomLeft, R(8, 1039, 1368, 888), .bottomLeft),
            T(5, .bottomLeft, R(188, 1062, 1755, 965), .bottomLeft),
            T(6, .bottomLeft, R(98, 1207, 1131, 770), .bottomLeft),
            T(7, .bottomLeft, R(278, 1403, 927, 674), .bottomLeft),
            T(8, .bottomRight, R(2905, 1333, 927, 674), .bottomRight),
            T(9, .bottomRight, R(2857, 1368, 927, 674), .bottomRight),
            T(10, .bottomRight, R(2809, 1403, 927, 674), .bottomRight),
            T(14, .middle, R(1140, 567, 1645, 1029), .topRight),
            T(11, .middle, R(1056, 514, 1368, 888), .topLeft),
            T(3, .middle, R(1592, 418, 1368, 888), .topRight),
            T(12, .middle, R(1928, 1168, 1032, 524), .bottomRight),
            T(13, .middle, R(880, 1071, 1243, 621), .bottomLeft),
            T(15, .middle, R(630, 648, 1665, 815), .bottomLeft),
            T(16, .middle, R(2434, 599, 776, 912), .bottomRight),
        ],
        raise: [RG(.bottomLeft, [7, 5, 6, 4]), RG(.middle, [3, 12, 13, 15, 16, 14, 11])]),
    "kept sizes 1470x923": Golden(
        targets: [
            T(3, .topLeft, R(8, 41, 1323, 771), .topLeft),
            T(2, .topRight, R(462, 41, 1000, 900), .topRight),
            T(0, .bottomRight, R(621, 348, 800, 600), .bottomRight),
            T(1, .bottomRight, R(792, 430, 670, 487), .bottomRight),
            T(5, .middle, R(262, 69, 1200, 800), .topRight),
            T(6, .middle, R(8, 41, 1426, 879), .topLeft),
            T(4, .middle, R(300, 41, 1100, 760), .topRight),
            T(7, .middle, R(385, 196, 1077, 599), .bottomRight),
        ],
        raise: [RG(.bottomRight, [0, 1]), RG(.middle, [4, 7, 5, 6])]),
    "kept sizes 2560x1336": Golden(
        targets: [
            T(3, .topLeft, R(8, 38, 1333, 771), .topLeft),
            T(2, .topRight, R(1552, 38, 1000, 900), .topRight),
            T(0, .bottomRight, R(1704, 758, 800, 600), .bottomRight),
            T(1, .bottomRight, R(1625, 649, 927, 674), .bottomRight),
            T(5, .middle, R(869, 224, 1200, 800), .topRight),
            T(6, .middle, R(492, 173, 1500, 1000), .topLeft),
            T(4, .middle, R(1085, 92, 1100, 760), .topRight),
            T(7, .middle, R(1273, 399, 1077, 599), .bottomRight),
        ],
        raise: [RG(.bottomRight, [0, 1]), RG(.middle, [4, 7, 5, 6])]),
    "kept sizes ultrawide": Golden(
        targets: [
            T(3, .middle, R(348, 248, 1300, 900), .topLeft),
            T(5, .middle, R(145.6, 216, 1704, 965), .bottomRight),
            T(2, .middle, R(749.6, 146, 1100, 760), .topRight),
            T(0, .middle, R(1692, 248, 1500, 1000), .topLeft),
            T(4, .middle, R(1701, 156, 1544, 868), .topRight),
            T(1, .middle, R(2383, 460, 911, 577), .bottomRight),
        ],
        raise: [RG(.middle, [5, 2, 3, 4, 1, 0])]),
    "middle developer tools are a hull 2560x1336": Golden(
        targets: [
            T(0, .middle, R(930, 458, 700, 480), .topLeft),
            T(1, .middle, R(1006, 410, 911, 577), .bottomRight),
            T(2, .middle, R(626, 387, 1122, 674), .topRight),
        ],
        raise: [RG(.middle, [1, 2, 0])]),
    "middle no hull 1470x923": Golden(
        targets: [
            T(1, .middle, R(173, 143, 1124, 703), .topLeft),
            T(0, .middle, R(62, 451, 700, 480), .bottomLeft),
            T(2, .middle, R(286, 257, 1122, 674), .bottomRight),
            T(3, .middle, R(139, 109, 1323, 771), .bottomRight),
            T(4, .middle, R(85, 58, 1323, 803), .topRight),
        ],
        raise: [RG(.middle, [0, 2, 3, 4, 1])]),
    "middle no hull 2560x1336": Golden(
        targets: [
            T(1, .middle, R(458, 184, 1645, 1029), .topLeft),
            T(0, .middle, R(1797, 458, 700, 480), .bottomRight),
            T(2, .middle, R(1144, 92, 1122, 674), .topRight),
            T(3, .middle, R(294, 533, 1333, 771), .bottomLeft),
            T(4, .middle, R(722, 436, 1544, 868), .bottomRight),
        ],
        raise: [RG(.middle, [0, 2, 3, 4, 1])]),
    "middle no hull, one window 2560x1336": Golden(
        targets: [
            T(0, .middle, R(930, 458, 700, 480), .topLeft),
        ],
        raise: []),
    "middle no hull, only Finder 2560x1336": Golden(
        targets: [
            T(0, .middle, R(930, 458, 700, 480), .topLeft),
            T(1, .middle, R(815, 397, 911, 577), .topRight),
        ],
        raise: []),
    "middle one hull 1470x923": Golden(
        targets: [
            T(2, .middle, R(202, 161, 1124, 703), .topRight),
            T(0, .middle, R(144, 125, 952, 618), .topLeft),
            T(1, .middle, R(57, 371, 911, 577), .bottomLeft),
            T(3, .middle, R(139, 109, 1323, 771), .bottomRight),
            T(4, .middle, R(90, 41, 1323, 803), .topRight),
            T(5, .middle, R(90, 145, 1323, 803), .bottomRight),
        ],
        raise: [RG(.middle, [1, 3, 4, 5, 2, 0])]),
    "middle one hull 2560x1336": Golden(
        targets: [
            T(2, .middle, R(500, 210, 1645, 1029), .topRight),
            T(0, .middle, R(416, 157, 1368, 888), .topLeft),
            T(1, .middle, R(1641, 410, 911, 577), .bottomRight),
            T(3, .middle, R(981, 55, 1333, 771), .topRight),
            T(4, .middle, R(770, 473, 1544, 868), .bottomRight),
            T(5, .middle, R(246, 376, 1755, 965), .bottomLeft),
        ],
        raise: [RG(.middle, [1, 3, 4, 5, 2, 0])]),
    "middle one hull alone 2560x1336": Golden(
        targets: [
            T(0, .middle, R(596, 254, 1368, 888), .topLeft),
        ],
        raise: []),
    "middle one hull, many round it 2560x1336": Golden(
        targets: [
            T(3, .middle, R(542, 237, 1645, 1029), .topRight),
            T(8, .middle, R(458, 184, 1645, 1029), .topRight),
            T(0, .middle, R(374, 131, 1368, 888), .topLeft),
            T(1, .middle, R(1641, 410, 911, 577), .bottomRight),
            T(2, .middle, R(8, 362, 1122, 674), .bottomLeft),
            T(4, .middle, R(774, 464, 1544, 868), .bottomRight),
            T(5, .middle, R(242, 367, 1755, 965), .bottomLeft),
            T(6, .middle, R(242, 64, 866, 502), .topLeft),
            T(7, .middle, R(1277, 38, 1077, 599), .topRight),
            T(9, .middle, R(819, 64, 1499, 793), .topRight),
        ],
        raise: [RG(.middle, [1, 2, 4, 5, 6, 7, 9, 3, 8, 0])]),
    "middle three hulls 2560x1336": Golden(
        targets: [
            T(4, .middle, R(500, 210, 1645, 1029), .topRight),
            T(0, .middle, R(416, 157, 1368, 888), .topLeft),
            T(1, .middle, R(1641, 410, 911, 577), .bottomRight),
            T(2, .middle, R(1192, 667, 1122, 674), .bottomRight),
            T(3, .middle, R(981, 55, 1333, 771), .topRight),
            T(5, .middle, R(246, 376, 1755, 965), .bottomLeft),
        ],
        raise: [RG(.middle, [1, 2, 3, 5, 4, 0])]),
    "middle two hulls 1470x923": Golden(
        targets: [
            T(3, .middle, R(202, 161, 1124, 703), .topRight),
            T(0, .middle, R(144, 125, 952, 618), .topLeft),
            T(1, .middle, R(57, 371, 911, 577), .bottomLeft),
            T(2, .middle, R(340, 158, 1122, 674), .bottomRight),
            T(4, .middle, R(90, 41, 1323, 803), .topRight),
            T(5, .middle, R(90, 145, 1323, 803), .bottomRight),
        ],
        raise: [RG(.middle, [1, 2, 4, 5, 3, 0])]),
    "middle two hulls 2560x1336": Golden(
        targets: [
            T(3, .middle, R(500, 210, 1645, 1029), .topRight),
            T(0, .middle, R(416, 157, 1368, 888), .topLeft),
            T(1, .middle, R(1641, 410, 911, 577), .bottomRight),
            T(2, .middle, R(1192, 55, 1122, 674), .topRight),
            T(4, .middle, R(770, 473, 1544, 868), .bottomRight),
            T(5, .middle, R(246, 376, 1755, 965), .bottomLeft),
        ],
        raise: [RG(.middle, [1, 2, 4, 5, 3, 0])]),
    "middle two hulls alone 2560x1336": Golden(
        targets: [
            T(0, .middle, R(596, 254, 1368, 888), .topLeft),
            T(1, .middle, R(1149, 193, 911, 577), .topRight),
        ],
        raise: []),
    "nothing": Golden(
        targets: [
        ],
        raise: []),
    "organise in order 1470": Golden(
        targets: [
            T(0, .bottomLeft, R(8, 225, 952, 618), .bottomLeft),
            T(1, .bottomLeft, R(66, 332, 802, 546), .bottomLeft),
            T(2, .bottomLeft, R(124, 239, 1122, 674), .bottomLeft),
            T(3, .bottomLeft, R(182, 461, 670, 487), .bottomLeft),
        ],
        raise: []),
    "organise in order 2560": Golden(
        targets: [
            T(0, .bottomLeft, R(8, 332, 1368, 888), .bottomLeft),
            T(1, .bottomLeft, R(78, 496, 1131, 770), .bottomLeft),
            T(2, .bottomLeft, R(148, 638, 1122, 674), .bottomLeft),
            T(3, .bottomLeft, R(218, 684, 927, 674), .bottomLeft),
        ],
        raise: []),
    "organise out of order 1470": Golden(
        targets: [
            T(0, .bottomLeft, R(155, 461, 670, 487), .bottomLeft),
            T(1, .bottomLeft, R(106, 339, 911, 577), .bottomLeft),
            T(2, .bottomLeft, R(57, 338, 802, 546), .bottomLeft),
            T(3, .bottomLeft, R(8, 234, 952, 618), .bottomLeft),
            T(4, .middle, R(74, 93, 1323, 803), .topLeft),
        ],
        raise: [RG(.bottomLeft, [0, 1, 2, 3]), RG(.middle, [4])]),
    "organise out of order 2560": Golden(
        targets: [
            T(0, .bottomLeft, R(218, 684, 927, 674), .bottomLeft),
            T(1, .bottomLeft, R(148, 735, 911, 577), .bottomLeft),
            T(2, .bottomLeft, R(78, 496, 1131, 770), .bottomLeft),
            T(3, .bottomLeft, R(8, 332, 1368, 888), .bottomLeft),
            T(4, .middle, R(508, 264, 1544, 868), .topLeft),
        ],
        raise: [RG(.bottomLeft, [0, 1, 2, 3]), RG(.middle, [4])]),
    "ultrawide every region": Golden(
        targets: [
            T(0, .topLeft, R(8, 68, 700, 480), .topLeft),
            T(1, .topLeft, R(55, 38, 911, 577), .topLeft),
            T(2, .topRight, R(2310, 38, 1122, 674), .topRight),
            T(4, .bottomLeft, R(8, 320, 1368, 888), .bottomLeft),
            T(5, .bottomLeft, R(188, 343, 1755, 965), .bottomLeft),
            T(6, .bottomLeft, R(98, 488, 1131, 770), .bottomLeft),
            T(7, .bottomLeft, R(278, 684, 927, 674), .bottomLeft),
            T(8, .bottomRight, R(2505, 614, 927, 674), .bottomRight),
            T(9, .bottomRight, R(2457, 649, 927, 674), .bottomRight),
            T(10, .bottomRight, R(2409, 684, 927, 674), .bottomRight),
            T(14, .middle, R(175, 184, 1645, 1029), .topLeft),
            T(12, .middle, R(806, 97, 1032, 524), .topRight),
            T(15, .middle, R(184.6, 291, 1665, 815), .bottomRight),
            T(11, .middle, R(1758, 184, 1368, 888), .topLeft),
            T(3, .middle, R(1828, 88, 1368, 888), .topRight),
            T(13, .middle, R(1953, 547, 1243, 621), .bottomRight),
            T(16, .middle, R(2518, 172, 776, 912), .bottomRight),
        ],
        raise: [RG(.bottomLeft, [7, 5, 6, 4]), RG(.middle, [12, 15, 14, 3, 13, 16, 11])]),
    "ultrawide no hull": Golden(
        targets: [
            T(1, .middle, R(175, 184, 1645, 1029), .topLeft),
            T(4, .middle, R(1670, 264, 1544, 868), .topLeft),
            T(0, .middle, R(2594, 459, 700, 480), .bottomRight),
            T(2, .middle, R(2089, 539, 1122, 674), .bottomRight),
            T(3, .middle, R(1878, 183, 1333, 771), .topRight),
        ],
        raise: [RG(.middle, [1, 0, 2, 3, 4])]),
    "ultrawide one hull": Golden(
        targets: [
            T(2, .middle, R(175, 184, 1645, 1029), .topLeft),
            T(5, .middle, R(145.6, 82, 1704, 965), .topRight),
            T(3, .middle, R(516.6, 313, 1333, 771), .bottomRight),
            T(0, .middle, R(1758, 184, 1368, 888), .topLeft),
            T(4, .middle, R(1690, 92, 1544, 868), .topRight),
            T(1, .middle, R(2383, 340, 911, 577), .bottomRight),
        ],
        raise: [RG(.middle, [5, 3, 2, 4, 1, 0])]),
    "ultrawide one hull alone": Golden(
        targets: [
            T(0, .middle, R(1036, 254, 1368, 888), .topLeft),
        ],
        raise: []),
    "ultrawide one hull and Finder": Golden(
        targets: [
            T(0, .middle, R(1370, 458, 700, 480), .topLeft),
            T(1, .middle, R(1255, 397, 911, 577), .topRight),
        ],
        raise: []),
    "ultrawide three hulls": Golden(
        targets: [
            T(4, .middle, R(175, 184, 1645, 1029), .topLeft),
            T(1, .middle, R(938.6, 410, 911, 577), .bottomRight),
            T(2, .middle, R(638, 112, 1122, 674), .topRight),
            T(0, .middle, R(1758, 184, 1368, 888), .topLeft),
            T(5, .middle, R(1590.4, 209, 1704, 965), .bottomRight),
            T(6, .middle, R(2428, 82, 866, 502), .topRight),
            T(3, .middle, R(1961, 243, 1333, 771), .bottomRight),
        ],
        raise: [RG(.middle, [1, 2, 4, 5, 6, 3, 0])]),
    "ultrawide two hulls": Golden(
        targets: [
            T(3, .middle, R(175, 184, 1645, 1029), .topLeft),
            T(5, .middle, R(145.6, 216, 1704, 965), .bottomRight),
            T(6, .middle, R(983.6, 82, 866, 502), .topRight),
            T(0, .middle, R(1758, 184, 1368, 888), .topLeft),
            T(4, .middle, R(1690, 296, 1544, 868), .bottomRight),
            T(1, .middle, R(2383, 340, 911, 577), .bottomRight),
            T(2, .middle, R(2112, 92, 1122, 674), .topRight),
        ],
        raise: [RG(.middle, [5, 6, 3, 4, 1, 2, 0])]),
    "ultrawide two hulls alone": Golden(
        targets: [
            T(1, .middle, R(314, 254, 1368, 888), .topLeft),
            T(0, .middle, R(2092, 458, 700, 480), .topLeft),
        ],
        raise: []),
    "ultrawide two hulls, Word in front": Golden(
        targets: [
            T(3, .middle, R(175, 184, 1645, 1029), .topLeft),
            T(6, .middle, R(942, 92, 866, 502), .topRight),
            T(4, .middle, R(305.6, 264, 1544, 868), .bottomRight),
            T(0, .middle, R(1758, 184, 1368, 888), .topLeft),
            T(1, .middle, R(2383, 340, 911, 577), .bottomRight),
            T(2, .middle, R(2172, 82, 1122, 674), .topRight),
            T(5, .middle, R(1590.4, 209, 1704, 965), .bottomRight),
        ],
        raise: [RG(.middle, [6, 4, 3, 1, 2, 5, 0])]),
    "ultrawide two hulls, none is T3": Golden(
        targets: [
            T(3, .middle, R(175, 184, 1645, 1029), .topLeft),
            T(4, .middle, R(1670, 264, 1544, 868), .topLeft),
            T(0, .middle, R(2594, 459, 700, 480), .bottomRight),
            T(5, .middle, R(1590.4, 269, 1704, 965), .bottomRight),
            T(1, .middle, R(2383, 162, 911, 577), .topRight),
            T(6, .middle, R(1590.4, 732, 866, 502), .bottomLeft),
            T(2, .middle, R(1590.4, 362, 1122, 674), .bottomLeft),
        ],
        raise: [RG(.middle, [3, 0, 5, 1, 6, 2, 4])]),
    ]
}
