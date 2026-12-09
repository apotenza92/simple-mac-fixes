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
            T(0, .middle, R(285, 168, 900, 654), .topLeft),
            T(1, .middle, R(562, 168, 900, 654), .bottomRight),
            T(2, .middle, R(633, 41, 735, 534), .topRight),
        ],
        raise: [RG(.middle, [1, 2, 0])]),
    "Finder in front 2560x1336": Golden(
        targets: [
            T(0, .middle, R(755, 317, 1050, 763), .topLeft),
            T(1, .middle, R(1220, 317, 1050, 763), .bottomRight),
            T(2, .middle, R(1063, 93, 1050, 763), .topRight),
        ],
        raise: [RG(.middle, [1, 2, 0])]),
    "both Messenger builds in order 1470": Golden(
        targets: [
            T(0, .bottomRight, R(604, 414, 735, 534), .bottomRight),
            T(1, .bottomRight, R(645, 384, 735, 534), .bottomRight),
            T(2, .bottomRight, R(686, 354, 735, 534), .bottomRight),
            T(3, .bottomRight, R(662, 277, 800, 581), .bottomRight),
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
            T(0, .bottomRight, R(604, 414, 735, 534), .bottomRight),
            T(1, .bottomRight, R(645, 384, 735, 534), .bottomRight),
            T(2, .bottomRight, R(686, 354, 735, 534), .bottomRight),
            T(3, .bottomRight, R(662, 277, 800, 581), .bottomRight),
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
            T(0, .bottomRight, R(604, 414, 735, 534), .bottomRight),
            T(1, .bottomRight, R(645, 384, 735, 534), .bottomRight),
            T(2, .bottomRight, R(621, 307, 800, 581), .bottomRight),
            T(3, .bottomRight, R(662, 277, 800, 581), .bottomRight),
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
            T(0, .bottomRight, R(621, 277, 800, 581), .bottomRight),
            T(1, .bottomRight, R(580, 307, 800, 581), .bottomRight),
            T(2, .bottomRight, R(604, 384, 735, 534), .bottomRight),
            T(3, .bottomRight, R(563, 414, 735, 534), .bottomRight),
            T(4, .bottomRight, R(727, 294, 735, 534), .bottomRight),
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
            T(0, .bottomRight, R(662, 277, 800, 581), .bottomRight),
            T(1, .bottomRight, R(621, 307, 800, 581), .bottomRight),
            T(2, .bottomRight, R(645, 384, 735, 534), .bottomRight),
            T(3, .bottomRight, R(604, 414, 735, 534), .bottomRight),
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
            T(0, .bottomRight, R(727, 354, 735, 534), .bottomRight),
            T(1, .bottomRight, R(621, 337, 800, 581), .bottomRight),
            T(3, .bottomRight, R(645, 414, 735, 534), .bottomRight),
            T(2, .middle, R(368, 228, 735, 534), .topLeft),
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
            T(4, .topLeft, R(8, 41, 1029, 668), .topLeft),
            T(5, .topRight, R(727, 41, 735, 534), .topRight),
            T(0, .bottomLeft, R(55, 325, 914, 623), .bottomLeft),
            T(1, .bottomLeft, R(8, 382, 735, 534), .bottomLeft),
            T(2, .bottomRight, R(686, 414, 735, 534), .bottomRight),
            T(3, .bottomRight, R(662, 337, 800, 581), .bottomRight),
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
            T(0, .topLeft, R(8, 58, 756, 491), .topLeft),
            T(1, .topLeft, R(47, 33, 756, 491), .topLeft),
            T(2, .topRight, R(482, 33, 540, 392), .topRight),
            T(3, .topRight, R(92, 70, 980, 712), .topRight),
            T(4, .bottomLeft, R(149, 1214, 914, 623), .bottomLeft),
            T(5, .bottomLeft, R(55, 1264, 700, 509), .bottomLeft),
            T(6, .bottomLeft, R(102, 1413, 540, 392), .bottomLeft),
            T(7, .bottomLeft, R(8, 1201, 570, 540), .bottomLeft),
            T(8, .bottomRight, R(330, 1357, 660, 480), .bottomRight),
            T(9, .bottomRight, R(231, 1226, 800, 581), .bottomRight),
            T(10, .bottomRight, R(272, 1196, 800, 581), .bottomRight),
            T(11, .middle, R(15, 554, 1050, 763), .topLeft),
            T(12, .middle, R(172, 608, 900, 654), .bottomRight),
            T(13, .middle, R(149, 854, 900, 654), .bottomRight),
            T(14, .middle, R(8, 739, 540, 392), .bottomLeft),
            T(15, .middle, R(509, 362, 540, 392), .topRight),
            T(16, .middle, R(31, 1116, 540, 392), .bottomLeft),
        ],
        raise: [RG(.bottomLeft, [7, 5, 6, 4]), RG(.middle, [12, 13, 14, 15, 16, 11])]),
    "every region 1280x775": Golden(
        targets: [
            T(0, .topLeft, R(8, 63, 896, 582), .topLeft),
            T(1, .topLeft, R(54, 33, 896, 582), .topLeft),
            T(2, .topRight, R(582, 33, 640, 465), .topRight),
            T(3, .topRight, R(292, 70, 980, 712), .topRight),
            T(4, .bottomLeft, R(149, 169, 914, 623), .bottomLeft),
            T(5, .bottomLeft, R(55, 219, 700, 509), .bottomLeft),
            T(6, .bottomLeft, R(102, 295, 640, 465), .bottomLeft),
            T(7, .bottomLeft, R(8, 131, 570, 565), .bottomLeft),
            T(8, .bottomRight, R(530, 312, 660, 480), .bottomRight),
            T(9, .bottomRight, R(431, 181, 800, 581), .bottomRight),
            T(10, .bottomRight, R(472, 151, 800, 581), .bottomRight),
            T(11, .middle, R(115, 34, 1050, 758), .topLeft),
            T(12, .middle, R(320, 138, 900, 654), .bottomRight),
            T(13, .middle, R(372, 86, 900, 654), .bottomRight),
            T(14, .middle, R(60, 327, 640, 465), .bottomLeft),
            T(15, .middle, R(8, 181, 640, 465), .bottomLeft),
            T(16, .middle, R(580, 33, 640, 465), .topRight),
        ],
        raise: [RG(.bottomLeft, [7, 5, 6, 4]), RG(.middle, [12, 13, 14, 15, 16, 11])]),
    "every region 1470x923": Golden(
        targets: [
            T(0, .topLeft, R(8, 75, 1029, 668), .topLeft),
            T(1, .topLeft, R(61, 41, 1029, 668), .topLeft),
            T(2, .topRight, R(677, 41, 735, 534), .topRight),
            T(3, .topRight, R(482, 78, 980, 712), .topRight),
            T(4, .bottomLeft, R(149, 325, 914, 623), .bottomLeft),
            T(5, .bottomLeft, R(55, 346, 735, 534), .bottomLeft),
            T(6, .bottomLeft, R(102, 380, 735, 534), .bottomLeft),
            T(7, .bottomLeft, R(8, 191, 570, 655), .bottomLeft),
            T(8, .bottomRight, R(645, 414, 735, 534), .bottomRight),
            T(9, .bottomRight, R(621, 337, 800, 581), .bottomRight),
            T(10, .bottomRight, R(662, 307, 800, 581), .bottomRight),
            T(11, .middle, R(210, 113, 1050, 763), .topLeft),
            T(12, .middle, R(483, 41, 900, 654), .topRight),
            T(13, .middle, R(483, 294, 900, 654), .bottomRight),
            T(14, .middle, R(87, 414, 735, 534), .bottomLeft),
            T(15, .middle, R(8, 228, 735, 534), .bottomLeft),
            T(16, .middle, R(727, 228, 735, 534), .bottomRight),
        ],
        raise: [RG(.bottomLeft, [7, 5, 6, 4]), RG(.middle, [12, 13, 14, 15, 16, 11])]),
    "every region 1512x944": Golden(
        targets: [
            T(0, .topLeft, R(8, 81, 1058, 687), .topLeft),
            T(1, .topLeft, R(62, 46, 1058, 687), .topLeft),
            T(2, .topRight, R(698, 46, 756, 549), .topRight),
            T(3, .topRight, R(524, 83, 980, 712), .topRight),
            T(4, .bottomLeft, R(149, 351, 914, 623), .bottomLeft),
            T(5, .bottomLeft, R(55, 355, 756, 549), .bottomLeft),
            T(6, .bottomLeft, R(102, 390, 756, 549), .bottomLeft),
            T(7, .bottomLeft, R(8, 196, 570, 673), .bottomLeft),
            T(8, .bottomRight, R(666, 425, 756, 549), .bottomRight),
            T(9, .bottomRight, R(663, 363, 800, 581), .bottomRight),
            T(10, .bottomRight, R(704, 333, 800, 581), .bottomRight),
            T(11, .middle, R(231, 129, 1050, 763), .topLeft),
            T(12, .middle, R(519, 46, 900, 654), .topRight),
            T(13, .middle, R(519, 320, 900, 654), .bottomRight),
            T(14, .middle, R(93, 425, 756, 549), .bottomLeft),
            T(15, .middle, R(8, 236, 756, 549), .bottomLeft),
            T(16, .middle, R(748, 236, 756, 549), .bottomRight),
        ],
        raise: [RG(.bottomLeft, [7, 5, 6, 4]), RG(.middle, [12, 13, 14, 15, 16, 11])]),
    "every region 1920x1001": Golden(
        targets: [
            T(0, .topLeft, R(8, 75, 1249, 811), .topLeft),
            T(1, .topLeft, R(72, 33, 1249, 811), .topLeft),
            T(2, .topRight, R(989, 70, 923, 671), .topRight),
            T(3, .topRight, R(882, 33, 980, 712), .topRight),
            T(4, .bottomLeft, R(176, 277, 1087, 741), .bottomLeft),
            T(5, .bottomLeft, R(64, 265, 923, 671), .bottomLeft),
            T(6, .bottomLeft, R(120, 306, 923, 671), .bottomLeft),
            T(7, .bottomLeft, R(8, 94, 582, 801), .bottomLeft),
            T(8, .bottomRight, R(895, 347, 923, 671), .bottomRight),
            T(9, .bottomRight, R(942, 313, 923, 671), .bottomRight),
            T(10, .bottomRight, R(989, 279, 923, 671), .bottomRight),
            T(11, .middle, R(435, 144, 1050, 763), .topLeft),
            T(12, .middle, R(832, 33, 923, 671), .topRight),
            T(13, .middle, R(832, 347, 923, 671), .bottomRight),
            T(14, .middle, R(26, 190, 923, 671), .bottomLeft),
            T(15, .middle, R(165, 347, 923, 671), .bottomLeft),
            T(16, .middle, R(971, 190, 923, 671), .bottomRight),
        ],
        raise: [RG(.bottomLeft, [7, 5, 6, 4]), RG(.middle, [12, 13, 14, 15, 16, 11])]),
    "every region 1920x1055 left of zero": Golden(
        targets: [
            T(0, .topLeft, R(-1912, 77, 1317, 855), .topLeft),
            T(1, .topLeft, R(-1844, 33, 1317, 855), .topLeft),
            T(2, .topRight, R(-968, 70, 960, 698), .topRight),
            T(3, .topRight, R(-1038, 33, 980, 712), .topRight),
            T(4, .bottomLeft, R(-1735, 291, 1146, 781), .bottomLeft),
            T(5, .bottomLeft, R(-1853, 290, 960, 698), .bottomLeft),
            T(6, .bottomLeft, R(-1794, 332, 960, 698), .bottomLeft),
            T(7, .bottomLeft, R(-1912, 121, 600, 825), .bottomLeft),
            T(8, .bottomRight, R(-1066, 374, 960, 698), .bottomRight),
            T(9, .bottomRight, R(-1017, 338, 960, 698), .bottomRight),
            T(10, .bottomRight, R(-968, 302, 960, 698), .bottomRight),
            T(11, .middle, R(-1485, 171, 1050, 763), .topLeft),
            T(12, .middle, R(-1114, 33, 960, 698), .topRight),
            T(13, .middle, R(-1114, 374, 960, 698), .bottomRight),
            T(14, .middle, R(-1910, 204, 960, 698), .bottomLeft),
            T(15, .middle, R(-1766, 374, 960, 698), .bottomLeft),
            T(16, .middle, R(-970, 204, 960, 698), .bottomRight),
        ],
        raise: [RG(.bottomLeft, [7, 5, 6, 4]), RG(.middle, [12, 13, 14, 15, 16, 11])]),
    "every region 2560x1336": Golden(
        targets: [
            T(0, .topLeft, R(8, 88, 1510, 980), .topLeft),
            T(1, .topLeft, R(85, 38, 1510, 980), .topLeft),
            T(2, .topRight, R(1502, 77, 1050, 763), .topRight),
            T(3, .topRight, R(1448, 38, 1050, 763), .topRight),
            T(4, .bottomLeft, R(206, 486, 1280, 872), .bottomLeft),
            T(5, .bottomLeft, R(74, 501, 1050, 763), .bottomLeft),
            T(6, .bottomLeft, R(140, 548, 1050, 763), .bottomLeft),
            T(7, .bottomLeft, R(8, 295, 670, 922), .bottomLeft),
            T(8, .bottomRight, R(1394, 595, 1050, 763), .bottomRight),
            T(9, .bottomRight, R(1448, 556, 1050, 763), .bottomRight),
            T(10, .bottomRight, R(1502, 517, 1050, 763), .bottomRight),
            T(11, .middle, R(755, 317, 1050, 763), .topLeft),
            T(12, .middle, R(1063, 93, 1050, 763), .topRight),
            T(13, .middle, R(447, 540, 1050, 763), .bottomLeft),
            T(14, .middle, R(1220, 317, 1050, 763), .bottomRight),
            T(15, .middle, R(290, 317, 1050, 763), .bottomLeft),
            T(16, .middle, R(1063, 540, 1050, 763), .bottomRight),
        ],
        raise: [RG(.bottomLeft, [7, 5, 6, 4]), RG(.middle, [12, 13, 14, 15, 16, 11])]),
    "every region 2560x1336 gap 0": Golden(
        targets: [
            T(0, .topLeft, R(0, 80, 1510, 980), .topLeft),
            T(1, .topLeft, R(77, 30, 1510, 980), .topLeft),
            T(2, .topRight, R(1510, 69, 1050, 763), .topRight),
            T(3, .topRight, R(1456, 30, 1050, 763), .topRight),
            T(4, .bottomLeft, R(198, 494, 1280, 872), .bottomLeft),
            T(5, .bottomLeft, R(66, 509, 1050, 763), .bottomLeft),
            T(6, .bottomLeft, R(132, 556, 1050, 763), .bottomLeft),
            T(7, .bottomLeft, R(0, 303, 670, 922), .bottomLeft),
            T(8, .bottomRight, R(1402, 603, 1050, 763), .bottomRight),
            T(9, .bottomRight, R(1456, 564, 1050, 763), .bottomRight),
            T(10, .bottomRight, R(1510, 525, 1050, 763), .bottomRight),
            T(11, .middle, R(755, 317, 1050, 763), .topLeft),
            T(12, .middle, R(1063, 93, 1050, 763), .topRight),
            T(13, .middle, R(447, 540, 1050, 763), .bottomLeft),
            T(14, .middle, R(1220, 317, 1050, 763), .bottomRight),
            T(15, .middle, R(290, 317, 1050, 763), .bottomLeft),
            T(16, .middle, R(1063, 540, 1050, 763), .bottomRight),
        ],
        raise: [RG(.bottomLeft, [7, 5, 6, 4]), RG(.middle, [12, 13, 14, 15, 16, 11])]),
    "every region 2560x1336 gap 32": Golden(
        targets: [
            T(0, .topLeft, R(32, 112, 1510, 980), .topLeft),
            T(1, .topLeft, R(109, 62, 1510, 980), .topLeft),
            T(2, .topRight, R(1478, 101, 1050, 763), .topRight),
            T(3, .topRight, R(1424, 62, 1050, 763), .topRight),
            T(4, .bottomLeft, R(230, 462, 1280, 872), .bottomLeft),
            T(5, .bottomLeft, R(98, 477, 1050, 763), .bottomLeft),
            T(6, .bottomLeft, R(164, 524, 1050, 763), .bottomLeft),
            T(7, .bottomLeft, R(32, 271, 670, 922), .bottomLeft),
            T(8, .bottomRight, R(1370, 571, 1050, 763), .bottomRight),
            T(9, .bottomRight, R(1424, 532, 1050, 763), .bottomRight),
            T(10, .bottomRight, R(1478, 493, 1050, 763), .bottomRight),
            T(11, .middle, R(755, 317, 1050, 763), .topLeft),
            T(12, .middle, R(1063, 93, 1050, 763), .topRight),
            T(13, .middle, R(447, 540, 1050, 763), .bottomLeft),
            T(14, .middle, R(1220, 317, 1050, 763), .bottomRight),
            T(15, .middle, R(290, 317, 1050, 763), .bottomLeft),
            T(16, .middle, R(1063, 540, 1050, 763), .bottomRight),
        ],
        raise: [RG(.bottomLeft, [7, 5, 6, 4]), RG(.middle, [12, 13, 14, 15, 16, 11])]),
    "every region 3008x1592": Golden(
        targets: [
            T(0, .topLeft, R(8, 83, 1510, 980), .topLeft),
            T(1, .topLeft, R(85, 33, 1510, 980), .topLeft),
            T(2, .topRight, R(1950, 72, 1050, 763), .topRight),
            T(3, .topRight, R(1896, 33, 1050, 763), .topRight),
            T(4, .bottomLeft, R(206, 737, 1280, 872), .bottomLeft),
            T(5, .bottomLeft, R(74, 746, 1050, 763), .bottomLeft),
            T(6, .bottomLeft, R(140, 796, 1050, 763), .bottomLeft),
            T(7, .bottomLeft, R(8, 485, 708, 974), .bottomLeft),
            T(8, .bottomRight, R(1842, 846, 1050, 763), .bottomRight),
            T(9, .bottomRight, R(1896, 807, 1050, 763), .bottomRight),
            T(10, .bottomRight, R(1950, 768, 1050, 763), .bottomRight),
            T(11, .middle, R(979, 440, 1050, 763), .topLeft),
            T(12, .middle, R(1287, 216, 1050, 763), .topRight),
            T(13, .middle, R(514, 440, 1050, 763), .bottomLeft),
            T(14, .middle, R(1444, 440, 1050, 763), .bottomRight),
            T(15, .middle, R(671, 663, 1050, 763), .bottomLeft),
            T(16, .middle, R(1287, 663, 1050, 763), .bottomRight),
        ],
        raise: [RG(.bottomLeft, [7, 5, 6, 4]), RG(.middle, [12, 13, 14, 15, 16, 11])]),
    "every region 3840x2060": Golden(
        targets: [
            T(0, .topLeft, R(8, 83, 1510, 980), .topLeft),
            T(1, .topLeft, R(85, 33, 1510, 980), .topLeft),
            T(2, .topRight, R(2782, 72, 1050, 763), .topRight),
            T(3, .topRight, R(2728, 33, 1050, 763), .topRight),
            T(4, .bottomLeft, R(206, 1205, 1280, 872), .bottomLeft),
            T(5, .bottomLeft, R(74, 1206, 1050, 763), .bottomLeft),
            T(6, .bottomLeft, R(140, 1260, 1050, 763), .bottomLeft),
            T(7, .bottomLeft, R(8, 865, 763, 1050), .bottomLeft),
            T(8, .bottomRight, R(2674, 1314, 1050, 763), .bottomRight),
            T(9, .bottomRight, R(2728, 1275, 1050, 763), .bottomRight),
            T(10, .bottomRight, R(2782, 1236, 1050, 763), .bottomRight),
            T(11, .middle, R(1395, 674, 1050, 763), .topLeft),
            T(12, .middle, R(1087, 897, 1050, 763), .bottomLeft),
            T(13, .middle, R(930, 674, 1050, 763), .bottomLeft),
            T(14, .middle, R(1860, 674, 1050, 763), .bottomRight),
            T(15, .middle, R(1703, 897, 1050, 763), .bottomRight),
            T(16, .middle, R(1703, 450, 1050, 763), .topRight),
        ],
        raise: [RG(.bottomLeft, [7, 5, 6, 4]), RG(.middle, [12, 13, 14, 15, 16, 11])]),
    "kept sizes 1470x923": Golden(
        targets: [
            T(3, .topLeft, R(8, 41, 1029, 668), .topLeft),
            T(2, .topRight, R(462, 41, 1000, 900), .topRight),
            T(0, .bottomRight, R(662, 317, 800, 600), .bottomRight),
            T(1, .bottomRight, R(686, 414, 735, 534), .bottomRight),
            T(6, .middle, R(9, 42, 1453, 906), .topLeft),
            T(4, .middle, R(362, 115, 1100, 760), .bottomRight),
            T(5, .middle, R(227, 41, 1200, 800), .topRight),
            T(7, .middle, R(692, 414, 735, 534), .bottomRight),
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
            T(0, .middle, R(248, 198, 1500, 1000), .topLeft),
            T(4, .middle, R(1917, 317, 1050, 763), .topLeft),
            T(5, .middle, R(2244, 317, 1050, 763), .bottomRight),
            T(1, .middle, R(2157, 580, 1050, 763), .bottomRight),
            T(2, .middle, R(2107, 53, 1100, 760), .topRight),
            T(3, .middle, R(1678, 443, 1300, 900), .bottomLeft),
        ],
        raise: [RG(.middle, [0, 5, 1, 2, 3, 4])]),
    "middle developer tools are a hull 2560x1336": Golden(
        targets: [
            T(0, .middle, R(755, 317, 1050, 763), .topLeft),
            T(1, .middle, R(1220, 317, 1050, 763), .bottomRight),
            T(2, .middle, R(1063, 93, 1050, 763), .topRight),
        ],
        raise: [RG(.middle, [1, 2, 0])]),
    "middle no hull 1470x923": Golden(
        targets: [
            T(4, .middle, R(368, 228, 735, 534), .topLeft),
            T(0, .middle, R(562, 168, 900, 654), .bottomRight),
            T(1, .middle, R(609, 41, 735, 534), .topRight),
            T(2, .middle, R(126, 414, 735, 534), .bottomLeft),
            T(3, .middle, R(609, 414, 735, 534), .bottomRight),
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
            T(0, .middle, R(755, 317, 1050, 763), .topLeft),
            T(1, .middle, R(1063, 93, 1050, 763), .topRight),
        ],
        raise: []),
    "middle one hull 1470x923": Golden(
        targets: [
            T(0, .middle, R(210, 113, 1050, 763), .topLeft),
            T(1, .middle, R(8, 168, 900, 654), .bottomLeft),
            T(2, .middle, R(648, 41, 735, 534), .topRight),
            T(3, .middle, R(727, 228, 735, 534), .bottomRight),
            T(4, .middle, R(648, 414, 735, 534), .bottomRight),
            T(5, .middle, R(87, 414, 735, 534), .bottomLeft),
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
            T(0, .middle, R(755, 317, 1050, 763), .topLeft),
            T(1, .middle, R(1220, 317, 1050, 763), .bottomRight),
            T(2, .middle, R(1063, 93, 1050, 763), .topRight),
            T(3, .middle, R(290, 317, 1050, 763), .bottomLeft),
            T(4, .middle, R(447, 540, 1050, 763), .bottomLeft),
            T(5, .middle, R(1063, 540, 1050, 763), .bottomRight),
        ],
        raise: [RG(.middle, [1, 2, 3, 4, 5, 0])]),
    "middle two hulls 1470x923": Golden(
        targets: [
            T(0, .middle, R(210, 113, 1050, 763), .topLeft),
            T(1, .middle, R(8, 228, 735, 534), .bottomLeft),
            T(2, .middle, R(483, 41, 900, 654), .topRight),
            T(3, .middle, R(727, 228, 735, 534), .bottomRight),
            T(4, .middle, R(648, 414, 735, 534), .bottomRight),
            T(5, .middle, R(87, 414, 735, 534), .bottomLeft),
        ],
        raise: [RG(.middle, [1, 2, 3, 4, 5, 0])]),
    "middle two hulls 2560x1336": Golden(
        targets: [
            T(0, .middle, R(755, 317, 1050, 763), .topLeft),
            T(1, .middle, R(1220, 317, 1050, 763), .bottomRight),
            T(2, .middle, R(1063, 93, 1050, 763), .topRight),
            T(3, .middle, R(290, 317, 1050, 763), .bottomLeft),
            T(4, .middle, R(447, 540, 1050, 763), .bottomLeft),
            T(5, .middle, R(1063, 540, 1050, 763), .bottomRight),
        ],
        raise: [RG(.middle, [1, 2, 3, 4, 5, 0])]),
    "middle two hulls alone 2560x1336": Golden(
        targets: [
            T(0, .middle, R(755, 317, 1050, 763), .topLeft),
            T(1, .middle, R(1063, 93, 1050, 763), .topRight),
        ],
        raise: []),
    "nothing": Golden(
        targets: [
        ],
        raise: []),
    "organise in order 1470": Golden(
        targets: [
            T(0, .bottomLeft, R(149, 325, 914, 623), .bottomLeft),
            T(1, .bottomLeft, R(102, 380, 735, 534), .bottomLeft),
            T(2, .bottomLeft, R(55, 346, 735, 534), .bottomLeft),
            T(3, .bottomLeft, R(8, 191, 570, 655), .bottomLeft),
        ],
        raise: []),
    "organise in order 2560": Golden(
        targets: [
            T(0, .bottomLeft, R(206, 486, 1280, 872), .bottomLeft),
            T(1, .bottomLeft, R(140, 548, 1050, 763), .bottomLeft),
            T(2, .bottomLeft, R(74, 501, 1050, 763), .bottomLeft),
            T(3, .bottomLeft, R(8, 295, 670, 922), .bottomLeft),
        ],
        raise: []),
    "organise out of order 1470": Golden(
        targets: [
            T(0, .bottomLeft, R(55, 191, 570, 655), .bottomLeft),
            T(1, .bottomLeft, R(102, 346, 735, 534), .bottomLeft),
            T(2, .bottomLeft, R(149, 380, 735, 534), .bottomLeft),
            T(3, .bottomLeft, R(196, 325, 914, 623), .bottomLeft),
            T(4, .bottomLeft, R(8, 157, 476, 655), .bottomLeft),
        ],
        raise: [RG(.bottomLeft, [4, 0, 1, 2, 3])]),
    "organise out of order 2560": Golden(
        targets: [
            T(0, .bottomLeft, R(74, 295, 670, 922), .bottomLeft),
            T(1, .bottomLeft, R(140, 501, 1050, 763), .bottomLeft),
            T(2, .bottomLeft, R(206, 548, 1050, 763), .bottomLeft),
            T(3, .bottomLeft, R(272, 486, 1280, 872), .bottomLeft),
            T(4, .bottomLeft, R(8, 248, 670, 922), .bottomLeft),
        ],
        raise: [RG(.bottomLeft, [4, 0, 1, 2, 3])]),
    "ultrawide every region": Golden(
        targets: [
            T(0, .topLeft, R(8, 88, 1510, 980), .topLeft),
            T(1, .topLeft, R(85, 38, 1510, 980), .topLeft),
            T(2, .topRight, R(2382, 77, 1050, 763), .topRight),
            T(3, .topRight, R(2328, 38, 1050, 763), .topRight),
            T(4, .bottomLeft, R(206, 486, 1280, 872), .bottomLeft),
            T(5, .bottomLeft, R(74, 501, 1050, 763), .bottomLeft),
            T(6, .bottomLeft, R(140, 548, 1050, 763), .bottomLeft),
            T(7, .bottomLeft, R(8, 295, 670, 922), .bottomLeft),
            T(8, .bottomRight, R(2274, 595, 1050, 763), .bottomRight),
            T(9, .bottomRight, R(2328, 556, 1050, 763), .bottomRight),
            T(10, .bottomRight, R(2382, 517, 1050, 763), .bottomRight),
            T(11, .middle, R(473, 317, 1050, 763), .topLeft),
            T(12, .middle, R(1917, 317, 1050, 763), .topLeft),
            T(13, .middle, R(1701, 540, 1050, 763), .bottomLeft),
            T(14, .middle, R(2244, 317, 1050, 763), .bottomRight),
            T(15, .middle, R(2134, 540, 1050, 763), .bottomRight),
            T(16, .middle, R(2134, 93, 1050, 763), .topRight),
        ],
        raise: [RG(.bottomLeft, [7, 5, 6, 4]), RG(.middle, [11, 13, 14, 15, 16, 12])]),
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
            T(0, .middle, R(1195, 317, 1050, 763), .topLeft),
            T(1, .middle, R(1503, 93, 1050, 763), .topRight),
        ],
        raise: []),
    "ultrawide three hulls": Golden(
        targets: [
            T(0, .middle, R(473, 317, 1050, 763), .topLeft),
            T(4, .middle, R(1917, 317, 1050, 763), .topLeft),
            T(5, .middle, R(2244, 317, 1050, 763), .bottomRight),
            T(1, .middle, R(2134, 540, 1050, 763), .bottomRight),
            T(6, .middle, R(2134, 93, 1050, 763), .topRight),
            T(2, .middle, R(1701, 540, 1050, 763), .bottomLeft),
            T(3, .middle, R(1590.4, 317, 1050, 763), .bottomLeft),
        ],
        raise: [RG(.middle, [0, 5, 1, 6, 2, 3, 4])]),
    "ultrawide two hulls": Golden(
        targets: [
            T(0, .middle, R(473, 317, 1050, 763), .topLeft),
            T(4, .middle, R(1917, 317, 1050, 763), .topLeft),
            T(5, .middle, R(2244, 317, 1050, 763), .bottomRight),
            T(1, .middle, R(2134, 540, 1050, 763), .bottomRight),
            T(6, .middle, R(2134, 93, 1050, 763), .topRight),
            T(2, .middle, R(1701, 540, 1050, 763), .bottomLeft),
            T(3, .middle, R(1590.4, 317, 1050, 763), .bottomLeft),
        ],
        raise: [RG(.middle, [0, 5, 1, 6, 2, 3, 4])]),
    "ultrawide two hulls alone": Golden(
        targets: [
            T(1, .middle, R(473, 317, 1050, 763), .topLeft),
            T(0, .middle, R(1917, 317, 1050, 763), .topLeft),
        ],
        raise: []),
    "ultrawide two hulls, Word in front": Golden(
        targets: [
            T(0, .middle, R(473, 317, 1050, 763), .topLeft),
            T(1, .middle, R(1917, 317, 1050, 763), .topLeft),
            T(6, .middle, R(2134, 540, 1050, 763), .bottomRight),
            T(2, .middle, R(2134, 93, 1050, 763), .topRight),
            T(3, .middle, R(1701, 540, 1050, 763), .bottomLeft),
            T(4, .middle, R(1590.4, 317, 1050, 763), .bottomLeft),
            T(5, .middle, R(2244, 317, 1050, 763), .bottomRight),
        ],
        raise: [RG(.middle, [0, 6, 2, 3, 4, 5, 1])]),
    "ultrawide two hulls, none is T3": Golden(
        targets: [
            T(4, .middle, R(1195, 317, 1050, 763), .topLeft),
            T(0, .middle, R(1660, 317, 1050, 763), .bottomRight),
            T(1, .middle, R(1503, 93, 1050, 763), .topRight),
            T(2, .middle, R(887, 93, 1050, 763), .topLeft),
            T(3, .middle, R(730, 317, 1050, 763), .bottomLeft),
            T(5, .middle, R(1503, 540, 1050, 763), .bottomRight),
            T(6, .middle, R(887, 540, 1050, 763), .bottomLeft),
        ],
        raise: [RG(.middle, [0, 1, 2, 3, 5, 6, 4])]),
    ]
}
