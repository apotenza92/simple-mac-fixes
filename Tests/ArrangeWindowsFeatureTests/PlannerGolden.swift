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
            T(2, .middle, R(221, 161, 1029, 668), .topLeft),
            T(0, .middle, R(762, 255, 700, 480), .bottomRight),
            T(1, .middle, R(424, 100, 911, 577), .topRight),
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
            T(0, .bottomRight, R(874, 406, 588, 470), .bottomRight),
            T(1, .bottomRight, R(844, 430, 588, 470), .bottomRight),
            T(2, .bottomRight, R(814, 454, 588, 470), .bottomRight),
            T(3, .bottomRight, R(784, 478, 588, 470), .bottomRight),
        ],
        raise: []),
    "both Messenger builds in order 2560": Golden(
        targets: [
            T(0, .bottomRight, R(1733, 601, 819, 655), .bottomRight),
            T(1, .bottomRight, R(1691, 635, 819, 655), .bottomRight),
            T(2, .bottomRight, R(1649, 669, 819, 655), .bottomRight),
            T(3, .bottomRight, R(1607, 703, 819, 655), .bottomRight),
        ],
        raise: []),
    "both Messenger builds out of order 1470": Golden(
        targets: [
            T(0, .bottomRight, R(874, 406, 588, 470), .bottomRight),
            T(1, .bottomRight, R(844, 430, 588, 470), .bottomRight),
            T(2, .bottomRight, R(814, 454, 588, 470), .bottomRight),
            T(3, .bottomRight, R(784, 478, 588, 470), .bottomRight),
        ],
        raise: [RG(.bottomRight, [3, 2, 1, 0])]),
    "both Messenger builds out of order 2560": Golden(
        targets: [
            T(0, .bottomRight, R(1733, 601, 819, 655), .bottomRight),
            T(1, .bottomRight, R(1691, 635, 819, 655), .bottomRight),
            T(2, .bottomRight, R(1649, 669, 819, 655), .bottomRight),
            T(3, .bottomRight, R(1607, 703, 819, 655), .bottomRight),
        ],
        raise: [RG(.bottomRight, [3, 2, 1, 0])]),
    "chat in order 1470": Golden(
        targets: [
            T(0, .bottomRight, R(874, 406, 588, 470), .bottomRight),
            T(1, .bottomRight, R(844, 430, 588, 470), .bottomRight),
            T(2, .bottomRight, R(814, 454, 588, 470), .bottomRight),
            T(3, .bottomRight, R(784, 478, 588, 470), .bottomRight),
        ],
        raise: []),
    "chat in order 2560": Golden(
        targets: [
            T(0, .bottomRight, R(1733, 601, 819, 655), .bottomRight),
            T(1, .bottomRight, R(1691, 635, 819, 655), .bottomRight),
            T(2, .bottomRight, R(1649, 669, 819, 655), .bottomRight),
            T(3, .bottomRight, R(1607, 703, 819, 655), .bottomRight),
        ],
        raise: []),
    "chat in reach of the others 2560x1336": Golden(
        targets: [
            T(3, .topLeft, R(87, 38, 1333, 771), .topLeft),
            T(4, .topLeft, R(8, 83, 1544, 868), .topLeft),
            T(6, .bottomLeft, R(8, 486, 1280, 872), .bottomLeft),
            T(0, .bottomRight, R(1733, 635, 819, 655), .bottomRight),
            T(1, .bottomRight, R(1691, 669, 819, 655), .bottomRight),
            T(2, .bottomRight, R(1649, 703, 819, 655), .bottomRight),
            T(8, .middle, R(640, 262, 1280, 872), .topLeft),
            T(5, .middle, R(798, 170, 1280, 872), .topRight),
            T(7, .middle, R(1226, 399, 1077, 599), .bottomRight),
            T(9, .middle, R(579, 433, 1499, 793), .bottomRight),
        ],
        raise: [RG(.middle, [5, 7, 9, 8])]),
    "chat out of order 1470": Golden(
        targets: [
            T(0, .bottomRight, R(784, 478, 588, 470), .bottomRight),
            T(1, .bottomRight, R(814, 454, 588, 470), .bottomRight),
            T(2, .bottomRight, R(844, 430, 588, 470), .bottomRight),
            T(3, .bottomRight, R(874, 406, 588, 470), .bottomRight),
            T(4, .middle, R(147, 127, 1176, 736), .topLeft),
        ],
        raise: [RG(.bottomRight, [0, 1, 2, 3]), RG(.middle, [4])]),
    "chat out of order 2560": Golden(
        targets: [
            T(0, .bottomRight, R(1607, 703, 819, 655), .bottomRight),
            T(1, .bottomRight, R(1649, 669, 819, 655), .bottomRight),
            T(2, .bottomRight, R(1691, 635, 819, 655), .bottomRight),
            T(3, .bottomRight, R(1733, 601, 819, 655), .bottomRight),
            T(4, .middle, R(508, 264, 1544, 868), .topLeft),
        ],
        raise: [RG(.bottomRight, [0, 1, 2, 3]), RG(.middle, [4])]),
    "chat reversed 1470": Golden(
        targets: [
            T(0, .bottomRight, R(784, 478, 588, 470), .bottomRight),
            T(1, .bottomRight, R(814, 454, 588, 470), .bottomRight),
            T(2, .bottomRight, R(844, 430, 588, 470), .bottomRight),
            T(3, .bottomRight, R(874, 406, 588, 470), .bottomRight),
        ],
        raise: [RG(.bottomRight, [0, 1, 2, 3])]),
    "chat reversed 2560": Golden(
        targets: [
            T(0, .bottomRight, R(1607, 703, 819, 655), .bottomRight),
            T(1, .bottomRight, R(1649, 669, 819, 655), .bottomRight),
            T(2, .bottomRight, R(1691, 635, 819, 655), .bottomRight),
            T(3, .bottomRight, R(1733, 601, 819, 655), .bottomRight),
        ],
        raise: [RG(.bottomRight, [0, 1, 2, 3])]),
    "chat some without a place 1470": Golden(
        targets: [
            T(1, .bottomRight, R(844, 478, 588, 470), .bottomRight),
            T(3, .bottomRight, R(874, 454, 588, 470), .bottomRight),
            T(0, .middle, R(385, 255, 700, 480), .topLeft),
            T(2, .middle, R(81, 183, 1122, 674), .topRight),
        ],
        raise: [RG(.bottomRight, [1, 3]), RG(.middle, [2, 0])]),
    "chat some without a place 2560": Golden(
        targets: [
            T(1, .bottomRight, R(1691, 703, 819, 655), .bottomRight),
            T(3, .bottomRight, R(1733, 669, 819, 655), .bottomRight),
            T(0, .middle, R(930, 458, 700, 480), .topLeft),
            T(2, .middle, R(626, 387, 1122, 674), .topRight),
        ],
        raise: [RG(.bottomRight, [1, 3]), RG(.middle, [2, 0])]),
    "corners only 1470": Golden(
        targets: [
            T(4, .topLeft, R(8, 41, 1176, 736), .topLeft),
            T(5, .topRight, R(286, 41, 1176, 736), .topRight),
            T(0, .bottomLeft, R(8, 316, 882, 601), .bottomLeft),
            T(1, .bottomLeft, R(55, 371, 911, 577), .bottomLeft),
            T(2, .bottomRight, R(874, 454, 588, 470), .bottomRight),
            T(3, .bottomRight, R(844, 478, 588, 470), .bottomRight),
        ],
        raise: [RG(.bottomLeft, [1, 0])]),
    "corners only 2560": Golden(
        targets: [
            T(4, .topLeft, R(8, 38, 1544, 868), .topLeft),
            T(5, .topRight, R(811, 38, 1741, 965), .topRight),
            T(0, .bottomLeft, R(8, 441, 1280, 872), .bottomLeft),
            T(1, .bottomLeft, R(74, 781, 911, 577), .bottomLeft),
            T(2, .bottomRight, R(1733, 669, 819, 655), .bottomRight),
            T(3, .bottomRight, R(1691, 703, 819, 655), .bottomRight),
        ],
        raise: [RG(.bottomLeft, [1, 0])]),
    "every region 1080x1820": Golden(
        targets: [
            T(0, .topLeft, R(8, 61, 700, 480), .topLeft),
            T(1, .topLeft, R(52, 33, 864, 540), .topLeft),
            T(2, .topRight, R(208, 33, 864, 540), .topRight),
            T(4, .bottomLeft, R(8, 1312, 648, 441), .bottomLeft),
            T(5, .bottomLeft, R(96, 1269, 864, 540), .bottomLeft),
            T(6, .bottomLeft, R(52, 1389, 540, 392), .bottomLeft),
            T(7, .bottomLeft, R(140, 1492, 432, 345), .bottomLeft),
            T(8, .bottomRight, R(640, 1456, 432, 345), .bottomRight),
            T(9, .bottomRight, R(616, 1474, 432, 345), .bottomRight),
            T(10, .bottomRight, R(592, 1492, 432, 345), .bottomRight),
            T(14, .middle, R(182, 702, 756, 491), .topRight),
            T(11, .middle, R(143, 677, 648, 441), .topLeft),
            T(3, .middle, R(354, 620, 648, 441), .topRight),
            T(12, .middle, R(8, 673, 864, 524), .bottomLeft),
            T(13, .middle, R(138, 710, 864, 540), .bottomRight),
            T(15, .middle, R(208, 665, 864, 540), .bottomRight),
            T(16, .middle, R(78, 710, 776, 540), .bottomLeft),
        ],
        raise: [RG(.bottomLeft, [7, 5, 6, 4]), RG(.middle, [3, 12, 13, 15, 16, 14, 11])]),
    "every region 1280x775": Golden(
        targets: [
            T(0, .topLeft, R(8, 63, 700, 480), .topLeft),
            T(1, .topLeft, R(55, 33, 911, 577), .topLeft),
            T(2, .topRight, R(248, 33, 1024, 641), .topRight),
            T(4, .bottomLeft, R(8, 170, 768, 523), .bottomLeft),
            T(5, .bottomLeft, R(114, 118, 1024, 641), .bottomLeft),
            T(6, .bottomLeft, R(61, 261, 640, 465), .bottomLeft),
            T(7, .bottomLeft, R(167, 383, 512, 409), .bottomLeft),
            T(8, .bottomRight, R(760, 341, 512, 409), .bottomRight),
            T(9, .bottomRight, R(734, 362, 512, 409), .bottomRight),
            T(10, .bottomRight, R(708, 383, 512, 409), .bottomRight),
            T(14, .middle, R(215, 137, 896, 582), .topRight),
            T(11, .middle, R(169, 107, 768, 523), .topLeft),
            T(3, .middle, R(420, 39, 768, 523), .topRight),
            T(12, .middle, R(248, 151, 1024, 524), .bottomRight),
            T(13, .middle, R(8, 102, 1024, 621), .bottomLeft),
            T(15, .middle, R(92, 145, 1024, 641), .bottomLeft),
            T(16, .middle, R(412, 145, 776, 641), .bottomRight),
        ],
        raise: [RG(.bottomLeft, [7, 5, 6, 4]), RG(.middle, [3, 12, 13, 15, 16, 14, 11])]),
    "every region 1470x923": Golden(
        targets: [
            T(0, .topLeft, R(8, 71, 700, 480), .topLeft),
            T(1, .topLeft, R(55, 41, 911, 577), .topLeft),
            T(2, .topRight, R(340, 41, 1122, 674), .topRight),
            T(4, .bottomLeft, R(8, 233, 882, 601), .bottomLeft),
            T(5, .bottomLeft, R(128, 174, 1176, 736), .bottomLeft),
            T(6, .bottomLeft, R(68, 338, 735, 534), .bottomLeft),
            T(7, .bottomLeft, R(188, 478, 588, 470), .bottomLeft),
            T(8, .bottomRight, R(874, 430, 588, 470), .bottomRight),
            T(9, .bottomRight, R(844, 454, 588, 470), .bottomRight),
            T(10, .bottomRight, R(814, 478, 588, 470), .bottomRight),
            T(14, .middle, R(247, 178, 1029, 668), .topRight),
            T(11, .middle, R(194, 144, 882, 601), .topLeft),
            T(3, .middle, R(483, 66, 882, 601), .topRight),
            T(12, .middle, R(430, 233, 1032, 524), .bottomRight),
            T(13, .middle, R(8, 185, 1176, 621), .bottomLeft),
            T(15, .middle, R(189, 187, 1176, 736), .bottomRight),
            T(16, .middle, R(105, 187, 776, 736), .bottomLeft),
        ],
        raise: [RG(.bottomLeft, [7, 5, 6, 4]), RG(.middle, [3, 12, 13, 15, 16, 14, 11])]),
    "every region 1512x944": Golden(
        targets: [
            T(0, .topLeft, R(8, 76, 700, 480), .topLeft),
            T(1, .topLeft, R(55, 46, 911, 577), .topLeft),
            T(2, .topRight, R(382, 46, 1122, 674), .topRight),
            T(4, .bottomLeft, R(8, 239, 907, 618), .bottomLeft),
            T(5, .bottomLeft, R(132, 178, 1210, 757), .bottomLeft),
            T(6, .bottomLeft, R(70, 347, 756, 549), .bottomLeft),
            T(7, .bottomLeft, R(194, 490, 605, 484), .bottomLeft),
            T(8, .bottomRight, R(899, 440, 605, 484), .bottomRight),
            T(9, .bottomRight, R(868, 465, 605, 484), .bottomRight),
            T(10, .bottomRight, R(837, 490, 605, 484), .bottomRight),
            T(14, .middle, R(254, 184, 1058, 687), .topRight),
            T(11, .middle, R(200, 149, 907, 618), .topLeft),
            T(3, .middle, R(497, 69, 907, 618), .topRight),
            T(12, .middle, R(8, 249, 1032, 524), .bottomLeft),
            T(13, .middle, R(294, 200, 1210, 621), .bottomRight),
            T(15, .middle, R(194, 194, 1210, 757), .bottomRight),
            T(16, .middle, R(108, 194, 776, 757), .bottomLeft),
        ],
        raise: [RG(.bottomLeft, [7, 5, 6, 4]), RG(.middle, [3, 12, 13, 15, 16, 14, 11])]),
    "every region 1920x1001": Golden(
        targets: [
            T(0, .topLeft, R(8, 63, 700, 480), .topLeft),
            T(1, .topLeft, R(55, 33, 911, 577), .topLeft),
            T(2, .topRight, R(790, 33, 1122, 674), .topRight),
            T(4, .bottomLeft, R(8, 173, 1087, 741), .bottomLeft),
            T(5, .bottomLeft, R(152, 102, 1408, 881), .bottomLeft),
            T(6, .bottomLeft, R(80, 278, 923, 671), .bottomLeft),
            T(7, .bottomLeft, R(224, 417, 751, 601), .bottomLeft),
            T(8, .bottomRight, R(1161, 355, 751, 601), .bottomRight),
            T(9, .bottomRight, R(1122, 386, 751, 601), .bottomRight),
            T(10, .bottomRight, R(1083, 417, 751, 601), .bottomRight),
            T(14, .middle, R(368, 141, 1249, 811), .topRight),
            T(11, .middle, R(304, 99, 1087, 741), .topLeft),
            T(3, .middle, R(657, 33, 1087, 741), .topRight),
            T(12, .middle, R(880, 264, 1032, 524), .bottomRight),
            T(13, .middle, R(501, 397, 1243, 621), .bottomRight),
            T(15, .middle, R(8, 118, 1408, 815), .bottomLeft),
            T(16, .middle, R(176, 137, 776, 881), .bottomLeft),
        ],
        raise: [RG(.bottomLeft, [7, 5, 6, 4]), RG(.middle, [3, 12, 13, 15, 16, 14, 11])]),
    "every region 1920x1055 left of zero": Golden(
        targets: [
            T(0, .topLeft, R(-1912, 63, 700, 480), .topLeft),
            T(1, .topLeft, R(-1865, 33, 911, 577), .topLeft),
            T(2, .topRight, R(-1130, 33, 1122, 674), .topRight),
            T(4, .bottomLeft, R(-1912, 180, 1146, 781), .bottomLeft),
            T(5, .bottomLeft, R(-1760, 107, 1484, 928), .bottomLeft),
            T(6, .bottomLeft, R(-1836, 300, 960, 698), .bottomLeft),
            T(7, .bottomLeft, R(-1684, 458, 768, 614), .bottomLeft),
            T(8, .bottomRight, R(-776, 394, 768, 614), .bottomRight),
            T(9, .bottomRight, R(-815, 426, 768, 614), .bottomRight),
            T(10, .bottomRight, R(-854, 458, 768, 614), .bottomRight),
            T(14, .middle, R(-1585, 147, 1317, 855), .topRight),
            T(11, .middle, R(-1653, 103, 1146, 781), .topLeft),
            T(3, .middle, R(-1296, 33, 1146, 781), .topRight),
            T(12, .middle, R(-1040, 291, 1032, 524), .bottomRight),
            T(13, .middle, R(-1393, 451, 1243, 621), .bottomRight),
            T(15, .middle, R(-1770, 257, 1484, 815), .bottomLeft),
            T(16, .middle, R(-1912, 97, 776, 912), .bottomLeft),
        ],
        raise: [RG(.bottomLeft, [7, 5, 6, 4]), RG(.middle, [3, 12, 13, 15, 16, 14, 11])]),
    "every region 2560x1336": Golden(
        targets: [
            T(0, .topLeft, R(8, 68, 700, 480), .topLeft),
            T(1, .topLeft, R(55, 38, 911, 577), .topLeft),
            T(2, .topRight, R(1430, 38, 1122, 674), .topRight),
            T(4, .bottomLeft, R(8, 336, 1280, 872), .bottomLeft),
            T(5, .bottomLeft, R(186, 343, 1741, 965), .bottomLeft),
            T(6, .bottomLeft, R(97, 495, 1050, 763), .bottomLeft),
            T(7, .bottomLeft, R(275, 703, 819, 655), .bottomLeft),
            T(8, .bottomRight, R(1733, 635, 819, 655), .bottomRight),
            T(9, .bottomRight, R(1691, 669, 819, 655), .bottomRight),
            T(10, .bottomRight, R(1649, 703, 819, 655), .bottomRight),
            T(14, .middle, R(564, 233, 1510, 980), .topRight),
            T(11, .middle, R(487, 183, 1280, 872), .topLeft),
            T(3, .middle, R(969, 87, 1280, 872), .topRight),
            T(12, .middle, R(1467, 436, 1032, 524), .bottomRight),
            T(13, .middle, R(1006, 688, 1243, 621), .bottomRight),
            T(15, .middle, R(61, 291, 1665, 815), .bottomLeft),
            T(16, .middle, R(311, 397, 776, 912), .bottomLeft),
        ],
        raise: [RG(.bottomLeft, [7, 5, 6, 4]), RG(.middle, [3, 12, 13, 15, 16, 14, 11])]),
    "every region 2560x1336 gap 0": Golden(
        targets: [
            T(0, .topLeft, R(0, 60, 700, 480), .topLeft),
            T(1, .topLeft, R(47, 30, 911, 577), .topLeft),
            T(2, .topRight, R(1438, 30, 1122, 674), .topRight),
            T(4, .bottomLeft, R(0, 344, 1280, 872), .bottomLeft),
            T(5, .bottomLeft, R(178, 351, 1741, 965), .bottomLeft),
            T(6, .bottomLeft, R(89, 503, 1050, 763), .bottomLeft),
            T(7, .bottomLeft, R(267, 711, 819, 655), .bottomLeft),
            T(8, .bottomRight, R(1741, 643, 819, 655), .bottomRight),
            T(9, .bottomRight, R(1699, 677, 819, 655), .bottomRight),
            T(10, .bottomRight, R(1657, 711, 819, 655), .bottomRight),
            T(14, .middle, R(564, 233, 1510, 980), .topRight),
            T(11, .middle, R(487, 183, 1280, 872), .topLeft),
            T(3, .middle, R(969, 87, 1280, 872), .topRight),
            T(12, .middle, R(1467, 436, 1032, 524), .bottomRight),
            T(13, .middle, R(1006, 688, 1243, 621), .bottomRight),
            T(15, .middle, R(61, 291, 1665, 815), .bottomLeft),
            T(16, .middle, R(311, 397, 776, 912), .bottomLeft),
        ],
        raise: [RG(.bottomLeft, [7, 5, 6, 4]), RG(.middle, [3, 12, 13, 15, 16, 14, 11])]),
    "every region 2560x1336 gap 32": Golden(
        targets: [
            T(0, .topLeft, R(32, 92, 700, 480), .topLeft),
            T(1, .topLeft, R(79, 62, 911, 577), .topLeft),
            T(2, .topRight, R(1406, 62, 1122, 674), .topRight),
            T(4, .bottomLeft, R(32, 312, 1280, 872), .bottomLeft),
            T(5, .bottomLeft, R(210, 319, 1741, 965), .bottomLeft),
            T(6, .bottomLeft, R(121, 471, 1050, 763), .bottomLeft),
            T(7, .bottomLeft, R(299, 679, 819, 655), .bottomLeft),
            T(8, .bottomRight, R(1709, 611, 819, 655), .bottomRight),
            T(9, .bottomRight, R(1667, 645, 819, 655), .bottomRight),
            T(10, .bottomRight, R(1625, 679, 819, 655), .bottomRight),
            T(14, .middle, R(564, 233, 1510, 980), .topRight),
            T(11, .middle, R(487, 183, 1280, 872), .topLeft),
            T(3, .middle, R(969, 87, 1280, 872), .topRight),
            T(12, .middle, R(1467, 436, 1032, 524), .bottomRight),
            T(13, .middle, R(1006, 688, 1243, 621), .bottomRight),
            T(15, .middle, R(61, 291, 1665, 815), .bottomLeft),
            T(16, .middle, R(311, 397, 776, 912), .bottomLeft),
        ],
        raise: [RG(.bottomLeft, [7, 5, 6, 4]), RG(.middle, [3, 12, 13, 15, 16, 14, 11])]),
    "every region 3008x1592": Golden(
        targets: [
            T(0, .topLeft, R(8, 63, 700, 480), .topLeft),
            T(1, .topLeft, R(55, 33, 911, 577), .topLeft),
            T(2, .topRight, R(1878, 33, 1122, 674), .topRight),
            T(4, .bottomLeft, R(8, 587, 1280, 872), .bottomLeft),
            T(5, .bottomLeft, R(186, 594, 1741, 965), .bottomLeft),
            T(6, .bottomLeft, R(97, 746, 1050, 763), .bottomLeft),
            T(7, .bottomLeft, R(275, 954, 819, 655), .bottomLeft),
            T(8, .bottomRight, R(2181, 886, 819, 655), .bottomRight),
            T(9, .bottomRight, R(2139, 920, 819, 655), .bottomRight),
            T(10, .bottomRight, R(2097, 954, 819, 655), .bottomRight),
            T(14, .middle, R(788, 356, 1510, 980), .topRight),
            T(11, .middle, R(711, 306, 1280, 872), .topLeft),
            T(3, .middle, R(1193, 210, 1280, 872), .topRight),
            T(12, .middle, R(1691, 559, 1032, 524), .bottomRight),
            T(13, .middle, R(1230, 811, 1243, 621), .bottomRight),
            T(15, .middle, R(285, 414, 1665, 815), .bottomLeft),
            T(16, .middle, R(535, 520, 776, 912), .bottomLeft),
        ],
        raise: [RG(.bottomLeft, [7, 5, 6, 4]), RG(.middle, [3, 12, 13, 15, 16, 14, 11])]),
    "every region 3840x2060": Golden(
        targets: [
            T(0, .topLeft, R(8, 63, 700, 480), .topLeft),
            T(1, .topLeft, R(55, 33, 911, 577), .topLeft),
            T(2, .topRight, R(2710, 33, 1122, 674), .topRight),
            T(4, .bottomLeft, R(8, 1055, 1280, 872), .bottomLeft),
            T(5, .bottomLeft, R(186, 1062, 1741, 965), .bottomLeft),
            T(6, .bottomLeft, R(97, 1214, 1050, 763), .bottomLeft),
            T(7, .bottomLeft, R(275, 1422, 819, 655), .bottomLeft),
            T(8, .bottomRight, R(3013, 1354, 819, 655), .bottomRight),
            T(9, .bottomRight, R(2971, 1388, 819, 655), .bottomRight),
            T(10, .bottomRight, R(2929, 1422, 819, 655), .bottomRight),
            T(14, .middle, R(1204, 590, 1510, 980), .topRight),
            T(11, .middle, R(1127, 540, 1280, 872), .topLeft),
            T(3, .middle, R(1609, 444, 1280, 872), .topRight),
            T(12, .middle, R(1857, 1142, 1032, 524), .bottomRight),
            T(13, .middle, R(951, 1045, 1243, 621), .bottomLeft),
            T(15, .middle, R(701, 648, 1665, 815), .bottomLeft),
            T(16, .middle, R(2363, 599, 776, 912), .bottomRight),
        ],
        raise: [RG(.bottomLeft, [7, 5, 6, 4]), RG(.middle, [3, 12, 13, 15, 16, 14, 11])]),
    "kept sizes 1470x923": Golden(
        targets: [
            T(3, .topLeft, R(8, 41, 1176, 736), .topLeft),
            T(2, .topRight, R(462, 41, 1000, 900), .topRight),
            T(0, .bottomRight, R(621, 348, 800, 600), .bottomRight),
            T(1, .bottomRight, R(874, 447, 588, 470), .bottomRight),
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
            T(0, .bottomRight, R(1710, 758, 800, 600), .bottomRight),
            T(1, .bottomRight, R(1733, 669, 819, 655), .bottomRight),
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
            T(1, .middle, R(221, 161, 1029, 668), .topLeft),
            T(0, .middle, R(116, 426, 700, 480), .bottomLeft),
            T(2, .middle, R(232, 232, 1122, 674), .bottomRight),
            T(3, .middle, R(286, 127, 1176, 736), .bottomRight),
            T(4, .middle, R(178, 83, 1176, 736), .topRight),
        ],
        raise: [RG(.middle, [0, 2, 3, 4, 1])]),
    "middle no hull 2560x1336": Golden(
        targets: [
            T(1, .middle, R(525, 208, 1510, 980), .topLeft),
            T(0, .middle, R(1730, 458, 700, 480), .bottomRight),
            T(2, .middle, R(1076, 116, 1122, 674), .topRight),
            T(3, .middle, R(362, 509, 1333, 771), .bottomLeft),
            T(4, .middle, R(654, 412, 1544, 868), .bottomRight),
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
            T(2, .middle, R(247, 178, 1029, 668), .topRight),
            T(0, .middle, R(194, 144, 882, 601), .topLeft),
            T(1, .middle, R(454, 66, 911, 577), .topRight),
            T(3, .middle, R(286, 127, 1176, 736), .bottomRight),
            T(4, .middle, R(189, 187, 1176, 736), .bottomRight),
            T(5, .middle, R(105, 187, 1176, 736), .bottomLeft),
        ],
        raise: [RG(.middle, [1, 3, 4, 5, 2, 0])]),
    "middle one hull 2560x1336": Golden(
        targets: [
            T(2, .middle, R(564, 233, 1510, 980), .topRight),
            T(0, .middle, R(487, 183, 1280, 872), .topLeft),
            T(1, .middle, R(1607, 410, 911, 577), .bottomRight),
            T(3, .middle, R(924, 81, 1333, 771), .topRight),
            T(4, .middle, R(713, 447, 1544, 868), .bottomRight),
            T(5, .middle, R(303, 350, 1741, 965), .bottomLeft),
        ],
        raise: [RG(.middle, [1, 3, 4, 5, 2, 0])]),
    "middle one hull alone 2560x1336": Golden(
        targets: [
            T(0, .middle, R(640, 262, 1280, 872), .topLeft),
        ],
        raise: []),
    "middle one hull, many round it 2560x1336": Golden(
        targets: [
            T(3, .middle, R(602, 258, 1510, 980), .topRight),
            T(8, .middle, R(525, 208, 1510, 980), .topRight),
            T(0, .middle, R(448, 158, 1280, 872), .topLeft),
            T(1, .middle, R(1641, 410, 911, 577), .bottomRight),
            T(2, .middle, R(281, 654, 1122, 674), .bottomLeft),
            T(4, .middle, R(735, 460, 1544, 868), .bottomRight),
            T(5, .middle, R(8, 216, 1741, 965), .bottomLeft),
            T(6, .middle, R(281, 68, 866, 502), .topLeft),
            T(7, .middle, R(1244, 38, 1077, 599), .topRight),
            T(9, .middle, R(780, 68, 1499, 793), .topRight),
        ],
        raise: [RG(.middle, [1, 2, 4, 5, 6, 7, 9, 3, 8, 0])]),
    "middle three hulls 2560x1336": Golden(
        targets: [
            T(4, .middle, R(564, 233, 1510, 980), .topRight),
            T(0, .middle, R(487, 183, 1280, 872), .topLeft),
            T(1, .middle, R(1607, 410, 911, 577), .bottomRight),
            T(2, .middle, R(1135, 641, 1122, 674), .bottomRight),
            T(3, .middle, R(924, 81, 1333, 771), .topRight),
            T(5, .middle, R(303, 350, 1741, 965), .bottomLeft),
        ],
        raise: [RG(.middle, [1, 2, 3, 5, 4, 0])]),
    "middle two hulls 1470x923": Golden(
        targets: [
            T(3, .middle, R(247, 178, 1029, 668), .topRight),
            T(0, .middle, R(194, 144, 882, 601), .topLeft),
            T(1, .middle, R(454, 66, 911, 577), .topRight),
            T(2, .middle, R(243, 249, 1122, 674), .bottomRight),
            T(4, .middle, R(286, 127, 1176, 736), .bottomRight),
            T(5, .middle, R(105, 187, 1176, 736), .bottomLeft),
        ],
        raise: [RG(.middle, [1, 2, 4, 5, 3, 0])]),
    "middle two hulls 2560x1336": Golden(
        targets: [
            T(3, .middle, R(564, 233, 1510, 980), .topRight),
            T(0, .middle, R(487, 183, 1280, 872), .topLeft),
            T(1, .middle, R(1607, 410, 911, 577), .bottomRight),
            T(2, .middle, R(1135, 81, 1122, 674), .topRight),
            T(4, .middle, R(713, 447, 1544, 868), .bottomRight),
            T(5, .middle, R(303, 350, 1741, 965), .bottomLeft),
        ],
        raise: [RG(.middle, [1, 2, 4, 5, 3, 0])]),
    "middle two hulls alone 2560x1336": Golden(
        targets: [
            T(0, .middle, R(640, 262, 1280, 872), .topLeft),
            T(1, .middle, R(1105, 201, 911, 577), .topRight),
        ],
        raise: []),
    "nothing": Golden(
        targets: [
        ],
        raise: []),
    "organise in order 1470": Golden(
        targets: [
            T(0, .bottomLeft, R(8, 242, 882, 601), .bottomLeft),
            T(1, .bottomLeft, R(66, 344, 735, 534), .bottomLeft),
            T(2, .bottomLeft, R(124, 239, 1122, 674), .bottomLeft),
            T(3, .bottomLeft, R(182, 478, 588, 470), .bottomLeft),
        ],
        raise: []),
    "organise in order 2560": Golden(
        targets: [
            T(0, .bottomLeft, R(8, 351, 1280, 872), .bottomLeft),
            T(1, .bottomLeft, R(74, 505, 1050, 763), .bottomLeft),
            T(2, .bottomLeft, R(140, 639, 1122, 674), .bottomLeft),
            T(3, .bottomLeft, R(206, 703, 819, 655), .bottomLeft),
        ],
        raise: []),
    "organise out of order 1470": Golden(
        targets: [
            T(0, .bottomLeft, R(149, 478, 588, 470), .bottomLeft),
            T(1, .bottomLeft, R(102, 340, 911, 577), .bottomLeft),
            T(2, .bottomLeft, R(55, 352, 735, 534), .bottomLeft),
            T(3, .bottomLeft, R(8, 254, 882, 601), .bottomLeft),
            T(4, .middle, R(147, 127, 1176, 736), .topLeft),
        ],
        raise: [RG(.bottomLeft, [0, 1, 2, 3]), RG(.middle, [4])]),
    "organise out of order 2560": Golden(
        targets: [
            T(0, .bottomLeft, R(206, 703, 819, 655), .bottomLeft),
            T(1, .bottomLeft, R(140, 736, 911, 577), .bottomLeft),
            T(2, .bottomLeft, R(74, 505, 1050, 763), .bottomLeft),
            T(3, .bottomLeft, R(8, 351, 1280, 872), .bottomLeft),
            T(4, .middle, R(508, 264, 1544, 868), .topLeft),
        ],
        raise: [RG(.bottomLeft, [0, 1, 2, 3]), RG(.middle, [4])]),
    "ultrawide every region": Golden(
        targets: [
            T(0, .topLeft, R(8, 68, 700, 480), .topLeft),
            T(1, .topLeft, R(55, 38, 911, 577), .topLeft),
            T(2, .topRight, R(2310, 38, 1122, 674), .topRight),
            T(4, .bottomLeft, R(8, 336, 1280, 872), .bottomLeft),
            T(5, .bottomLeft, R(186, 343, 1741, 965), .bottomLeft),
            T(6, .bottomLeft, R(97, 495, 1050, 763), .bottomLeft),
            T(7, .bottomLeft, R(275, 703, 819, 655), .bottomLeft),
            T(8, .bottomRight, R(2613, 635, 819, 655), .bottomRight),
            T(9, .bottomRight, R(2571, 669, 819, 655), .bottomRight),
            T(10, .bottomRight, R(2529, 703, 819, 655), .bottomRight),
            T(14, .middle, R(243, 208, 1510, 980), .topLeft),
            T(12, .middle, R(804, 122, 1032, 524), .topRight),
            T(15, .middle, R(184.6, 291, 1665, 815), .bottomRight),
            T(11, .middle, R(1802, 208, 1280, 872), .topLeft),
            T(3, .middle, R(1890, 112, 1280, 872), .topRight),
            T(13, .middle, R(1927, 555, 1243, 621), .bottomRight),
            T(16, .middle, R(2518, 188, 776, 912), .bottomRight),
        ],
        raise: [RG(.bottomLeft, [7, 5, 6, 4]), RG(.middle, [12, 15, 14, 3, 13, 16, 11])]),
    "ultrawide no hull": Golden(
        targets: [
            T(1, .middle, R(243, 208, 1510, 980), .topLeft),
            T(4, .middle, R(1670, 264, 1544, 868), .topLeft),
            T(0, .middle, R(2594, 459, 700, 480), .bottomRight),
            T(2, .middle, R(2089, 539, 1122, 674), .bottomRight),
            T(3, .middle, R(1878, 183, 1333, 771), .topRight),
        ],
        raise: [RG(.middle, [1, 0, 2, 3, 4])]),
    "ultrawide one hull": Golden(
        targets: [
            T(2, .middle, R(243, 208, 1510, 980), .topLeft),
            T(5, .middle, R(145.6, 106, 1704, 965), .topRight),
            T(3, .middle, R(516.6, 313, 1333, 771), .bottomRight),
            T(0, .middle, R(1802, 208, 1280, 872), .topLeft),
            T(4, .middle, R(1680, 116, 1544, 868), .topRight),
            T(1, .middle, R(2383, 356, 911, 577), .bottomRight),
        ],
        raise: [RG(.middle, [5, 3, 2, 4, 1, 0])]),
    "ultrawide one hull alone": Golden(
        targets: [
            T(0, .middle, R(1080, 262, 1280, 872), .topLeft),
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
            T(4, .middle, R(243, 208, 1510, 980), .topLeft),
            T(1, .middle, R(938.6, 410, 911, 577), .bottomRight),
            T(2, .middle, R(626, 137, 1122, 674), .topRight),
            T(0, .middle, R(1802, 208, 1280, 872), .topLeft),
            T(5, .middle, R(1590.4, 217, 1704, 965), .bottomRight),
            T(6, .middle, R(2428, 106, 866, 502), .topRight),
            T(3, .middle, R(1961, 259, 1333, 771), .bottomRight),
        ],
        raise: [RG(.middle, [1, 2, 4, 5, 6, 3, 0])]),
    "ultrawide two hulls": Golden(
        targets: [
            T(3, .middle, R(243, 208, 1510, 980), .topLeft),
            T(5, .middle, R(145.6, 216, 1704, 965), .bottomRight),
            T(6, .middle, R(983.6, 106, 866, 502), .topRight),
            T(0, .middle, R(1802, 208, 1280, 872), .topLeft),
            T(4, .middle, R(1680, 304, 1544, 868), .bottomRight),
            T(1, .middle, R(2383, 356, 911, 577), .bottomRight),
            T(2, .middle, R(2102, 116, 1122, 674), .topRight),
        ],
        raise: [RG(.middle, [5, 6, 3, 4, 1, 2, 0])]),
    "ultrawide two hulls alone": Golden(
        targets: [
            T(1, .middle, R(358, 262, 1280, 872), .topLeft),
            T(0, .middle, R(2092, 458, 700, 480), .topLeft),
        ],
        raise: []),
    "ultrawide two hulls, Word in front": Golden(
        targets: [
            T(3, .middle, R(243, 208, 1510, 980), .topLeft),
            T(6, .middle, R(935, 116, 866, 502), .topRight),
            T(4, .middle, R(305.6, 264, 1544, 868), .bottomRight),
            T(0, .middle, R(1802, 208, 1280, 872), .topLeft),
            T(1, .middle, R(2383, 356, 911, 577), .bottomRight),
            T(2, .middle, R(2172, 106, 1122, 674), .topRight),
            T(5, .middle, R(1590.4, 217, 1704, 965), .bottomRight),
        ],
        raise: [RG(.middle, [6, 4, 3, 1, 2, 5, 0])]),
    "ultrawide two hulls, none is T3": Golden(
        targets: [
            T(3, .middle, R(243, 208, 1510, 980), .topLeft),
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
