import AppKit
import ObjectiveC
import QuartzCore
import SwiftUI

/// The window of one Dock copy: a clear strip along one edge of a screen that holds the
/// glass, the icons and the name label. It never takes focus, and lets clicks through
/// everywhere but on the Dock itself.
@MainActor
final class DockMirrorWindow: NSPanel {
    let dockView = DockMirrorView()
    /// The screen this copy is on, in top-left screen coordinates.
    private(set) var screenFrame: CGRect = .zero

    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isFloatingPanel = false
        // The Dock's own level; after isFloatingPanel, which resets it.
        level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.dockWindow)))
        hidesOnDeactivate = false
        backgroundColor = .clear
        isOpaque = false
        hasShadow = false
        animationBehavior = .none
        ignoresMouseEvents = true
        // On every space, but not over a full-screen app, where the real Dock does not show
        // either; panels kept over full-screen spaces turned other displays black for others.
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        contentView = dockView
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    // Glass draws frosted in a window that does not look active, and a copy on each screen
    // cannot be key on all of them. Told that it looks active, the glass draws clear: over
    // the same desktop, within 1.2 levels on average of glass in a key window.
    @objc func _hasActiveAppearance() -> Bool { true }
    @objc func _hasActiveAppearanceIgnoringKeyFocus() -> Bool { true }
    @objc func _hasKeyAppearance() -> Bool { true }
    @objc func hasKeyAppearance() -> Bool { true }

    /// Covers the strip of `screen` (top-left coordinates) that the Dock, its magnified
    /// icons and its name label can reach.
    func place(on screen: CGRect, edge: String, depth: CGFloat) {
        screenFrame = screen
        // Whole points, so on a 1x screen nothing inside sits between two pixels.
        let depth = ceil(depth)
        var strip: CGRect
        switch edge {
        case "left": strip = CGRect(x: screen.minX, y: screen.minY, width: depth, height: screen.height)
        case "right": strip = CGRect(x: screen.maxX - depth, y: screen.minY, width: depth, height: screen.height)
        default: strip = CGRect(x: screen.minX, y: screen.maxY - depth, width: screen.width, height: depth)
        }
        strip = strip.intersection(screen)
        let appKitFrame = DockMirrorCoordinates.appKit(strip)
        if frame != appKitFrame { setFrame(appKitFrame, display: true) }
        dockView.origin = strip.origin
    }
}

/// Converts between top-left screen coordinates (accessibility, the window server) and
/// AppKit's bottom-left ones.
enum DockMirrorCoordinates {
    @MainActor static var primaryHeight: CGFloat { NSScreen.screens.first?.frame.height ?? 0 }

    @MainActor static func appKit(_ rect: CGRect) -> CGRect {
        CGRect(x: rect.minX, y: primaryHeight - rect.maxY, width: rect.width, height: rect.height)
    }

    @MainActor static func topLeft(_ rect: CGRect) -> CGRect {
        CGRect(x: rect.minX, y: primaryHeight - rect.maxY, width: rect.width, height: rect.height)
    }

    @MainActor static func topLeft(_ point: CGPoint) -> CGPoint {
        CGPoint(x: point.x, y: primaryHeight - point.y)
    }
}

/// Draws one Dock copy: the Dock's glass, then each item's icon, running dot and badge,
/// and the name label of the item under the pointer.
@MainActor
final class DockMirrorView: NSView {
    /// The window's top-left corner in top-left screen coordinates; layouts come in those.
    var origin: CGPoint = .zero
    private let glass: NSView
    private let iconsView = DockMirrorFlippedView()
    private var itemLayers: [DockMirrorItemLayer] = []
    private let label = DockMirrorLabel()

    override init(frame: NSRect) {
        glass = Self.makeGlass()
        super.init(frame: frame)
        wantsLayer = true
        // A layer of its own (layer-hosting): only then do the dots and separators blend
        // with the glass under them; in AppKit's own layer they blended with nothing.
        let host = CALayer()
        host.isGeometryFlipped = true
        iconsView.layer = host
        iconsView.wantsLayer = true
        addSubview(glass)
        addSubview(iconsView)
        addSubview(label)
        label.isHidden = true
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }

    /// Every click on the copy comes here, not to the glass or the label.
    override func hitTest(_ point: NSPoint) -> NSView? {
        let local = convert(point, from: superview)
        return bounds.contains(local) ? self : nil
    }

    /// The glass the Dock bar is made of: AppKit's glass view in its private variant 3,
    /// which matched the Dock bar exactly (see `DockGlass`). Before macOS 26, a material.
    private static func makeGlass() -> NSView {
        if #available(macOS 26.0, *), NSGlassEffectView.instancesRespond(to: NSSelectorFromString("set_variant:")) {
            let view = NSGlassEffectView()
            view.setValue(3, forKey: "_variant")
            return view
        }
        let view = NSVisualEffectView()
        view.material = .hudWindow
        view.state = .active
        view.blendingMode = .behindWindow
        view.wantsLayer = true
        return view
    }

    /// Shows `items` at the places in `layout`.
    func show(items: [DockMirrorItem], images: [NSImage], layout: DockMirrorLayout, largestIcon: CGFloat,
              showsIndicators: Bool, pressed: Int?, dropTarget: Int?) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        let scale = window?.backingScaleFactor ?? 2
        growing = largestIcon > 0 && layout.slots.contains { abs($0.icon.width - (layout.slots.first?.icon.width ?? 0)) > 0.01 }
        glass.frame = snapped(local(layout.glass), scale: scale)
        if #available(macOS 26.0, *), let glass = glass as? NSGlassEffectView {
            glass.cornerRadius = layout.cornerRadius
        } else {
            glass.layer?.cornerRadius = layout.cornerRadius
            glass.layer?.cornerCurve = .continuous
            glass.layer?.masksToBounds = true
        }
        iconsView.frame = bounds
        guard let host = iconsView.layer else { return }
        while itemLayers.count < items.count {
            let layer = DockMirrorItemLayer()
            host.addSublayer(layer.separator)
            host.addSublayer(layer.dot)
            host.addSublayer(layer)
            itemLayers.append(layer)
        }
        while itemLayers.count > items.count {
            let layer = itemLayers.removeLast()
            for sublayer in [layer, layer.dot, layer.separator] { sublayer.removeFromSuperlayer() }
        }
        for (index, item) in items.enumerated() where index < layout.slots.count {
            let slot = layout.slots[index]
            let layer = itemLayers[index]
            layer.contentsScale = scale
            layer.update(image: item.kind == .separator ? nil : images[index], icon: onWholePoints(local(slot.icon)), largest: largestIcon,
                         badge: item.badge, darkened: pressed == index || dropTarget == index)
            layer.updateDot(at: local(slot.dot), scale: scale, visible: showsIndicators && item.isRunning && item.kind == .app,
                            colour: dotColour, filter: blendFilter)
            layer.updateSeparator(item.kind == .separator ? local(slot.frame) : nil, colour: separatorColour,
                                  thickness: layout.glass.height, filter: blendFilter)
        }
    }

    /// Starts or stops the bounce of a launching app's icon.
    func setBouncing(_ bouncing: Bool, index: Int, height: CGFloat, edge: String) {
        guard itemLayers.indices.contains(index) else { return }
        itemLayers[index].setBouncing(bouncing, height: height, edge: edge)
    }

    /// The name label with its arrow's tip at `tip` (top-left screen coordinates), or none.
    func showLabel(_ title: String?, tip screenTip: CGPoint, edge: String) {
        guard let title, !title.isEmpty else { label.isHidden = true; return }
        label.text = title
        label.setEdge(edge)
        let tip = local(screenTip)
        var frame = DockMirrorLabel.frame(tip: tip, body: DockMirrorLabel.bodySize(for: title), edge: edge)
        // On whole pixels so the text stays sharp.
        let scale = window?.backingScaleFactor ?? 2
        frame.origin.x = (frame.minX * scale).rounded() / scale
        frame.origin.y = (frame.minY * scale).rounded() / scale
        label.frame = frame
        label.isHidden = false
    }

    private func local(_ rect: CGRect) -> CGRect { rect.offsetBy(dx: -origin.x, dy: -origin.y) }

    /// On the screen's pixels, as the Dock draws: the real Dock's icon at 554.7 points was
    /// drawn from 555 on a 1x screen, sharp, where 554.7 blurred it.
    private func snapped(_ rect: CGRect, scale: CGFloat) -> CGRect {
        CGRect(x: (rect.minX * scale).rounded() / scale, y: (rect.minY * scale).rounded() / scale,
               width: (rect.width * scale).rounded() / scale, height: (rect.height * scale).rounded() / scale)
    }
    private func local(_ point: CGPoint) -> CGPoint { CGPoint(x: point.x - origin.x, y: point.y - origin.y) }

    /// An icon at rest starts on a whole point, as the Dock's does: its icon at 350.7 points
    /// was drawn from 351 on a 2x screen and from 555 for 554.7 on a 1x screen. A growing
    /// icon keeps its size between pixels.
    /// A resting icon also gets a whole number of pixels, as the Dock's shrunk icons do (67.82
    /// points drew as 68 pixels, sharp); a growing icon keeps its size between pixels.
    private func onWholePoints(_ rect: CGRect) -> CGRect {
        let scale = window?.backingScaleFactor ?? 2
        let size = rect.width * scale
        let width = abs(size - size.rounded()) < 0.5 && !growing ? size.rounded() / scale : rect.width
        return CGRect(x: rect.minX.rounded(), y: rect.minY.rounded(), width: width, height: width)
    }

    /// Whether any icon is magnified now.
    private var growing = false

    /// The Dock draws its dots and separators darker than the glass under them, not in a
    /// colour of their own ("plus darker": each channel is the glass's plus the grey, less
    /// 255). Measured in light mode on both a 1x and a 2x screen: the dot's grey is 125
    /// (glass 151, 137, 147 gave 21, 8, 18, and darker glass gave pure black), the
    /// separator's 198 (each channel 57 below the glass). Dark mode is not measured yet:
    /// "plus lighter" with the same distance from the other end.
    private var blendFilter: String { isDark ? "plusL" : "plusD" }
    private var dotColour: CGColor { Self.grey(isDark ? 130 : 125) }
    private var separatorColour: CGColor { Self.grey(isDark ? 57 : 198) }

    /// In sRGB: the same value as a plain grey came out as 144 for 125.
    private static func grey(_ value: CGFloat) -> CGColor {
        CGColor(srgbRed: value / 255, green: value / 255, blue: value / 255, alpha: 1)
    }

    private var isDark: Bool { effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua }

    private func resolved(_ colour: NSColor) -> CGColor {
        var result = colour.cgColor
        effectiveAppearance.performAsCurrentDrawingAppearance { result = colour.cgColor }
        return result
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        appearanceChanged()
    }

    /// Set by the feature: redraws with the colours of the new appearance.
    var appearanceChanged: () -> Void = {}

    // MARK: Pointer and drops, passed to the feature.

    var mouseDown: (NSEvent) -> Void = { _ in }
    var mouseUp: (NSEvent) -> Void = { _ in }
    var rightMouseDown: (NSEvent) -> Void = { _ in }
    var dragUpdated: (NSDraggingInfo) -> NSDragOperation = { _ in [] }
    var dragEnded: () -> Void = {}
    var performDrop: (NSDraggingInfo) -> Bool = { _ in false }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { mouseDown(event) }
    override func mouseUp(with event: NSEvent) { mouseUp(event) }
    override func rightMouseDown(with event: NSEvent) { rightMouseDown(event) }
    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation { dragUpdated(sender) }
    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation { dragUpdated(sender) }
    override func draggingExited(_ sender: NSDraggingInfo?) { dragEnded() }
    override func draggingEnded(_ sender: NSDraggingInfo) { dragEnded() }
    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool { performDrop(sender) }
}

/// Holds the item layers in top-left coordinates, like the layouts.
final class DockMirrorFlippedView: NSView {
    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

/// One item: its icon, running dot, badge, or the line of a separator.
@MainActor
final class DockMirrorItemLayer: CALayer {
    private let icon = CALayer()
    private let shade = CALayer()
    private let shadeMask = CALayer()
    /// The dot and the separator blend with the glass only as direct sublayers of the hosting
    /// layer (in a container layer they blended with nothing), so the view adds them there.
    let dot = CALayer()
    private let badge = CALayer()
    let separator = CALayer()
    private var image: NSImage?
    private var shownPixels: Int?
    private var bouncing = false

    /// The window server's own "plus darker" and "plus lighter", which AppKit uses for the
    /// same effect. Core Image's blend filters did nothing here.
    private static func blend(_ layer: CALayer, _ filter: String) {
        guard currentFilter(of: layer) != filter else { return }
        layer.compositingFilter = caFilter(filter)
    }

    private static func currentFilter(of layer: CALayer) -> String? {
        (layer.compositingFilter as? NSObject)?.value(forKey: "type") as? String
    }

    private static func caFilter(_ type: String) -> Any? {
        guard let filterClass = NSClassFromString("CAFilter") as? NSObject.Type else { return nil }
        let make = NSSelectorFromString("filterWithType:")
        guard filterClass.responds(to: make) else { return nil }
        return filterClass.perform(make, with: type)?.takeUnretainedValue()
    }

    private static var badges: [String: CGImage] = [:]

    /// A badge: the red capsule with its number centred in white, at `scale` pixels a point.
    private static func badgeImage(_ text: String, size: CGSize, font: NSFont, scale: CGFloat) -> CGImage? {
        let key = "\(text)|\(size.width)|\(size.height)|\(font.pointSize)|\(scale)"
        if let cached = badges[key] { return cached }
        let width = Int((size.width * scale).rounded()), height = Int((size.height * scale).rounded())
        guard width > 0, height > 0,
              let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue) else { return nil }
        context.scaleBy(x: scale, y: scale)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        let rect = CGRect(origin: .zero, size: size)
        NSColor(srgbRed: 241 / 255, green: 62 / 255, blue: 53 / 255, alpha: 1).setFill()
        NSBezierPath(roundedRect: rect, xRadius: size.height / 2, yRadius: size.height / 2).fill()
        let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor.white]
        let textSize = (text as NSString).size(withAttributes: attributes)
        // Centred on the digits' height, the baseline on a whole pixel.
        let baseline = ((size.height - font.capHeight) / 2 * scale).rounded() / scale
        let x = (((size.width - textSize.width) / 2) * scale).rounded() / scale
        (text as NSString).draw(at: CGPoint(x: x, y: baseline + font.descender), withAttributes: attributes)
        NSGraphicsContext.restoreGraphicsState()
        let image = context.makeImage()
        if badges.count > 200 { badges.removeAll() }
        badges[key] = image
        return image
    }

    /// The bitmaps made from an image live with the image itself, so they go with it.
    private static var bitmapsKey: UInt8 = 0

    /// `image` drawn into a bitmap `pixels` wide, scaled down from its image at least 4 times
    /// that size. Tested against the real Dock at 32 pixels: from the 128-pixel image within
    /// 4.3 to 4.5 levels on average, from the 32-pixel image 14 (jagged edges), and from a
    /// mipmap of the 128-pixel image 8.
    private static func bitmap(of image: NSImage, pixels: Int) -> CGImage? {
        var cached = objc_getAssociatedObject(image, &bitmapsKey) as? [Int: CGImage] ?? [:]
        if let bitmap = cached[pixels] { return bitmap }
        guard pixels > 0, let context = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8,
                                                  bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.displayP3)!,
                                                  bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue) else { return nil }
        context.interpolationQuality = .high
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        let source = image.representations.filter { $0.pixelsWide >= pixels * 4 }.min { $0.pixelsWide < $1.pixelsWide }
            ?? image.representations.max { $0.pixelsWide < $1.pixelsWide }
        let rect = CGRect(x: 0, y: 0, width: pixels, height: pixels)
        if let source { _ = source.draw(in: rect) } else { image.draw(in: rect) }
        NSGraphicsContext.restoreGraphicsState()
        guard let bitmap = context.makeImage() else { return nil }
        cached[pixels] = bitmap
        objc_setAssociatedObject(image, &bitmapsKey, cached, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        return bitmap
    }

    override init() {
        super.init()
        icon.minificationFilter = .trilinear
        icon.contentsGravity = .resizeAspect
        shade.backgroundColor = CGColor(gray: 0, alpha: 0.35)
        shadeMask.contentsGravity = .resizeAspect
        shade.mask = shadeMask
        shade.isHidden = true
        icon.addSublayer(shade)
        badge.contentsGravity = .resize
        for layer in [icon, badge] { addSublayer(layer) }
        for layer in [self, icon, shade, shadeMask, dot, badge, separator] as [CALayer] {
            layer.actions = ["position": NSNull(), "bounds": NSNull(), "contents": NSNull(), "hidden": NSNull(),
                             "frame": NSNull(), "backgroundColor": NSNull(), "string": NSNull()]
        }
    }

    override init(layer: Any) { super.init(layer: layer) }
    required init?(coder: NSCoder) { fatalError() }

    override var contentsScale: CGFloat {
        didSet { for layer in [icon, shade, shadeMask, dot, badge, separator] { layer.contentsScale = contentsScale } }
    }

    func update(image newImage: NSImage?, icon frame: CGRect, largest: CGFloat, badge text: String?, darkened: Bool) {
        // At a whole number of pixels (at rest), the icon is drawn at exactly that size, from
        // the icon's own image for that size, as the Dock does. While it grows, a bitmap at its
        // full magnified size scales down; the layer's own choice of image scaled a smaller
        // one up and looked soft.
        let pixels = frame.width * contentsScale
        let exact = abs(pixels - pixels.rounded()) < 0.01 ? Int(pixels.rounded()) : nil
        let wanted = exact ?? Int(ceil(max(largest, frame.width) * contentsScale))
        if newImage !== image || wanted != shownPixels {
            image = newImage
            shownPixels = wanted
            let contents: Any? = newImage.flatMap { Self.bitmap(of: $0, pixels: wanted) }
            icon.contents = contents
            shadeMask.contents = contents
        }
        icon.isHidden = newImage == nil
        // The bounce moves the icon with a transform, so the frame stays the place at rest.
        icon.bounds = CGRect(origin: .zero, size: frame.size)
        icon.position = CGPoint(x: frame.midX, y: frame.midY)
        shade.frame = icon.bounds
        shadeMask.frame = icon.bounds
        shade.isHidden = !darkened

        // The badge, fitted to the real Dock's pixels at icon size 32 on a 1x screen: a red
        // circle 12.5 points wide, its right edge 0.25 past the icon's and its top 0.25 above
        // the icon's, with the number in 6.5-point system text. A longer number widens it to
        // the text plus 1.3 points each side ("724": 15 points), still from the right edge.
        if let text, newImage != nil {
            let unit = frame.width / 32
            let diameter = 12.5 * unit
            let font = NSFont.systemFont(ofSize: 6.5 * unit)
            let textWidth = (text as NSString).size(withAttributes: [.font: font]).width
            let width = max(diameter, textWidth + 2.6 * unit)
            let scale = contentsScale
            func snap(_ value: CGFloat) -> CGFloat { (value * scale).rounded() / scale }
            badge.frame = CGRect(x: snap(frame.maxX + 0.25 * unit - width), y: snap(frame.minY - 0.25 * unit),
                                 width: snap(width), height: snap(diameter))
            // Drawn as one bitmap at the screen's pixels, the digits on whole pixels: a text
            // layer between pixels drew them dimmer and softer than the Dock's.
            badge.contents = Self.badgeImage(text, size: badge.bounds.size, font: font, scale: scale)
            badge.isHidden = false
        } else {
            badge.isHidden = true
        }
    }

    /// The dot on whole pixels: 4 by 4 on a 1x screen, as measured, and 7 by 7 on a 2x one.
    func updateDot(at centre: CGPoint, scale: CGFloat, visible: Bool, colour: CGColor, filter: String) {
        Self.blend(dot, filter)
        let size = (DockMirrorGeometry.dotDiameter * scale).rounded() / scale
        dot.frame = CGRect(x: ((centre.x - size / 2) * scale).rounded() / scale,
                           y: ((centre.y - size / 2) * scale).rounded() / scale, width: size, height: size)
        dot.cornerRadius = size / 2
        dot.backgroundColor = colour
        dot.isHidden = !visible
    }

    /// A separator is a line 1 point wide, 6 points short of each side of the glass,
    /// measured on the Dock at icon size 32.
    func updateSeparator(_ frame: CGRect?, colour: CGColor, thickness: CGFloat, filter: String) {
        guard let frame else { separator.isHidden = true; return }
        Self.blend(separator, filter)
        let vertical = frame.height > frame.width * 1.5
        let length = thickness - 12
        // At the item's middle rounded to a whole point (measured: 1003.35 drew at 1003).
        separator.frame = vertical
            ? CGRect(x: frame.midX.rounded(), y: (frame.midY - length / 2).rounded(), width: 1, height: length)
            : CGRect(x: (frame.midX - length / 2).rounded(), y: frame.midY.rounded(), width: length, height: 1)
        separator.backgroundColor = colour
        separator.isHidden = false
    }

    /// A launching app's icon jumps away from the screen's edge and falls back, again and
    /// again, until the app has started.
    func setBouncing(_ on: Bool, height: CGFloat, edge: String) {
        guard on != bouncing else { return }
        bouncing = on
        guard on else {
            // The bounce under way ends, then the icon rests.
            icon.removeAnimation(forKey: "bounce")
            return
        }
        let animation = CAKeyframeAnimation(keyPath: edge == "bottom" ? "transform.translation.y" : "transform.translation.x")
        let away: CGFloat = edge == "right" ? -height : edge == "left" ? height : -height
        animation.values = [0, away, 0]
        animation.keyTimes = [0, 0.5, 1]
        animation.timingFunctions = [CAMediaTimingFunction(name: .easeOut), CAMediaTimingFunction(name: .easeIn)]
        animation.duration = 0.6
        animation.repeatCount = .infinity
        icon.add(animation, forKey: "bounce")
    }
}

/// The Dock's name label, measured on the real one: the name in 14-point system text,
/// centred on its capital height, in a capsule 26 points tall and 13.5 points longer than the
/// name at each end, with an arrow 7 points long and 20 wide at its base pointing at the icon.
@MainActor
final class DockMirrorLabel: NSView {
    static let bodyHeight: CGFloat = 26
    /// From the capsule to the point the Dock measures its label from (`labelEdge`).
    static let arrowLength: CGFloat = 8
    static let font = NSFont.systemFont(ofSize: 14)

    private let background: NSView
    private let shape = CAShapeLayer()
    private let textView = DockMirrorLabelText()
    /// Where the arrow points: "bottom" (down at a bottom Dock), "left" or "right".
    private var edge = "bottom"

    var text: String {
        get { textView.text }
        set {
            guard newValue != textView.text else { return }
            textView.text = newValue
            textView.needsDisplay = true
        }
    }

    override init(frame: NSRect) {
        if #available(macOS 26.0, *) {
            // SwiftUI's glass in the bubble's own shape keeps the glass's edge and shadow, as
            // the Dock's label has (a dark line round it: 31 against the Dock's 27 on a 69
            // backdrop). AppKit's glass cut to the shape with a mask lost that edge entirely.
            background = NSHostingView(rootView: DockMirrorBubbleGlass(path: CGMutablePath()))
        } else {
            let material = NSVisualEffectView()
            material.material = .toolTip
            material.state = .active
            background = material
        }
        super.init(frame: frame)
        wantsLayer = true
        background.wantsLayer = true
        addSubview(background)
        addSubview(textView)
        updateTint()
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }

    /// The capsule's size for `title`.
    static func bodySize(for title: String) -> CGSize {
        CGSize(width: ceil((title as NSString).size(withAttributes: [.font: font]).width * 2) / 2 + 27, height: bodyHeight)
    }

    /// The label's frame with the arrow's tip at `tip`, in its superview's coordinates.
    static func frame(tip: CGPoint, body: CGSize, edge: String) -> CGRect {
        switch edge {
        case "left": CGRect(x: tip.x, y: tip.y - body.height / 2, width: body.width + arrowLength, height: body.height)
        case "right": CGRect(x: tip.x - body.width - arrowLength, y: tip.y - body.height / 2,
                             width: body.width + arrowLength, height: body.height)
        default: CGRect(x: tip.x - body.width / 2, y: tip.y - arrowLength - body.height, width: body.width,
                        height: body.height + arrowLength)
        }
    }

    func setEdge(_ edge: String) {
        guard edge != self.edge else { return }
        self.edge = edge
        needsLayout = true
    }

    override func layout() {
        super.layout()
        // Not before the label has its size: at zero the text's frame came out −27 wide.
        guard bounds.width > 27, bounds.height >= Self.bodyHeight else { return }
        let body: CGRect = switch edge {
        case "left": CGRect(x: Self.arrowLength, y: 0, width: bounds.width - Self.arrowLength, height: bounds.height)
        case "right": CGRect(x: 0, y: 0, width: bounds.width - Self.arrowLength, height: bounds.height)
        default: CGRect(x: 0, y: 0, width: bounds.width, height: Self.bodyHeight)
        }
        background.frame = bounds
        let outline = Self.bubble(body: body, edge: edge, in: bounds)
        if #available(macOS 26.0, *), let hosting = background as? NSHostingView<DockMirrorBubbleGlass> {
            hosting.rootView = DockMirrorBubbleGlass(path: outline)
        } else {
            // The material view is not flipped (its origin is bottom left), so the outline,
            // worked out from the top, is turned over to fit it.
            var turn = CGAffineTransform(translationX: 0, y: bounds.height).scaledBy(x: 1, y: -1)
            shape.path = outline.copy(using: &turn)
            background.layer?.mask = shape
        }
        textView.frame = body.offsetBy(dx: Self.textNudge.x, dy: Self.textNudge.y).insetBy(dx: 13.5, dy: 0)
    }

    /// The capsule and its arrow as one outline, traced from the Dock's own on a 1x screen:
    /// the rows below the capsule are 20, 14, 12, 8, 6, 4 and 2 pixels wide, and the arrow's
    /// middle is half a point right of the capsule's. The point the Dock measures its label
    /// from is 8 points below the capsule.
    private static let arrowProfile: [(half: CGFloat, depth: CGFloat)] = [
        (12, 0), (11, 0.5), (7.2, 1.5), (6, 2.5), (4.2, 3.5), (2.9, 4.5), (1.9, 5.5), (1.2, 6.5), (0, 7.1),
    ]
    static let arrowShift: CGFloat = 0.5

    private static func bubble(body: CGRect, edge: String, in bounds: CGRect) -> CGPath {
        let path = CGMutablePath()
        path.addRoundedRect(in: body, cornerWidth: body.height / 2, cornerHeight: body.height / 2)
        let arrow = CGMutablePath()
        // Points down one side of the arrow and back up the other, from the capsule outwards.
        func point(_ along: CGFloat, _ out: CGFloat) -> CGPoint {
            switch edge {
            case "left": CGPoint(x: body.minX + 0.5 - out, y: body.midY + along)
            case "right": CGPoint(x: body.maxX - 0.5 + out, y: body.midY + along)
            default: CGPoint(x: body.midX + arrowShift + along, y: body.maxY - 0.5 + out)
            }
        }
        let side = arrowProfile.map { point(-$0.half, $0.depth) }
        let other = arrowProfile.reversed().dropFirst().map { point($0.half, $0.depth) }
        arrow.addLines(between: side + other)
        arrow.closeSubpath()
        // One outline, not two shapes on top of each other: the glass draws its edge along
        // every outline, and with two it drew a line across the top of the arrow (the user saw
        // it; measured as a dark then a bright row there, which the Dock's label does not have).
        return path.union(arrow)
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateTint()
    }

    /// Moves the name from the middle of the capsule to where the Dock draws it: measured, the
    /// Dock's letters start 14 points into the capsule and their tops 8 points down.
    static var textNudge = CGPoint(x: -0.5, y: -0.6)  // tuned: 3.17 levels from the Dock's label, the least

    /// Plain regular glass, measured in place of the Dock's own label over a dark, a mid-grey
    /// and a white background: within 1.05, 0.89 and 0.21 levels on average (clear glass with
    /// a white tint of 0.32 was 16.9, 11.9 and 4.1). Regular glass also goes solid with Reduce
    /// Transparency, as the Dock's label does.
    private func updateTint() {}
}

/// The label's name, drawn centred on its capital height in the label's colour.
@MainActor
final class DockMirrorLabelText: NSView {
    var text = ""
    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func draw(_ dirtyRect: NSRect) {
        let font = DockMirrorLabel.font
        let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor.labelColor]
        // Measured: the capitals' tops 8 points below the capsule's top, so centred on them.
        let capTop = (bounds.height - font.capHeight) / 2
        let baseline = capTop + font.capHeight
        (text as NSString).draw(at: CGPoint(x: 0, y: baseline - font.ascender), withAttributes: attributes)
    }
}

/// Regular glass in the label's bubble shape (the outline in top-left coordinates, as SwiftUI's).
@available(macOS 26.0, *)
struct DockMirrorBubbleGlass: View {
    let outline: Path

    init(path: CGPath) { outline = Path(path) }

    private struct Outline: Shape {
        let outline: Path
        func path(in rect: CGRect) -> Path { outline }
    }

    var body: some View {
        Color.clear.glassEffect(.regular, in: Outline(outline: outline))
    }
}
