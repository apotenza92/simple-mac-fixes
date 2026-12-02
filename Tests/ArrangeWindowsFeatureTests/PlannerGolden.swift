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
            T(1, .middle, R(458, 41, 900, 654), .topRight),
        ],
        raise: [RG(.middle, [0, 1, 2])]),
    "Finder is never the hull 2560x1336": Golden(
        targets: [
            T(1, .middle, R(755, 317, 1050, 763), .topLeft),
            T(0, .middle, R(1228, 317, 1050, 763), .bottomRight),
            T(2, .middle, R(1070, 88, 1050, 763), .topRight),
        ],
        raise: [RG(.middle, [0, 2, 1])]),
    "both Messenger builds in order 1470": Golden(
        targets: [
            T(0, .bottomRight, R(529, 359, 810, 589), .bottomRight),
            T(1, .bottomRight, R(570, 330, 810, 589), .bottomRight),
            T(2, .bottomRight, R(611, 301, 810, 589), .bottomRight),
            T(3, .bottomRight, R(652, 272, 810, 589), .bottomRight),
        ],
        raise: []),
    "both Messenger builds in order 2560": Golden(
        targets: [
            T(0, .bottomRight, R(1343, 595, 1050, 763), .bottomRight),
            T(1, .bottomRight, R(1396, 557, 1050, 763), .bottomRight),
            T(2, .bottomRight, R(1449, 519, 1050, 763), .bottomRight),
            T(3, .bottomRight, R(1502, 481, 1050, 763), .bottomRight),
        ],
        raise: []),
    "both Messenger builds out of order 1470": Golden(
        targets: [
            T(0, .bottomRight, R(529, 359, 810, 589), .bottomRight),
            T(1, .bottomRight, R(570, 330, 810, 589), .bottomRight),
            T(2, .bottomRight, R(611, 301, 810, 589), .bottomRight),
            T(3, .bottomRight, R(652, 272, 810, 589), .bottomRight),
        ],
        raise: [RG(.bottomRight, [3, 2, 1, 0])]),
    "both Messenger builds out of order 2560": Golden(
        targets: [
            T(0, .bottomRight, R(1343, 595, 1050, 763), .bottomRight),
            T(1, .bottomRight, R(1396, 557, 1050, 763), .bottomRight),
            T(2, .bottomRight, R(1449, 519, 1050, 763), .bottomRight),
            T(3, .bottomRight, R(1502, 481, 1050, 763), .bottomRight),
        ],
        raise: [RG(.bottomRight, [3, 2, 1, 0])]),
    "chat in order 1470": Golden(
        targets: [
            T(0, .bottomRight, R(529, 359, 810, 589), .bottomRight),
            T(1, .bottomRight, R(570, 330, 810, 589), .bottomRight),
            T(2, .bottomRight, R(611, 301, 810, 589), .bottomRight),
            T(3, .bottomRight, R(652, 272, 810, 589), .bottomRight),
        ],
        raise: []),
    "chat in order 2560": Golden(
        targets: [
            T(0, .bottomRight, R(1343, 595, 1050, 763), .bottomRight),
            T(1, .bottomRight, R(1396, 557, 1050, 763), .bottomRight),
            T(2, .bottomRight, R(1449, 519, 1050, 763), .bottomRight),
            T(3, .bottomRight, R(1502, 481, 1050, 763), .bottomRight),
        ],
        raise: []),
    "chat in reach of the others 2560x1336": Golden(
        targets: [
            T(3, .topLeft, R(84, 38, 1510, 980), .topLeft),
            T(4, .topLeft, R(8, 87, 1510, 980), .topLeft),
            T(5, .topRight, R(1502, 38, 1050, 763), .topRight),
            T(6, .bottomLeft, R(8, 486, 1280, 872), .bottomLeft),
            T(0, .bottomRight, R(1396, 595, 1050, 763), .bottomRight),
            T(1, .bottomRight, R(1449, 557, 1050, 763), .bottomRight),
            T(2, .bottomRight, R(1502, 519, 1050, 763), .bottomRight),
            T(8, .middle, R(755, 317, 1050, 763), .topLeft),
            T(7, .middle, R(1228, 317, 1050, 763), .bottomRight),
            T(9, .middle, R(1070, 88, 1050, 763), .topRight),
        ],
        raise: []),
    "chat out of order 1470": Golden(
        targets: [
            T(0, .bottomRight, R(611, 272, 810, 589), .bottomRight),
            T(1, .bottomRight, R(570, 301, 810, 589), .bottomRight),
            T(2, .bottomRight, R(529, 330, 810, 589), .bottomRight),
            T(3, .bottomRight, R(488, 359, 810, 589), .bottomRight),
            T(4, .bottomRight, R(652, 243, 810, 589), .bottomRight),
        ],
        raise: [RG(.bottomRight, [4, 0, 1, 2, 3])]),
    "chat out of order 2560": Golden(
        targets: [
            T(0, .bottomRight, R(1449, 481, 1050, 763), .bottomRight),
            T(1, .bottomRight, R(1396, 519, 1050, 763), .bottomRight),
            T(2, .bottomRight, R(1343, 557, 1050, 763), .bottomRight),
            T(3, .bottomRight, R(1290, 595, 1050, 763), .bottomRight),
            T(4, .bottomRight, R(1502, 443, 1050, 763), .bottomRight),
        ],
        raise: [RG(.bottomRight, [4, 0, 1, 2, 3])]),
    "chat reversed 1470": Golden(
        targets: [
            T(0, .bottomRight, R(652, 272, 810, 589), .bottomRight),
            T(1, .bottomRight, R(611, 301, 810, 589), .bottomRight),
            T(2, .bottomRight, R(570, 330, 810, 589), .bottomRight),
            T(3, .bottomRight, R(529, 359, 810, 589), .bottomRight),
        ],
        raise: [RG(.bottomRight, [0, 1, 2, 3])]),
    "chat reversed 2560": Golden(
        targets: [
            T(0, .bottomRight, R(1502, 481, 1050, 763), .bottomRight),
            T(1, .bottomRight, R(1449, 519, 1050, 763), .bottomRight),
            T(2, .bottomRight, R(1396, 557, 1050, 763), .bottomRight),
            T(3, .bottomRight, R(1343, 595, 1050, 763), .bottomRight),
        ],
        raise: [RG(.bottomRight, [0, 1, 2, 3])]),
    "chat some without a place 1470": Golden(
        targets: [
            T(0, .bottomRight, R(652, 301, 810, 589), .bottomRight),
            T(1, .bottomRight, R(611, 330, 810, 589), .bottomRight),
            T(3, .bottomRight, R(570, 359, 810, 589), .bottomRight),
            T(2, .middle, R(330, 200, 810, 589), .topLeft),
        ],
        raise: [RG(.bottomRight, [0, 1, 3]), RG(.middle, [2])]),
    "chat some without a place 2560": Golden(
        targets: [
            T(0, .bottomRight, R(1502, 519, 1050, 763), .bottomRight),
            T(1, .bottomRight, R(1449, 557, 1050, 763), .bottomRight),
            T(3, .bottomRight, R(1396, 595, 1050, 763), .bottomRight),
            T(2, .middle, R(755, 317, 1050, 763), .topLeft),
        ],
        raise: [RG(.bottomRight, [0, 1, 3]), RG(.middle, [2])]),
    "corners only 1470": Golden(
        targets: [
            T(4, .topLeft, R(8, 41, 1110, 720), .topLeft),
            T(5, .topRight, R(652, 41, 810, 589), .topRight),
            T(0, .bottomLeft, R(56, 294, 960, 654), .bottomLeft),
            T(1, .bottomLeft, R(8, 326, 810, 589), .bottomLeft),
            T(2, .bottomRight, R(611, 359, 810, 589), .bottomRight),
            T(3, .bottomRight, R(652, 330, 810, 589), .bottomRight),
        ],
        raise: [RG(.bottomLeft, [1, 0])]),
    "corners only 2560": Golden(
        targets: [
            T(4, .topLeft, R(8, 38, 1510, 980), .topLeft),
            T(5, .topRight, R(1502, 38, 1050, 763), .topRight),
            T(0, .bottomLeft, R(72, 486, 1280, 872), .bottomLeft),
            T(1, .bottomLeft, R(8, 551, 1050, 763), .bottomLeft),
            T(2, .bottomRight, R(1449, 595, 1050, 763), .bottomRight),
            T(3, .bottomRight, R(1502, 557, 1050, 763), .bottomRight),
        ],
        raise: [RG(.bottomLeft, [1, 0])]),
    "every region 1080x1820": Golden(
        targets: [
            T(0, .topLeft, R(32, 33, 1040, 720), .topLeft),
            T(1, .topLeft, R(8, 69, 1040, 720), .topLeft),
            T(2, .topRight, R(262, 69, 810, 589), .topRight),
            T(3, .topRight, R(43, 33, 980, 713), .topRight),
            T(4, .bottomLeft, R(112, 1183, 960, 654), .bottomLeft),
            T(5, .bottomLeft, R(43, 1138, 810, 589), .bottomLeft),
            T(6, .bottomLeft, R(77, 1193, 810, 589), .bottomLeft),
            T(7, .bottomLeft, R(8, 572, 570, 1100), .bottomLeft),
            T(8, .bottomRight, R(180, 1248, 810, 589), .bottomRight),
            T(9, .bottomRight, R(221, 1219, 810, 589), .bottomRight),
            T(10, .bottomRight, R(262, 1190, 810, 589), .bottomRight),
            T(16, .middle, R(15, 570, 810, 589), .bottomLeft),
            T(11, .middle, R(15, 538, 1050, 763), .topLeft),
            T(12, .middle, R(31, 875, 900, 654), .bottomLeft),
            T(13, .middle, R(149, 875, 900, 654), .bottomRight),
            T(14, .middle, R(262, 641, 810, 589), .bottomRight),
            T(15, .middle, R(239, 341, 810, 589), .topRight),
        ],
        raise: [RG(.bottomLeft, [7, 5, 6, 4]), RG(.middle, [12, 13, 14, 15, 16, 11])]),
    "every region 1280x775": Golden(
        targets: [
            T(0, .topLeft, R(8, 69, 1110, 720), .topLeft),
            T(1, .topLeft, R(64, 33, 1110, 720), .topLeft),
            T(2, .topRight, R(413, 33, 810, 589), .topRight),
            T(3, .topRight, R(292, 69, 980, 713), .topRight),
            T(4, .bottomLeft, R(152, 138, 960, 654), .bottomLeft),
            T(5, .bottomLeft, R(56, 171, 810, 589), .bottomLeft),
            T(6, .bottomLeft, R(104, 187, 810, 589), .bottomLeft),
            T(7, .bottomLeft, R(8, 33, 570, 711), .bottomLeft),
            T(8, .bottomRight, R(380, 203, 810, 589), .bottomRight),
            T(9, .bottomRight, R(421, 174, 810, 589), .bottomRight),
            T(10, .bottomRight, R(462, 145, 810, 589), .bottomRight),
            T(16, .middle, R(115, 65, 810, 589), .bottomLeft),
            T(11, .middle, R(115, 33, 1050, 727), .topLeft),
            T(12, .middle, R(321, 138, 900, 654), .bottomRight),
            T(13, .middle, R(372, 86, 900, 654), .bottomRight),
            T(14, .middle, R(59, 203, 810, 589), .bottomLeft),
            T(15, .middle, R(411, 33, 810, 589), .topRight),
        ],
        raise: [RG(.bottomLeft, [7, 5, 6, 4]), RG(.middle, [12, 13, 14, 15, 16, 11])]),
    "every region 1470x923": Golden(
        targets: [
            T(0, .topLeft, R(8, 77, 1110, 720), .topLeft),
            T(1, .topLeft, R(64, 41, 1110, 720), .topLeft),
            T(2, .topRight, R(603, 41, 810, 589), .topRight),
            T(3, .topRight, R(482, 77, 980, 713), .topRight),
            T(4, .bottomLeft, R(152, 294, 960, 654), .bottomLeft),
            T(5, .bottomLeft, R(56, 287, 810, 589), .bottomLeft),
            T(6, .bottomLeft, R(104, 323, 810, 589), .bottomLeft),
            T(7, .bottomLeft, R(8, 127, 570, 713), .bottomLeft),
            T(8, .bottomRight, R(570, 359, 810, 589), .bottomRight),
            T(9, .bottomRight, R(611, 330, 810, 589), .bottomRight),
            T(10, .bottomRight, R(652, 301, 810, 589), .bottomRight),
            T(16, .middle, R(210, 129, 810, 589), .bottomLeft),
            T(11, .middle, R(210, 97, 1050, 763), .topLeft),
            T(12, .middle, R(484, 41, 900, 654), .topRight),
            T(13, .middle, R(484, 294, 900, 654), .bottomRight),
            T(14, .middle, R(86, 359, 810, 589), .bottomLeft),
            T(15, .middle, R(652, 201, 810, 589), .bottomRight),
        ],
        raise: [RG(.bottomLeft, [7, 5, 6, 4]), RG(.middle, [12, 13, 14, 15, 16, 11])]),
    "every region 1512x944": Golden(
        targets: [
            T(0, .topLeft, R(8, 82, 1110, 720), .topLeft),
            T(1, .topLeft, R(64, 46, 1110, 720), .topLeft),
            T(2, .topRight, R(645, 46, 810, 589), .topRight),
            T(3, .topRight, R(524, 82, 980, 713), .topRight),
            T(4, .bottomLeft, R(152, 320, 960, 654), .bottomLeft),
            T(5, .bottomLeft, R(56, 313, 810, 589), .bottomLeft),
            T(6, .bottomLeft, R(104, 349, 810, 589), .bottomLeft),
            T(7, .bottomLeft, R(8, 153, 570, 713), .bottomLeft),
            T(8, .bottomRight, R(612, 385, 810, 589), .bottomRight),
            T(9, .bottomRight, R(653, 356, 810, 589), .bottomRight),
            T(10, .bottomRight, R(694, 327, 810, 589), .bottomRight),
            T(16, .middle, R(231, 145, 810, 589), .bottomLeft),
            T(11, .middle, R(231, 113, 1050, 763), .topLeft),
            T(12, .middle, R(520, 46, 900, 654), .topRight),
            T(13, .middle, R(520, 320, 900, 654), .bottomRight),
            T(14, .middle, R(92, 385, 810, 589), .bottomLeft),
            T(15, .middle, R(694, 216, 810, 589), .bottomRight),
        ],
        raise: [RG(.bottomLeft, [7, 5, 6, 4]), RG(.middle, [12, 13, 14, 15, 16, 11])]),
    "every region 1920x1001": Golden(
        targets: [
            T(0, .topLeft, R(8, 70, 1132, 734), .topLeft),
            T(1, .topLeft, R(65, 33, 1132, 734), .topLeft),
            T(2, .topRight, R(1102, 69, 810, 589), .topRight),
            T(3, .topRight, R(883, 33, 980, 713), .topRight),
            T(4, .bottomLeft, R(152, 364, 960, 654), .bottomLeft),
            T(5, .bottomLeft, R(56, 353, 810, 589), .bottomLeft),
            T(6, .bottomLeft, R(104, 391, 810, 589), .bottomLeft),
            T(7, .bottomLeft, R(8, 153, 570, 751), .bottomLeft),
            T(8, .bottomRight, R(1020, 429, 810, 589), .bottomRight),
            T(9, .bottomRight, R(1061, 400, 810, 589), .bottomRight),
            T(10, .bottomRight, R(1102, 371, 810, 589), .bottomRight),
            T(16, .middle, R(435, 160, 810, 589), .bottomLeft),
            T(11, .middle, R(435, 128, 1050, 763), .topLeft),
            T(12, .middle, R(855, 33, 900, 654), .topRight),
            T(13, .middle, R(855, 364, 900, 654), .bottomRight),
            T(14, .middle, R(1080, 232, 810, 589), .bottomRight),
            T(15, .middle, R(165, 429, 810, 589), .bottomLeft),
        ],
        raise: [RG(.bottomLeft, [7, 5, 6, 4]), RG(.middle, [12, 13, 14, 15, 16, 11])]),
    "every region 1920x1055 left of zero": Golden(
        targets: [
            T(0, .topLeft, R(-1912, 70, 1133, 735), .topLeft),
            T(1, .topLeft, R(-1855, 33, 1133, 735), .topLeft),
            T(2, .topRight, R(-818, 69, 810, 589), .topRight),
            T(3, .topRight, R(-1037, 33, 980, 713), .topRight),
            T(4, .bottomLeft, R(-1768, 418, 960, 654), .bottomLeft),
            T(5, .bottomLeft, R(-1864, 403, 810, 589), .bottomLeft),
            T(6, .bottomLeft, R(-1816, 443, 810, 589), .bottomLeft),
            T(7, .bottomLeft, R(-1912, 161, 570, 791), .bottomLeft),
            T(8, .bottomRight, R(-900, 483, 810, 589), .bottomRight),
            T(9, .bottomRight, R(-859, 454, 810, 589), .bottomRight),
            T(10, .bottomRight, R(-818, 425, 810, 589), .bottomRight),
            T(16, .middle, R(-1485, 187, 810, 589), .bottomLeft),
            T(11, .middle, R(-1485, 155, 1050, 763), .topLeft),
            T(12, .middle, R(-1065, 33, 900, 654), .topRight),
            T(13, .middle, R(-1065, 418, 900, 654), .bottomRight),
            T(14, .middle, R(-840, 259, 810, 589), .bottomRight),
            T(15, .middle, R(-1755, 483, 810, 589), .bottomLeft),
        ],
        raise: [RG(.bottomLeft, [7, 5, 6, 4]), RG(.middle, [12, 13, 14, 15, 16, 11])]),
    "every region 2560x1336": Golden(
        targets: [
            T(0, .topLeft, R(8, 87, 1510, 980), .topLeft),
            T(1, .topLeft, R(84, 38, 1510, 980), .topLeft),
            T(2, .topRight, R(1502, 76, 1050, 763), .topRight),
            T(3, .topRight, R(1449, 38, 1050, 763), .topRight),
            T(4, .bottomLeft, R(200, 486, 1280, 872), .bottomLeft),
            T(5, .bottomLeft, R(72, 495, 1050, 763), .bottomLeft),
            T(6, .bottomLeft, R(136, 545, 1050, 763), .bottomLeft),
            T(7, .bottomLeft, R(8, 206, 589, 1002), .bottomLeft),
            T(8, .bottomRight, R(1396, 595, 1050, 763), .bottomRight),
            T(9, .bottomRight, R(1449, 557, 1050, 763), .bottomRight),
            T(10, .bottomRight, R(1502, 519, 1050, 763), .bottomRight),
            T(16, .middle, R(755, 333, 1050, 763), .bottomLeft),
            T(11, .middle, R(755, 301, 1050, 763), .topLeft),
            T(12, .middle, R(1070, 561, 1050, 763), .bottomRight),
            T(13, .middle, R(1070, 72, 1050, 763), .topRight),
            T(14, .middle, R(1228, 317, 1050, 763), .bottomRight),
            T(15, .middle, R(440, 561, 1050, 763), .bottomLeft),
        ],
        raise: [RG(.bottomLeft, [7, 5, 6, 4]), RG(.middle, [12, 13, 14, 15, 16, 11])]),
    "every region 2560x1336 gap 0": Golden(
        targets: [
            T(0, .topLeft, R(0, 79, 1510, 980), .topLeft),
            T(1, .topLeft, R(76, 30, 1510, 980), .topLeft),
            T(2, .topRight, R(1510, 68, 1050, 763), .topRight),
            T(3, .topRight, R(1457, 30, 1050, 763), .topRight),
            T(4, .bottomLeft, R(192, 494, 1280, 872), .bottomLeft),
            T(5, .bottomLeft, R(64, 503, 1050, 763), .bottomLeft),
            T(6, .bottomLeft, R(128, 553, 1050, 763), .bottomLeft),
            T(7, .bottomLeft, R(0, 214, 589, 1002), .bottomLeft),
            T(8, .bottomRight, R(1404, 603, 1050, 763), .bottomRight),
            T(9, .bottomRight, R(1457, 565, 1050, 763), .bottomRight),
            T(10, .bottomRight, R(1510, 527, 1050, 763), .bottomRight),
            T(16, .middle, R(755, 333, 1050, 763), .bottomLeft),
            T(11, .middle, R(755, 301, 1050, 763), .topLeft),
            T(12, .middle, R(1070, 561, 1050, 763), .bottomRight),
            T(13, .middle, R(1070, 72, 1050, 763), .topRight),
            T(14, .middle, R(1228, 317, 1050, 763), .bottomRight),
            T(15, .middle, R(440, 561, 1050, 763), .bottomLeft),
        ],
        raise: [RG(.bottomLeft, [7, 5, 6, 4]), RG(.middle, [12, 13, 14, 15, 16, 11])]),
    "every region 2560x1336 gap 32": Golden(
        targets: [
            T(0, .topLeft, R(32, 111, 1510, 980), .topLeft),
            T(1, .topLeft, R(108, 62, 1510, 980), .topLeft),
            T(2, .topRight, R(1478, 100, 1050, 763), .topRight),
            T(3, .topRight, R(1425, 62, 1050, 763), .topRight),
            T(4, .bottomLeft, R(224, 462, 1280, 872), .bottomLeft),
            T(5, .bottomLeft, R(96, 471, 1050, 763), .bottomLeft),
            T(6, .bottomLeft, R(160, 521, 1050, 763), .bottomLeft),
            T(7, .bottomLeft, R(32, 182, 589, 1002), .bottomLeft),
            T(8, .bottomRight, R(1372, 571, 1050, 763), .bottomRight),
            T(9, .bottomRight, R(1425, 533, 1050, 763), .bottomRight),
            T(10, .bottomRight, R(1478, 495, 1050, 763), .bottomRight),
            T(16, .middle, R(755, 333, 1050, 763), .bottomLeft),
            T(11, .middle, R(755, 301, 1050, 763), .topLeft),
            T(12, .middle, R(1070, 561, 1050, 763), .bottomRight),
            T(13, .middle, R(1070, 72, 1050, 763), .topRight),
            T(14, .middle, R(1228, 317, 1050, 763), .bottomRight),
            T(15, .middle, R(440, 561, 1050, 763), .bottomLeft),
        ],
        raise: [RG(.bottomLeft, [7, 5, 6, 4]), RG(.middle, [12, 13, 14, 15, 16, 11])]),
    "every region 3008x1592": Golden(
        targets: [
            T(0, .topLeft, R(8, 85, 1599, 1038), .topLeft),
            T(1, .topLeft, R(88, 33, 1599, 1038), .topLeft),
            T(2, .topRight, R(1800, 77, 1200, 873), .topRight),
            T(3, .topRight, R(1740, 33, 1200, 873), .topRight),
            T(4, .bottomLeft, R(218, 656, 1399, 953), .bottomLeft),
            T(5, .bottomLeft, R(78, 626, 1200, 873), .bottomLeft),
            T(6, .bottomLeft, R(148, 681, 1200, 873), .bottomLeft),
            T(7, .bottomLeft, R(8, 344, 692, 1100), .bottomLeft),
            T(8, .bottomRight, R(1680, 736, 1200, 873), .bottomRight),
            T(9, .bottomRight, R(1740, 692, 1200, 873), .bottomRight),
            T(10, .bottomRight, R(1800, 648, 1200, 873), .bottomRight),
            T(16, .middle, R(904, 401, 1200, 873), .bottomLeft),
            T(11, .middle, R(904, 369, 1200, 873), .topLeft),
            T(12, .middle, R(1264, 107, 1200, 873), .topRight),
            T(13, .middle, R(544, 662, 1200, 873), .bottomLeft),
            T(14, .middle, R(1444, 385, 1200, 873), .bottomRight),
            T(15, .middle, R(1264, 662, 1200, 873), .bottomRight),
        ],
        raise: [RG(.bottomLeft, [7, 5, 6, 4]), RG(.middle, [12, 13, 14, 15, 16, 11])]),
    "every region 3840x2060": Golden(
        targets: [
            T(0, .topLeft, R(8, 85, 1599, 1038), .topLeft),
            T(1, .topLeft, R(88, 33, 1599, 1038), .topLeft),
            T(2, .topRight, R(2632, 77, 1200, 873), .topRight),
            T(3, .topRight, R(2572, 33, 1200, 873), .topRight),
            T(4, .bottomLeft, R(218, 1124, 1399, 953), .bottomLeft),
            T(5, .bottomLeft, R(78, 1094, 1200, 873), .bottomLeft),
            T(6, .bottomLeft, R(148, 1149, 1200, 873), .bottomLeft),
            T(7, .bottomLeft, R(8, 812, 700, 1100), .bottomLeft),
            T(8, .bottomRight, R(2512, 1204, 1200, 873), .bottomRight),
            T(9, .bottomRight, R(2572, 1160, 1200, 873), .bottomRight),
            T(10, .bottomRight, R(2632, 1116, 1200, 873), .bottomRight),
            T(16, .middle, R(1320, 635, 1200, 873), .bottomLeft),
            T(11, .middle, R(1320, 603, 1200, 873), .topLeft),
            T(12, .middle, R(1680, 341, 1200, 873), .topRight),
            T(13, .middle, R(960, 896, 1200, 873), .bottomLeft),
            T(14, .middle, R(1860, 619, 1200, 873), .bottomRight),
            T(15, .middle, R(1680, 896, 1200, 873), .bottomRight),
        ],
        raise: [RG(.bottomLeft, [7, 5, 6, 4]), RG(.middle, [12, 13, 14, 15, 16, 11])]),
    "kept sizes 1470x923": Golden(
        targets: [
            T(3, .topLeft, R(8, 41, 1110, 720), .topLeft),
            T(2, .topRight, R(462, 41, 1000, 900), .topRight),
            T(0, .bottomRight, R(662, 318, 800, 600), .bottomRight),
            T(1, .bottomRight, R(611, 359, 810, 589), .bottomRight),
            T(6, .middle, R(9, 42, 1453, 906), .topLeft),
            T(4, .middle, R(362, 115, 1100, 760), .bottomRight),
            T(5, .middle, R(228, 41, 1200, 800), .topRight),
            T(7, .middle, R(618, 359, 810, 589), .bottomRight),
        ],
        raise: [RG(.bottomRight, [0, 1]), RG(.middle, [4, 5, 7, 6])]),
    "kept sizes 2560x1336": Golden(
        targets: [
            T(3, .topLeft, R(8, 38, 1510, 980), .topLeft),
            T(2, .topRight, R(1552, 38, 1000, 900), .topRight),
            T(0, .bottomRight, R(1752, 720, 800, 600), .bottomRight),
            T(1, .bottomRight, R(1449, 595, 1050, 763), .bottomRight),
            T(6, .middle, R(530, 198, 1500, 1000), .topLeft),
            T(4, .middle, R(1277, 598, 1100, 760), .bottomRight),
            T(5, .middle, R(1352, 298, 1200, 800), .bottomRight),
            T(7, .middle, R(1327, 38, 1050, 763), .topRight),
        ],
        raise: [RG(.bottomRight, [0, 1]), RG(.middle, [4, 5, 7, 6])]),
    "kept sizes ultrawide": Golden(
        targets: [
            T(1, .middle, R(473, 317, 1050, 763), .topLeft),
            T(5, .middle, R(714, 46, 1050, 763), .topRight),
            T(3, .middle, R(549.5999999999999, 248, 1300, 900), .bottomRight),
            T(0, .middle, R(1692, 317, 1500, 1000), .topLeft),
            T(4, .middle, R(2173, 157, 1050, 763), .topRight),
            T(2, .middle, R(2194, 438, 1100, 760), .bottomRight),
        ],
        raise: [RG(.middle, [5, 3, 1, 4, 2, 0])]),
    "middle developer tools are a hull 2560x1336": Golden(
        targets: [
            T(0, .middle, R(755, 317, 1050, 763), .topLeft),
            T(1, .middle, R(1228, 317, 1050, 763), .bottomRight),
            T(2, .middle, R(1070, 88, 1050, 763), .topRight),
        ],
        raise: [RG(.middle, [1, 2, 0])]),
    "middle no hull 1470x923": Golden(
        targets: [
            T(4, .middle, R(330, 200, 810, 589), .topLeft),
            T(0, .middle, R(562, 168, 900, 654), .bottomRight),
            T(1, .middle, R(548, 41, 810, 589), .topRight),
            T(2, .middle, R(112, 359, 810, 589), .bottomLeft),
            T(3, .middle, R(548, 359, 810, 589), .bottomRight),
        ],
        raise: [RG(.middle, [0, 1, 2, 3, 4])]),
    "middle no hull 2560x1336": Golden(
        targets: [
            T(4, .middle, R(755, 317, 1050, 763), .topLeft),
            T(0, .middle, R(1228, 317, 1050, 763), .bottomRight),
            T(1, .middle, R(1070, 545, 1050, 763), .bottomRight),
            T(2, .middle, R(1070, 88, 1050, 763), .topRight),
            T(3, .middle, R(440, 545, 1050, 763), .bottomLeft),
        ],
        raise: [RG(.middle, [0, 1, 2, 3, 4])]),
    "middle no hull, one window 2560x1336": Golden(
        targets: [
            T(0, .middle, R(755, 317, 1050, 763), .topLeft),
        ],
        raise: []),
    "middle no hull, only Finder 2560x1336": Golden(
        targets: [
            T(0, .middle, R(1228, 317, 1050, 763), .bottomRight),
            T(1, .middle, R(1070, 88, 1050, 763), .topRight),
        ],
        raise: [RG(.middle, [0, 1])]),
    "middle one hull 1470x923": Golden(
        targets: [
            T(0, .middle, R(210, 113, 1050, 763), .topLeft),
            T(1, .middle, R(8, 168, 900, 654), .bottomLeft),
            T(2, .middle, R(574, 41, 810, 589), .topRight),
            T(3, .middle, R(652, 201, 810, 589), .bottomRight),
            T(4, .middle, R(574, 359, 810, 589), .bottomRight),
            T(5, .middle, R(86, 359, 810, 589), .bottomLeft),
        ],
        raise: [RG(.middle, [1, 2, 3, 4, 5, 0])]),
    "middle one hull 2560x1336": Golden(
        targets: [
            T(0, .middle, R(755, 317, 1050, 763), .topLeft),
            T(1, .middle, R(1228, 317, 1050, 763), .bottomRight),
            T(2, .middle, R(1070, 88, 1050, 763), .topRight),
            T(3, .middle, R(282, 317, 1050, 763), .bottomLeft),
            T(4, .middle, R(440, 545, 1050, 763), .bottomLeft),
            T(5, .middle, R(1070, 545, 1050, 763), .bottomRight),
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
            T(1, .middle, R(1276, 317, 1050, 763), .bottomRight),
            T(2, .middle, R(235, 317, 1050, 763), .bottomLeft),
            T(3, .middle, R(1118, 56, 1050, 763), .topRight),
            T(4, .middle, R(440, 545, 1050, 763), .bottomLeft),
            T(5, .middle, R(1324, 349, 1050, 763), .bottomRight),
            T(6, .middle, R(1118, 577, 1050, 763), .bottomRight),
            T(7, .middle, R(440, 88, 1050, 763), .topLeft),
            T(8, .middle, R(1070, 88, 1050, 763), .topRight),
            T(9, .middle, R(1070, 545, 1050, 763), .bottomRight),
        ],
        raise: [RG(.middle, [1, 2, 3, 4, 5, 6, 7, 8, 9, 0])]),
    "middle three hulls 2560x1336": Golden(
        targets: [
            T(2, .middle, R(755, 349, 1050, 763), .bottomLeft),
            T(1, .middle, R(755, 317, 1050, 763), .bottomLeft),
            T(0, .middle, R(755, 285, 1050, 763), .topLeft),
            T(3, .middle, R(1070, 56, 1050, 763), .topRight),
            T(4, .middle, R(1070, 577, 1050, 763), .bottomRight),
            T(5, .middle, R(1228, 317, 1050, 763), .bottomRight),
        ],
        raise: [RG(.middle, [3, 4, 5, 2, 1, 0])]),
    "middle two hulls 1470x923": Golden(
        targets: [
            T(1, .middle, R(210, 129, 810, 589), .bottomLeft),
            T(0, .middle, R(210, 97, 1050, 763), .topLeft),
            T(2, .middle, R(484, 41, 900, 654), .topRight),
            T(3, .middle, R(652, 201, 810, 589), .bottomRight),
            T(4, .middle, R(574, 359, 810, 589), .bottomRight),
            T(5, .middle, R(86, 359, 810, 589), .bottomLeft),
        ],
        raise: [RG(.middle, [2, 3, 4, 5, 1, 0])]),
    "middle two hulls 2560x1336": Golden(
        targets: [
            T(1, .middle, R(755, 333, 1050, 763), .bottomLeft),
            T(0, .middle, R(755, 301, 1050, 763), .topLeft),
            T(2, .middle, R(1070, 561, 1050, 763), .bottomRight),
            T(3, .middle, R(1070, 72, 1050, 763), .topRight),
            T(4, .middle, R(440, 561, 1050, 763), .bottomLeft),
            T(5, .middle, R(1228, 317, 1050, 763), .bottomRight),
        ],
        raise: [RG(.middle, [2, 3, 4, 5, 1, 0])]),
    "middle two hulls alone 2560x1336": Golden(
        targets: [
            T(1, .middle, R(755, 333, 1050, 763), .bottomLeft),
            T(0, .middle, R(755, 301, 1050, 763), .topLeft),
        ],
        raise: []),
    "nothing": Golden(
        targets: [
        ],
        raise: []),
    "organise in order 1470": Golden(
        targets: [
            T(0, .bottomLeft, R(152, 294, 960, 654), .bottomLeft),
            T(1, .bottomLeft, R(104, 323, 810, 589), .bottomLeft),
            T(2, .bottomLeft, R(56, 287, 810, 589), .bottomLeft),
            T(3, .bottomLeft, R(8, 127, 570, 713), .bottomLeft),
        ],
        raise: []),
    "organise in order 2560": Golden(
        targets: [
            T(0, .bottomLeft, R(200, 486, 1280, 872), .bottomLeft),
            T(1, .bottomLeft, R(136, 545, 1050, 763), .bottomLeft),
            T(2, .bottomLeft, R(72, 495, 1050, 763), .bottomLeft),
            T(3, .bottomLeft, R(8, 206, 589, 1002), .bottomLeft),
        ],
        raise: []),
    "organise out of order 1470": Golden(
        targets: [
            T(0, .bottomLeft, R(56, 127, 570, 713), .bottomLeft),
            T(1, .bottomLeft, R(104, 287, 810, 589), .bottomLeft),
            T(2, .bottomLeft, R(152, 323, 810, 589), .bottomLeft),
            T(3, .bottomLeft, R(200, 294, 960, 654), .bottomLeft),
            T(4, .bottomLeft, R(8, 112, 480, 692), .bottomLeft),
        ],
        raise: [RG(.bottomLeft, [4, 0, 1, 2, 3])]),
    "organise out of order 2560": Golden(
        targets: [
            T(0, .bottomLeft, R(72, 206, 589, 1002), .bottomLeft),
            T(1, .bottomLeft, R(136, 495, 1050, 763), .bottomLeft),
            T(2, .bottomLeft, R(200, 545, 1050, 763), .bottomLeft),
            T(3, .bottomLeft, R(264, 486, 1280, 872), .bottomLeft),
            T(4, .bottomLeft, R(8, 156, 589, 1002), .bottomLeft),
        ],
        raise: [RG(.bottomLeft, [4, 0, 1, 2, 3])]),
    "ultrawide every region": Golden(
        targets: [
            T(0, .topLeft, R(8, 87, 1510, 980), .topLeft),
            T(1, .topLeft, R(84, 38, 1510, 980), .topLeft),
            T(2, .topRight, R(2382, 76, 1050, 763), .topRight),
            T(3, .topRight, R(2329, 38, 1050, 763), .topRight),
            T(4, .bottomLeft, R(200, 486, 1280, 872), .bottomLeft),
            T(5, .bottomLeft, R(72, 495, 1050, 763), .bottomLeft),
            T(6, .bottomLeft, R(136, 545, 1050, 763), .bottomLeft),
            T(7, .bottomLeft, R(8, 206, 589, 1002), .bottomLeft),
            T(8, .bottomRight, R(2276, 595, 1050, 763), .bottomRight),
            T(9, .bottomRight, R(2329, 557, 1050, 763), .bottomRight),
            T(10, .bottomRight, R(2382, 519, 1050, 763), .bottomRight),
            T(16, .middle, R(473, 317, 1050, 763), .topLeft),
            T(13, .middle, R(691, 88, 1050, 763), .topRight),
            T(15, .middle, R(799.5999999999999, 317, 1050, 763), .bottomRight),
            T(11, .middle, R(1917, 317, 1050, 763), .topLeft),
            T(12, .middle, R(2135, 88, 1050, 763), .topRight),
            T(14, .middle, R(2244, 317, 1050, 763), .bottomRight),
        ],
        raise: [RG(.bottomLeft, [7, 5, 6, 4]), RG(.middle, [13, 15, 16, 12, 14, 11])]),
    "ultrawide no hull": Golden(
        targets: [
            T(4, .middle, R(1195, 317, 1050, 763), .topLeft),
            T(0, .middle, R(1668, 317, 1050, 763), .bottomRight),
            T(1, .middle, R(1510, 545, 1050, 763), .bottomRight),
            T(2, .middle, R(1510, 88, 1050, 763), .topRight),
            T(3, .middle, R(880, 545, 1050, 763), .bottomLeft),
        ],
        raise: [RG(.middle, [0, 1, 2, 3, 4])]),
    "ultrawide one hull": Golden(
        targets: [
            T(0, .middle, R(473, 317, 1050, 763), .topLeft),
            T(4, .middle, R(1917, 317, 1050, 763), .topLeft),
            T(5, .middle, R(2244, 317, 1050, 763), .bottomRight),
            T(1, .middle, R(2135, 545, 1050, 763), .bottomRight),
            T(2, .middle, R(2135, 88, 1050, 763), .topRight),
            T(3, .middle, R(1699, 545, 1050, 763), .bottomLeft),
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
            T(1, .middle, R(2232, 88, 1050, 763), .topRight),
        ],
        raise: [RG(.middle, [0, 1])]),
    "ultrawide three hulls": Golden(
        targets: [
            T(2, .middle, R(473, 333, 1050, 763), .bottomLeft),
            T(1, .middle, R(473, 301, 1050, 763), .topLeft),
            T(5, .middle, R(799.5999999999999, 317, 1050, 763), .bottomRight),
            T(3, .middle, R(691, 72, 1050, 763), .topRight),
            T(0, .middle, R(1917, 301, 1050, 763), .topLeft),
            T(4, .middle, R(2135, 72, 1050, 763), .topRight),
            T(6, .middle, R(2244, 301, 1050, 763), .bottomRight),
        ],
        raise: [RG(.middle, [5, 3, 2, 1, 4, 6, 0])]),
    "ultrawide two hulls": Golden(
        targets: [
            T(1, .middle, R(473, 317, 1050, 763), .topLeft),
            T(5, .middle, R(799.5999999999999, 317, 1050, 763), .bottomRight),
            T(2, .middle, R(691, 88, 1050, 763), .topRight),
            T(0, .middle, R(1917, 317, 1050, 763), .topLeft),
            T(4, .middle, R(2135, 545, 1050, 763), .bottomRight),
            T(6, .middle, R(2244, 317, 1050, 763), .bottomRight),
            T(3, .middle, R(2135, 88, 1050, 763), .topRight),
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
            T(2, .middle, R(691, 88, 1050, 763), .topRight),
            T(4, .middle, R(799.5999999999999, 317, 1050, 763), .bottomRight),
            T(0, .middle, R(1917, 317, 1050, 763), .topLeft),
            T(6, .middle, R(2135, 545, 1050, 763), .bottomRight),
            T(3, .middle, R(2135, 88, 1050, 763), .topRight),
            T(5, .middle, R(2244, 317, 1050, 763), .bottomRight),
        ],
        raise: [RG(.middle, [2, 4, 1, 6, 3, 5, 0])]),
    "ultrawide two hulls, none is T3": Golden(
        targets: [
            T(1, .middle, R(473, 317, 1050, 763), .topLeft),
            T(5, .middle, R(799.5999999999999, 317, 1050, 763), .bottomRight),
            T(2, .middle, R(691, 88, 1050, 763), .topRight),
            T(0, .middle, R(1917, 317, 1050, 763), .topLeft),
            T(4, .middle, R(2135, 545, 1050, 763), .bottomRight),
            T(6, .middle, R(2244, 317, 1050, 763), .bottomRight),
            T(3, .middle, R(2135, 88, 1050, 763), .topRight),
        ],
        raise: [RG(.middle, [5, 2, 1, 4, 6, 3, 0])]),
    ]
}
