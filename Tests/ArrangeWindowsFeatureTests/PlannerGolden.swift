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
            T(2, .middle, R(255, 195, 960, 600), .topLeft),
            T(0, .middle, R(561, 194, 900, 600), .bottomRight),
            T(1, .middle, R(465, 94, 900, 600), .topRight),
        ],
        raise: [RG(.middle, [0, 1, 2])]),
    "Finder is never the hull 2560x1336": Golden(
        targets: [
            T(1, .middle, R(652, 323, 1256, 750), .topLeft),
            T(0, .middle, R(1526, 398, 900, 600), .bottomRight),
            T(2, .middle, R(1510, 41, 796, 562), .topRight),
        ],
        raise: [RG(.middle, [0, 2, 1])]),
    "both Messenger builds in order 1470": Golden(
        targets: [
            T(0, .bottomRight, R(658, 448, 660, 500), .bottomRight),
            T(1, .bottomRight, R(706, 416, 660, 500), .bottomRight),
            T(2, .bottomRight, R(689, 384, 725, 500), .bottomRight),
            T(3, .bottomRight, R(662, 319, 800, 533), .bottomRight),
        ],
        raise: []),
    "both Messenger builds in order 2560": Golden(
        targets: [
            T(0, .bottomRight, R(1640, 757, 768, 601), .bottomRight),
            T(1, .bottomRight, R(1688, 725, 768, 601), .bottomRight),
            T(2, .bottomRight, R(1736, 693, 768, 601), .bottomRight),
            T(3, .bottomRight, R(1752, 661, 800, 601), .bottomRight),
        ],
        raise: []),
    "both Messenger builds out of order 1470": Golden(
        targets: [
            T(0, .bottomRight, R(658, 448, 660, 500), .bottomRight),
            T(1, .bottomRight, R(706, 416, 660, 500), .bottomRight),
            T(2, .bottomRight, R(689, 384, 725, 500), .bottomRight),
            T(3, .bottomRight, R(662, 319, 800, 533), .bottomRight),
        ],
        raise: [RG(.bottomRight, [3, 2, 1, 0])]),
    "both Messenger builds out of order 2560": Golden(
        targets: [
            T(0, .bottomRight, R(1640, 757, 768, 601), .bottomRight),
            T(1, .bottomRight, R(1688, 725, 768, 601), .bottomRight),
            T(2, .bottomRight, R(1736, 693, 768, 601), .bottomRight),
            T(3, .bottomRight, R(1752, 661, 800, 601), .bottomRight),
        ],
        raise: [RG(.bottomRight, [3, 2, 1, 0])]),
    "chat in order 1470": Golden(
        targets: [
            T(0, .bottomRight, R(658, 448, 660, 500), .bottomRight),
            T(1, .bottomRight, R(641, 416, 725, 500), .bottomRight),
            T(2, .bottomRight, R(614, 351, 800, 533), .bottomRight),
            T(3, .bottomRight, R(662, 319, 800, 533), .bottomRight),
        ],
        raise: []),
    "chat in order 2560": Golden(
        targets: [
            T(0, .bottomRight, R(1640, 757, 768, 601), .bottomRight),
            T(1, .bottomRight, R(1688, 725, 768, 601), .bottomRight),
            T(2, .bottomRight, R(1704, 693, 800, 601), .bottomRight),
            T(3, .bottomRight, R(1752, 661, 800, 601), .bottomRight),
        ],
        raise: []),
    "chat in reach of the others 2560x1336": Golden(
        targets: [
            T(3, .topLeft, R(56, 38, 1741, 1136), .topLeft),
            T(4, .topLeft, R(8, 70, 1741, 1136), .topLeft),
            T(5, .topRight, R(1400, 38, 1152, 775), .topRight),
            T(6, .bottomLeft, R(8, 556, 1152, 802), .bottomLeft),
            T(0, .bottomRight, R(1688, 757, 768, 601), .bottomRight),
            T(1, .bottomRight, R(1704, 725, 800, 601), .bottomRight),
            T(2, .bottomRight, R(1752, 693, 800, 601), .bottomRight),
            T(8, .middle, R(717, 323, 1125, 750), .topLeft),
            T(7, .middle, R(1460, 398, 900, 600), .bottomRight),
            T(9, .middle, R(1445, 41, 796, 562), .topRight),
        ],
        raise: []),
    "chat out of order 1470": Golden(
        targets: [
            T(0, .bottomRight, R(614, 319, 800, 533), .bottomRight),
            T(1, .bottomRight, R(566, 351, 800, 533), .bottomRight),
            T(2, .bottomRight, R(593, 416, 725, 500), .bottomRight),
            T(3, .bottomRight, R(610, 448, 660, 500), .bottomRight),
            T(4, .bottomRight, R(802, 320, 660, 500), .bottomRight),
        ],
        raise: [RG(.bottomRight, [4, 0, 1, 2, 3])]),
    "chat out of order 2560": Golden(
        targets: [
            T(0, .bottomRight, R(1704, 661, 800, 601), .bottomRight),
            T(1, .bottomRight, R(1656, 693, 800, 601), .bottomRight),
            T(2, .bottomRight, R(1640, 725, 768, 601), .bottomRight),
            T(3, .bottomRight, R(1592, 757, 768, 601), .bottomRight),
            T(4, .bottomRight, R(1784, 629, 768, 601), .bottomRight),
        ],
        raise: [RG(.bottomRight, [4, 0, 1, 2, 3])]),
    "chat reversed 1470": Golden(
        targets: [
            T(0, .bottomRight, R(662, 319, 800, 533), .bottomRight),
            T(1, .bottomRight, R(614, 351, 800, 533), .bottomRight),
            T(2, .bottomRight, R(641, 416, 725, 500), .bottomRight),
            T(3, .bottomRight, R(658, 448, 660, 500), .bottomRight),
        ],
        raise: [RG(.bottomRight, [0, 1, 2, 3])]),
    "chat reversed 2560": Golden(
        targets: [
            T(0, .bottomRight, R(1752, 661, 800, 601), .bottomRight),
            T(1, .bottomRight, R(1704, 693, 800, 601), .bottomRight),
            T(2, .bottomRight, R(1688, 725, 768, 601), .bottomRight),
            T(3, .bottomRight, R(1640, 757, 768, 601), .bottomRight),
        ],
        raise: [RG(.bottomRight, [0, 1, 2, 3])]),
    "chat some without a place 1470": Golden(
        targets: [
            T(0, .bottomRight, R(802, 384, 660, 500), .bottomRight),
            T(1, .bottomRight, R(614, 383, 800, 533), .bottomRight),
            T(3, .bottomRight, R(706, 448, 660, 500), .bottomRight),
            T(2, .middle, R(267, 198, 936, 594), .topLeft),
        ],
        raise: [RG(.bottomRight, [0, 1, 3]), RG(.middle, [2])]),
    "chat some without a place 2560": Golden(
        targets: [
            T(0, .bottomRight, R(1784, 693, 768, 601), .bottomRight),
            T(1, .bottomRight, R(1704, 725, 800, 601), .bottomRight),
            T(3, .bottomRight, R(1688, 757, 768, 601), .bottomRight),
            T(2, .middle, R(560, 268, 1440, 860), .topLeft),
        ],
        raise: [RG(.bottomRight, [0, 1, 3]), RG(.middle, [2])]),
    "corners only 1470": Golden(
        targets: [
            T(4, .topLeft, R(8, 41, 1250, 785), .topLeft),
            T(5, .topRight, R(502, 41, 960, 600), .topRight),
            T(0, .bottomLeft, R(56, 348, 960, 600), .bottomLeft),
            T(1, .bottomLeft, R(8, 316, 960, 600), .bottomLeft),
            T(2, .bottomRight, R(754, 448, 660, 500), .bottomRight),
            T(3, .bottomRight, R(662, 383, 800, 533), .bottomRight),
        ],
        raise: [RG(.bottomLeft, [1, 0])]),
    "corners only 2560": Golden(
        targets: [
            T(4, .topLeft, R(8, 38, 1741, 1136), .topLeft),
            T(5, .topRight, R(1352, 38, 1200, 835), .topRight),
            T(0, .bottomLeft, R(56, 556, 1152, 802), .bottomLeft),
            T(1, .bottomLeft, R(8, 524, 1152, 802), .bottomLeft),
            T(2, .bottomRight, R(1736, 757, 768, 601), .bottomRight),
            T(3, .bottomRight, R(1752, 725, 800, 601), .bottomRight),
        ],
        raise: [RG(.bottomLeft, [1, 0])]),
    "every region 1080x1820": Golden(
        targets: [
            T(0, .topLeft, R(32, 33, 1040, 893), .topLeft),
            T(1, .topLeft, R(8, 65, 1040, 893), .topLeft),
            T(2, .topRight, R(112, 65, 960, 722), .topRight),
            T(3, .topRight, R(44, 33, 980, 700), .topRight),
            T(4, .bottomLeft, R(112, 1115, 960, 722), .bottomLeft),
            T(5, .bottomLeft, R(43, 1051, 960, 722), .bottomLeft),
            T(6, .bottomLeft, R(77, 1181, 749, 624), .bottomLeft),
            T(7, .bottomLeft, R(8, 641, 570, 1100), .bottomLeft),
            T(8, .bottomRight, R(316, 1287, 660, 550), .bottomRight),
            T(9, .bottomRight, R(224, 1138, 800, 667), .bottomRight),
            T(10, .bottomRight, R(272, 1106, 800, 667), .bottomRight),
            T(16, .middle, R(8, 551, 1064, 800), .bottomLeft),
            T(11, .middle, R(8, 519, 1064, 800), .topLeft),
            T(12, .middle, R(172, 819, 900, 600), .bottomRight),
            T(13, .middle, R(172, 451, 900, 600), .topRight),
            T(14, .middle, R(8, 1283, 243, 136), .bottomLeft),
            T(15, .middle, R(829, 867, 243, 136), .bottomRight),
        ],
        raise: [RG(.bottomLeft, [7, 5, 6, 4]), RG(.middle, [12, 13, 14, 15, 16, 11])]),
    "every region 1280x775": Golden(
        targets: [
            T(0, .topLeft, R(8, 49, 1240, 743), .topLeft),
            T(1, .topLeft, R(32, 33, 1240, 743), .topLeft),
            T(2, .topRight, R(312, 65, 960, 600), .topRight),
            T(3, .topRight, R(244, 33, 980, 613), .topRight),
            T(4, .bottomLeft, R(152, 192, 960, 600), .bottomLeft),
            T(5, .bottomLeft, R(56, 160, 960, 600), .bottomLeft),
            T(6, .bottomLeft, R(104, 277, 749, 499), .bottomLeft),
            T(7, .bottomLeft, R(8, 33, 570, 711), .bottomLeft),
            T(8, .bottomRight, R(516, 292, 660, 500), .bottomRight),
            T(9, .bottomRight, R(424, 227, 800, 533), .bottomRight),
            T(10, .bottomRight, R(472, 195, 800, 533), .bottomRight),
            T(16, .middle, R(40, 65, 1200, 727), .bottomLeft),
            T(11, .middle, R(40, 33, 1200, 727), .topLeft),
            T(12, .middle, R(372, 33, 900, 600), .topRight),
            T(13, .middle, R(372, 113, 900, 600), .bottomRight),
            T(14, .middle, R(1002, 641, 270, 151), .bottomRight),
            T(15, .middle, R(8, 641, 270, 151), .bottomLeft),
        ],
        raise: [RG(.bottomLeft, [7, 5, 6, 4]), RG(.middle, [12, 13, 14, 15, 16, 11])]),
    "every region 1470x923": Golden(
        targets: [
            T(0, .topLeft, R(8, 73, 1250, 785), .topLeft),
            T(1, .topLeft, R(56, 41, 1250, 785), .topLeft),
            T(2, .topRight, R(454, 41, 960, 600), .topRight),
            T(3, .topRight, R(482, 73, 980, 613), .topRight),
            T(4, .bottomLeft, R(152, 348, 960, 600), .bottomLeft),
            T(5, .bottomLeft, R(56, 284, 960, 600), .bottomLeft),
            T(6, .bottomLeft, R(104, 385, 749, 531), .bottomLeft),
            T(7, .bottomLeft, R(8, 139, 570, 713), .bottomLeft),
            T(8, .bottomRight, R(706, 448, 660, 500), .bottomRight),
            T(9, .bottomRight, R(614, 383, 800, 533), .bottomRight),
            T(10, .bottomRight, R(662, 351, 800, 533), .bottomRight),
            T(16, .middle, R(135, 111, 1200, 800), .bottomLeft),
            T(11, .middle, R(135, 79, 1200, 800), .topLeft),
            T(12, .middle, R(562, 41, 900, 600), .topRight),
            T(13, .middle, R(562, 195, 900, 600), .bottomRight),
            T(14, .middle, R(1192, 797, 270, 151), .bottomRight),
            T(15, .middle, R(8, 797, 270, 151), .bottomLeft),
        ],
        raise: [RG(.bottomLeft, [7, 5, 6, 4]), RG(.middle, [12, 13, 14, 15, 16, 11])]),
    "every region 1512x944": Golden(
        targets: [
            T(0, .topLeft, R(8, 78, 1250, 802), .topLeft),
            T(1, .topLeft, R(56, 46, 1250, 802), .topLeft),
            T(2, .topRight, R(496, 46, 960, 600), .topRight),
            T(3, .topRight, R(524, 78, 980, 613), .topRight),
            T(4, .bottomLeft, R(152, 374, 960, 600), .bottomLeft),
            T(5, .bottomLeft, R(56, 310, 960, 600), .bottomLeft),
            T(6, .bottomLeft, R(104, 399, 749, 543), .bottomLeft),
            T(7, .bottomLeft, R(8, 165, 570, 713), .bottomLeft),
            T(8, .bottomRight, R(748, 474, 660, 500), .bottomRight),
            T(9, .bottomRight, R(656, 409, 800, 533), .bottomRight),
            T(10, .bottomRight, R(704, 377, 800, 533), .bottomRight),
            T(16, .middle, R(156, 126, 1200, 800), .bottomLeft),
            T(11, .middle, R(156, 94, 1200, 800), .topLeft),
            T(12, .middle, R(604, 210, 900, 600), .bottomRight),
            T(13, .middle, R(591, 46, 900, 600), .topRight),
            T(14, .middle, R(1221, 823, 270, 151), .bottomRight),
            T(15, .middle, R(21, 823, 270, 151), .bottomLeft),
        ],
        raise: [RG(.bottomLeft, [7, 5, 6, 4]), RG(.middle, [12, 13, 14, 15, 16, 11])]),
    "every region 1920x1001": Golden(
        targets: [
            T(0, .topLeft, R(8, 65, 1304, 851), .topLeft),
            T(1, .topLeft, R(56, 33, 1304, 851), .topLeft),
            T(2, .topRight, R(952, 65, 960, 601), .topRight),
            T(3, .topRight, R(884, 33, 980, 613), .topRight),
            T(4, .bottomLeft, R(152, 417, 960, 601), .bottomLeft),
            T(5, .bottomLeft, R(56, 353, 960, 601), .bottomLeft),
            T(6, .bottomLeft, R(104, 411, 863, 575), .bottomLeft),
            T(7, .bottomLeft, R(8, 171, 570, 751), .bottomLeft),
            T(8, .bottomRight, R(1156, 518, 660, 500), .bottomRight),
            T(9, .bottomRight, R(1064, 453, 800, 533), .bottomRight),
            T(10, .bottomRight, R(1112, 421, 800, 533), .bottomRight),
            T(16, .middle, R(510, 246, 900, 592), .bottomLeft),
            T(11, .middle, R(510, 214, 900, 592), .topLeft),
            T(12, .middle, R(875, 226, 900, 600), .bottomRight),
            T(13, .middle, R(779, 34, 900, 600), .topRight),
            T(14, .middle, R(1141, 658, 538, 359), .bottomRight),
            T(15, .middle, R(241, 658, 538, 359), .bottomLeft),
        ],
        raise: [RG(.bottomLeft, [7, 5, 6, 4]), RG(.middle, [12, 13, 14, 15, 16, 11])]),
    "every region 1920x1055 left of zero": Golden(
        targets: [
            T(0, .topLeft, R(-1912, 65, 1306, 897), .topLeft),
            T(1, .topLeft, R(-1864, 33, 1306, 897), .topLeft),
            T(2, .topRight, R(-968, 65, 960, 633), .topRight),
            T(3, .topRight, R(-1036, 33, 980, 613), .topRight),
            T(4, .bottomLeft, R(-1768, 439, 960, 633), .bottomLeft),
            T(5, .bottomLeft, R(-1864, 375, 960, 633), .bottomLeft),
            T(6, .bottomLeft, R(-1816, 434, 864, 606), .bottomLeft),
            T(7, .bottomLeft, R(-1912, 185, 570, 791), .bottomLeft),
            T(8, .bottomRight, R(-764, 572, 660, 500), .bottomRight),
            T(9, .bottomRight, R(-856, 507, 800, 533), .bottomRight),
            T(10, .bottomRight, R(-808, 475, 800, 533), .bottomRight),
            T(16, .middle, R(-1410, 273, 900, 592), .bottomLeft),
            T(11, .middle, R(-1410, 241, 900, 592), .topLeft),
            T(12, .middle, R(-1003, 252, 900, 600), .bottomRight),
            T(13, .middle, R(-1099, 33, 900, 600), .topRight),
            T(14, .middle, R(-821, 657, 622, 414), .bottomRight),
            T(15, .middle, R(-1721, 657, 622, 414), .bottomLeft),
        ],
        raise: [RG(.bottomLeft, [7, 5, 6, 4]), RG(.middle, [12, 13, 14, 15, 16, 11])]),
    "every region 2560x1336": Golden(
        targets: [
            T(0, .topLeft, R(8, 70, 1741, 1136), .topLeft),
            T(1, .topLeft, R(56, 38, 1741, 1136), .topLeft),
            T(2, .topRight, R(1352, 70, 1200, 835), .topRight),
            T(3, .topRight, R(1352, 38, 1152, 775), .topRight),
            T(4, .bottomLeft, R(152, 556, 1152, 802), .bottomLeft),
            T(5, .bottomLeft, R(56, 492, 1152, 802), .bottomLeft),
            T(6, .bottomLeft, R(104, 558, 1152, 768), .bottomLeft),
            T(7, .bottomLeft, R(8, 260, 589, 1002), .bottomLeft),
            T(8, .bottomRight, R(1688, 757, 768, 601), .bottomRight),
            T(9, .bottomRight, R(1704, 725, 800, 601), .bottomRight),
            T(10, .bottomRight, R(1752, 693, 800, 601), .bottomRight),
            T(16, .middle, R(735, 355, 1089, 718), .bottomLeft),
            T(11, .middle, R(735, 323, 1089, 718), .topLeft),
            T(12, .middle, R(1442, 398, 900, 600), .bottomRight),
            T(13, .middle, R(1323, 41, 900, 600), .topRight),
            T(14, .middle, R(1427, 792, 796, 562), .bottomRight),
            T(15, .middle, R(337, 792, 796, 562), .bottomLeft),
        ],
        raise: [RG(.bottomLeft, [7, 5, 6, 4]), RG(.middle, [12, 13, 14, 15, 16, 11])]),
    "every region 2560x1336 gap 0": Golden(
        targets: [
            T(0, .topLeft, R(0, 62, 1741, 1136), .topLeft),
            T(1, .topLeft, R(48, 30, 1741, 1136), .topLeft),
            T(2, .topRight, R(1360, 62, 1200, 835), .topRight),
            T(3, .topRight, R(1360, 30, 1152, 775), .topRight),
            T(4, .bottomLeft, R(144, 564, 1152, 802), .bottomLeft),
            T(5, .bottomLeft, R(48, 500, 1152, 802), .bottomLeft),
            T(6, .bottomLeft, R(96, 566, 1152, 768), .bottomLeft),
            T(7, .bottomLeft, R(0, 268, 589, 1002), .bottomLeft),
            T(8, .bottomRight, R(1696, 765, 768, 601), .bottomRight),
            T(9, .bottomRight, R(1712, 733, 800, 601), .bottomRight),
            T(10, .bottomRight, R(1760, 701, 800, 601), .bottomRight),
            T(16, .middle, R(729, 350, 1102, 727), .bottomLeft),
            T(11, .middle, R(729, 318, 1102, 727), .topLeft),
            T(12, .middle, R(1454, 398, 900, 600), .bottomRight),
            T(13, .middle, R(1333, 33, 900, 600), .topRight),
            T(14, .middle, R(1428, 793, 805, 569), .bottomRight),
            T(15, .middle, R(326, 793, 805, 569), .bottomLeft),
        ],
        raise: [RG(.bottomLeft, [7, 5, 6, 4]), RG(.middle, [12, 13, 14, 15, 16, 11])]),
    "every region 2560x1336 gap 32": Golden(
        targets: [
            T(0, .topLeft, R(32, 94, 1741, 1136), .topLeft),
            T(1, .topLeft, R(80, 62, 1741, 1136), .topLeft),
            T(2, .topRight, R(1328, 94, 1200, 835), .topRight),
            T(3, .topRight, R(1328, 62, 1152, 775), .topRight),
            T(4, .bottomLeft, R(176, 532, 1152, 802), .bottomLeft),
            T(5, .bottomLeft, R(80, 468, 1152, 802), .bottomLeft),
            T(6, .bottomLeft, R(128, 534, 1152, 768), .bottomLeft),
            T(7, .bottomLeft, R(32, 236, 589, 1002), .bottomLeft),
            T(8, .bottomRight, R(1664, 733, 768, 601), .bottomRight),
            T(9, .bottomRight, R(1680, 701, 800, 601), .bottomRight),
            T(10, .bottomRight, R(1728, 669, 800, 601), .bottomRight),
            T(16, .middle, R(742, 360, 1075, 709), .bottomLeft),
            T(11, .middle, R(742, 328, 1075, 709), .topLeft),
            T(12, .middle, R(1405, 398, 900, 600), .bottomRight),
            T(13, .middle, R(1293, 62, 900, 600), .topRight),
            T(14, .middle, R(1443, 803, 750, 530), .bottomRight),
            T(15, .middle, R(367, 803, 750, 530), .bottomLeft),
        ],
        raise: [RG(.bottomLeft, [7, 5, 6, 4]), RG(.middle, [12, 13, 14, 15, 16, 11])]),
    "every region 3008x1592": Golden(
        targets: [
            T(0, .topLeft, R(8, 65, 1800, 1286), .topLeft),
            T(1, .topLeft, R(56, 33, 1800, 1286), .topLeft),
            T(2, .topRight, R(1646, 65, 1354, 955), .topRight),
            T(3, .topRight, R(1598, 33, 1354, 923), .topRight),
            T(4, .bottomLeft, R(152, 654, 1354, 955), .bottomLeft),
            T(5, .bottomLeft, R(56, 590, 1354, 955), .bottomLeft),
            T(6, .bottomLeft, R(104, 662, 1354, 915), .bottomLeft),
            T(7, .bottomLeft, R(8, 413, 692, 1100), .bottomLeft),
            T(8, .bottomRight, R(2002, 893, 902, 716), .bottomRight),
            T(9, .bottomRight, R(2050, 861, 902, 716), .bottomRight),
            T(10, .bottomRight, R(2098, 829, 902, 716), .bottomRight),
            T(16, .middle, R(851, 405, 1306, 864), .bottomLeft),
            T(11, .middle, R(851, 373, 1306, 864), .topLeft),
            T(12, .middle, R(1825, 485, 950, 672), .bottomRight),
            T(13, .middle, R(1682, 37, 950, 672), .topRight),
            T(14, .middle, R(1682, 933, 950, 672), .bottomRight),
            T(15, .middle, R(376, 933, 950, 672), .bottomLeft),
        ],
        raise: [RG(.bottomLeft, [7, 5, 6, 4]), RG(.middle, [12, 13, 14, 15, 16, 11])]),
    "every region 3840x2060": Golden(
        targets: [
            T(0, .topLeft, R(8, 65, 1800, 1286), .topLeft),
            T(1, .topLeft, R(56, 33, 1800, 1286), .topLeft),
            T(2, .topRight, R(2332, 65, 1500, 1000), .topRight),
            T(3, .topRight, R(2284, 33, 1500, 1000), .topRight),
            T(4, .bottomLeft, R(152, 1077, 1500, 1000), .bottomLeft),
            T(5, .bottomLeft, R(56, 1013, 1500, 1000), .bottomLeft),
            T(6, .bottomLeft, R(104, 893, 1728, 1152), .bottomLeft),
            T(7, .bottomLeft, R(8, 881, 700, 1100), .bottomLeft),
            T(8, .bottomRight, R(2736, 1277, 1000, 800), .bottomRight),
            T(9, .bottomRight, R(2784, 1245, 1000, 800), .bottomRight),
            T(10, .bottomRight, R(2832, 1213, 1000, 800), .bottomRight),
            T(16, .middle, R(1068, 506, 1704, 1130), .bottomLeft),
            T(11, .middle, R(1068, 474, 1704, 1130), .topLeft),
            T(12, .middle, R(2341, 619, 1232, 871), .bottomRight),
            T(13, .middle, R(2156, 38, 1232, 871), .topRight),
            T(14, .middle, R(2156, 1200, 1232, 871), .bottomRight),
            T(15, .middle, R(451, 1200, 1232, 871), .bottomLeft),
        ],
        raise: [RG(.bottomLeft, [7, 5, 6, 4]), RG(.middle, [12, 13, 14, 15, 16, 11])]),
    "kept sizes 1470x923": Golden(
        targets: [
            T(3, .topLeft, R(8, 41, 1250, 785), .topLeft),
            T(2, .topRight, R(462, 41, 1000, 900), .topRight),
            T(0, .bottomRight, R(662, 316, 800, 600), .bottomRight),
            T(1, .bottomRight, R(754, 448, 660, 500), .bottomRight),
            T(6, .middle, R(8, 41, 1454, 907), .topLeft),
            T(4, .middle, R(362, 115, 1100, 760), .bottomRight),
            T(5, .middle, R(262, 148, 1200, 800), .bottomRight),
            T(7, .middle, R(1125, 41, 337, 189), .topRight),
        ],
        raise: [RG(.bottomRight, [0, 1]), RG(.middle, [4, 5, 7, 6])]),
    "kept sizes 2560x1336": Golden(
        targets: [
            T(3, .topLeft, R(8, 38, 1741, 1136), .topLeft),
            T(2, .topRight, R(1552, 38, 1000, 900), .topRight),
            T(0, .bottomRight, R(1752, 726, 800, 600), .bottomRight),
            T(1, .bottomRight, R(1736, 757, 768, 601), .bottomRight),
            T(6, .middle, R(717, 323, 1125, 750), .topLeft),
            T(4, .middle, R(1141, 41, 1100, 760), .topRight),
            T(5, .middle, R(1041, 554, 1200, 800), .bottomRight),
            T(7, .middle, R(1564, 417, 796, 562), .bottomRight),
        ],
        raise: [RG(.bottomRight, [0, 1]), RG(.middle, [4, 5, 7, 6])]),
    "kept sizes ultrawide": Golden(
        targets: [
            T(1, .middle, R(460, 340, 1075, 717), .topLeft),
            T(5, .middle, R(1414, 544, 435, 307), .bottomRight),
            T(3, .middle, R(453, 186, 1300, 900), .topRight),
            T(0, .middle, R(1880, 340, 1125, 750), .topLeft),
            T(4, .middle, R(2812, 204, 385, 272), .topRight),
            T(2, .middle, R(2193, 335, 1100, 760), .bottomRight),
        ],
        raise: [RG(.middle, [5, 3, 1, 4, 2, 0])]),
    "middle developer tools are a hull 2560x1336": Golden(
        targets: [
            T(0, .middle, R(717, 323, 1125, 750), .topLeft),
            T(1, .middle, R(1460, 398, 900, 600), .bottomRight),
            T(2, .middle, R(1445, 41, 796, 562), .topRight),
        ],
        raise: [RG(.middle, [1, 2, 0])]),
    "middle no hull 1470x923": Golden(
        targets: [
            T(4, .middle, R(267, 198, 936, 594), .topLeft),
            T(0, .middle, R(465, 299, 900, 600), .bottomRight),
            T(1, .middle, R(1137, 386, 324, 216), .bottomRight),
            T(2, .middle, R(1041, 89, 324, 216), .topRight),
            T(3, .middle, R(105, 683, 324, 216), .bottomLeft),
        ],
        raise: [RG(.middle, [0, 1, 2, 3, 4])]),
    "middle no hull 2560x1336": Golden(
        targets: [
            T(4, .middle, R(652, 323, 1256, 750), .topLeft),
            T(0, .middle, R(1406, 754, 900, 600), .bottomRight),
            T(1, .middle, R(1630, 417, 796, 562), .bottomRight),
            T(2, .middle, R(1510, 41, 796, 562), .topRight),
            T(3, .middle, R(254, 792, 796, 562), .bottomLeft),
        ],
        raise: [RG(.middle, [0, 1, 2, 3, 4])]),
    "middle no hull, one window 2560x1336": Golden(
        targets: [
            T(0, .middle, R(560, 268, 1440, 860), .topLeft),
        ],
        raise: []),
    "middle no hull, only Finder 2560x1336": Golden(
        targets: [
            T(0, .middle, R(1630, 398, 900, 600), .bottomRight),
            T(1, .middle, R(1508, 38, 900, 600), .topRight),
        ],
        raise: [RG(.middle, [0, 1])]),
    "middle one hull 1470x923": Golden(
        targets: [
            T(0, .middle, R(135, 95, 1200, 800), .topLeft),
            T(1, .middle, R(562, 348, 900, 600), .bottomRight),
            T(2, .middle, R(1192, 41, 270, 151), .topRight),
            T(3, .middle, R(8, 797, 270, 151), .bottomLeft),
            T(4, .middle, R(1192, 419, 270, 151), .bottomRight),
            T(5, .middle, R(8, 419, 270, 151), .bottomLeft),
        ],
        raise: [RG(.middle, [1, 2, 3, 4, 5, 0])]),
    "middle one hull 2560x1336": Golden(
        targets: [
            T(0, .middle, R(717, 323, 1125, 750), .topLeft),
            T(1, .middle, R(1341, 754, 900, 600), .bottomRight),
            T(2, .middle, R(1564, 417, 796, 562), .bottomRight),
            T(3, .middle, R(1445, 41, 796, 562), .topRight),
            T(4, .middle, R(319, 792, 796, 562), .bottomLeft),
            T(5, .middle, R(200, 417, 796, 562), .bottomLeft),
        ],
        raise: [RG(.middle, [1, 2, 3, 4, 5, 0])]),
    "middle one hull alone 2560x1336": Golden(
        targets: [
            T(0, .middle, R(563, 220, 1434, 956), .topLeft),
        ],
        raise: []),
    "middle one hull, many round it 2560x1336": Golden(
        targets: [
            T(0, .middle, R(742, 340, 1075, 717), .topLeft),
            T(1, .middle, R(1508, 430, 900, 600), .bottomRight),
            T(2, .middle, R(1460, 398, 900, 600), .bottomRight),
            T(3, .middle, R(1438, 788, 760, 537), .bottomRight),
            T(4, .middle, R(362, 788, 760, 537), .bottomLeft),
            T(5, .middle, R(200, 429, 760, 537), .bottomLeft),
            T(6, .middle, R(1486, 820, 760, 537), .bottomRight),
            T(7, .middle, R(362, 71, 760, 537), .topLeft),
            T(8, .middle, R(1486, 39, 760, 537), .topRight),
            T(9, .middle, R(1438, 71, 760, 537), .topRight),
        ],
        raise: [RG(.middle, [1, 2, 3, 4, 5, 6, 7, 8, 9, 0])]),
    "middle three hulls 2560x1336": Golden(
        targets: [
            T(2, .middle, R(742, 380, 1075, 701), .bottomLeft),
            T(1, .middle, R(742, 348, 1075, 701), .bottomLeft),
            T(0, .middle, R(742, 316, 1075, 701), .topLeft),
            T(3, .middle, R(1425, 398, 900, 600), .bottomRight),
            T(4, .middle, R(1427, 39, 781, 552), .topRight),
            T(5, .middle, R(1427, 804, 781, 552), .bottomRight),
        ],
        raise: [RG(.middle, [3, 4, 5, 2, 1, 0])]),
    "middle two hulls 1470x923": Golden(
        targets: [
            T(1, .middle, R(135, 111, 1200, 800), .bottomLeft),
            T(0, .middle, R(135, 79, 1200, 800), .topLeft),
            T(2, .middle, R(562, 348, 900, 600), .bottomRight),
            T(3, .middle, R(1192, 41, 270, 151), .topRight),
            T(4, .middle, R(1192, 419, 270, 151), .bottomRight),
            T(5, .middle, R(8, 797, 270, 151), .bottomLeft),
        ],
        raise: [RG(.middle, [2, 3, 4, 5, 1, 0])]),
    "middle two hulls 2560x1336": Golden(
        targets: [
            T(1, .middle, R(735, 355, 1089, 718), .bottomLeft),
            T(0, .middle, R(735, 323, 1089, 718), .topLeft),
            T(2, .middle, R(1442, 398, 900, 600), .bottomRight),
            T(3, .middle, R(1427, 792, 796, 562), .bottomRight),
            T(4, .middle, R(1427, 41, 796, 562), .topRight),
            T(5, .middle, R(337, 792, 796, 562), .bottomLeft),
        ],
        raise: [RG(.middle, [2, 3, 4, 5, 1, 0])]),
    "middle two hulls alone 2560x1336": Golden(
        targets: [
            T(1, .middle, R(563, 236, 1434, 956), .bottomLeft),
            T(0, .middle, R(563, 204, 1434, 956), .topLeft),
        ],
        raise: []),
    "nothing": Golden(
        targets: [
        ],
        raise: []),
    "organise in order 1470": Golden(
        targets: [
            T(0, .bottomLeft, R(152, 348, 960, 600), .bottomLeft),
            T(1, .bottomLeft, R(104, 385, 749, 531), .bottomLeft),
            T(2, .bottomLeft, R(56, 284, 960, 600), .bottomLeft),
            T(3, .bottomLeft, R(8, 139, 570, 713), .bottomLeft),
        ],
        raise: []),
    "organise in order 2560": Golden(
        targets: [
            T(0, .bottomLeft, R(152, 556, 1152, 802), .bottomLeft),
            T(1, .bottomLeft, R(104, 558, 1152, 768), .bottomLeft),
            T(2, .bottomLeft, R(56, 492, 1152, 802), .bottomLeft),
            T(3, .bottomLeft, R(8, 260, 589, 1002), .bottomLeft),
        ],
        raise: []),
    "organise out of order 1470": Golden(
        targets: [
            T(0, .bottomLeft, R(56, 139, 570, 713), .bottomLeft),
            T(1, .bottomLeft, R(104, 284, 960, 600), .bottomLeft),
            T(2, .bottomLeft, R(152, 385, 749, 531), .bottomLeft),
            T(3, .bottomLeft, R(200, 348, 960, 600), .bottomLeft),
            T(4, .bottomLeft, R(8, 128, 480, 692), .bottomLeft),
        ],
        raise: [RG(.bottomLeft, [4, 0, 1, 2, 3])]),
    "organise out of order 2560": Golden(
        targets: [
            T(0, .bottomLeft, R(56, 260, 589, 1002), .bottomLeft),
            T(1, .bottomLeft, R(104, 492, 1152, 802), .bottomLeft),
            T(2, .bottomLeft, R(152, 558, 1152, 768), .bottomLeft),
            T(3, .bottomLeft, R(200, 556, 1152, 802), .bottomLeft),
            T(4, .bottomLeft, R(8, 228, 589, 1002), .bottomLeft),
        ],
        raise: [RG(.bottomLeft, [4, 0, 1, 2, 3])]),
    "ultrawide every region": Golden(
        targets: [
            T(0, .topLeft, R(8, 70, 1741, 1136), .topLeft),
            T(1, .topLeft, R(56, 38, 1741, 1136), .topLeft),
            T(2, .topRight, R(2232, 70, 1200, 835), .topRight),
            T(3, .topRight, R(2232, 38, 1152, 775), .topRight),
            T(4, .bottomLeft, R(152, 556, 1152, 802), .bottomLeft),
            T(5, .bottomLeft, R(56, 492, 1152, 802), .bottomLeft),
            T(6, .bottomLeft, R(104, 558, 1152, 768), .bottomLeft),
            T(7, .bottomLeft, R(8, 260, 589, 1002), .bottomLeft),
            T(8, .bottomRight, R(2568, 757, 768, 601), .bottomRight),
            T(9, .bottomRight, R(2584, 725, 800, 601), .bottomRight),
            T(10, .bottomRight, R(2632, 693, 800, 601), .bottomRight),
            T(16, .middle, R(460, 340, 1075, 717), .topLeft),
            T(13, .middle, R(853, 186, 900, 600), .topRight),
            T(15, .middle, R(1414, 544, 435, 307), .bottomRight),
            T(11, .middle, R(1905, 340, 1075, 717), .topLeft),
            T(12, .middle, R(2297, 186, 900, 600), .topRight),
            T(14, .middle, R(2858, 544, 435, 307), .bottomRight),
        ],
        raise: [RG(.bottomLeft, [7, 5, 6, 4]), RG(.middle, [13, 15, 16, 12, 14, 11])]),
    "ultrawide no hull": Golden(
        targets: [
            T(4, .middle, R(1092, 323, 1256, 750), .topLeft),
            T(0, .middle, R(1966, 398, 900, 600), .bottomRight),
            T(1, .middle, R(1950, 792, 796, 562), .bottomRight),
            T(2, .middle, R(1950, 41, 796, 562), .topRight),
            T(3, .middle, R(694, 792, 796, 562), .bottomLeft),
        ],
        raise: [RG(.middle, [0, 1, 2, 3, 4])]),
    "ultrawide one hull": Golden(
        targets: [
            T(0, .middle, R(281, 220, 1434, 956), .topLeft),
            T(4, .middle, R(1902, 376, 1080, 645), .topLeft),
            T(5, .middle, R(2863, 546, 430, 304), .bottomRight),
            T(1, .middle, R(2297, 572, 900, 600), .bottomRight),
            T(2, .middle, R(2767, 223, 430, 304), .topRight),
            T(3, .middle, R(1687, 868, 430, 304), .bottomLeft),
        ],
        raise: [RG(.middle, [0, 5, 1, 2, 3, 4])]),
    "ultrawide one hull alone": Golden(
        targets: [
            T(0, .middle, R(1003, 220, 1434, 956), .topLeft),
        ],
        raise: []),
    "ultrawide one hull and Finder": Golden(
        targets: [
            T(0, .middle, R(281, 220, 1434, 956), .topLeft),
            T(1, .middle, R(2394.4, 147, 900, 600), .topRight),
        ],
        raise: [RG(.middle, [0, 1])]),
    "ultrawide three hulls": Golden(
        targets: [
            T(2, .middle, R(460, 360, 1075, 709), .bottomLeft),
            T(1, .middle, R(460, 328, 1075, 709), .topLeft),
            T(5, .middle, R(1413, 544, 435, 308), .bottomRight),
            T(3, .middle, R(852, 173, 900, 600), .topRight),
            T(0, .middle, R(1905, 328, 1075, 717), .topLeft),
            T(4, .middle, R(2762, 174, 435, 307), .topRight),
            T(6, .middle, R(2858, 532, 435, 307), .bottomRight),
        ],
        raise: [RG(.middle, [5, 3, 2, 1, 4, 6, 0])]),
    "ultrawide two hulls": Golden(
        targets: [
            T(1, .middle, R(460, 340, 1075, 717), .topLeft),
            T(5, .middle, R(1414, 544, 435, 307), .bottomRight),
            T(2, .middle, R(853, 186, 900, 600), .topRight),
            T(0, .middle, R(1905, 340, 1075, 717), .topLeft),
            T(4, .middle, R(2762, 186, 435, 307), .topRight),
            T(6, .middle, R(2858, 544, 435, 307), .bottomRight),
            T(3, .middle, R(2762, 903, 435, 307), .bottomRight),
        ],
        raise: [RG(.middle, [5, 2, 1, 4, 6, 3, 0])]),
    "ultrawide two hulls alone": Golden(
        targets: [
            T(0, .middle, R(281, 220, 1434, 956), .topLeft),
            T(1, .middle, R(1725, 220, 1434, 956), .topLeft),
        ],
        raise: [RG(.middle, [0, 1])]),
    "ultrawide two hulls, Word in front": Golden(
        targets: [
            T(1, .middle, R(460, 340, 1075, 717), .topLeft),
            T(2, .middle, R(949, 398, 900, 600), .bottomRight),
            T(4, .middle, R(1318, 186, 435, 307), .topRight),
            T(0, .middle, R(1905, 340, 1075, 717), .topLeft),
            T(6, .middle, R(2762, 903, 435, 307), .bottomRight),
            T(3, .middle, R(2762, 186, 435, 307), .topRight),
            T(5, .middle, R(2858, 544, 435, 307), .bottomRight),
        ],
        raise: [RG(.middle, [2, 4, 1, 6, 3, 5, 0])]),
    "ultrawide two hulls, none is T3": Golden(
        targets: [
            T(1, .middle, R(460, 340, 1075, 717), .topLeft),
            T(5, .middle, R(1414, 544, 435, 307), .bottomRight),
            T(2, .middle, R(853, 186, 900, 600), .topRight),
            T(0, .middle, R(1905, 340, 1075, 717), .topLeft),
            T(4, .middle, R(2762, 186, 435, 307), .topRight),
            T(6, .middle, R(2858, 544, 435, 307), .bottomRight),
            T(3, .middle, R(2762, 903, 435, 307), .bottomRight),
        ],
        raise: [RG(.middle, [5, 2, 1, 4, 6, 3, 0])]),
    ]
}
