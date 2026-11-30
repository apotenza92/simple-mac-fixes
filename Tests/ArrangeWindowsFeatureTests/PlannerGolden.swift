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
// owner's request): top right, right, bottom right, bottom left, left, top left.

/// A rectangle, as x, y, width and height.
func R(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat) -> CGRect {
    CGRect(x: x, y: y, width: width, height: height)
}

/// A target: the window's id, its region, the frame from the layout, the frame after the cut
/// for the chat windows, and the corner that stays free.
struct T {
    let id: Int
    let region: LegacyRegion
    let frame: CGRect
    let trimmed: CGRect
    let corner: WindowLayout.Corner

    init(_ id: Int, _ region: LegacyRegion, _ frame: CGRect, _ trimmed: CGRect, _ corner: WindowLayout.Corner) {
        self.id = id
        self.region = region
        self.frame = frame
        self.trimmed = trimmed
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
    let protected: [CGRect]
    let raise: [RG]
}

enum PlannerGolden {
    static let plans: [String: Golden] = [
    "Finder is never the hull 1470x923": Golden(
        targets: [
            T(2, .middle, R(255, 195, 960, 600), R(255, 195, 960, 600), .topLeft),
            T(0, .middle, R(561, 72, 900, 600), R(561, 72, 900, 600), .bottomRight),
            T(1, .middle, R(465, 88, 900, 600), R(465, 88, 900, 600), .topRight),
        ],
        protected: [],
        raise: [RG(.middle, [0, 1, 2])]),
    "Finder is never the hull 2560x1336": Golden(
        targets: [
            T(1, .middle, R(560, 268, 1440, 860), R(560, 268, 1440, 860), .topLeft),
            T(0, .middle, R(1455, 378, 900, 600), R(1455, 378, 900, 600), .bottomRight),
            T(2, .middle, R(1447, 100, 790, 559), R(1447, 100, 790, 559), .topRight),
        ],
        protected: [],
        raise: [RG(.middle, [0, 2, 1])]),
    "chat in order 1470": Golden(
        targets: [
            T(0, .bottomRight, R(658, 448, 660, 500), R(658, 448, 660, 500), .bottomRight),
            T(1, .bottomRight, R(641, 416, 725, 500), R(641, 416, 725, 500), .bottomRight),
            T(2, .bottomRight, R(614, 351, 800, 533), R(614, 351, 800, 533), .bottomRight),
            T(3, .bottomRight, R(662, 319, 800, 533), R(662, 319, 800, 533), .bottomRight),
        ],
        protected: [R(1270, 916, 48, 32), R(1318, 884, 48, 32), R(1366, 852, 48, 32), R(1414, 820, 48, 32)],
        raise: []),
    "chat in order 2560": Golden(
        targets: [
            T(0, .bottomRight, R(1640, 757, 768, 601), R(1640, 757, 768, 601), .bottomRight),
            T(1, .bottomRight, R(1688, 725, 768, 601), R(1688, 725, 768, 601), .bottomRight),
            T(2, .bottomRight, R(1704, 693, 800, 601), R(1704, 693, 800, 601), .bottomRight),
            T(3, .bottomRight, R(1752, 661, 800, 601), R(1752, 661, 800, 601), .bottomRight),
        ],
        protected: [R(2360, 1326, 48, 32), R(2408, 1294, 48, 32), R(2456, 1262, 48, 32), R(2504, 1230, 48, 32)],
        raise: []),
    "chat in reach of the others 2560x1336": Golden(
        targets: [
            T(3, .topLeft, R(56, 38, 1741, 1136), R(56, 38, 1741, 1136), .topLeft),
            T(4, .topLeft, R(8, 70, 1741, 1136), R(8, 70, 1741, 1136), .topLeft),
            T(5, .topRight, R(1400, 38, 1152, 775), R(1400, 38, 1152, 775), .topRight),
            T(6, .bottomLeft, R(8, 556, 1152, 802), R(8, 556, 1152, 802), .bottomLeft),
            T(0, .bottomRight, R(1688, 757, 768, 601), R(1688, 757, 768, 601), .bottomRight),
            T(1, .bottomRight, R(1704, 725, 800, 601), R(1704, 725, 800, 601), .bottomRight),
            T(2, .bottomRight, R(1752, 693, 800, 601), R(1752, 693, 800, 601), .bottomRight),
            T(8, .middle, R(571, 226, 1417, 944), R(571, 226, 1417, 944), .topLeft),
            T(7, .middle, R(1479, 391, 900, 614), R(1479, 391, 900, 614), .bottomRight),
            T(9, .middle, R(1381, 41, 868, 614), R(1381, 41, 868, 614), .topRight),
        ],
        protected: [R(2408, 1326, 48, 32), R(2456, 1294, 48, 32), R(2504, 1262, 48, 32)],
        raise: []),
    "chat out of order 1470": Golden(
        targets: [
            T(0, .bottomRight, R(614, 319, 800, 533), R(614, 319, 800, 533), .bottomRight),
            T(1, .bottomRight, R(566, 351, 800, 533), R(566, 351, 800, 533), .bottomRight),
            T(2, .bottomRight, R(593, 416, 725, 500), R(593, 416, 725, 500), .bottomRight),
            T(3, .bottomRight, R(610, 448, 660, 500), R(610, 448, 660, 500), .bottomRight),
            T(4, .bottomRight, R(802, 320, 660, 500), R(802, 320, 660, 500), .bottomRight),
        ],
        protected: [R(1366, 820, 48, 32), R(1318, 852, 48, 32), R(1270, 884, 48, 32), R(1222, 916, 48, 32), R(1414, 788, 48, 32)],
        raise: [RG(.bottomRight, [4, 0, 1, 2, 3])]),
    "chat out of order 2560": Golden(
        targets: [
            T(0, .bottomRight, R(1704, 661, 800, 601), R(1704, 661, 800, 601), .bottomRight),
            T(1, .bottomRight, R(1656, 693, 800, 601), R(1656, 693, 800, 601), .bottomRight),
            T(2, .bottomRight, R(1640, 725, 768, 601), R(1640, 725, 768, 601), .bottomRight),
            T(3, .bottomRight, R(1592, 757, 768, 601), R(1592, 757, 768, 601), .bottomRight),
            T(4, .bottomRight, R(1784, 629, 768, 601), R(1784, 629, 768, 601), .bottomRight),
        ],
        protected: [R(2456, 1230, 48, 32), R(2408, 1262, 48, 32), R(2360, 1294, 48, 32), R(2312, 1326, 48, 32), R(2504, 1198, 48, 32)],
        raise: [RG(.bottomRight, [4, 0, 1, 2, 3])]),
    "chat reversed 1470": Golden(
        targets: [
            T(0, .bottomRight, R(662, 319, 800, 533), R(662, 319, 800, 533), .bottomRight),
            T(1, .bottomRight, R(614, 351, 800, 533), R(614, 351, 800, 533), .bottomRight),
            T(2, .bottomRight, R(641, 416, 725, 500), R(641, 416, 725, 500), .bottomRight),
            T(3, .bottomRight, R(658, 448, 660, 500), R(658, 448, 660, 500), .bottomRight),
        ],
        protected: [R(1414, 820, 48, 32), R(1366, 852, 48, 32), R(1318, 884, 48, 32), R(1270, 916, 48, 32)],
        raise: [RG(.bottomRight, [0, 1, 2, 3])]),
    "chat reversed 2560": Golden(
        targets: [
            T(0, .bottomRight, R(1752, 661, 800, 601), R(1752, 661, 800, 601), .bottomRight),
            T(1, .bottomRight, R(1704, 693, 800, 601), R(1704, 693, 800, 601), .bottomRight),
            T(2, .bottomRight, R(1688, 725, 768, 601), R(1688, 725, 768, 601), .bottomRight),
            T(3, .bottomRight, R(1640, 757, 768, 601), R(1640, 757, 768, 601), .bottomRight),
        ],
        protected: [R(2504, 1230, 48, 32), R(2456, 1262, 48, 32), R(2408, 1294, 48, 32), R(2360, 1326, 48, 32)],
        raise: [RG(.bottomRight, [0, 1, 2, 3])]),
    "chat some without a place 1470": Golden(
        targets: [
            T(0, .bottomRight, R(802, 384, 660, 500), R(802, 384, 660, 500), .bottomRight),
            T(1, .bottomRight, R(614, 383, 800, 533), R(614, 383, 800, 533), .bottomRight),
            T(3, .bottomRight, R(706, 448, 660, 500), R(706, 448, 660, 500), .bottomRight),
            T(2, .middle, R(267, 198, 936, 594), R(267, 198, 936, 594), .topLeft),
        ],
        protected: [R(1414, 852, 48, 32), R(1366, 884, 48, 32), R(1318, 916, 48, 32)],
        raise: [RG(.bottomRight, [0, 1, 3]), RG(.middle, [2])]),
    "chat some without a place 2560": Golden(
        targets: [
            T(0, .bottomRight, R(1784, 693, 768, 601), R(1784, 693, 768, 601), .bottomRight),
            T(1, .bottomRight, R(1704, 725, 800, 601), R(1704, 725, 800, 601), .bottomRight),
            T(3, .bottomRight, R(1688, 757, 768, 601), R(1688, 757, 768, 601), .bottomRight),
            T(2, .middle, R(560, 268, 1440, 860), R(560, 268, 1440, 860), .topLeft),
        ],
        protected: [R(2504, 1262, 48, 32), R(2456, 1294, 48, 32), R(2408, 1326, 48, 32)],
        raise: [RG(.bottomRight, [0, 1, 3]), RG(.middle, [2])]),
    "every region 1080x1820": Golden(
        targets: [
            T(0, .topLeft, R(32, 33, 1040, 893), R(32, 33, 1040, 893), .topLeft),
            T(1, .topLeft, R(8, 65, 1040, 893), R(8, 65, 1040, 893), .topLeft),
            T(2, .topRight, R(112, 65, 960, 722), R(112, 65, 960, 722), .topRight),
            T(3, .topRight, R(44, 33, 980, 700), R(44, 33, 980, 700), .topRight),
            T(4, .bottomLeft, R(112, 1115, 960, 722), R(112, 1115, 960, 626), .bottomLeft),
            T(5, .bottomLeft, R(43, 1051, 960, 722), R(43, 1051, 960, 722), .bottomLeft),
            T(6, .bottomLeft, R(77, 1181, 749, 624), R(77, 1181, 749, 624), .bottomLeft),
            T(7, .bottomLeft, R(8, 641, 570, 1100), R(8, 641, 570, 1100), .bottomLeft),
            T(8, .bottomRight, R(316, 1287, 660, 550), R(316, 1287, 660, 550), .bottomRight),
            T(9, .bottomRight, R(224, 1138, 800, 667), R(224, 1138, 800, 667), .bottomRight),
            T(10, .bottomRight, R(272, 1106, 800, 667), R(272, 1106, 800, 667), .bottomRight),
            T(16, .middle, R(8, 519, 1064, 800), R(8, 519, 1064, 800), .topLeft),
            T(11, .middle, R(8, 551, 1064, 800), R(8, 551, 1064, 800), .topLeft),
            T(12, .middle, R(172, 840, 900, 600), R(172, 840, 900, 600), .bottomRight),
            T(13, .middle, R(172, 430, 900, 600), R(172, 430, 900, 600), .topRight),
            T(14, .middle, R(8, 1144, 526, 296), R(8, 1144, 526, 296), .bottomLeft),
            T(15, .middle, R(546, 787, 526, 296), R(546, 787, 526, 296), .bottomRight),
        ],
        protected: [R(928, 1805, 48, 32), R(976, 1773, 48, 32), R(1024, 1741, 48, 32)],
        raise: [RG(.bottomLeft, [7, 5, 6, 4]), RG(.middle, [12, 13, 14, 15, 16, 11])]),
    "every region 1280x775": Golden(
        targets: [
            T(0, .topLeft, R(8, 49, 1240, 743), R(8, 49, 1216, 679), .topLeft),
            T(1, .topLeft, R(32, 33, 1240, 743), R(32, 33, 1192, 695), .topLeft),
            T(2, .topRight, R(312, 65, 960, 600), R(312, 65, 960, 600), .topRight),
            T(3, .topRight, R(244, 33, 980, 613), R(244, 33, 980, 613), .topRight),
            T(4, .bottomLeft, R(152, 192, 960, 600), R(152, 192, 960, 600), .bottomLeft),
            T(5, .bottomLeft, R(56, 160, 960, 600), R(56, 160, 960, 600), .bottomLeft),
            T(6, .bottomLeft, R(104, 277, 749, 499), R(104, 277, 749, 499), .bottomLeft),
            T(7, .bottomLeft, R(8, 33, 570, 711), R(8, 33, 570, 711), .bottomLeft),
            T(8, .bottomRight, R(516, 292, 660, 500), R(516, 292, 660, 500), .bottomRight),
            T(9, .bottomRight, R(424, 227, 800, 533), R(424, 227, 800, 533), .bottomRight),
            T(10, .bottomRight, R(472, 195, 800, 533), R(472, 195, 800, 533), .bottomRight),
            T(16, .middle, R(40, 33, 1200, 727), R(40, 33, 1184, 695), .topLeft),
            T(11, .middle, R(40, 65, 1200, 727), R(40, 65, 1184, 663), .topLeft),
            T(12, .middle, R(372, 33, 900, 600), R(372, 33, 900, 600), .topRight),
            T(13, .middle, R(372, 33, 900, 600), R(372, 33, 900, 600), .bottomRight),
            T(14, .middle, R(8, 463, 585, 329), R(8, 463, 585, 329), .bottomLeft),
            T(15, .middle, R(687, 463, 585, 329), R(687, 463, 537, 265), .bottomRight),
        ],
        protected: [R(1128, 760, 48, 32), R(1176, 728, 48, 32), R(1224, 696, 48, 32)],
        raise: [RG(.bottomLeft, [7, 5, 6, 4]), RG(.middle, [12, 13, 14, 15, 16, 11])]),
    "every region 1470x923": Golden(
        targets: [
            T(0, .topLeft, R(8, 73, 1250, 785), R(8, 73, 1250, 785), .topLeft),
            T(1, .topLeft, R(56, 41, 1250, 785), R(56, 41, 1250, 785), .topLeft),
            T(2, .topRight, R(454, 41, 960, 600), R(454, 41, 960, 600), .topRight),
            T(3, .topRight, R(482, 73, 980, 613), R(482, 73, 980, 613), .topRight),
            T(4, .bottomLeft, R(152, 348, 960, 600), R(152, 348, 960, 600), .bottomLeft),
            T(5, .bottomLeft, R(56, 284, 960, 600), R(56, 284, 960, 600), .bottomLeft),
            T(6, .bottomLeft, R(104, 385, 749, 531), R(104, 385, 749, 531), .bottomLeft),
            T(7, .bottomLeft, R(8, 139, 570, 713), R(8, 139, 570, 713), .bottomLeft),
            T(8, .bottomRight, R(706, 448, 660, 500), R(706, 448, 660, 500), .bottomRight),
            T(9, .bottomRight, R(614, 383, 800, 533), R(614, 383, 800, 533), .bottomRight),
            T(10, .bottomRight, R(662, 351, 800, 533), R(662, 351, 800, 533), .bottomRight),
            T(16, .middle, R(135, 79, 1200, 800), R(135, 79, 1200, 800), .topLeft),
            T(11, .middle, R(135, 111, 1200, 800), R(135, 111, 1200, 800), .topLeft),
            T(12, .middle, R(562, 41, 900, 600), R(562, 41, 900, 600), .topRight),
            T(13, .middle, R(562, 59, 900, 600), R(562, 59, 900, 600), .bottomRight),
            T(14, .middle, R(877, 619, 585, 329), R(877, 619, 537, 265), .bottomRight),
            T(15, .middle, R(8, 619, 585, 329), R(8, 619, 585, 329), .bottomLeft),
        ],
        protected: [R(1318, 916, 48, 32), R(1366, 884, 48, 32), R(1414, 852, 48, 32)],
        raise: [RG(.bottomLeft, [7, 5, 6, 4]), RG(.middle, [12, 13, 14, 15, 16, 11])]),
    "every region 1512x944": Golden(
        targets: [
            T(0, .topLeft, R(8, 78, 1250, 802), R(8, 78, 1250, 802), .topLeft),
            T(1, .topLeft, R(56, 46, 1250, 802), R(56, 46, 1250, 802), .topLeft),
            T(2, .topRight, R(496, 46, 960, 600), R(496, 46, 960, 600), .topRight),
            T(3, .topRight, R(524, 78, 980, 613), R(524, 78, 980, 613), .topRight),
            T(4, .bottomLeft, R(152, 374, 960, 600), R(152, 374, 960, 600), .bottomLeft),
            T(5, .bottomLeft, R(56, 310, 960, 600), R(56, 310, 960, 600), .bottomLeft),
            T(6, .bottomLeft, R(104, 399, 749, 543), R(104, 399, 749, 543), .bottomLeft),
            T(7, .bottomLeft, R(8, 165, 570, 713), R(8, 165, 570, 713), .bottomLeft),
            T(8, .bottomRight, R(748, 474, 660, 500), R(748, 474, 660, 500), .bottomRight),
            T(9, .bottomRight, R(656, 409, 800, 533), R(656, 409, 800, 533), .bottomRight),
            T(10, .bottomRight, R(704, 377, 800, 533), R(704, 377, 800, 533), .bottomRight),
            T(16, .middle, R(156, 94, 1200, 800), R(156, 94, 1200, 800), .topLeft),
            T(11, .middle, R(156, 126, 1200, 800), R(156, 126, 1200, 800), .topLeft),
            T(12, .middle, R(604, 46, 900, 600), R(604, 46, 900, 600), .topRight),
            T(13, .middle, R(604, 105, 900, 600), R(604, 105, 900, 600), .bottomRight),
            T(14, .middle, R(919, 584, 585, 390), R(919, 584, 537, 326), .bottomRight),
            T(15, .middle, R(8, 584, 585, 390), R(8, 584, 585, 390), .bottomLeft),
        ],
        protected: [R(1360, 942, 48, 32), R(1408, 910, 48, 32), R(1456, 878, 48, 32)],
        raise: [RG(.bottomLeft, [7, 5, 6, 4]), RG(.middle, [12, 13, 14, 15, 16, 11])]),
    "every region 1920x1001": Golden(
        targets: [
            T(0, .topLeft, R(8, 65, 1304, 851), R(8, 65, 1304, 851), .topLeft),
            T(1, .topLeft, R(56, 33, 1304, 851), R(56, 33, 1304, 851), .topLeft),
            T(2, .topRight, R(952, 65, 960, 601), R(952, 65, 960, 601), .topRight),
            T(3, .topRight, R(884, 33, 980, 613), R(884, 33, 980, 613), .topRight),
            T(4, .bottomLeft, R(152, 417, 960, 601), R(152, 417, 960, 601), .bottomLeft),
            T(5, .bottomLeft, R(56, 353, 960, 601), R(56, 353, 960, 601), .bottomLeft),
            T(6, .bottomLeft, R(104, 411, 863, 575), R(104, 411, 863, 575), .bottomLeft),
            T(7, .bottomLeft, R(8, 171, 570, 751), R(8, 171, 570, 751), .bottomLeft),
            T(8, .bottomRight, R(1156, 518, 660, 500), R(1156, 518, 660, 500), .bottomRight),
            T(9, .bottomRight, R(1064, 453, 800, 533), R(1064, 453, 800, 533), .bottomRight),
            T(10, .bottomRight, R(1112, 421, 800, 533), R(1112, 421, 800, 533), .bottomRight),
            T(16, .middle, R(452, 173, 1016, 673), R(452, 173, 1016, 673), .topLeft),
            T(11, .middle, R(452, 205, 1016, 673), R(452, 205, 1016, 673), .topLeft),
            T(12, .middle, R(860, 154, 900, 600), R(860, 154, 900, 600), .bottomRight),
            T(13, .middle, R(763, 35, 900, 600), R(763, 35, 900, 600), .topRight),
            T(14, .middle, R(1015, 557, 648, 458), R(1015, 557, 648, 458), .bottomRight),
            T(15, .middle, R(257, 557, 648, 458), R(257, 557, 648, 458), .bottomLeft),
        ],
        protected: [R(1768, 986, 48, 32), R(1816, 954, 48, 32), R(1864, 922, 48, 32)],
        raise: [RG(.bottomLeft, [7, 5, 6, 4]), RG(.middle, [12, 13, 14, 15, 16, 11])]),
    "every region 1920x1055 left of zero": Golden(
        targets: [
            T(0, .topLeft, R(-1912, 65, 1306, 897), R(-1912, 65, 1306, 897), .topLeft),
            T(1, .topLeft, R(-1864, 33, 1306, 897), R(-1864, 33, 1306, 897), .topLeft),
            T(2, .topRight, R(-968, 65, 960, 633), R(-968, 65, 960, 633), .topRight),
            T(3, .topRight, R(-1036, 33, 980, 613), R(-1036, 33, 980, 613), .topRight),
            T(4, .bottomLeft, R(-1768, 439, 960, 633), R(-1768, 439, 960, 633), .bottomLeft),
            T(5, .bottomLeft, R(-1864, 375, 960, 633), R(-1864, 375, 960, 633), .bottomLeft),
            T(6, .bottomLeft, R(-1816, 434, 864, 606), R(-1816, 434, 864, 606), .bottomLeft),
            T(7, .bottomLeft, R(-1912, 185, 570, 791), R(-1912, 185, 570, 791), .bottomLeft),
            T(8, .bottomRight, R(-764, 572, 660, 500), R(-764, 572, 660, 500), .bottomRight),
            T(9, .bottomRight, R(-856, 507, 800, 533), R(-856, 507, 800, 533), .bottomRight),
            T(10, .bottomRight, R(-808, 475, 800, 533), R(-808, 475, 800, 533), .bottomRight),
            T(16, .middle, R(-1496, 181, 1072, 711), R(-1496, 181, 1072, 711), .topLeft),
            T(11, .middle, R(-1496, 213, 1072, 711), R(-1496, 213, 1072, 711), .topLeft),
            T(12, .middle, R(-1017, 194, 900, 600), R(-1017, 194, 900, 600), .bottomRight),
            T(13, .middle, R(-1119, 36, 900, 600), R(-1119, 36, 900, 600), .topRight),
            T(14, .middle, R(-902, 586, 683, 483), R(-902, 586, 683, 483), .bottomRight),
            T(15, .middle, R(-1701, 586, 683, 483), R(-1701, 586, 683, 483), .bottomLeft),
        ],
        protected: [R(-152, 1040, 48, 32), R(-104, 1008, 48, 32), R(-56, 976, 48, 32)],
        raise: [RG(.bottomLeft, [7, 5, 6, 4]), RG(.middle, [12, 13, 14, 15, 16, 11])]),
    "every region 2560x1336": Golden(
        targets: [
            T(0, .topLeft, R(8, 70, 1741, 1136), R(8, 70, 1741, 1136), .topLeft),
            T(1, .topLeft, R(56, 38, 1741, 1136), R(56, 38, 1741, 1136), .topLeft),
            T(2, .topRight, R(1352, 70, 1200, 835), R(1352, 70, 1200, 835), .topRight),
            T(3, .topRight, R(1352, 38, 1152, 775), R(1352, 38, 1152, 775), .topRight),
            T(4, .bottomLeft, R(152, 556, 1152, 802), R(152, 556, 1152, 802), .bottomLeft),
            T(5, .bottomLeft, R(56, 492, 1152, 802), R(56, 492, 1152, 802), .bottomLeft),
            T(6, .bottomLeft, R(104, 558, 1152, 768), R(104, 558, 1152, 768), .bottomLeft),
            T(7, .bottomLeft, R(8, 260, 589, 1002), R(8, 260, 589, 1002), .bottomLeft),
            T(8, .bottomRight, R(1688, 757, 768, 601), R(1688, 757, 768, 601), .bottomRight),
            T(9, .bottomRight, R(1704, 725, 800, 601), R(1704, 725, 800, 601), .bottomRight),
            T(10, .bottomRight, R(1752, 693, 800, 601), R(1752, 693, 800, 601), .bottomRight),
            T(16, .middle, R(594, 226, 1371, 912), R(594, 226, 1371, 912), .topLeft),
            T(11, .middle, R(594, 258, 1371, 912), R(594, 258, 1371, 912), .topLeft),
            T(12, .middle, R(1456, 391, 900, 614), R(1456, 391, 900, 614), .bottomRight),
            T(13, .middle, R(1326, 41, 900, 614), R(1326, 41, 900, 614), .topRight),
            T(14, .middle, R(1358, 741, 868, 614), R(1358, 741, 868, 614), .bottomRight),
            T(15, .middle, R(334, 741, 868, 614), R(334, 741, 868, 614), .bottomLeft),
        ],
        protected: [R(2408, 1326, 48, 32), R(2456, 1294, 48, 32), R(2504, 1262, 48, 32)],
        raise: [RG(.bottomLeft, [7, 5, 6, 4]), RG(.middle, [12, 13, 14, 15, 16, 11])]),
    "every region 2560x1336 gap 0": Golden(
        targets: [
            T(0, .topLeft, R(0, 62, 1741, 1136), R(0, 62, 1741, 1136), .topLeft),
            T(1, .topLeft, R(48, 30, 1741, 1136), R(48, 30, 1741, 1136), .topLeft),
            T(2, .topRight, R(1360, 62, 1200, 835), R(1360, 62, 1200, 835), .topRight),
            T(3, .topRight, R(1360, 30, 1152, 775), R(1360, 30, 1152, 775), .topRight),
            T(4, .bottomLeft, R(144, 564, 1152, 802), R(144, 564, 1152, 802), .bottomLeft),
            T(5, .bottomLeft, R(48, 500, 1152, 802), R(48, 500, 1152, 802), .bottomLeft),
            T(6, .bottomLeft, R(96, 566, 1152, 768), R(96, 566, 1152, 768), .bottomLeft),
            T(7, .bottomLeft, R(0, 268, 589, 1002), R(0, 268, 589, 1002), .bottomLeft),
            T(8, .bottomRight, R(1696, 765, 768, 601), R(1696, 765, 768, 601), .bottomRight),
            T(9, .bottomRight, R(1712, 733, 800, 601), R(1712, 733, 800, 601), .bottomRight),
            T(10, .bottomRight, R(1760, 701, 800, 601), R(1760, 701, 800, 601), .bottomRight),
            T(16, .middle, R(586, 220, 1388, 924), R(586, 220, 1388, 924), .topLeft),
            T(11, .middle, R(586, 252, 1388, 924), R(586, 252, 1388, 924), .topLeft),
            T(12, .middle, R(1470, 387, 900, 621), R(1470, 387, 900, 621), .bottomRight),
            T(13, .middle, R(1338, 33, 900, 621), R(1338, 33, 900, 621), .topRight),
            T(14, .middle, R(1359, 741, 879, 621), R(1359, 741, 879, 621), .bottomRight),
            T(15, .middle, R(322, 741, 879, 621), R(322, 741, 879, 621), .bottomLeft),
        ],
        protected: [R(2416, 1334, 48, 32), R(2464, 1302, 48, 32), R(2512, 1270, 48, 32)],
        raise: [RG(.bottomLeft, [7, 5, 6, 4]), RG(.middle, [12, 13, 14, 15, 16, 11])]),
    "every region 2560x1336 gap 32": Golden(
        targets: [
            T(0, .topLeft, R(32, 94, 1741, 1136), R(32, 94, 1741, 1136), .topLeft),
            T(1, .topLeft, R(80, 62, 1741, 1136), R(80, 62, 1741, 1136), .topLeft),
            T(2, .topRight, R(1328, 94, 1200, 835), R(1328, 94, 1200, 835), .topRight),
            T(3, .topRight, R(1328, 62, 1152, 775), R(1328, 62, 1152, 775), .topRight),
            T(4, .bottomLeft, R(176, 532, 1152, 802), R(176, 532, 1152, 802), .bottomLeft),
            T(5, .bottomLeft, R(80, 468, 1152, 802), R(80, 468, 1152, 802), .bottomLeft),
            T(6, .bottomLeft, R(128, 534, 1152, 768), R(128, 534, 1152, 768), .bottomLeft),
            T(7, .bottomLeft, R(32, 236, 589, 1002), R(32, 236, 589, 1002), .bottomLeft),
            T(8, .bottomRight, R(1664, 733, 768, 601), R(1664, 733, 768, 601), .bottomRight),
            T(9, .bottomRight, R(1680, 701, 800, 601), R(1680, 701, 800, 601), .bottomRight),
            T(10, .bottomRight, R(1728, 669, 800, 601), R(1728, 669, 800, 601), .bottomRight),
            T(16, .middle, R(619, 243, 1321, 878), R(619, 243, 1321, 878), .topLeft),
            T(11, .middle, R(619, 275, 1321, 878), R(619, 275, 1321, 878), .topLeft),
            T(12, .middle, R(1416, 393, 900, 600), R(1416, 393, 900, 600), .bottomRight),
            T(13, .middle, R(1291, 65, 900, 600), R(1291, 65, 900, 600), .topRight),
            T(14, .middle, R(1355, 739, 836, 591), R(1355, 739, 836, 591), .bottomRight),
            T(15, .middle, R(368, 739, 836, 591), R(368, 739, 836, 591), .bottomLeft),
        ],
        protected: [R(2384, 1302, 48, 32), R(2432, 1270, 48, 32), R(2480, 1238, 48, 32)],
        raise: [RG(.bottomLeft, [7, 5, 6, 4]), RG(.middle, [12, 13, 14, 15, 16, 11])]),
    "every region 3008x1592": Golden(
        targets: [
            T(0, .topLeft, R(8, 65, 1800, 1286), R(8, 65, 1800, 1286), .topLeft),
            T(1, .topLeft, R(56, 33, 1800, 1286), R(56, 33, 1800, 1286), .topLeft),
            T(2, .topRight, R(1646, 65, 1354, 955), R(1646, 65, 1354, 955), .topRight),
            T(3, .topRight, R(1598, 33, 1354, 923), R(1598, 33, 1354, 923), .topRight),
            T(4, .bottomLeft, R(152, 654, 1354, 955), R(152, 654, 1354, 955), .bottomLeft),
            T(5, .bottomLeft, R(56, 590, 1354, 955), R(56, 590, 1354, 955), .bottomLeft),
            T(6, .bottomLeft, R(104, 662, 1354, 915), R(104, 662, 1354, 915), .bottomLeft),
            T(7, .bottomLeft, R(8, 413, 692, 1100), R(8, 413, 692, 1100), .bottomLeft),
            T(8, .bottomRight, R(2002, 893, 902, 716), R(2002, 893, 902, 716), .bottomRight),
            T(9, .bottomRight, R(2050, 861, 902, 716), R(2050, 861, 902, 716), .bottomRight),
            T(10, .bottomRight, R(2098, 829, 902, 716), R(2098, 829, 902, 716), .bottomRight),
            T(16, .middle, R(682, 257, 1644, 1096), R(682, 257, 1644, 1096), .topLeft),
            T(11, .middle, R(682, 289, 1644, 1096), R(682, 289, 1644, 1096), .topLeft),
            T(12, .middle, R(1756, 454, 1037, 733), R(1756, 454, 1037, 733), .bottomRight),
            T(13, .middle, R(1600, 37, 1037, 733), R(1600, 37, 1037, 733), .topRight),
            T(14, .middle, R(1600, 872, 1037, 733), R(1600, 872, 1037, 733), .bottomRight),
            T(15, .middle, R(370, 872, 1037, 733), R(370, 872, 1037, 733), .bottomLeft),
        ],
        protected: [R(2856, 1577, 48, 32), R(2904, 1545, 48, 32), R(2952, 1513, 48, 32)],
        raise: [RG(.bottomLeft, [7, 5, 6, 4]), RG(.middle, [12, 13, 14, 15, 16, 11])]),
    "every region 3840x2060": Golden(
        targets: [
            T(0, .topLeft, R(8, 65, 1800, 1286), R(8, 65, 1800, 1286), .topLeft),
            T(1, .topLeft, R(56, 33, 1800, 1286), R(56, 33, 1800, 1286), .topLeft),
            T(2, .topRight, R(2332, 65, 1500, 1000), R(2332, 65, 1500, 1000), .topRight),
            T(3, .topRight, R(2284, 33, 1500, 1000), R(2284, 33, 1500, 1000), .topRight),
            T(4, .bottomLeft, R(152, 1077, 1500, 1000), R(152, 1077, 1500, 1000), .bottomLeft),
            T(5, .bottomLeft, R(56, 1013, 1500, 1000), R(56, 1013, 1500, 1000), .bottomLeft),
            T(6, .bottomLeft, R(104, 893, 1728, 1152), R(104, 893, 1728, 1152), .bottomLeft),
            T(7, .bottomLeft, R(8, 881, 700, 1100), R(8, 881, 700, 1100), .bottomLeft),
            T(8, .bottomRight, R(2736, 1277, 1000, 800), R(2736, 1277, 1000, 800), .bottomRight),
            T(9, .bottomRight, R(2784, 1245, 1000, 800), R(2784, 1245, 1000, 800), .bottomRight),
            T(10, .bottomRight, R(2832, 1213, 1000, 800), R(2832, 1213, 1000, 800), .bottomRight),
            T(16, .middle, R(845, 322, 2150, 1434), R(845, 322, 2150, 1434), .topLeft),
            T(11, .middle, R(845, 354, 2150, 1434), R(845, 354, 2150, 1434), .topLeft),
            T(12, .middle, R(2254, 579, 1347, 952), R(2254, 579, 1347, 952), .bottomRight),
            T(13, .middle, R(2052, 36, 1347, 952), R(2052, 36, 1347, 952), .topRight),
            T(14, .middle, R(2052, 1121, 1347, 952), R(2052, 1121, 1347, 952), .bottomRight),
            T(15, .middle, R(441, 1121, 1347, 952), R(441, 1121, 1347, 952), .bottomLeft),
        ],
        protected: [R(3688, 2045, 48, 32), R(3736, 2013, 48, 32), R(3784, 1981, 48, 32)],
        raise: [RG(.bottomLeft, [7, 5, 6, 4]), RG(.middle, [12, 13, 14, 15, 16, 11])]),
    "kept sizes 1470x923": Golden(
        targets: [
            T(3, .topLeft, R(8, 41, 1250, 785), R(8, 41, 1250, 785), .topLeft),
            T(2, .topRight, R(462, 41, 1000, 900), R(462, 41, 952, 875), .topRight),
            T(0, .bottomRight, R(662, 316, 800, 600), R(662, 316, 800, 600), .bottomRight),
            T(1, .bottomRight, R(754, 448, 660, 500), R(754, 448, 660, 500), .bottomRight),
            T(6, .middle, R(8, 41, 1454, 907), R(8, 41, 1358, 907), .topLeft),
            T(4, .middle, R(362, 41, 1100, 760), R(362, 41, 1100, 760), .bottomRight),
            T(5, .middle, R(262, 148, 1200, 800), R(262, 148, 1152, 768), .bottomRight),
            T(7, .middle, R(731, 41, 731, 411), R(731, 41, 731, 411), .topRight),
        ],
        protected: [R(1414, 884, 48, 32), R(1366, 916, 48, 32)],
        raise: [RG(.bottomRight, [0, 1]), RG(.middle, [4, 5, 7, 6])]),
    "kept sizes 2560x1336": Golden(
        targets: [
            T(3, .topLeft, R(8, 38, 1741, 1136), R(8, 38, 1741, 1136), .topLeft),
            T(2, .topRight, R(1552, 38, 1000, 900), R(1552, 38, 1000, 900), .topRight),
            T(0, .bottomRight, R(1752, 726, 800, 600), R(1752, 726, 800, 600), .bottomRight),
            T(1, .bottomRight, R(1736, 757, 768, 601), R(1736, 757, 768, 601), .bottomRight),
            T(6, .middle, R(571, 226, 1417, 944), R(571, 226, 1417, 944), .topLeft),
            T(4, .middle, R(1149, 41, 1100, 760), R(1149, 41, 1100, 760), .topRight),
            T(5, .middle, R(1179, 205, 1200, 800), R(1179, 205, 1200, 800), .bottomRight),
            T(7, .middle, R(1381, 741, 868, 614), R(1381, 741, 868, 614), .bottomRight),
        ],
        protected: [R(2504, 1294, 48, 32), R(2456, 1326, 48, 32)],
        raise: [RG(.bottomRight, [0, 1]), RG(.middle, [4, 5, 7, 6])]),
    "kept sizes ultrawide": Golden(
        targets: [
            T(1, .middle, R(451, 334, 1092, 728), R(451, 334, 1092, 728), .topLeft),
            T(5, .middle, R(1176, 461, 669, 473), R(1176, 461, 669, 473), .bottomRight),
            T(3, .middle, R(444, 192, 1300, 900), R(444, 192, 1300, 900), .topRight),
            T(0, .middle, R(1880, 334, 1125, 750), R(1880, 334, 1125, 750), .topLeft),
            T(4, .middle, R(2522, 188, 689, 487), R(2522, 188, 689, 487), .topRight),
            T(2, .middle, R(2194.4, 192, 1100, 760), R(2194.4, 192, 1100, 760), .bottomRight),
        ],
        protected: [],
        raise: [RG(.middle, [5, 3, 1, 4, 2, 0])]),
    "middle developer tools are a hull 2560x1336": Golden(
        targets: [
            T(0, .middle, R(571, 226, 1417, 944), R(571, 226, 1417, 944), .topLeft),
            T(1, .middle, R(1479, 391, 900, 614), R(1479, 391, 900, 614), .bottomRight),
            T(2, .middle, R(1381, 41, 868, 614), R(1381, 41, 868, 614), .topRight),
        ],
        protected: [],
        raise: [RG(.middle, [1, 2, 0])]),
    "middle no hull 1470x923": Golden(
        targets: [
            T(4, .middle, R(267, 198, 936, 594), R(267, 198, 936, 594), .topLeft),
            T(0, .middle, R(561, 86, 900, 600), R(561, 86, 900, 600), .bottomRight),
            T(1, .middle, R(823, 523, 542, 383), R(823, 523, 542, 383), .bottomRight),
            T(2, .middle, R(104, 523, 542, 383), R(104, 523, 542, 383), .bottomLeft),
            T(3, .middle, R(823, 82, 542, 383), R(823, 82, 542, 383), .topRight),
        ],
        protected: [],
        raise: [RG(.middle, [0, 1, 2, 3, 4])]),
    "middle no hull 2560x1336": Golden(
        targets: [
            T(4, .middle, R(560, 268, 1440, 860), R(560, 268, 1440, 860), .topLeft),
            T(0, .middle, R(1455, 378, 900, 600), R(1455, 378, 900, 600), .bottomRight),
            T(1, .middle, R(1447, 737, 790, 559), R(1447, 737, 790, 559), .bottomRight),
            T(2, .middle, R(1447, 100, 790, 559), R(1447, 100, 790, 559), .topRight),
            T(3, .middle, R(323, 737, 790, 559), R(323, 737, 790, 559), .bottomLeft),
        ],
        protected: [],
        raise: [RG(.middle, [0, 1, 2, 3, 4])]),
    "middle no hull, one window 2560x1336": Golden(
        targets: [
            T(0, .middle, R(560, 268, 1440, 860), R(560, 268, 1440, 860), .topLeft),
        ],
        protected: [],
        raise: []),
    "middle no hull, only Finder 2560x1336": Golden(
        targets: [
            T(0, .middle, R(1472, 394, 1080, 607), R(1472, 394, 1080, 607), .bottomRight),
            T(1, .middle, R(1355, 38, 1080, 607), R(1355, 38, 1080, 607), .topRight),
        ],
        protected: [],
        raise: [RG(.middle, [0, 1])]),
    "middle one hull 1470x923": Golden(
        targets: [
            T(0, .middle, R(135, 95, 1200, 800), R(135, 95, 1200, 800), .topLeft),
            T(1, .middle, R(562, 348, 900, 600), R(562, 348, 900, 600), .bottomRight),
            T(2, .middle, R(8, 619, 585, 329), R(8, 619, 585, 329), .bottomLeft),
            T(3, .middle, R(877, 41, 585, 329), R(877, 41, 585, 329), .topRight),
            T(4, .middle, R(877, 330, 585, 329), R(877, 330, 585, 329), .bottomRight),
            T(5, .middle, R(8, 330, 585, 329), R(8, 330, 585, 329), .bottomLeft),
        ],
        protected: [],
        raise: [RG(.middle, [1, 2, 3, 4, 5, 0])]),
    "middle one hull 2560x1336": Golden(
        targets: [
            T(0, .middle, R(571, 226, 1417, 944), R(571, 226, 1417, 944), .topLeft),
            T(1, .middle, R(1479, 391, 900, 614), R(1479, 391, 900, 614), .bottomRight),
            T(2, .middle, R(1381, 741, 868, 614), R(1381, 741, 868, 614), .bottomRight),
            T(3, .middle, R(1381, 41, 868, 614), R(1381, 41, 868, 614), .topRight),
            T(4, .middle, R(311, 741, 868, 614), R(311, 741, 868, 614), .bottomLeft),
            T(5, .middle, R(180, 391, 868, 614), R(180, 391, 868, 614), .bottomLeft),
        ],
        protected: [],
        raise: [RG(.middle, [1, 2, 3, 4, 5, 0])]),
    "middle one hull alone 2560x1336": Golden(
        targets: [
            T(0, .middle, R(563, 220, 1434, 956), R(563, 220, 1434, 956), .topLeft),
        ],
        protected: [],
        raise: []),
    "middle one hull, many round it 2560x1336": Golden(
        targets: [
            T(0, .middle, R(604, 247, 1352, 901), R(604, 247, 1352, 901), .topLeft),
            T(1, .middle, R(1524, 422, 900, 600), R(1524, 422, 900, 600), .bottomRight),
            T(2, .middle, R(1352, 756, 900, 600), R(1352, 756, 900, 600), .bottomRight),
            T(3, .middle, R(1376, 739, 828, 585), R(1376, 739, 828, 585), .bottomRight),
            T(4, .middle, R(355, 739, 828, 585), R(355, 739, 828, 585), .bottomLeft),
            T(5, .middle, R(183, 405, 828, 585), R(183, 405, 828, 585), .bottomLeft),
            T(6, .middle, R(1548, 405, 828, 585), R(1548, 405, 828, 585), .bottomRight),
            T(7, .middle, R(355, 71, 828, 585), R(355, 71, 828, 585), .topLeft),
            T(8, .middle, R(1424, 39, 828, 585), R(1424, 39, 828, 585), .topRight),
            T(9, .middle, R(1376, 71, 828, 585), R(1376, 71, 828, 585), .topRight),
        ],
        protected: [],
        raise: [RG(.middle, [1, 2, 3, 4, 5, 6, 7, 8, 9, 0])]),
    "middle three hulls 2560x1336": Golden(
        targets: [
            T(2, .middle, R(615, 225, 1330, 882), R(615, 225, 1330, 882), .topLeft),
            T(1, .middle, R(615, 257, 1330, 882), R(615, 257, 1330, 882), .topLeft),
            T(0, .middle, R(615, 289, 1330, 882), R(615, 289, 1330, 882), .topLeft),
            T(3, .middle, R(1304, 743, 900, 611), R(1304, 743, 900, 611), .bottomRight),
            T(4, .middle, R(1340, 41, 864, 611), R(1340, 41, 864, 611), .topRight),
            T(5, .middle, R(1470, 392, 864, 611), R(1470, 392, 864, 611), .bottomRight),
        ],
        protected: [],
        raise: [RG(.middle, [3, 4, 5, 2, 1, 0])]),
    "middle two hulls 1470x923": Golden(
        targets: [
            T(1, .middle, R(135, 79, 1200, 800), R(135, 79, 1200, 800), .topLeft),
            T(0, .middle, R(135, 111, 1200, 800), R(135, 111, 1200, 800), .topLeft),
            T(2, .middle, R(562, 348, 900, 600), R(562, 348, 900, 600), .bottomRight),
            T(3, .middle, R(877, 41, 585, 329), R(877, 41, 585, 329), .topRight),
            T(4, .middle, R(877, 330, 585, 329), R(877, 330, 585, 329), .bottomRight),
            T(5, .middle, R(8, 619, 585, 329), R(8, 619, 585, 329), .bottomLeft),
        ],
        protected: [],
        raise: [RG(.middle, [2, 3, 4, 5, 1, 0])]),
    "middle two hulls 2560x1336": Golden(
        targets: [
            T(1, .middle, R(594, 226, 1371, 912), R(594, 226, 1371, 912), .topLeft),
            T(0, .middle, R(594, 258, 1371, 912), R(594, 258, 1371, 912), .topLeft),
            T(2, .middle, R(1456, 391, 900, 614), R(1456, 391, 900, 614), .bottomRight),
            T(3, .middle, R(1358, 741, 868, 614), R(1358, 741, 868, 614), .bottomRight),
            T(4, .middle, R(1358, 41, 868, 614), R(1358, 41, 868, 614), .topRight),
            T(5, .middle, R(334, 741, 868, 614), R(334, 741, 868, 614), .bottomLeft),
        ],
        protected: [],
        raise: [RG(.middle, [2, 3, 4, 5, 1, 0])]),
    "middle two hulls alone 2560x1336": Golden(
        targets: [
            T(1, .middle, R(563, 204, 1434, 956), R(563, 204, 1434, 956), .topLeft),
            T(0, .middle, R(563, 236, 1434, 956), R(563, 236, 1434, 956), .topLeft),
        ],
        protected: [],
        raise: []),
    "nothing": Golden(
        targets: [
        ],
        protected: [],
        raise: []),
    "organise in order 1470": Golden(
        targets: [
            T(0, .bottomLeft, R(152, 348, 960, 600), R(152, 348, 960, 600), .bottomLeft),
            T(1, .bottomLeft, R(104, 385, 749, 531), R(104, 385, 749, 531), .bottomLeft),
            T(2, .bottomLeft, R(56, 284, 960, 600), R(56, 284, 960, 600), .bottomLeft),
            T(3, .bottomLeft, R(8, 139, 570, 713), R(8, 139, 570, 713), .bottomLeft),
        ],
        protected: [],
        raise: []),
    "organise in order 2560": Golden(
        targets: [
            T(0, .bottomLeft, R(152, 556, 1152, 802), R(152, 556, 1152, 802), .bottomLeft),
            T(1, .bottomLeft, R(104, 558, 1152, 768), R(104, 558, 1152, 768), .bottomLeft),
            T(2, .bottomLeft, R(56, 492, 1152, 802), R(56, 492, 1152, 802), .bottomLeft),
            T(3, .bottomLeft, R(8, 260, 589, 1002), R(8, 260, 589, 1002), .bottomLeft),
        ],
        protected: [],
        raise: []),
    "organise out of order 1470": Golden(
        targets: [
            T(0, .bottomLeft, R(56, 139, 570, 713), R(56, 139, 570, 713), .bottomLeft),
            T(1, .bottomLeft, R(104, 284, 960, 600), R(104, 284, 960, 600), .bottomLeft),
            T(2, .bottomLeft, R(152, 385, 749, 531), R(152, 385, 749, 531), .bottomLeft),
            T(3, .bottomLeft, R(200, 348, 960, 600), R(200, 348, 960, 600), .bottomLeft),
            T(4, .bottomLeft, R(8, 128, 480, 692), R(8, 128, 480, 692), .bottomLeft),
        ],
        protected: [],
        raise: [RG(.bottomLeft, [4, 0, 1, 2, 3])]),
    "organise out of order 2560": Golden(
        targets: [
            T(0, .bottomLeft, R(56, 260, 589, 1002), R(56, 260, 589, 1002), .bottomLeft),
            T(1, .bottomLeft, R(104, 492, 1152, 802), R(104, 492, 1152, 802), .bottomLeft),
            T(2, .bottomLeft, R(152, 558, 1152, 768), R(152, 558, 1152, 768), .bottomLeft),
            T(3, .bottomLeft, R(200, 556, 1152, 802), R(200, 556, 1152, 802), .bottomLeft),
            T(4, .bottomLeft, R(8, 228, 589, 1002), R(8, 228, 589, 1002), .bottomLeft),
        ],
        protected: [],
        raise: [RG(.bottomLeft, [4, 0, 1, 2, 3])]),
    "ultrawide every region": Golden(
        targets: [
            T(0, .topLeft, R(8, 70, 1741, 1136), R(8, 70, 1741, 1136), .topLeft),
            T(1, .topLeft, R(56, 38, 1741, 1136), R(56, 38, 1741, 1136), .topLeft),
            T(2, .topRight, R(2232, 70, 1200, 835), R(2232, 70, 1200, 835), .topRight),
            T(3, .topRight, R(2232, 38, 1152, 775), R(2232, 38, 1152, 775), .topRight),
            T(4, .bottomLeft, R(152, 556, 1152, 802), R(152, 556, 1152, 802), .bottomLeft),
            T(5, .bottomLeft, R(56, 492, 1152, 802), R(56, 492, 1152, 802), .bottomLeft),
            T(6, .bottomLeft, R(104, 558, 1152, 768), R(104, 558, 1152, 768), .bottomLeft),
            T(7, .bottomLeft, R(8, 260, 589, 1002), R(8, 260, 589, 1002), .bottomLeft),
            T(8, .bottomRight, R(2568, 757, 768, 601), R(2568, 757, 768, 601), .bottomRight),
            T(9, .bottomRight, R(2584, 725, 800, 601), R(2584, 725, 800, 601), .bottomRight),
            T(10, .bottomRight, R(2632, 693, 800, 601), R(2632, 693, 800, 601), .bottomRight),
            T(16, .middle, R(451, 334, 1092, 728), R(451, 334, 1092, 728), .topLeft),
            T(13, .middle, R(844, 192, 900, 600), R(844, 192, 900, 600), .topRight),
            T(15, .middle, R(1176, 461, 669, 473), R(1176, 461, 669, 473), .bottomRight),
            T(11, .middle, R(1896, 334, 1092, 728), R(1896, 334, 1092, 728), .topLeft),
            T(12, .middle, R(2289, 192, 900, 600), R(2289, 192, 900, 600), .topRight),
            T(14, .middle, R(2620, 461, 669, 473), R(2620, 461, 669, 473), .bottomRight),
        ],
        protected: [R(3288, 1326, 48, 32), R(3336, 1294, 48, 32), R(3384, 1262, 48, 32)],
        raise: [RG(.bottomLeft, [7, 5, 6, 4]), RG(.middle, [13, 15, 16, 12, 14, 11])]),
    "ultrawide no hull": Golden(
        targets: [
            T(4, .middle, R(1000, 268, 1440, 860), R(1000, 268, 1440, 860), .topLeft),
            T(0, .middle, R(1895, 378, 900, 600), R(1895, 378, 900, 600), .bottomRight),
            T(1, .middle, R(1887, 737, 790, 559), R(1887, 737, 790, 559), .bottomRight),
            T(2, .middle, R(1887, 100, 790, 559), R(1887, 100, 790, 559), .topRight),
            T(3, .middle, R(763, 737, 790, 559), R(763, 737, 790, 559), .bottomLeft),
        ],
        protected: [],
        raise: [RG(.middle, [0, 1, 2, 3, 4])]),
    "ultrawide one hull": Golden(
        targets: [
            T(0, .middle, R(281, 220, 1434, 956), R(281, 220, 1434, 956), .topLeft),
            T(4, .middle, R(1875, 359, 1134, 677), R(1875, 359, 1134, 677), .topLeft),
            T(5, .middle, R(2670, 478, 622, 440), R(2670, 478, 622, 440), .bottomRight),
            T(1, .middle, R(2296, 568, 900, 600), R(2296, 568, 900, 600), .bottomRight),
            T(2, .middle, R(2574, 227, 622, 440), R(2574, 227, 622, 440), .topRight),
            T(3, .middle, R(1688, 728, 622, 440), R(1688, 728, 622, 440), .bottomLeft),
        ],
        protected: [],
        raise: [RG(.middle, [0, 5, 1, 2, 3, 4])]),
    "ultrawide one hull alone": Golden(
        targets: [
            T(0, .middle, R(1003, 220, 1434, 956), R(1003, 220, 1434, 956), .topLeft),
        ],
        protected: [],
        raise: []),
    "ultrawide one hull and Finder": Golden(
        targets: [
            T(0, .middle, R(281, 220, 1434, 956), R(281, 220, 1434, 956), .topLeft),
            T(1, .middle, R(2214.4, 38, 1080, 607), R(2214.4, 38, 1080, 607), .topRight),
        ],
        protected: [],
        raise: [RG(.middle, [0, 1])]),
    "ultrawide three hulls": Golden(
        targets: [
            T(2, .middle, R(458, 326, 1079, 712), R(458, 326, 1079, 712), .topLeft),
            T(1, .middle, R(458, 358, 1079, 712), R(458, 358, 1079, 712), .topLeft),
            T(5, .middle, R(1161, 456, 683, 483), R(1161, 456, 683, 483), .bottomRight),
            T(3, .middle, R(842, 181, 900, 600), R(842, 181, 900, 600), .topRight),
            T(0, .middle, R(1896, 326, 1092, 728), R(1896, 326, 1092, 728), .topLeft),
            T(4, .middle, R(2520, 184, 669, 473), R(2520, 184, 669, 473), .topRight),
            T(6, .middle, R(2620, 453, 669, 473), R(2620, 453, 669, 473), .bottomRight),
        ],
        protected: [],
        raise: [RG(.middle, [5, 3, 2, 1, 4, 6, 0])]),
    "ultrawide two hulls": Golden(
        targets: [
            T(1, .middle, R(451, 334, 1092, 728), R(451, 334, 1092, 728), .topLeft),
            T(5, .middle, R(1176, 461, 669, 473), R(1176, 461, 669, 473), .bottomRight),
            T(2, .middle, R(844, 192, 900, 600), R(844, 192, 900, 600), .topRight),
            T(0, .middle, R(1896, 334, 1092, 728), R(1896, 334, 1092, 728), .topLeft),
            T(4, .middle, R(2520, 192, 669, 473), R(2520, 192, 669, 473), .topRight),
            T(6, .middle, R(2620, 461, 669, 473), R(2620, 461, 669, 473), .bottomRight),
            T(3, .middle, R(2520, 731, 669, 473), R(2520, 731, 669, 473), .bottomRight),
        ],
        protected: [],
        raise: [RG(.middle, [5, 2, 1, 4, 6, 3, 0])]),
    "ultrawide two hulls alone": Golden(
        targets: [
            T(0, .middle, R(281, 220, 1434, 956), R(281, 220, 1434, 956), .topLeft),
            T(1, .middle, R(1725, 220, 1434, 956), R(1725, 220, 1434, 956), .topLeft),
        ],
        protected: [],
        raise: [RG(.middle, [0, 1])]),
    "ultrawide two hulls, Word in front": Golden(
        targets: [
            T(1, .middle, R(451, 334, 1092, 728), R(451, 334, 1092, 728), .topLeft),
            T(2, .middle, R(945, 334, 900, 600), R(945, 334, 900, 600), .bottomRight),
            T(4, .middle, R(1075, 192, 669, 473), R(1075, 192, 669, 473), .topRight),
            T(0, .middle, R(1896, 334, 1092, 728), R(1896, 334, 1092, 728), .topLeft),
            T(6, .middle, R(2520, 731, 669, 473), R(2520, 731, 669, 473), .bottomRight),
            T(3, .middle, R(2520, 192, 669, 473), R(2520, 192, 669, 473), .topRight),
            T(5, .middle, R(2620, 461, 669, 473), R(2620, 461, 669, 473), .bottomRight),
        ],
        protected: [],
        raise: [RG(.middle, [2, 4, 1, 6, 3, 5, 0])]),
    "ultrawide two hulls, none is T3": Golden(
        targets: [
            T(1, .middle, R(451, 334, 1092, 728), R(451, 334, 1092, 728), .topLeft),
            T(5, .middle, R(1176, 461, 669, 473), R(1176, 461, 669, 473), .bottomRight),
            T(2, .middle, R(844, 192, 900, 600), R(844, 192, 900, 600), .topRight),
            T(0, .middle, R(1896, 334, 1092, 728), R(1896, 334, 1092, 728), .topLeft),
            T(4, .middle, R(2520, 192, 669, 473), R(2520, 192, 669, 473), .topRight),
            T(6, .middle, R(2620, 461, 669, 473), R(2620, 461, 669, 473), .bottomRight),
            T(3, .middle, R(2520, 731, 669, 473), R(2520, 731, 669, 473), .bottomRight),
        ],
        protected: [],
        raise: [RG(.middle, [5, 2, 1, 4, 6, 3, 0])]),
    "both Messenger builds in order 2560": Golden(
        targets: [
            T(0, .bottomRight, R(1640, 757, 768, 601), R(1640, 757, 768, 601), .bottomRight),
            T(1, .bottomRight, R(1688, 725, 768, 601), R(1688, 725, 768, 601), .bottomRight),
            T(2, .bottomRight, R(1736, 693, 768, 601), R(1736, 693, 768, 601), .bottomRight),
            T(3, .bottomRight, R(1752, 661, 800, 601), R(1752, 661, 800, 601), .bottomRight),
        ],
        protected: [R(2360, 1326, 48, 32), R(2408, 1294, 48, 32), R(2456, 1262, 48, 32), R(2504, 1230, 48, 32)],
        raise: []),
    "both Messenger builds in order 1470": Golden(
        targets: [
            T(0, .bottomRight, R(658, 448, 660, 500), R(658, 448, 660, 500), .bottomRight),
            T(1, .bottomRight, R(706, 416, 660, 500), R(706, 416, 660, 500), .bottomRight),
            T(2, .bottomRight, R(689, 384, 725, 500), R(689, 384, 725, 500), .bottomRight),
            T(3, .bottomRight, R(662, 319, 800, 533), R(662, 319, 800, 533), .bottomRight),
        ],
        protected: [R(1270, 916, 48, 32), R(1318, 884, 48, 32), R(1366, 852, 48, 32), R(1414, 820, 48, 32)],
        raise: []),
    "both Messenger builds out of order 2560": Golden(
        targets: [
            T(0, .bottomRight, R(1640, 757, 768, 601), R(1640, 757, 768, 601), .bottomRight),
            T(1, .bottomRight, R(1688, 725, 768, 601), R(1688, 725, 768, 601), .bottomRight),
            T(2, .bottomRight, R(1736, 693, 768, 601), R(1736, 693, 768, 601), .bottomRight),
            T(3, .bottomRight, R(1752, 661, 800, 601), R(1752, 661, 800, 601), .bottomRight),
        ],
        protected: [R(2360, 1326, 48, 32), R(2408, 1294, 48, 32), R(2456, 1262, 48, 32), R(2504, 1230, 48, 32)],
        raise: [RG(.bottomRight, [3, 2, 1, 0])]),
    "both Messenger builds out of order 1470": Golden(
        targets: [
            T(0, .bottomRight, R(658, 448, 660, 500), R(658, 448, 660, 500), .bottomRight),
            T(1, .bottomRight, R(706, 416, 660, 500), R(706, 416, 660, 500), .bottomRight),
            T(2, .bottomRight, R(689, 384, 725, 500), R(689, 384, 725, 500), .bottomRight),
            T(3, .bottomRight, R(662, 319, 800, 533), R(662, 319, 800, 533), .bottomRight),
        ],
        protected: [R(1270, 916, 48, 32), R(1318, 884, 48, 32), R(1366, 852, 48, 32), R(1414, 820, 48, 32)],
        raise: [RG(.bottomRight, [3, 2, 1, 0])]),
    "corners only 2560": Golden(
        targets: [
            T(4, .topLeft, R(8, 38, 1741, 1136), R(8, 38, 1741, 1136), .topLeft),
            T(5, .topRight, R(1352, 38, 1200, 835), R(1352, 38, 1200, 835), .topRight),
            T(0, .bottomLeft, R(56, 556, 1152, 802), R(56, 556, 1152, 802), .bottomLeft),
            T(1, .bottomLeft, R(8, 524, 1152, 802), R(8, 524, 1152, 802), .bottomLeft),
            T(2, .bottomRight, R(1736, 757, 768, 601), R(1736, 757, 768, 601), .bottomRight),
            T(3, .bottomRight, R(1752, 725, 800, 601), R(1752, 725, 800, 601), .bottomRight),
        ],
        protected: [R(2456, 1326, 48, 32), R(2504, 1294, 48, 32)],
        raise: [RG(.bottomLeft, [1, 0])]),
    "corners only 1470": Golden(
        targets: [
            T(4, .topLeft, R(8, 41, 1250, 785), R(8, 41, 1250, 785), .topLeft),
            T(5, .topRight, R(502, 41, 960, 600), R(502, 41, 960, 600), .topRight),
            T(0, .bottomLeft, R(56, 348, 960, 600), R(56, 348, 960, 600), .bottomLeft),
            T(1, .bottomLeft, R(8, 316, 960, 600), R(8, 316, 960, 600), .bottomLeft),
            T(2, .bottomRight, R(754, 448, 660, 500), R(754, 448, 660, 500), .bottomRight),
            T(3, .bottomRight, R(662, 383, 800, 533), R(662, 383, 800, 533), .bottomRight),
        ],
        protected: [R(1366, 916, 48, 32), R(1414, 884, 48, 32)],
        raise: [RG(.bottomLeft, [1, 0])]),
    ]
}
