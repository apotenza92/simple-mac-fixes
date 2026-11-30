import AppKit
import ArrangeWindowsFeature
import SwiftUI

/// The Zones window's preview of the chosen zone only: the windows that are open now, placed by the
/// real planner with the setup being edited, on the screen the person chose (`LiveSample`), then
/// faint placeholders until the zone's layout shows. The other zones are not drawn. Each window has
/// a label for its place in the order (Main 1, Around 2, or 1, 2, 3); an open window also has its
/// app's icon and name. Colours are the system's, so it reads in light and dark mode.
struct LivePreview: View {
    let setup: ArrangeSetup
    var screen: CGRect
    var windows: [OpenWindow]
    var selected: Zone.ID
    var icon: (String?) -> NSImage?

    var body: some View {
        let sample = LiveSample.make(setup: setup, screen: screen, windows: windows, zone: selected)
        Color.clear
            .aspectRatio(sample.screen.width / sample.screen.height, contentMode: .fit)
            .overlay {
                GeometryReader { proxy in
                    picture(of: sample, scale: proxy.size.width / sample.screen.width)
                }
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Preview of the zone " + (setup.zone(id: selected)?.name ?? ""))
    }

    // MARK: Drawing

    private func picture(of sample: LiveSample, scale: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(Color.primary.opacity(0.06))
                .overlay { RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(Color.primary.opacity(0.15)) }
            ForEach(Array(sample.blocks.enumerated()), id: \.offset) { _, block in
                ForEach(Array(block.items.enumerated()), id: \.offset) { _, item in
                    windowView(item, scale: scale)
                }
            }
            // Labels last, so no window covers one.
            labels(of: sample, scale: scale)
        }
        .frame(width: sample.screen.width * scale, height: sample.screen.height * scale, alignment: .topLeading)
    }

    private func windowView(_ item: LiveSample.Item, scale: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: 3, style: .continuous)
        let width = item.frame.width * scale, height = item.frame.height * scale
        return shape
            .fill(Color(nsColor: .textBackgroundColor))
            .overlay { shape.fill(Color.accentColor.opacity(0.4)) }
            .overlay { shape.strokeBorder(Color.accentColor.opacity(0.9), lineWidth: item.isPlaceholder ? 1 : 2) }
            .overlay {
                if !item.isPlaceholder, height >= 40, let image = icon(item.bundleIdentifier) {
                    Image(nsImage: image).resizable().frame(width: 18, height: 18)
                }
            }
            .opacity(item.isPlaceholder ? 0.45 : 1)
            .frame(width: width, height: height)
            .offset(x: item.frame.minX * scale, y: item.frame.minY * scale)
    }

    // MARK: Labels

    /// The labels of the picture, over every window so none covers one. Each window has a chip with
    /// its place in the order and, for an open window, its app's name. `layout` keeps every label
    /// apart from the others.
    private func labels(of sample: LiveSample, scale: CGFloat) -> some View {
        let placed = Self.layout(sample.blocks, selected: selected, scale: scale)
        return ZStack(alignment: .topLeading) {
            ForEach(Array(placed.enumerated()), id: \.offset) { _, label in
                chip(label)
                    .frame(width: label.rect.width, height: label.rect.height)
                    .offset(x: label.rect.minX, y: label.rect.minY)
            }
        }
        .allowsHitTesting(false)
    }

    private func chip(_ label: PlacedLabel) -> some View {
        let shape = RoundedRectangle(cornerRadius: 3, style: .continuous)
        return VStack(spacing: 0) {
            Text(label.text).font(.system(size: Self.fontSize, weight: .semibold)).foregroundStyle(.primary)
            if let name = label.name {
                Text(name).font(.system(size: Self.nameSize)).foregroundStyle(.secondary)
            }
        }
        .lineLimit(1)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: .controlBackgroundColor), in: shape)
        .overlay { shape.strokeBorder(Color.primary.opacity(0.45), lineWidth: 0.5) }
    }

    static let fontSize: CGFloat = 9
    static let nameSize: CGFloat = 8
    /// The places a chip can slide to when its corner is taken.
    static let slides = 12
    static let oneLine: CGFloat = 13
    static let twoLines: CGFloat = 22

    struct PlacedLabel: Equatable {
        var text: String
        /// The app's name, under the order label.
        var name: String?
        var rect: CGRect
    }

    private static func width(_ text: String, size: CGFloat, weight: NSFont.Weight) -> CGFloat {
        ceil((text as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: size, weight: weight)]).width)
    }

    /// The labels' places. The chosen zone's windows come first, each with a chip at its free
    /// corner, the part that no other window of the zone covers. A chip takes the first form that
    /// fits its window and covers no other label: the order and the app's name ("Around 1" over
    /// "Claude"), the order alone, then the short order ("A1"). A short chip that still covers
    /// another slides along its window's edge to free room. A placeholder has no app name, so its
    /// chip has the order only.
    static func layout(_ blocks: [LiveSample.Block], selected: Zone.ID, scale: CGFloat) -> [PlacedLabel] {
        var result: [PlacedLabel] = []
        func scaled(_ frame: CGRect) -> CGRect {
            CGRect(x: frame.minX * scale, y: frame.minY * scale, width: frame.width * scale, height: frame.height * scale)
        }
        func free(_ rect: CGRect) -> Bool {
            !result.contains { $0.rect.insetBy(dx: -0.5, dy: -0.5).intersects(rect) }
        }
        func anchored(width w: CGFloat, height h: CGFloat, in frame: CGRect, corner: WindowLayout.Corner) -> CGRect {
            let inset: CGFloat = 1
            let x = (corner == .topLeft || corner == .bottomLeft) ? frame.minX + inset : frame.maxX - w - inset
            let y = (corner == .topLeft || corner == .topRight) ? frame.minY + inset : frame.maxY - h - inset
            return CGRect(x: x, y: y, width: w, height: h)
        }
        /// The chip moved `step` places along its window: first across (steps 1 to half of `slides`), then down.
        func slid(_ rect: CGRect, by step: Int, corner: WindowLayout.Corner, in frame: CGRect) -> CGRect {
            guard step > 0 else { return rect }
            let toRight: CGFloat = (corner == .topLeft || corner == .bottomLeft) ? 1 : -1
            let toInside: CGFloat = (corner == .topLeft || corner == .topRight) ? 1 : -1
            if step <= slides / 2 { return rect.offsetBy(dx: toRight * CGFloat(step) * (rect.width + 2), dy: 0) }
            return rect.offsetBy(dx: 0, dy: toInside * CGFloat(step - slides / 2) * (rect.height + 2))
        }
        if let block = blocks.first(where: { $0.zone.id == selected }) {
            // Front window first, so it keeps the fullest chip and the ones behind take what is left.
            var inFront: [CGRect] = []
            for item in block.items.reversed() {
                let frame = scaled(item.frame)
                defer { inFront.append(frame) }
                let name = String(item.appName)
                let nameWidth = min(width(name, size: nameSize, weight: .regular), 110, max(20, frame.width - 12))
                var forms: [(text: String, name: String?, w: CGFloat, h: CGFloat)] = [
                    (item.label.title, nil, width(item.label.title, size: fontSize, weight: .semibold) + 8, oneLine),
                    (item.label.shortTitle, nil, width(item.label.shortTitle, size: fontSize, weight: .semibold) + 8, oneLine),
                ]
                if !item.isPlaceholder {
                    forms.insert((item.label.title, name,
                                  max(width(item.label.title, size: fontSize, weight: .semibold), nameWidth) + 8, twoLines),
                                 at: 0)
                }
                // At the free corner first; else slid along the window's top or bottom edge, away
                // from the corner, then along its side. At each place the fullest form that fits.
                var chosen: PlacedLabel?
                search: for step in 0...Self.slides {
                    for (index, form) in forms.enumerated() {
                        let fits = form.w <= frame.width - 2 && form.h <= frame.height - 2
                        guard fits || index == forms.count - 1 else { continue }
                        let rect = slid(anchored(width: form.w, height: form.h, in: frame, corner: item.freeCorner),
                                        by: step, corner: item.freeCorner, in: frame)
                        // A slid chip stays on the part of its window that the windows in front do not cover.
                        let covered = step > 0 && inFront.contains { $0.intersects(rect) }
                        if frame.insetBy(dx: -0.5, dy: -0.5).contains(rect), !covered, free(rect) {
                            chosen = PlacedLabel(text: form.text, name: form.name, rect: rect)
                            break search
                        }
                    }
                }
                if chosen == nil, let short = forms.last {
                    // No room on the part that shows: the short form at the first place of the window
                    // that covers no other label, also under a window in front. With none, no label,
                    // since a label over another label reads as neither.
                    for step in 0...Self.slides {
                        let rect = slid(anchored(width: short.w, height: short.h, in: frame, corner: item.freeCorner),
                                        by: step, corner: item.freeCorner, in: frame)
                        if frame.insetBy(dx: -0.5, dy: -0.5).contains(rect), free(rect) {
                            chosen = PlacedLabel(text: short.text, name: nil, rect: rect)
                            break
                        }
                    }
                }
                if let chosen { result.append(chosen) }
            }
        }
        return result
    }
}
