import CoreGraphics
import Foundation
import Testing
@testable import DockExposeFeature

/// The real Dock as read over accessibility on a 1512 × 982 laptop screen, icon size 32:
/// 19 apps, a separator, 2 recent apps, a separator, Downloads and the Trash.
private func laptopDock(magnifiedAt magnified: Int? = nil) -> DockMirrorSnapshot {
    let kinds = Array(repeating: DockMirrorItem.Kind.app, count: 19) + [.separator, .app, .app, .separator, .folder, .trash]
    var x: CGFloat = 349.7
    var items: [DockMirrorItem] = []
    for (index, kind) in kinds.enumerated() {
        let width: CGFloat = kind == .separator ? 15.3 : (index == magnified ? 64 : 34)
        items.append(DockMirrorItem(kind: kind, title: "Item \(index)", url: nil, isRunning: true, badge: nil,
                                    frame: CGRect(x: x, y: 931, width: width, height: 46)))
        x += width
    }
    var settings = DockMirrorSettings()
    settings.tileSize = 32
    settings.largeSize = 64
    settings.magnifies = true
    return DockMirrorSnapshot(items: items, listFrame: CGRect(x: 347, y: 926, width: 818, height: 46),
                              settings: settings, trashIsFull: true)
}

private let laptop = CGRect(x: 0, y: 0, width: 1512, height: 982)
private let dell = CGRect(x: 793, y: 982, width: 1920, height: 1080)

@Test func measuresTheRealDockAtRest() throws {
    let geometry = try #require(DockMirrorGeometry.measure(laptopDock()))
    #expect(geometry.itemExtent == 34)
    #expect(geometry.separatorExtent == 15.3)
    #expect(abs(geometry.padding - 2.7) < 0.001)
    #expect(geometry.thickness == 46)
    #expect(geometry.edgeGap == 5)
    #expect(geometry.iconSize == 32)
    // The glass, traced on screen, has corners of about 16 points.
    #expect(geometry.cornerRadius == 16)
}

/// Rest frames read from the real Dock at icon sizes 16 to 54 (laptop, nothing shrunk).
@Test func theModelGivesTheDocksSizesAtEveryIconSize() {
    // tile: (item, separator, thickness), as the Dock reported them.
    let measured: [CGFloat: (CGFloat, CGFloat, CGFloat)] = [
        16: (18, 8.1, 30), 24: (26, 11.7, 38), 32: (34, 15.3, 46), 40: (42, 18.9, 54),
        48: (52, 23.4, 68), 50: (54, 24.3, 70), 53: (57, 25.65, 73),
    ]
    for (tile, sizes) in measured {
        let model = DockMirrorGeometry.model(tile: tile)
        #expect(model.itemExtent == sizes.0, "item at \(tile)")
        #expect(abs(model.separatorExtent - sizes.1) < 0.001, "separator at \(tile)")
        #expect(model.thickness == sizes.2, "thickness at \(tile)")
    }
    // The padding rule holds outside 30 to 47: 5.9 at 16 and 7.6 at 48, as measured.
    #expect(abs(DockMirrorGeometry.model(tile: 16).padding - 5.9) < 0.001)
    #expect(abs(DockMirrorGeometry.model(tile: 48).padding - 7.6) < 0.001)
}

@Test func aMagnifiedDockIsNotMeasured() {
    #expect(DockMirrorGeometry.measure(laptopDock(magnifiedAt: 5)) == nil)
}

private func layout(_ snapshot: DockMirrorSnapshot, _ geometry: DockMirrorGeometry, on screen: CGRect,
                    pointer: CGFloat? = nil, easing: CGFloat = 1) -> DockMirrorLayout {
    DockMirrorLayout.make(kinds: snapshot.items.map(\.kind), geometry: geometry, edge: "bottom", screen: screen,
                          pointer: pointer, largeSize: 64, easing: easing)
}

@Test func onTheRealDocksScreenTheCopyLandsExactlyOnTheRealDock() throws {
    let snapshot = laptopDock()
    let geometry = try #require(DockMirrorGeometry.measure(snapshot))
    let rest = layout(snapshot, geometry, on: laptop)
    #expect(abs(rest.glass.minX - 347) < 0.01 && abs(rest.glass.width - 818) < 0.01)
    for (slot, item) in zip(rest.slots, snapshot.items) {
        #expect(abs(slot.frame.minX - item.frame.minX) < 0.01)
        #expect(slot.frame.minY == item.frame.minY && slot.frame.height == item.frame.height)
    }
    // The icon is centred in its item; the dot is 0.75 below the icon (measured at y 970.75).
    let icon = rest.slots[0].icon
    #expect(abs(icon.minX - 350.7) < 0.01 && icon.minY == 938 && icon.width == 32 && icon.height == 32)
    #expect(rest.slots[0].dot.y == 970.75)
}

@Test func anotherScreenGetsTheSameDockCentredOnItsBottomEdge() throws {
    let snapshot = laptopDock()
    let geometry = try #require(DockMirrorGeometry.measure(snapshot))
    let rest = layout(snapshot, geometry, on: dell)
    #expect(abs(rest.glass.minX - (793 + (1920 - 818) / 2)) < 0.01)
    #expect(abs(rest.glass.maxY - (2062 - 5)) < 0.01)
    #expect(abs(rest.glass.width - 818) < 0.01 && rest.glass.height == 46)
}

@Test func aDockTooLongForItsScreenShrinksAsTheDockDoes() {
    // Icon size 64 on the 1512-point laptop: the real Dock's items were 58.84 wide and 74.84
    // tall, its separators 26.48 and its glass 1422 wide, 45 from each end of the screen.
    let snapshot = laptopDock()
    let full = DockMirrorGeometry.model(tile: 64)
    let shrunk = layout(snapshot, full, on: laptop)
    #expect(abs(shrunk.slots[0].frame.width - 58.84) < 0.02)
    #expect(abs(shrunk.slots[0].frame.height - 74.84) < 0.02)
    #expect(abs(shrunk.slots[19].frame.width - 26.48) < 0.02)
    #expect(abs(shrunk.glass.width - 1422) < 0.01 && abs(shrunk.glass.minX - 45) < 0.01)
    // On a wider screen the same Dock keeps its full size.
    let wide = layout(snapshot, full, on: dell)
    #expect(wide.slots[0].frame.width == 68)
    // Icon size 80 on the 1920-point Dell, 26 items with 2 separators: items 71.82, separators
    // 32.32, glass 1804 wide (58 from each end), as the Dock reported.
    let kinds = Array(repeating: DockMirrorItem.Kind.app, count: 20) + [.separator, .app, .app, .separator, .folder, .trash]
    let dellDock = DockMirrorLayout.make(kinds: kinds, geometry: DockMirrorGeometry.model(tile: 80), edge: "bottom",
                                         screen: dell, pointer: nil, largeSize: nil, easing: 0)
    #expect(abs(dellDock.slots[0].frame.width - 71.82) < 0.02)
    #expect(abs(dellDock.slots[20].frame.width - 32.32) < 0.02)
    #expect(abs(dellDock.glass.width - 1804) < 0.01 && abs(dellDock.glass.minX - (793 + 58)) < 0.01)
}

@Test func magnificationMatchesTheRealDock() throws {
    // The real Dock at icon size 32, magnified size 64, pointer at x 755: items 10 to 15.
    let snapshot = laptopDock()
    let geometry = try #require(DockMirrorGeometry.measure(snapshot))
    let grown = layout(snapshot, geometry, on: laptop, pointer: 755)
    let widths: [CGFloat] = [43.56, 57.55, 65.23, 64.54, 55.67, 41.04]
    let starts: [CGFloat] = [593.93, 637.49, 695.04, 760.27, 824.81, 880.48]
    for (offset, index) in (9...14).enumerated() {
        #expect(abs(grown.slots[index].frame.width - widths[offset]) < 0.6, "width of item \(index)")
        #expect(abs(grown.slots[index].frame.minX - starts[offset]) < 0.7, "place of item \(index)")
    }
    // Icons grow away from the screen's edge; the glass keeps its height and grows to 942.
    #expect(grown.slots[11].icon.maxY == 970)
    #expect(grown.glass.height == 46 && abs(grown.glass.width - 942) < 1.5)
    // Half eased, half grown.
    let half = layout(snapshot, geometry, on: laptop, pointer: 755, easing: 0.5)
    #expect(abs(half.slots[11].icon.width - (32 + (grown.slots[11].icon.width - 32) / 2)) < 0.01)
    // The pointer counts over the grown icon above the glass.
    let kinds = snapshot.items.map(\.kind)
    #expect(grown.item(at: CGPoint(x: 755, y: grown.slots[11].icon.minY + 2), kinds: kinds) == 11)
}

@Test func theGrowthCurveIsTheMeasuredOne() {
    #expect(DockMirrorLayout.growth(atDistance: 0) == 1)
    #expect(abs(DockMirrorLayout.growth(atDistance: 1) - 0.8654) < 0.001)
    #expect(abs(DockMirrorLayout.growth(atDistance: 2) - 0.4994) < 0.001)
    #expect(abs(DockMirrorLayout.growth(atDistance: -2.5) - 0.2582) < 0.001)
    #expect(DockMirrorLayout.growth(atDistance: 3.5) == 0)
    #expect(DockMirrorLayout.growth(atDistance: 9) == 0)
}

@Test func aSideDockRunsDownTheScreensEdge() {
    let geometry = DockMirrorGeometry.model(tile: 32)
    let kinds: [DockMirrorItem.Kind] = [.app, .app, .separator, .trash]
    let left = DockMirrorLayout.make(kinds: kinds, geometry: geometry, edge: "left", screen: dell, pointer: nil,
                                     largeSize: nil, easing: 0)
    #expect(left.glass.minX == dell.minX + 5 && left.glass.width == 46)
    #expect(abs(left.glass.midY - dell.midY) < 0.01)
    #expect(left.slots[1].frame.minY == left.slots[0].frame.maxY)
    // The dot sits between the icon and the screen's edge.
    #expect(left.slots[0].dot.x < left.slots[0].icon.minX)
    let right = DockMirrorLayout.make(kinds: kinds, geometry: geometry, edge: "right", screen: dell, pointer: nil,
                                      largeSize: nil, easing: 0)
    #expect(right.glass.maxX == dell.maxX - 5)
    #expect(right.slots[0].dot.x > right.slots[0].icon.maxX)
}

@Test func folderListsFollowTheDocksOrder() throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    for name in ["b.txt", "a.txt", "c.txt"] {
        try Data().write(to: folder.appendingPathComponent(name))
    }
    #expect(DockMirrorFeature.folderContents(folder, arrangement: 1).map(\.lastPathComponent) == ["a.txt", "b.txt", "c.txt"])
    #expect(DockMirrorFeature.folderContents(folder, arrangement: 3).count == 3)
}
