import AppKit
import ArrangeWindowsFeature
import SwiftUI

/// A small picture of the zones: sample windows placed the way Arrange Now places them on a
/// large screen, each zone in its own colour with its name on its front window. Drawn from the
/// real planner (`ZoneSample`), so it always shows what the zones do. Colours are the system's,
/// so it reads in light and dark mode.
///
/// In the Zones window the picture takes a screen of its own, shows one zone in the accent colour
/// and lets a click on a window choose its zone.
struct ZonePreview: View {
    let setup: ArrangeSetup
    /// The usable area of the sample screen. The zones come out on it as Arrange Now would put them.
    var screen: CGRect = ZoneSample.sampleScreen
    /// The chosen zone, in the accent colour; the others are grey. With none, every zone has a colour.
    var selected: Zone.ID?
    /// Called with the zone of the window that was clicked. With none, a click does nothing.
    var onSelect: ((Zone.ID) -> Void)?

    /// One colour for each zone, by its place in the setup.
    private static let palette: [Color] = [.blue, .orange, .green, .purple, .pink, .teal]

    var body: some View {
        let sample = ZoneSample.make(setup: setup, screen: screen)
        Color.clear
            .aspectRatio(sample.screen.width / sample.screen.height, contentMode: .fit)
            .overlay {
                GeometryReader { proxy in
                    picture(of: sample, scale: proxy.size.width / sample.screen.width)
                }
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Zones: " + sample.blocks.map(\.zone.name).joined(separator: ", "))
    }

    private func picture(of sample: ZoneSample, scale: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(Color.primary.opacity(0.06))
                .overlay { RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(Color.primary.opacity(0.15)) }
            ForEach(Array(sample.blocks.enumerated()), id: \.offset) { index, block in
                let isSelected = selected == block.zone.id
                let tint = selected == nil ? Self.palette[index % Self.palette.count]
                    : isSelected ? Color.accentColor : Color.secondary
                ForEach(Array(block.windows.enumerated()), id: \.offset) { position, frame in
                    let isFront = position == block.windows.count - 1
                    window(frame, scale: scale, tint: tint, emphasis: isSelected,
                           label: isFront ? block.zone : nil)
                        .onTapGesture { onSelect?(block.zone.id) }
                }
            }
        }
        .frame(width: sample.screen.width * scale, height: sample.screen.height * scale, alignment: .topLeading)
    }

    /// An opaque window, so windows that overlap show their edges, tinted with the zone's colour.
    private func window(_ frame: CGRect, scale: CGFloat, tint: Color, emphasis: Bool = false,
                        label zone: Zone?) -> some View {
        let shape = RoundedRectangle(cornerRadius: 3, style: .continuous)
        return shape
            .fill(Color(nsColor: .textBackgroundColor))
            .overlay { shape.fill(tint.opacity(emphasis ? 0.4 : 0.22)) }
            .overlay { shape.strokeBorder(tint.opacity(0.9), lineWidth: emphasis ? 2 : 1) }
            .overlay(alignment: zone.map(Self.labelAlignment) ?? .center) {
                if let zone {
                    Text(zone.name)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .padding(4)
                }
            }
            .frame(width: frame.width * scale, height: frame.height * scale)
            .contentShape(Rectangle())
            .offset(x: frame.minX * scale, y: frame.minY * scale)
    }

    /// The name sits at the corner of the front window that is nearest the zone's place, where no
    /// window of the same zone covers it.
    private static func labelAlignment(of zone: Zone) -> Alignment {
        let horizontal: HorizontalAlignment = switch zone.anchor {
        case .topLeft, .left, .bottomLeft: .leading
        case .topRight, .right, .bottomRight: .trailing
        case .top, .middle, .bottom: .center
        }
        let vertical: VerticalAlignment = switch zone.anchor {
        case .topLeft, .top, .topRight: .top
        case .bottomLeft, .bottom, .bottomRight: .bottom
        case .left, .middle, .right: .center
        }
        return Alignment(horizontal: horizontal, vertical: vertical)
    }
}
