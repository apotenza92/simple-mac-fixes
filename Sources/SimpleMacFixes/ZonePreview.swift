import AppKit
import ArrangeWindowsFeature
import SwiftUI

/// A small picture of the zones: sample windows placed the way Arrange Now places them on a
/// large screen, each zone in its own colour with its name on its front window. Drawn from the
/// real planner (`ZoneSample`), so it always shows what the zones do. Colours are the system's,
/// so it reads in light and dark mode.
///
/// This is the small picture in Settings: sample windows, with no labels. The Zones window has
/// its own large preview of the windows that are open now (`LivePreview`).
struct ZonePreview: View {
    let setup: ArrangeSetup
    /// The usable area of the sample screen. The zones come out on it as Arrange Now would put them.
    var screen: CGRect = ZoneSample.sampleScreen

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
                let tint = Self.palette[index % Self.palette.count]
                ForEach(Array(block.windows.enumerated()), id: \.offset) { position, frame in
                    let isFront = position == block.windows.count - 1
                    window(frame, scale: scale, tint: tint, label: isFront ? block.zone : nil)
                }
            }
        }
        .frame(width: sample.screen.width * scale, height: sample.screen.height * scale, alignment: .topLeading)
    }

    /// An opaque window, so windows that overlap show their edges, tinted with the zone's colour.
    private func window(_ frame: CGRect, scale: CGFloat, tint: Color, label zone: Zone?) -> some View {
        let shape = RoundedRectangle(cornerRadius: 3, style: .continuous)
        return shape
            .fill(Color(nsColor: .textBackgroundColor))
            .overlay { shape.fill(tint.opacity(0.22)) }
            .overlay { shape.strokeBorder(tint.opacity(0.9), lineWidth: 1) }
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
