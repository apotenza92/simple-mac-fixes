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
    "Finder is never the hull 1470x923": Golden(
        targets: [
            T(2, .middle, R(330, 200, 810, 589), .topLeft),
            T(0, .middle, R(562, 168, 900, 654), .bottomRight),
            T(1, .middle, R(456, 41, 900, 654), .topRight),
        ],
        raise: [RG(.middle, [0, 1, 2])]),
    "Finder is never the hull 2560x1336": Golden(
        targets: [
            T(1, .middle, R(755, 317, 1050, 763), .topLeft),
            T(0, .middle, R(1220, 317, 1050, 763), .bottomRight),
            T(2, .middle, R(1063, 93, 1050, 763), .topRight),
        ],
        raise: [RG(.middle, [0, 2, 1])]),
    "both Messenger builds in order 1470": Golden(
        targets: [
            T(0, .bottomRight, R(526, 359, 810, 589), .bottomRight),
            T(1, .bottomRight, R(568, 329, 810, 589), .bottomRight),
            T(2, .bottomRight, R(610, 299, 810, 589), .bottomRight),
            T(3, .bottomRight, R(652, 269, 810, 589), .bottomRight),
        ],
        raise: []),
    "both Messenger builds in order 2560": Golden(
        targets: [
            T(0, .bottomRight, R(1340, 595, 1050, 763), .bottomRight),
            T(1, .bottomRight, R(1394, 556, 1050, 763), .bottomRight),
            T(2, .bottomRight, R(1448, 517, 1050, 763), .bottomRight),
            T(3, .bottomRight, R(1502, 478, 1050, 763), .bottomRight),
        ],
        raise: []),
    "both Messenger builds out of order 1470": Golden(
        targets: [
            T(0, .bottomRight, R(526, 359, 810, 589), .bottomRight),
            T(1, .bottomRight, R(568, 329, 810, 589), .bottomRight),
            T(2, .bottomRight, R(610, 299, 810, 589), .bottomRight),
            T(3, .bottomRight, R(652, 269, 810, 589), .bottomRight),
        ],
        raise: [RG(.bottomRight, [3, 2, 1, 0])]),
    "both Messenger builds out of order 2560": Golden(
        targets: [
            T(0, .bottomRight, R(1340, 595, 1050, 763), .bottomRight),
            T(1, .bottomRight, R(1394, 556, 1050, 763), .bottomRight),
            T(2, .bottomRight, R(1448, 517, 1050, 763), .bottomRight),
            T(3, .bottomRight, R(1502, 478, 1050, 763), .bottomRight),
        ],
        raise: [RG(.bottomRight, [3, 2, 1, 0])]),
    "chat in order 1470": Golden(
        targets: [
            T(0, .bottomRight, R(526, 359, 810, 589), .bottomRight),
            T(1, .bottomRight, R(568, 329, 810, 589), .bottomRight),
            T(2, .bottomRight, R(610, 299, 810, 589), .bottomRight),
            T(3, .bottomRight, R(652, 269, 810, 589), .bottomRight),
        ],
        raise: []),
    "chat in order 2560": Golden(
        targets: [
            T(0, .bottomRight, R(1340, 595, 1050, 763), .bottomRight),
            T(1, .bottomRight, R(1394, 556, 1050, 763), .bottomRight),
            T(2, .bottomRight, R(1448, 517, 1050, 763), .bottomRight),
            T(3, .bottomRight, R(1502, 478, 1050, 763), .bottomRight),
        ],
        raise: []),
    "chat in reach of the others 2560x1336": Golden(
        targets: [
            T(3, .topLeft, R(85, 38, 1510, 980), .topLeft),
            T(4, .topLeft, R(8, 88, 1510, 980), .topLeft),
            T(5, .topRight, R(1502, 38, 1050, 763), .topRight),
            T(6, .bottomLeft, R(8, 486, 1280, 872), .bottomLeft),
            T(0, .bottomRight, R(1394, 595, 1050, 763), .bottomRight),
            T(1, .bottomRight, R(1448, 556, 1050, 763), .bottomRight),
            T(2, .bottomRight, R(1502, 517, 1050, 763), .bottomRight),
            T(8, .middle, R(755, 317, 1050, 763), .topLeft),
            T(7, .middle, R(1220, 317, 1050, 763), .bottomRight),
            T(9, .middle, R(1063, 93, 1050, 763), .topRight),
        ],
        raise: []),
    "chat out of order 1470": Golden(
        targets: [
            T(0, .bottomRight, R(610, 269, 810, 589), .bottomRight),
            T(1, .bottomRight, R(568, 299, 810, 589), .bottomRight),
            T(2, .bottomRight, R(526, 329, 810, 589), .bottomRight),
            T(3, .bottomRight, R(484, 359, 810, 589), .bottomRight),
            T(4, .bottomRight, R(652, 239, 810, 589), .bottomRight),
        ],
        raise: [RG(.bottomRight, [4, 0, 1, 2, 3])]),
    "chat out of order 2560": Golden(
        targets: [
            T(0, .bottomRight, R(1448, 478, 1050, 763), .bottomRight),
            T(1, .bottomRight, R(1394, 517, 1050, 763), .bottomRight),
            T(2, .bottomRight, R(1340, 556, 1050, 763), .bottomRight),
            T(3, .bottomRight, R(1286, 595, 1050, 763), .bottomRight),
            T(4, .bottomRight, R(1502, 439, 1050, 763), .bottomRight),
        ],
        raise: [RG(.bottomRight, [4, 0, 1, 2, 3])]),
    "chat reversed 1470": Golden(
        targets: [
            T(0, .bottomRight, R(652, 269, 810, 589), .bottomRight),
            T(1, .bottomRight, R(610, 299, 810, 589), .bottomRight),
            T(2, .bottomRight, R(568, 329, 810, 589), .bottomRight),
            T(3, .bottomRight, R(526, 359, 810, 589), .bottomRight),
        ],
        raise: [RG(.bottomRight, [0, 1, 2, 3])]),
    "chat reversed 2560": Golden(
        targets: [
            T(0, .bottomRight, R(1502, 478, 1050, 763), .bottomRight),
            T(1, .bottomRight, R(1448, 517, 1050, 763), .bottomRight),
            T(2, .bottomRight, R(1394, 556, 1050, 763), .bottomRight),
            T(3, .bottomRight, R(1340, 595, 1050, 763), .bottomRight),
        ],
        raise: [RG(.bottomRight, [0, 1, 2, 3])]),
    "chat some without a place 1470": Golden(
        targets: [
            T(0, .bottomRight, R(652, 299, 810, 589), .bottomRight),
            T(1, .bottomRight, R(610, 329, 810, 589), .bottomRight),
            T(3, .bottomRight, R(568, 359, 810, 589), .bottomRight),
            T(2, .middle, R(330, 200, 810, 589), .topLeft),
        ],
        raise: [RG(.bottomRight, [0, 1, 3]), RG(.middle, [2])]),
    "chat some without a place 2560": Golden(
        targets: [
            T(0, .bottomRight, R(1502, 517, 1050, 763), .bottomRight),
            T(1, .bottomRight, R(1448, 556, 1050, 763), .bottomRight),
            T(3, .bottomRight, R(1394, 595, 1050, 763), .bottomRight),
            T(2, .middle, R(755, 317, 1050, 763), .topLeft),
        ],
        raise: [RG(.bottomRight, [0, 1, 3]), RG(.middle, [2])]),
    "corners only 1470": Golden(
        targets: [
            T(4, .topLeft, R(8, 41, 1110, 720), .topLeft),
            T(5, .topRight, R(652, 41, 810, 589), .topRight),
            T(0, .bottomLeft, R(57, 294, 960, 654), .bottomLeft),
            T(1, .bottomLeft, R(8, 325, 810, 589), .bottomLeft),
            T(2, .bottomRight, R(610, 359, 810, 589), .bottomRight),
            T(3, .bottomRight, R(652, 329, 810, 589), .bottomRight),
        ],
        raise: [RG(.bottomLeft, [1, 0])]),
    "corners only 2560": Golden(
        targets: [
            T(4, .topLeft, R(8, 38, 1510, 980), .topLeft),
            T(5, .topRight, R(1502, 38, 1050, 763), .topRight),
            T(0, .bottomLeft, R(74, 486, 1280, 872), .bottomLeft),
            T(1, .bottomLeft, R(8, 550, 1050, 763), .bottomLeft),
            T(2, .bottomRight, R(1448, 595, 1050, 763), .bottomRight),
            T(3, .bottomRight, R(1502, 556, 1050, 763), .bottomRight),
        ],
        raise: [RG(.bottomLeft, [1, 0])]),
    "every region 1080x1820": Golden(
        targets: [
            T(0, .topLeft, R(32, 33, 1040, 720), .topLeft),
            T(1, .topLeft, R(8, 70, 1040, 720), .topLeft),
            T(2, .topRight, R(262, 70, 810, 589), .topRight),
            T(3, .topRight, R(42, 33, 980, 713), .topRight),
            T(4, .bottomLeft, R(112, 1183, 960, 654), .bottomLeft),
            T(5, .bottomLeft, R(43, 1164, 810, 589), .bottomLeft),
            T(6, .bottomLeft, R(77, 1206, 810, 589), .bottomLeft),
            T(7, .bottomLeft, R(8, 901, 589, 810), .bottomLeft),
            T(8, .bottomRight, R(178, 1248, 810, 589), .bottomRight),
            T(9, .bottomRight, R(220, 1218, 810, 589), .bottomRight),
            T(10, .bottomRight, R(262, 1188, 810, 589), .bottomRight),
            T(16, .middle, R(262, 573, 810, 589), .topRight),
            T(11, .middle, R(8, 534, 1036, 763), .topLeft),
            T(12, .middle, R(31, 874, 900, 654), .bottomLeft),
            T(13, .middle, R(149, 874, 900, 654), .bottomRight),
            T(14, .middle, R(262, 641, 810, 589), .bottomRight),
            T(15, .middle, R(239, 342, 810, 589), .topRight),
        ],
        raise: [RG(.bottomLeft, [7, 5, 6, 4]), RG(.middle, [12, 13, 14, 15, 16, 11])]),
    "every region 1280x775": Golden(
        targets: [
            T(0, .topLeft, R(8, 70, 1110, 720), .topLeft),
            T(1, .topLeft, R(65, 33, 1110, 720), .topLeft),
            T(2, .topRight, R(412, 33, 810, 589), .topRight),
            T(3, .topRight, R(292, 70, 980, 713), .topRight),
            T(4, .bottomLeft, R(155, 138, 960, 654), .bottomLeft),
            T(5, .bottomLeft, R(57, 156, 810, 589), .bottomLeft),
            T(6, .bottomLeft, R(106, 180, 810, 589), .bottomLeft),
            T(7, .bottomLeft, R(8, 33, 570, 689), .bottomLeft),
            T(8, .bottomRight, R(378, 203, 810, 589), .bottomRight),
            T(9, .bottomRight, R(420, 173, 810, 589), .bottomRight),
            T(10, .bottomRight, R(462, 143, 810, 589), .bottomRight),
            T(16, .middle, R(382, 61, 810, 589), .topRight),
            T(11, .middle, R(88, 33, 1050, 731), .topLeft),
            T(12, .middle, R(323, 138, 900, 654), .bottomRight),
            T(13, .middle, R(372, 86, 900, 654), .bottomRight),
            T(14, .middle, R(57, 203, 810, 589), .bottomLeft),
            T(15, .middle, R(413, 33, 810, 589), .topRight),
        ],
        raise: [RG(.bottomLeft, [7, 5, 6, 4]), RG(.middle, [12, 13, 14, 15, 16, 11])]),
    "every region 1470x923": Golden(
        targets: [
            T(0, .topLeft, R(8, 78, 1110, 720), .topLeft),
            T(1, .topLeft, R(65, 41, 1110, 720), .topLeft),
            T(2, .topRight, R(602, 41, 810, 589), .topRight),
            T(3, .topRight, R(482, 78, 980, 713), .topRight),
            T(4, .bottomLeft, R(155, 294, 960, 654), .bottomLeft),
            T(5, .bottomLeft, R(57, 285, 810, 589), .bottomLeft),
            T(6, .bottomLeft, R(106, 322, 810, 589), .bottomLeft),
            T(7, .bottomLeft, R(8, 111, 570, 726), .bottomLeft),
            T(8, .bottomRight, R(568, 359, 810, 589), .bottomRight),
            T(9, .bottomRight, R(610, 329, 810, 589), .bottomRight),
            T(10, .bottomRight, R(652, 299, 810, 589), .bottomRight),
            T(16, .middle, R(477, 133, 810, 589), .topRight),
            T(11, .middle, R(183, 94, 1050, 763), .topLeft),
            T(12, .middle, R(487, 41, 900, 654), .topRight),
            T(13, .middle, R(487, 294, 900, 654), .bottomRight),
            T(14, .middle, R(83, 359, 810, 589), .bottomLeft),
            T(15, .middle, R(652, 201, 810, 589), .bottomRight),
        ],
        raise: [RG(.bottomLeft, [7, 5, 6, 4]), RG(.middle, [12, 13, 14, 15, 16, 11])]),
    "every region 1512x944": Golden(
        targets: [
            T(0, .topLeft, R(8, 83, 1110, 720), .topLeft),
            T(1, .topLeft, R(65, 46, 1110, 720), .topLeft),
            T(2, .topRight, R(644, 46, 810, 589), .topRight),
            T(3, .topRight, R(524, 83, 980, 713), .topRight),
            T(4, .bottomLeft, R(155, 320, 960, 654), .bottomLeft),
            T(5, .bottomLeft, R(57, 309, 810, 589), .bottomLeft),
            T(6, .bottomLeft, R(106, 347, 810, 589), .bottomLeft),
            T(7, .bottomLeft, R(8, 129, 570, 731), .bottomLeft),
            T(8, .bottomRight, R(610, 385, 810, 589), .bottomRight),
            T(9, .bottomRight, R(652, 355, 810, 589), .bottomRight),
            T(10, .bottomRight, R(694, 325, 810, 589), .bottomRight),
            T(16, .middle, R(498, 148, 810, 589), .topRight),
            T(11, .middle, R(204, 109, 1050, 763), .topLeft),
            T(12, .middle, R(524, 46, 900, 654), .topRight),
            T(13, .middle, R(524, 320, 900, 654), .bottomRight),
            T(14, .middle, R(88, 385, 810, 589), .bottomLeft),
            T(15, .middle, R(694, 216, 810, 589), .bottomRight),
        ],
        raise: [RG(.bottomLeft, [7, 5, 6, 4]), RG(.middle, [12, 13, 14, 15, 16, 11])]),
    "every region 1920x1001": Golden(
        targets: [
            T(0, .topLeft, R(8, 71, 1132, 734), .topLeft),
            T(1, .topLeft, R(66, 33, 1132, 734), .topLeft),
            T(2, .topRight, R(1102, 70, 810, 589), .topRight),
            T(3, .topRight, R(882, 33, 980, 713), .topRight),
            T(4, .bottomLeft, R(155, 364, 960, 654), .bottomLeft),
            T(5, .bottomLeft, R(57, 353, 810, 589), .bottomLeft),
            T(6, .bottomLeft, R(106, 391, 810, 589), .bottomLeft),
            T(7, .bottomLeft, R(8, 159, 570, 745), .bottomLeft),
            T(8, .bottomRight, R(1018, 429, 810, 589), .bottomRight),
            T(9, .bottomRight, R(1060, 399, 810, 589), .bottomRight),
            T(10, .bottomRight, R(1102, 369, 810, 589), .bottomRight),
            T(16, .middle, R(702, 164, 810, 589), .topRight),
            T(11, .middle, R(408, 125, 1050, 763), .topLeft),
            T(12, .middle, R(876, 33, 900, 654), .topRight),
            T(13, .middle, R(876, 364, 900, 654), .bottomRight),
            T(14, .middle, R(1101, 232, 810, 589), .bottomRight),
            T(15, .middle, R(144, 429, 810, 589), .bottomLeft),
        ],
        raise: [RG(.bottomLeft, [7, 5, 6, 4]), RG(.middle, [12, 13, 14, 15, 16, 11])]),
    "every region 1920x1055 left of zero": Golden(
        targets: [
            T(0, .topLeft, R(-1912, 71, 1133, 735), .topLeft),
            T(1, .topLeft, R(-1854, 33, 1133, 735), .topLeft),
            T(2, .topRight, R(-818, 70, 810, 589), .topRight),
            T(3, .topRight, R(-1038, 33, 980, 713), .topRight),
            T(4, .bottomLeft, R(-1765, 418, 960, 654), .bottomLeft),
            T(5, .bottomLeft, R(-1863, 405, 810, 589), .bottomLeft),
            T(6, .bottomLeft, R(-1814, 444, 810, 589), .bottomLeft),
            T(7, .bottomLeft, R(-1912, 196, 570, 759), .bottomLeft),
            T(8, .bottomRight, R(-902, 483, 810, 589), .bottomRight),
            T(9, .bottomRight, R(-860, 453, 810, 589), .bottomRight),
            T(10, .bottomRight, R(-818, 423, 810, 589), .bottomRight),
            T(16, .middle, R(-1218, 191, 810, 589), .topRight),
            T(11, .middle, R(-1512, 152, 1050, 763), .topLeft),
            T(12, .middle, R(-1044, 33, 900, 654), .topRight),
            T(13, .middle, R(-1044, 418, 900, 654), .bottomRight),
            T(14, .middle, R(-819, 259, 810, 589), .bottomRight),
            T(15, .middle, R(-1776, 483, 810, 589), .bottomLeft),
        ],
        raise: [RG(.bottomLeft, [7, 5, 6, 4]), RG(.middle, [12, 13, 14, 15, 16, 11])]),
    "every region 2560x1336": Golden(
        targets: [
            T(0, .topLeft, R(8, 88, 1510, 980), .topLeft),
            T(1, .topLeft, R(85, 38, 1510, 980), .topLeft),
            T(2, .topRight, R(1502, 77, 1050, 763), .topRight),
            T(3, .topRight, R(1448, 38, 1050, 763), .topRight),
            T(4, .bottomLeft, R(206, 486, 1280, 872), .bottomLeft),
            T(5, .bottomLeft, R(74, 497, 1050, 763), .bottomLeft),
            T(6, .bottomLeft, R(140, 546, 1050, 763), .bottomLeft),
            T(7, .bottomLeft, R(8, 263, 689, 948), .bottomLeft),
            T(8, .bottomRight, R(1394, 595, 1050, 763), .bottomRight),
            T(9, .bottomRight, R(1448, 556, 1050, 763), .bottomRight),
            T(10, .bottomRight, R(1502, 517, 1050, 763), .bottomRight),
            T(16, .middle, R(782, 336, 1050, 763), .topRight),
            T(11, .middle, R(728, 297, 1050, 763), .topLeft),
            T(12, .middle, R(1090, 559, 1050, 763), .bottomRight),
            T(13, .middle, R(1090, 74, 1050, 763), .topRight),
            T(14, .middle, R(1247, 317, 1050, 763), .bottomRight),
            T(15, .middle, R(420, 559, 1050, 763), .bottomLeft),
        ],
        raise: [RG(.bottomLeft, [7, 5, 6, 4]), RG(.middle, [12, 13, 14, 15, 16, 11])]),
    "every region 2560x1336 gap 0": Golden(
        targets: [
            T(0, .topLeft, R(0, 80, 1510, 980), .topLeft),
            T(1, .topLeft, R(77, 30, 1510, 980), .topLeft),
            T(2, .topRight, R(1510, 69, 1050, 763), .topRight),
            T(3, .topRight, R(1456, 30, 1050, 763), .topRight),
            T(4, .bottomLeft, R(198, 494, 1280, 872), .bottomLeft),
            T(5, .bottomLeft, R(66, 505, 1050, 763), .bottomLeft),
            T(6, .bottomLeft, R(132, 554, 1050, 763), .bottomLeft),
            T(7, .bottomLeft, R(0, 271, 689, 948), .bottomLeft),
            T(8, .bottomRight, R(1402, 603, 1050, 763), .bottomRight),
            T(9, .bottomRight, R(1456, 564, 1050, 763), .bottomRight),
            T(10, .bottomRight, R(1510, 525, 1050, 763), .bottomRight),
            T(16, .middle, R(782, 336, 1050, 763), .topRight),
            T(11, .middle, R(728, 297, 1050, 763), .topLeft),
            T(12, .middle, R(1090, 559, 1050, 763), .bottomRight),
            T(13, .middle, R(1090, 74, 1050, 763), .topRight),
            T(14, .middle, R(1247, 317, 1050, 763), .bottomRight),
            T(15, .middle, R(420, 559, 1050, 763), .bottomLeft),
        ],
        raise: [RG(.bottomLeft, [7, 5, 6, 4]), RG(.middle, [12, 13, 14, 15, 16, 11])]),
    "every region 2560x1336 gap 32": Golden(
        targets: [
            T(0, .topLeft, R(32, 112, 1510, 980), .topLeft),
            T(1, .topLeft, R(109, 62, 1510, 980), .topLeft),
            T(2, .topRight, R(1478, 101, 1050, 763), .topRight),
            T(3, .topRight, R(1424, 62, 1050, 763), .topRight),
            T(4, .bottomLeft, R(230, 462, 1280, 872), .bottomLeft),
            T(5, .bottomLeft, R(98, 473, 1050, 763), .bottomLeft),
            T(6, .bottomLeft, R(164, 522, 1050, 763), .bottomLeft),
            T(7, .bottomLeft, R(32, 239, 689, 948), .bottomLeft),
            T(8, .bottomRight, R(1370, 571, 1050, 763), .bottomRight),
            T(9, .bottomRight, R(1424, 532, 1050, 763), .bottomRight),
            T(10, .bottomRight, R(1478, 493, 1050, 763), .bottomRight),
            T(16, .middle, R(782, 336, 1050, 763), .topRight),
            T(11, .middle, R(728, 297, 1050, 763), .topLeft),
            T(12, .middle, R(1090, 559, 1050, 763), .bottomRight),
            T(13, .middle, R(1090, 74, 1050, 763), .topRight),
            T(14, .middle, R(1247, 317, 1050, 763), .bottomRight),
            T(15, .middle, R(420, 559, 1050, 763), .bottomLeft),
        ],
        raise: [RG(.bottomLeft, [7, 5, 6, 4]), RG(.middle, [12, 13, 14, 15, 16, 11])]),
    "every region 3008x1592": Golden(
        targets: [
            T(0, .topLeft, R(8, 86, 1599, 1038), .topLeft),
            T(1, .topLeft, R(90, 33, 1599, 1038), .topLeft),
            T(2, .topRight, R(1800, 78, 1200, 873), .topRight),
            T(3, .topRight, R(1738, 33, 1200, 873), .topRight),
            T(4, .bottomLeft, R(224, 656, 1399, 953), .bottomLeft),
            T(5, .bottomLeft, R(80, 622, 1200, 873), .bottomLeft),
            T(6, .bottomLeft, R(152, 679, 1200, 873), .bottomLeft),
            T(7, .bottomLeft, R(8, 318, 815, 1120), .bottomLeft),
            T(8, .bottomRight, R(1676, 736, 1200, 873), .bottomRight),
            T(9, .bottomRight, R(1738, 691, 1200, 873), .bottomRight),
            T(10, .bottomRight, R(1800, 646, 1200, 873), .bottomRight),
            T(16, .middle, R(935, 407, 1200, 873), .topRight),
            T(11, .middle, R(873, 362, 1200, 873), .topLeft),
            T(12, .middle, R(1286, 106, 1200, 873), .topRight),
            T(13, .middle, R(522, 663, 1200, 873), .bottomLeft),
            T(14, .middle, R(1466, 385, 1200, 873), .bottomRight),
            T(15, .middle, R(1286, 663, 1200, 873), .bottomRight),
        ],
        raise: [RG(.bottomLeft, [7, 5, 6, 4]), RG(.middle, [12, 13, 14, 15, 16, 11])]),
    "every region 3840x2060": Golden(
        targets: [
            T(0, .topLeft, R(8, 86, 1599, 1038), .topLeft),
            T(1, .topLeft, R(90, 33, 1599, 1038), .topLeft),
            T(2, .topRight, R(2632, 78, 1200, 873), .topRight),
            T(3, .topRight, R(2570, 33, 1200, 873), .topRight),
            T(4, .bottomLeft, R(224, 1124, 1399, 953), .bottomLeft),
            T(5, .bottomLeft, R(80, 1080, 1200, 873), .bottomLeft),
            T(6, .bottomLeft, R(152, 1142, 1200, 873), .bottomLeft),
            T(7, .bottomLeft, R(8, 691, 873, 1200), .bottomLeft),
            T(8, .bottomRight, R(2508, 1204, 1200, 873), .bottomRight),
            T(9, .bottomRight, R(2570, 1159, 1200, 873), .bottomRight),
            T(10, .bottomRight, R(2632, 1114, 1200, 873), .bottomRight),
            T(16, .middle, R(1351, 641, 1200, 873), .topRight),
            T(11, .middle, R(1289, 596, 1200, 873), .topLeft),
            T(12, .middle, R(1702, 340, 1200, 873), .topRight),
            T(13, .middle, R(938, 897, 1200, 873), .bottomLeft),
            T(14, .middle, R(1882, 619, 1200, 873), .bottomRight),
            T(15, .middle, R(1702, 897, 1200, 873), .bottomRight),
        ],
        raise: [RG(.bottomLeft, [7, 5, 6, 4]), RG(.middle, [12, 13, 14, 15, 16, 11])]),
    "kept sizes 1470x923": Golden(
        targets: [
            T(3, .topLeft, R(8, 41, 1110, 720), .topLeft),
            T(2, .topRight, R(462, 41, 1000, 900), .topRight),
            T(0, .bottomRight, R(662, 317, 800, 600), .bottomRight),
            T(1, .bottomRight, R(610, 359, 810, 589), .bottomRight),
            T(6, .middle, R(9, 42, 1453, 906), .topLeft),
            T(4, .middle, R(362, 115, 1100, 760), .bottomRight),
            T(5, .middle, R(227, 41, 1200, 800), .topRight),
            T(7, .middle, R(617, 359, 810, 589), .bottomRight),
        ],
        raise: [RG(.bottomRight, [0, 1]), RG(.middle, [4, 5, 7, 6])]),
    "kept sizes 2560x1336": Golden(
        targets: [
            T(3, .topLeft, R(8, 38, 1510, 980), .topLeft),
            T(2, .topRight, R(1552, 38, 1000, 900), .topRight),
            T(0, .bottomRight, R(1752, 719, 800, 600), .bottomRight),
            T(1, .bottomRight, R(1448, 595, 1050, 763), .bottomRight),
            T(6, .middle, R(530, 198, 1500, 1000), .topLeft),
            T(4, .middle, R(1275, 598, 1100, 760), .bottomRight),
            T(5, .middle, R(1352, 298, 1200, 800), .bottomRight),
            T(7, .middle, R(1325, 38, 1050, 763), .topRight),
        ],
        raise: [RG(.bottomRight, [0, 1]), RG(.middle, [4, 5, 7, 6])]),
    "kept sizes ultrawide": Golden(
        targets: [
            T(1, .middle, R(473, 317, 1050, 763), .topLeft),
            T(5, .middle, R(712, 53, 1050, 763), .topRight),
            T(3, .middle, R(549.5999999999999, 248, 1300, 900), .bottomRight),
            T(0, .middle, R(1692, 317, 1500, 1000), .topLeft),
            T(4, .middle, R(2172, 157, 1050, 763), .topRight),
            T(2, .middle, R(2194, 438, 1100, 760), .bottomRight),
        ],
        raise: [RG(.middle, [5, 3, 1, 4, 2, 0])]),
    "middle developer tools are a hull 2560x1336": Golden(
        targets: [
            T(0, .middle, R(755, 317, 1050, 763), .topLeft),
            T(1, .middle, R(1220, 317, 1050, 763), .bottomRight),
            T(2, .middle, R(1063, 93, 1050, 763), .topRight),
        ],
        raise: [RG(.middle, [1, 2, 0])]),
    "middle no hull 1470x923": Golden(
        targets: [
            T(4, .middle, R(330, 200, 810, 589), .topLeft),
            T(0, .middle, R(562, 168, 900, 654), .bottomRight),
            T(1, .middle, R(546, 41, 810, 589), .topRight),
            T(2, .middle, R(114, 359, 810, 589), .bottomLeft),
            T(3, .middle, R(546, 359, 810, 589), .bottomRight),
        ],
        raise: [RG(.middle, [0, 1, 2, 3, 4])]),
    "middle no hull 2560x1336": Golden(
        targets: [
            T(4, .middle, R(755, 317, 1050, 763), .topLeft),
            T(0, .middle, R(1220, 317, 1050, 763), .bottomRight),
            T(1, .middle, R(1063, 540, 1050, 763), .bottomRight),
            T(2, .middle, R(1063, 93, 1050, 763), .topRight),
            T(3, .middle, R(447, 540, 1050, 763), .bottomLeft),
        ],
        raise: [RG(.middle, [0, 1, 2, 3, 4])]),
    "middle no hull, one window 2560x1336": Golden(
        targets: [
            T(0, .middle, R(755, 317, 1050, 763), .topLeft),
        ],
        raise: []),
    "middle no hull, only Finder 2560x1336": Golden(
        targets: [
            T(0, .middle, R(1220, 317, 1050, 763), .bottomRight),
            T(1, .middle, R(1063, 93, 1050, 763), .topRight),
        ],
        raise: [RG(.middle, [0, 1])]),
    "middle one hull 1470x923": Golden(
        targets: [
            T(0, .middle, R(210, 113, 1050, 763), .topLeft),
            T(1, .middle, R(8, 168, 900, 654), .bottomLeft),
            T(2, .middle, R(573, 41, 810, 589), .topRight),
            T(3, .middle, R(652, 201, 810, 589), .bottomRight),
            T(4, .middle, R(573, 359, 810, 589), .bottomRight),
            T(5, .middle, R(87, 359, 810, 589), .bottomLeft),
        ],
        raise: [RG(.middle, [1, 2, 3, 4, 5, 0])]),
    "middle one hull 2560x1336": Golden(
        targets: [
            T(0, .middle, R(755, 317, 1050, 763), .topLeft),
            T(1, .middle, R(1220, 317, 1050, 763), .bottomRight),
            T(2, .middle, R(1063, 93, 1050, 763), .topRight),
            T(3, .middle, R(290, 317, 1050, 763), .bottomLeft),
            T(4, .middle, R(447, 540, 1050, 763), .bottomLeft),
            T(5, .middle, R(1063, 540, 1050, 763), .bottomRight),
        ],
        raise: [RG(.middle, [1, 2, 3, 4, 5, 0])]),
    "middle one hull alone 2560x1336": Golden(
        targets: [
            T(0, .middle, R(755, 317, 1050, 763), .topLeft),
        ],
        raise: []),
    "middle one hull, many round it 2560x1336": Golden(
        targets: [
            T(0, .middle, R(755, 317, 1050, 763), .topLeft),
            T(1, .middle, R(1268, 317, 1050, 763), .bottomRight),
            T(2, .middle, R(242, 317, 1050, 763), .bottomLeft),
            T(3, .middle, R(1111, 61, 1050, 763), .topRight),
            T(4, .middle, R(447, 540, 1050, 763), .bottomLeft),
            T(5, .middle, R(1316, 349, 1050, 763), .bottomRight),
            T(6, .middle, R(1111, 572, 1050, 763), .bottomRight),
            T(7, .middle, R(447, 93, 1050, 763), .topLeft),
            T(8, .middle, R(1063, 93, 1050, 763), .topRight),
            T(9, .middle, R(1063, 540, 1050, 763), .bottomRight),
        ],
        raise: [RG(.middle, [1, 2, 3, 4, 5, 6, 7, 8, 9, 0])]),
    "middle three hulls 2560x1336": Golden(
        targets: [
            T(2, .middle, R(809, 356, 1050, 763), .topRight),
            T(1, .middle, R(755, 317, 1050, 763), .topRight),
            T(0, .middle, R(701, 278, 1050, 763), .topLeft),
            T(3, .middle, R(1117, 54, 1050, 763), .topRight),
            T(4, .middle, R(1117, 579, 1050, 763), .bottomRight),
            T(5, .middle, R(1274, 317, 1050, 763), .bottomRight),
        ],
        raise: [RG(.middle, [3, 4, 5, 2, 1, 0])]),
    "middle two hulls 1470x923": Golden(
        targets: [
            T(1, .middle, R(477, 133, 810, 589), .topRight),
            T(0, .middle, R(183, 94, 1050, 763), .topLeft),
            T(2, .middle, R(487, 41, 900, 654), .topRight),
            T(3, .middle, R(652, 201, 810, 589), .bottomRight),
            T(4, .middle, R(577, 359, 810, 589), .bottomRight),
            T(5, .middle, R(83, 359, 810, 589), .bottomLeft),
        ],
        raise: [RG(.middle, [2, 3, 4, 5, 1, 0])]),
    "middle two hulls 2560x1336": Golden(
        targets: [
            T(1, .middle, R(782, 336, 1050, 763), .topRight),
            T(0, .middle, R(728, 297, 1050, 763), .topLeft),
            T(2, .middle, R(1090, 559, 1050, 763), .bottomRight),
            T(3, .middle, R(1090, 74, 1050, 763), .topRight),
            T(4, .middle, R(420, 559, 1050, 763), .bottomLeft),
            T(5, .middle, R(1247, 317, 1050, 763), .bottomRight),
        ],
        raise: [RG(.middle, [2, 3, 4, 5, 1, 0])]),
    "middle two hulls alone 2560x1336": Golden(
        targets: [
            T(1, .middle, R(782, 336, 1050, 763), .topRight),
            T(0, .middle, R(728, 297, 1050, 763), .topLeft),
        ],
        raise: []),
    "nothing": Golden(
        targets: [
        ],
        raise: []),
    "organise in order 1470": Golden(
        targets: [
            T(0, .bottomLeft, R(155, 294, 960, 654), .bottomLeft),
            T(1, .bottomLeft, R(106, 322, 810, 589), .bottomLeft),
            T(2, .bottomLeft, R(57, 285, 810, 589), .bottomLeft),
            T(3, .bottomLeft, R(8, 111, 570, 726), .bottomLeft),
        ],
        raise: []),
    "organise in order 2560": Golden(
        targets: [
            T(0, .bottomLeft, R(206, 486, 1280, 872), .bottomLeft),
            T(1, .bottomLeft, R(140, 546, 1050, 763), .bottomLeft),
            T(2, .bottomLeft, R(74, 497, 1050, 763), .bottomLeft),
            T(3, .bottomLeft, R(8, 263, 689, 948), .bottomLeft),
        ],
        raise: []),
    "organise out of order 1470": Golden(
        targets: [
            T(0, .bottomLeft, R(57, 111, 570, 726), .bottomLeft),
            T(1, .bottomLeft, R(106, 285, 810, 589), .bottomLeft),
            T(2, .bottomLeft, R(155, 322, 810, 589), .bottomLeft),
            T(3, .bottomLeft, R(204, 294, 960, 654), .bottomLeft),
            T(4, .bottomLeft, R(8, 74, 528, 726), .bottomLeft),
        ],
        raise: [RG(.bottomLeft, [4, 0, 1, 2, 3])]),
    "organise out of order 2560": Golden(
        targets: [
            T(0, .bottomLeft, R(74, 263, 689, 948), .bottomLeft),
            T(1, .bottomLeft, R(140, 497, 1050, 763), .bottomLeft),
            T(2, .bottomLeft, R(206, 546, 1050, 763), .bottomLeft),
            T(3, .bottomLeft, R(272, 486, 1280, 872), .bottomLeft),
            T(4, .bottomLeft, R(8, 214, 689, 948), .bottomLeft),
        ],
        raise: [RG(.bottomLeft, [4, 0, 1, 2, 3])]),
    "ultrawide every region": Golden(
        targets: [
            T(0, .topLeft, R(8, 88, 1510, 980), .topLeft),
            T(1, .topLeft, R(85, 38, 1510, 980), .topLeft),
            T(2, .topRight, R(2382, 77, 1050, 763), .topRight),
            T(3, .topRight, R(2328, 38, 1050, 763), .topRight),
            T(4, .bottomLeft, R(206, 486, 1280, 872), .bottomLeft),
            T(5, .bottomLeft, R(74, 497, 1050, 763), .bottomLeft),
            T(6, .bottomLeft, R(140, 546, 1050, 763), .bottomLeft),
            T(7, .bottomLeft, R(8, 263, 689, 948), .bottomLeft),
            T(8, .bottomRight, R(2274, 595, 1050, 763), .bottomRight),
            T(9, .bottomRight, R(2328, 556, 1050, 763), .bottomRight),
            T(10, .bottomRight, R(2382, 517, 1050, 763), .bottomRight),
            T(16, .middle, R(473, 317, 1050, 763), .topLeft),
            T(13, .middle, R(689, 93, 1050, 763), .topRight),
            T(15, .middle, R(799.5999999999999, 317, 1050, 763), .bottomRight),
            T(11, .middle, R(1917, 317, 1050, 763), .topLeft),
            T(12, .middle, R(2134, 93, 1050, 763), .topRight),
            T(14, .middle, R(2244, 317, 1050, 763), .bottomRight),
        ],
        raise: [RG(.bottomLeft, [7, 5, 6, 4]), RG(.middle, [13, 15, 16, 12, 14, 11])]),
    "ultrawide no hull": Golden(
        targets: [
            T(4, .middle, R(1195, 317, 1050, 763), .topLeft),
            T(0, .middle, R(1660, 317, 1050, 763), .bottomRight),
            T(1, .middle, R(1503, 540, 1050, 763), .bottomRight),
            T(2, .middle, R(1503, 93, 1050, 763), .topRight),
            T(3, .middle, R(887, 540, 1050, 763), .bottomLeft),
        ],
        raise: [RG(.middle, [0, 1, 2, 3, 4])]),
    "ultrawide one hull": Golden(
        targets: [
            T(0, .middle, R(473, 317, 1050, 763), .topLeft),
            T(4, .middle, R(1917, 317, 1050, 763), .topLeft),
            T(5, .middle, R(2244, 317, 1050, 763), .bottomRight),
            T(1, .middle, R(2134, 540, 1050, 763), .bottomRight),
            T(2, .middle, R(2134, 93, 1050, 763), .topRight),
            T(3, .middle, R(1701, 540, 1050, 763), .bottomLeft),
        ],
        raise: [RG(.middle, [0, 5, 1, 2, 3, 4])]),
    "ultrawide one hull alone": Golden(
        targets: [
            T(0, .middle, R(1195, 317, 1050, 763), .topLeft),
        ],
        raise: []),
    "ultrawide one hull and Finder": Golden(
        targets: [
            T(0, .middle, R(473, 317, 1050, 763), .topLeft),
            T(1, .middle, R(2225, 93, 1050, 763), .topRight),
        ],
        raise: [RG(.middle, [0, 1])]),
    "ultrawide three hulls": Golden(
        targets: [
            T(2, .middle, R(500, 336, 1050, 763), .topRight),
            T(1, .middle, R(446, 297, 1050, 763), .topLeft),
            T(5, .middle, R(799.5999999999999, 317, 1050, 763), .bottomRight),
            T(3, .middle, R(695, 74, 1050, 763), .topRight),
            T(0, .middle, R(1917, 297, 1050, 763), .topLeft),
            T(4, .middle, R(2134, 73, 1050, 763), .topRight),
            T(6, .middle, R(2244, 297, 1050, 763), .bottomRight),
        ],
        raise: [RG(.middle, [5, 3, 2, 1, 4, 6, 0])]),
    "ultrawide two hulls": Golden(
        targets: [
            T(1, .middle, R(473, 317, 1050, 763), .topLeft),
            T(5, .middle, R(799.5999999999999, 317, 1050, 763), .bottomRight),
            T(2, .middle, R(689, 93, 1050, 763), .topRight),
            T(0, .middle, R(1917, 317, 1050, 763), .topLeft),
            T(4, .middle, R(2134, 540, 1050, 763), .bottomRight),
            T(6, .middle, R(2244, 317, 1050, 763), .bottomRight),
            T(3, .middle, R(2134, 93, 1050, 763), .topRight),
        ],
        raise: [RG(.middle, [5, 2, 1, 4, 6, 3, 0])]),
    "ultrawide two hulls alone": Golden(
        targets: [
            T(0, .middle, R(473, 317, 1050, 763), .topLeft),
            T(1, .middle, R(1917, 317, 1050, 763), .topLeft),
        ],
        raise: [RG(.middle, [0, 1])]),
    "ultrawide two hulls, Word in front": Golden(
        targets: [
            T(1, .middle, R(473, 317, 1050, 763), .topLeft),
            T(2, .middle, R(689, 93, 1050, 763), .topRight),
            T(4, .middle, R(799.5999999999999, 317, 1050, 763), .bottomRight),
            T(0, .middle, R(1917, 317, 1050, 763), .topLeft),
            T(6, .middle, R(2134, 540, 1050, 763), .bottomRight),
            T(3, .middle, R(2134, 93, 1050, 763), .topRight),
            T(5, .middle, R(2244, 317, 1050, 763), .bottomRight),
        ],
        raise: [RG(.middle, [2, 4, 1, 6, 3, 5, 0])]),
    "ultrawide two hulls, none is T3": Golden(
        targets: [
            T(1, .middle, R(473, 317, 1050, 763), .topLeft),
            T(5, .middle, R(799.5999999999999, 317, 1050, 763), .bottomRight),
            T(2, .middle, R(689, 93, 1050, 763), .topRight),
            T(0, .middle, R(1917, 317, 1050, 763), .topLeft),
            T(4, .middle, R(2134, 540, 1050, 763), .bottomRight),
            T(6, .middle, R(2244, 317, 1050, 763), .bottomRight),
            T(3, .middle, R(2134, 93, 1050, 763), .topRight),
        ],
        raise: [RG(.middle, [5, 2, 1, 4, 6, 3, 0])]),
    ]
}
