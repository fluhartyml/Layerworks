//
//  LayerModel.swift
//  Layerworks
//
//  Created by Michael Fluharty on 11/25/26.
//

import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
import CryptoKit
import CoreImage
import CoreImage.CIFilterBuiltins

// REM: Blueprint 004 / 036 — the layer model. An ordered stack (index 0 = bottom), never
// flattened until export. Light and Dark are the bottom two layers and become the two
// appearances of an Icon Set export; they start blank and take a solid fill from the paint
// bucket (Image Producer's 2026-06-10 ruling: the opaque floor is what keeps an icon from being
// clear). Content layers are transparent.
//
// REM: Blueprint 006 — pictures are real PNG files inside the package, never base64 in JSON.
// Each picture is stored ONCE under its content hash (Images/<hash>.png), so every History step
// that shows the same pixels shares one file. That is the "lossless shrink" Optimize History
// used to do by hand, done on every Save.

nonisolated enum LayerRole: String, Codable, Equatable, Sendable {
    case light, dark, content
    var isBackground: Bool { self != .content }
}

nonisolated struct Layer: Identifiable, Codable, Equatable, Sendable {
    var id = UUID()
    var name: String
    var role: LayerRole
    var isVisible = true
    var opacity: Double = 1
    /// Layers sharing a link group move and resize together; each stays editable (036).
    var linkGroup: UUID?
    /// Solid fill as "#RRGGBB" — the backgrounds' floor color. nil = clear.
    var fillHex: String?
    /// Content hash of this layer's picture in the package's Images folder. nil = empty.
    var image: String?
    /// Where the picture sits, in canvas pixels from the top left. nil = the whole canvas.
    /// A canvas resize keeps each picture its own size, centered (never stretched).
    var frame: PixelRect?
    /// Pen (Pixels) square size for this layer, in canvas pixels (050: each layer has its own).
    var gridSize: Int?
    /// Turn in degrees around the frame's center (045: Rotation slider). nil = upright.
    var rotation: Double?
    /// Blend with the layers below (039 Blend): a Core Graphics blend mode name; nil = normal.
    var blendMode: String?
    /// A text layer's words and style (053). Its picture is drawn from this, so it stays editable.
    var text: TextContent?
    /// A symbol layer's SF Symbol and color (054).
    var symbol: SymbolContent?

    static func newPicture() -> [Layer] {
        // REM: HIS WORD 2026-11-30: "the background light and dark layers probably should have
        // black and white layer fills already and both probably should have hidden eyeballs".
        [Layer(name: "Light", role: .light, isVisible: false, fillHex: "#FFFFFF"),
         Layer(name: "Dark", role: .dark, isVisible: false, fillHex: "#000000"),
         Layer(name: "Layer 1", role: .content)]
    }
}

nonisolated struct TextContent: Codable, Equatable, Sendable {
    var string: String
    var fontName: String = "Helvetica"
    /// In canvas pixels.
    var size: Double = 96
    var colorHex: String = "#000000"
    var bold = false
    var italic = false
    var underline = false
    /// Outline edge in a palette color (053); nil = none.
    var outlineHex: String?
    var outlineWidth: Double = 4
    /// 3D / extruded letters (053; Image Producer's Text3D): depth in pixels; nil = flat.
    var depth: Double?
    /// Turn (left/right) and tilt (up/down) of the 3D letters, in degrees.
    var turn: Double = 25
    var tilt: Double = -15
}

nonisolated struct SymbolContent: Codable, Equatable, Sendable {
    var name: String
    var colorHex: String
}

/// A rectangle in canvas pixels, top-left origin.
nonisolated struct PixelRect: Codable, Equatable, Sendable {
    var x: Int, y: Int, width: Int, height: Int
}

/// The eight starting colors (044) — Image Producer's crayon box, so palettes match.
nonisolated enum Palette {
    static let starting = ["#000000", "#FFFFFF", "#FF3B30", "#FF9500",
                           "#FFCC00", "#34C759", "#007AFF", "#AF52DE"]
    static let minimum = 8
    static let maximum = 24

    /// Keeps valid #RRGGBB colors, pads to 8 with the starting set, caps at 24.
    static func normalized(_ colors: [String]) -> [String] {
        var out = colors.map { $0.uppercased() }.filter { Compositor.cgColor(hex: $0) != nil && $0.count == 7 }
        if out.count < minimum { out += starting.dropFirst(out.count).prefix(minimum - out.count) }
        return Array(out.prefix(maximum))
    }
}

/// A `.iconpalette` file — Image Producer's format, so palettes move between both apps.
nonisolated struct PaletteFile: Codable, Sendable {
    var schemaVersion = 1
    var name: String
    var colors: [String]
}

/// One step of History (037): a full, restorable layer stack. Pictures are shared by hash,
/// so a step costs only its JSON plus any picture no other step has.
nonisolated struct HistoryStep: Identifiable, Codable, Equatable, Sendable {
    var id = UUID()
    var title: String
    var date = Date()
    var layers: [Layer]
    var canvasWidth: Int
    var canvasHeight: Int
}

/// What is written to `manifest.json`.
nonisolated struct ProjectManifest: Codable, Equatable, Sendable {
    /// 1 = step-1 files (canvas only). 2 = layers + History.
    var layerworksFormat: Int = 2
    var canvasWidth: Int
    var canvasHeight: Int
    /// Print resolution. Blueprint 003: 300 dpi by default.
    var ppi: Int = 300
    var layers: [Layer] = []
    var history: [HistoryStep] = []
    /// The step the picture is showing. Always the last step unless the user is looking back.
    var historyCursor: Int = 0
    /// The document palette (044): every color in the app comes from it.
    var palette: [String] = Palette.starting
    /// The mask (048): what exports keep. nil = the whole canvas.
    var mask: MaskSpec?
    /// The Lightbox's frames (058), oldest first.
    var frames: [AnimFrame] = []
    /// Print setup (043): bleed, safe margin, crop / registration marks, RGB or CMYK.
    var printSetup = PrintSetup()
    /// The Storyboard (066): frame holds, transitions and a soundtrack. Empty = Lightbox speed.
    var storyboard = StoryboardSpec()

    init(canvasWidth: Int, canvasHeight: Int, ppi: Int = 300, layers: [Layer] = Layer.newPicture()) {
        self.canvasWidth = canvasWidth
        self.canvasHeight = canvasHeight
        self.ppi = ppi
        self.layers = layers
        self.history = [HistoryStep(title: "Original", layers: layers,
                                    canvasWidth: canvasWidth, canvasHeight: canvasHeight)]
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        layerworksFormat = try c.decode(Int.self, forKey: .layerworksFormat)
        canvasWidth = try c.decode(Int.self, forKey: .canvasWidth)
        canvasHeight = try c.decode(Int.self, forKey: .canvasHeight)
        ppi = try c.decodeIfPresent(Int.self, forKey: .ppi) ?? 300
        // A step-1 file has no layers: it opens as a new picture of its size.
        layers = try c.decodeIfPresent([Layer].self, forKey: .layers) ?? Layer.newPicture()
        history = try c.decodeIfPresent([HistoryStep].self, forKey: .history) ?? []
        if history.isEmpty {
            history = [HistoryStep(title: "Original", layers: layers,
                                   canvasWidth: canvasWidth, canvasHeight: canvasHeight)]
        }
        palette = Palette.normalized(try c.decodeIfPresent([String].self, forKey: .palette) ?? Palette.starting)
        mask = try c.decodeIfPresent(MaskSpec.self, forKey: .mask)
        frames = try c.decodeIfPresent([AnimFrame].self, forKey: .frames) ?? []
        printSetup = try c.decodeIfPresent(PrintSetup.self, forKey: .printSetup) ?? PrintSetup()
        storyboard = try c.decodeIfPresent(StoryboardSpec.self, forKey: .storyboard) ?? StoryboardSpec()
        historyCursor = min(max(try c.decodeIfPresent(Int.self, forKey: .historyCursor) ?? history.count - 1, 0),
                            history.count - 1)
    }
}

// MARK: - Image Producer files (Walk Q3: old files still open)

/// Reads an Image Producer manifest. REM: this is a READER of its saved format, not a copy of
/// its code. Layer names, order, roles, background fills, visibility, opacity and links come
/// across, and so does what each layer DRAWS (its "elements").
/// REM: his word 2026-12-02 10:2x: "i have layeworks on my ipad and the canvas is empty while all
/// the layers have green eyeballs" → "yes fix it". Until then every layer came in with no picture,
/// and editing such a file would have saved over the art. Placement follows Image Producer's
/// compositor (ImageCompositeView.elementView): a picture or symbol fits a square box whose side is
/// scale × the canvas's short edge, centered at center × canvas size, turned clockwise by
/// rotationDegrees; pixel art fills the whole canvas. One element keeps its own pixels in a frame
/// (stays movable at full quality); a layer holding several is flattened into one canvas picture.
nonisolated enum ImageProducerImport {
    struct Manifest: Decodable {
        var canvasSize: Int?
        var canvasWidth: Int?
        var canvasHeight: Int?
        var ppi: Double?
        var layers: [OldLayer]?
        var palette: [String]?
    }

    struct OldLayer: Decodable {
        var id: UUID?
        var name: String
        var isVisible: Bool?
        var opacity: Double?
        var linkGroup: UUID?
        var role: OldRole
        var transform: OldTransform?
        var elements: [OldElement]?
        var glow: OldGlow?
    }

    /// Image Producer's live layer glow (GlowTool.swift, LayerGlow).
    struct OldGlow: Decodable {
        var isEnabled: Bool?
        var style: String?
        var innerHex: String?
        var outerHex: String?
        var radiusFraction: Double?
        var intensity: Double?
    }

    struct OldTransform: Decodable {
        var center: [Double]?
        var scale: Double?
        var rotationDegrees: Double?
        /// Width ÷ height of the layer's content; nil = square (Image Producer's legacy default).
        var contentAspect: Double?
    }

    /// Swift's coding of `enum ElementContent { case pixels(_), image(_), text(_), symbol(_) }`.
    /// An element this reader doesn't know decodes as `.unknown` instead of failing the file.
    struct OldElement: Decodable {
        enum Kind { case picture(Data, pixelArt: Bool), symbol(name: String, tintHex: String), text(OldText), unknown }
        var kind: Kind = .unknown
        private enum Keys: String, CodingKey { case content }
        private enum KindKeys: String, CodingKey { case pixels, image, text, symbol }
        private enum PayloadKeys: String, CodingKey { case _0 }
        private struct PNG: Decodable { var pngData: Data? }
        private struct Symbol: Decodable { var systemName: String?; var tintHex: String? }
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: Keys.self)
            guard let k = try? c.nestedContainer(keyedBy: KindKeys.self, forKey: .content) else { return }
            func payload<T: Decodable>(_ key: KindKeys, _ type: T.Type) -> T? {
                (try? k.nestedContainer(keyedBy: PayloadKeys.self, forKey: key))
                    .flatMap { try? $0.decode(T.self, forKey: ._0) }
            }
            if let p = payload(.image, PNG.self), let d = p.pngData, !d.isEmpty {
                kind = .picture(d, pixelArt: false)
            } else if let p = payload(.pixels, PNG.self), let d = p.pngData, !d.isEmpty {
                kind = .picture(d, pixelArt: true)
            } else if let s = payload(.symbol, Symbol.self), let name = s.systemName {
                kind = .symbol(name: name, tintHex: s.tintHex ?? "#000000")
            } else if let t = payload(.text, OldText.self) {
                kind = .text(t)
            }
        }
    }

    struct OldText: Decodable {
        var string: String?
        var fontName: String?
        /// Point size as a fraction of the canvas's short edge.
        var sizeFraction: Double?
        var colorHex: String?
        var bold: Bool?
        var italic: Bool?
        var underline: Bool?
        var outline: Bool?
        var outlineWidth: Double?
        var outlineColorHex: String?
    }

    /// Swift's coding of `case background(_ role: BackgroundRole, fillHex: String?)` / `case content`.
    struct OldRole: Decodable {
        var role: LayerRole
        var fillHex: String?
        private enum Keys: String, CodingKey { case background, content }
        private enum BackgroundKeys: String, CodingKey { case _0, fillHex }
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: Keys.self)
            if c.contains(.background) {
                let b = try c.nestedContainer(keyedBy: BackgroundKeys.self, forKey: .background)
                role = (try b.decodeIfPresent(String.self, forKey: ._0)) == "dark" ? .dark : .light
                fillHex = try b.decodeIfPresent(String.self, forKey: .fillHex)
            } else {
                role = .content
            }
        }
    }

    /// The manifest plus the pictures it brings in, keyed the way `PackageLayout` stores them, and
    /// how many elements could not be brought across.
    /// REM: Grok's build 36 audit 2026-12-02 12:40, should-fix 1: "Unknown elements are dropped
    /// silently ... Consider counting them and telling the person on open." The count reaches the
    /// document, which says so when the file opens.
    static func manifest(from data: Data) throws -> (ProjectManifest, [String: Data], skipped: Int) {
        let old = try JSONDecoder().decode(Manifest.self, from: data)
        let width = old.canvasWidth ?? old.canvasSize ?? 1024
        let height = old.canvasHeight ?? old.canvasSize ?? 1024
        var blobs: [String: Data] = [:]
        var skipped = 0
        let layers: [Layer] = (old.layers ?? []).flatMap { o -> [Layer] in
            var layer = Layer(id: o.id ?? UUID(), name: o.name, role: o.role.role,
                              isVisible: o.isVisible ?? true, opacity: o.opacity ?? 1,
                              linkGroup: o.linkGroup, fillHex: o.role.fillHex, image: nil)
            if layer.role == .content {
                skipped += content(of: o, into: &layer, width: width, height: height, blobs: &blobs)
            }
            if let g = o.glow, g.isEnabled ?? true, layer.role == .content, layer.image != nil,
               let halo = glowLayer(g, under: layer, width: width, height: height, blobs: &blobs) {
                return [halo, layer]
            }
            return [layer]
        }
        var manifest = ProjectManifest(canvasWidth: width, canvasHeight: height,
                                       ppi: Int((old.ppi ?? 72).rounded()),
                                       layers: layers.isEmpty ? Layer.newPicture() : layers)
        manifest.palette = Palette.normalized(old.palette ?? Palette.starting)
        return (manifest, blobs, skipped)
    }

    /// REM: Grok's 13:39 note agreed glow is next after his TestFlight reports: in "Mediaworks Top
    /// Shelf" black text on black only shows through its white glow, so without it the import was
    /// invisible. Layerworks has no live glow, so the halo is drawn ONCE, the way Image Producer's
    /// GlowHalo draws it (7 passes, outermost first: color mask, blur maxRadius·(1 − 0.85t), opacity
    /// (0.16 + 0.34t)·intensity, maxRadius = radiusFraction × short edge), into its own layer just
    /// under the art. The art above stays a movable picture / editable text layer; the glow layer can
    /// be hidden, moved or deleted like any other.
    private static func glowLayer(_ g: OldGlow, under art: Layer, width: Int, height: Int,
                                  blobs: inout [String: Data]) -> Layer? {
        let mask = Bitmap(layer: art, blobs: blobs, canvasWidth: width, canvasHeight: height)
        guard let src = mask.cgImage() else { return nil }
        let input = CIImage(cgImage: src)
        let passes = 7
        let inner = RGBA(hex: g.innerHex ?? "#00A2FF") ?? RGBA(r: 0, g: 162, b: 255)
        let outer = RGBA(hex: g.outerHex ?? "#FF2D55") ?? RGBA(r: 255, g: 45, b: 85)
        let plasma = g.style == "plasma"
        let maxRadius = max(0.5, (g.radiusFraction ?? 0.05) * Double(min(width, height)))
        var halo: CIImage?
        for i in 0..<passes {
            let t = Double(i) / Double(passes - 1)
            func mix(_ a: UInt8, _ b: UInt8) -> CGFloat { CGFloat(Double(a) + (Double(b) - Double(a)) * t) / 255 }
            let r = plasma ? mix(outer.r, inner.r) : CGFloat(inner.r) / 255
            let gg = plasma ? mix(outer.g, inner.g) : CGFloat(inner.g) / 255
            let b = plasma ? mix(outer.b, inner.b) : CGFloat(inner.b) / 255
            let alpha = min(1, (0.16 + 0.34 * t) * (g.intensity ?? 1))
            let tint = CIFilter.colorMatrix()
            tint.inputImage = input
            tint.rVector = CIVector(x: 0, y: 0, z: 0, w: 0)
            tint.gVector = CIVector(x: 0, y: 0, z: 0, w: 0)
            tint.bVector = CIVector(x: 0, y: 0, z: 0, w: 0)
            tint.aVector = CIVector(x: 0, y: 0, z: 0, w: CGFloat(alpha))
            tint.biasVector = CIVector(x: r, y: gg, z: b, w: 0)
            guard let colored = tint.outputImage?.premultiplyingAlpha() else { continue }
            let blur = CIFilter.gaussianBlur()
            blur.inputImage = colored.clampedToExtent()
            blur.radius = Float(maxRadius * (1 - 0.85 * t))
            guard let blurred = blur.outputImage?.cropped(to: input.extent) else { continue }
            halo = halo.map { blurred.composited(over: $0) } ?? blurred
        }
        guard let halo, let image = Effects.ci.createCGImage(halo, from: input.extent),
              let png = Compositor.pngData(image) else { return nil }
        let key = PackageLayout.hash(png)
        blobs[key] = png
        var layer = Layer(name: art.name + " Glow", role: .content)
        layer.isVisible = art.isVisible
        layer.opacity = art.opacity
        layer.linkGroup = art.linkGroup
        layer.image = key
        return layer
    }

    /// One element drawn ready to place: its picture, its frame in canvas pixels, and what keeps
    /// it editable in Layerworks (a symbol or text layer).
    private struct Placed {
        var picture: CGImage
        var png: Data
        var frame: PixelRect?
        var symbol: SymbolContent?
        var text: TextContent?
    }

    /// Returns how many of the layer's elements could not be drawn (unknown kind or unreadable).
    @discardableResult
    private static func content(of o: OldLayer, into layer: inout Layer, width: Int, height: Int,
                                blobs: inout [String: Data]) -> Int {
        let t = o.transform
        let cx = (t?.center?.first ?? 0.5) * Double(width)
        let cy = ((t?.center?.count ?? 0) > 1 ? t!.center![1] : 0.5) * Double(height)
        let box = (t?.scale ?? 1) * Double(min(width, height))
        let rotation = t?.rotationDegrees ?? 0

        /// Image Producer's `.scaledToFit()` inside the square box, centered on the layer's center.
        func fitted(_ w: Int, _ h: Int) -> PixelRect {
            let s = box / Double(max(w, h, 1))
            let fw = max(1, Int((Double(w) * s).rounded())), fh = max(1, Int((Double(h) * s).rounded()))
            return PixelRect(x: Int((cx - Double(fw) / 2).rounded()), y: Int((cy - Double(fh) / 2).rounded()),
                             width: fw, height: fh)
        }

        let placed: [Placed] = (o.elements ?? []).compactMap { e in
            switch e.kind {
            case .picture(let data, let pixelArt):
                guard let image = Compositor.decode(data) else { return nil }
                // Pixel art fills the whole canvas (frame nil), as in Image Producer.
                return Placed(picture: image, png: data, frame: pixelArt ? nil : fitted(image.width, image.height))
            case .symbol(let name, let tint):
                let s = SymbolContent(name: name, colorHex: tint)
                guard let image = ContentRender.symbol(s, points: CGFloat(box)),
                      let png = Compositor.pngData(image) else { return nil }
                return Placed(picture: image, png: png, frame: fitted(image.width, image.height), symbol: s)
            case .text(let old):
                var text = TextContent(string: old.string ?? "A")
                if let f = old.fontName, f != "SF Pro" { text.fontName = f }
                // REM: Grok's build 36 audit 2026-12-02 12:40, should-fix 3 ("Text placement uses
                // the rendered text image's size ... confirm it lands where Image Producer puts
                // it"). Image Producer's TextElementView ignores sizeFraction: the font size is the
                // text box's height (contentSize.height × short edge), shrunk until the text fits
                // the box (.minimumScaleFactor), centered on the layer's center. Same here.
                let aspect = t?.contentAspect ?? 1
                let scale = t?.scale ?? 1
                let ref = Double(min(width, height))
                let boxW = (aspect >= 1 ? scale : scale * aspect) * ref
                let boxH = (aspect >= 1 ? scale / aspect : scale) * ref
                text.size = max(1, boxH)
                text.colorHex = old.colorHex ?? "#000000"
                text.bold = old.bold ?? false
                text.italic = old.italic ?? false
                text.underline = old.underline ?? false
                if old.outline == true {
                    text.outlineHex = old.outlineColorHex ?? "#000000"
                    text.outlineWidth = old.outlineWidth ?? 2
                }
                guard var image = ContentRender.text(text) else { return nil }
                let fit = min(1, boxW / Double(max(image.width, 1)), boxH / Double(max(image.height, 1)))
                if fit < 1 {
                    text.size = max(1, text.size * fit)
                    guard let smaller = ContentRender.text(text) else { return nil }
                    image = smaller
                }
                guard let png = Compositor.pngData(image) else { return nil }
                let frame = PixelRect(x: Int((cx - Double(image.width) / 2).rounded()),
                                      y: Int((cy - Double(image.height) / 2).rounded()),
                                      width: image.width, height: image.height)
                return Placed(picture: image, png: png, frame: frame, text: text)
            case .unknown:
                return nil
            }
        }

        let skipped = (o.elements ?? []).count - placed.count
        if placed.count == 1, let p = placed.first {
            let key = PackageLayout.hash(p.png)
            blobs[key] = p.png
            layer.image = key
            layer.frame = p.frame
            layer.rotation = (rotation == 0 || p.frame == nil) ? nil : rotation
            layer.symbol = p.symbol
            layer.text = p.text
        } else if placed.count > 1 {
            // Several elements on one layer: flatten them, bottom to top, into one canvas picture.
            guard let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return skipped + placed.count }
            let rect = CGRect(x: 0, y: 0, width: width, height: height)
            for p in placed {
                var temp = Layer(name: "", role: .content)
                temp.frame = p.frame
                temp.rotation = p.frame == nil ? nil : rotation
                Compositor.drawPicture(p.picture, layer: temp, canvasWidth: width, canvasHeight: height,
                                       in: ctx, rect: rect)
            }
            guard let flat = ctx.makeImage(), let png = Compositor.pngData(flat) else { return skipped + placed.count }
            let key = PackageLayout.hash(png)
            blobs[key] = png
            layer.image = key
        }
        return skipped
    }
}

// MARK: - Package layout

/// The package's folder layout, kept in one place so reader and writer cannot drift.
nonisolated enum PackageLayout {
    static let manifestName = "manifest.json"
    static let imagesFolder = "Images"
    static let soundsFolder = "Sounds"
    /// Blueprint 023a: Finder, Files, Spotlight and Open panels read a package's
    /// QuickLook/Thumbnail.png, so the file icon shows the picture.
    static let quickLookFolder = "QuickLook"
    static let thumbnail = "Thumbnail.png"

    /// Reads a package: a Layerworks manifest, or an Image Producer one.
    static func read(_ wrapper: FileWrapper) throws -> (ProjectManifest, [String: Data]) {
        let (manifest, blobs, _) = try readCounting(wrapper)
        return (manifest, blobs)
    }

    /// `read`, plus how many Image Producer elements could not be brought across (0 for a
    /// Layerworks file).
    static func readCounting(_ wrapper: FileWrapper) throws -> (ProjectManifest, [String: Data], skipped: Int) {
        guard wrapper.isDirectory,
              let data = wrapper.fileWrappers?[manifestName]?.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        var manifest: ProjectManifest
        var blobs: [String: Data] = [:]
        var skipped = 0
        if let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           object["layerworksFormat"] != nil {
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            manifest = try decoder.decode(ProjectManifest.self, from: data)
        } else {
            // An Image Producer file carries its pictures inside the manifest.
            (manifest, blobs, skipped) = try ImageProducerImport.manifest(from: data)
        }
        // REM: HIS YES 2026-12-04 19:3x ("code them please") to: "when a file opens, a Light layer
        // or Dark layer that has nothing on it gets white or black, and it keeps its eye setting."
        // Files made before the 2026-11-30 fills (his Archive Keeper picture, made 11-26) opened
        // with clear Light / Dark layers, so the checkerboard showed through. Only a layer with no
        // fill, picture, text or symbol is touched; its eye and everything else stay as saved.
        for i in manifest.layers.indices {
            let layer = manifest.layers[i]
            guard layer.role.isBackground, layer.fillHex == nil, layer.image == nil,
                  layer.text == nil, layer.symbol == nil else { continue }
            manifest.layers[i].fillHex = layer.role == .light ? "#FFFFFF" : "#000000"
        }
        for (name, file) in wrapper.fileWrappers?[imagesFolder]?.fileWrappers ?? [:] {
            if let bytes = file.regularFileContents {
                blobs[(name as NSString).deletingPathExtension] = bytes
            }
        }
        // 066: the soundtrack's bytes, by key (the file name without its extension).
        for (name, file) in wrapper.fileWrappers?[soundsFolder]?.fileWrappers ?? [:] {
            if let bytes = file.regularFileContents {
                blobs[(name as NSString).deletingPathExtension] = bytes
            }
        }
        return (manifest, blobs, skipped)
    }

    static func wrapper(for manifest: ProjectManifest, blobs: [String: Data]) throws -> FileWrapper {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let manifestFile = FileWrapper(regularFileWithContents: try encoder.encode(manifest))
        manifestFile.preferredFilename = manifestName
        var children: [String: FileWrapper] = [manifestName: manifestFile]

        // Only pictures some layer or step still uses are written.
        var images: [String: FileWrapper] = [:]
        for key in referencedImages(manifest) {
            guard let bytes = blobs[key] else { continue }
            let file = FileWrapper(regularFileWithContents: bytes)
            file.preferredFilename = key + ".png"
            images[key + ".png"] = file
        }
        let imagesDir = FileWrapper(directoryWithFileWrappers: images)
        imagesDir.preferredFilename = imagesFolder
        children[imagesFolder] = imagesDir

        if let sound = manifest.storyboard.soundtrack, let bytes = blobs[sound.key] {
            let name = sound.key + "." + sound.fileExtension
            let file = FileWrapper(regularFileWithContents: bytes)
            file.preferredFilename = name
            let soundsDir = FileWrapper(directoryWithFileWrappers: [name: file])
            soundsDir.preferredFilename = soundsFolder
            children[soundsFolder] = soundsDir
        }

        if let png = Compositor.png(layers: manifest.layers, blobs: blobs,
                                    width: manifest.canvasWidth, height: manifest.canvasHeight,
                                    maxSide: 512) {
            let thumb = FileWrapper(regularFileWithContents: png)
            thumb.preferredFilename = thumbnail
            let folder = FileWrapper(directoryWithFileWrappers: [thumbnail: thumb])
            folder.preferredFilename = quickLookFolder
            children[quickLookFolder] = folder
        }
        return FileWrapper(directoryWithFileWrappers: children)
    }

    static func referencedImages(_ manifest: ProjectManifest) -> Set<String> {
        var keys = Set(manifest.layers.compactMap(\.image))
        for f in manifest.frames { keys.insert(f.image); keys.formUnion(f.layers.compactMap(\.image)) }
        for step in manifest.history { keys.formUnion(step.layers.compactMap(\.image)) }
        return keys
    }

    static func hash(_ data: Data) -> String {
        SHA256.hash(data: data).prefix(16).map { String(format: "%02x", $0) }.joined()
    }
}

// MARK: - Compositing

/// Draws a layer stack bottom to top. Used by the file icon, Merge and (later) export.
nonisolated enum Compositor {
    static func image(layers: [Layer], blobs: [String: Data], width: Int, height: Int,
                      maxSide: Int? = nil, onlyVisible: Bool = true) -> CGImage? {
        var w = max(width, 1), h = max(height, 1)
        if let maxSide, max(w, h) > maxSide {
            let s = Double(maxSide) / Double(max(w, h))
            w = max(1, Int(Double(w) * s)); h = max(1, Int(Double(h) * s))
        }
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        let rect = CGRect(x: 0, y: 0, width: w, height: h)
        for layer in layers where layer.isVisible || !onlyVisible {
            ctx.saveGState()
            ctx.setAlpha(layer.opacity)
            if let mode = layer.blendMode.flatMap(LayerBlend.init(rawValue:)) { ctx.setBlendMode(mode.cgMode) }
            if let hex = layer.fillHex, let color = cgColor(hex: hex) {
                ctx.setFillColor(color)
                ctx.fill(rect)
            }
            if let key = layer.image, let data = blobs[key], let picture = decode(data) {
                drawPicture(picture, layer: layer, canvasWidth: width, canvasHeight: height, in: ctx, rect: rect)
            }
            ctx.restoreGState()
        }
        return ctx.makeImage()
    }

    static func png(layers: [Layer], blobs: [String: Data], width: Int, height: Int,
                    maxSide: Int? = nil, onlyVisible: Bool = true) -> Data? {
        guard let image = image(layers: layers, blobs: blobs, width: width, height: height,
                                maxSide: maxSide, onlyVisible: onlyVisible) else { return nil }
        return pngData(image)
    }

    /// Draws a layer's picture in its frame, turned by its rotation.
    static func drawPicture(_ picture: CGImage, layer: Layer, canvasWidth: Int, canvasHeight: Int,
                            in ctx: CGContext, rect: CGRect) {
        let r = drawRect(layer.frame, canvasWidth: canvasWidth, canvasHeight: canvasHeight, into: rect)
        guard let deg = layer.rotation, deg != 0 else { ctx.draw(picture, in: r); return }
        ctx.saveGState()
        ctx.translateBy(x: r.midX, y: r.midY)
        ctx.rotate(by: -deg * .pi / 180)   // clockwise on screen (y is up in the context)
        ctx.draw(picture, in: CGRect(x: -r.width / 2, y: -r.height / 2, width: r.width, height: r.height))
        ctx.restoreGState()
    }

    /// A layer frame (canvas pixels, top-left origin) in a context of `rect` (bottom-left origin).
    static func drawRect(_ frame: PixelRect?, canvasWidth: Int, canvasHeight: Int, into rect: CGRect) -> CGRect {
        guard let f = frame else { return rect }
        let sx = rect.width / CGFloat(max(canvasWidth, 1)), sy = rect.height / CGFloat(max(canvasHeight, 1))
        return CGRect(x: CGFloat(f.x) * sx, y: rect.height - CGFloat(f.y + f.height) * sy,
                      width: CGFloat(f.width) * sx, height: CGFloat(f.height) * sy)
    }

    static func pngData(_ image: CGImage) -> Data? {
        let out = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(out, UTType.png.identifier as CFString, 1, nil)
        else { return nil }
        CGImageDestinationAddImage(dest, image, nil)
        return CGImageDestinationFinalize(dest) ? out as Data : nil
    }

    static func decode(_ data: Data) -> CGImage? {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(src, 0, nil)
    }

    static func cgColor(hex: String) -> CGColor? {
        var s = hex.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("#") { s.removeFirst() }
        guard s.count == 6 || s.count == 8, let v = UInt64(s, radix: 16) else { return nil }
        let rgba = s.count == 6 ? (v << 8) | 0xFF : v
        return CGColor(srgbRed: CGFloat((rgba >> 24) & 0xFF) / 255, green: CGFloat((rgba >> 16) & 0xFF) / 255,
                       blue: CGFloat((rgba >> 8) & 0xFF) / 255, alpha: CGFloat(rgba & 0xFF) / 255)
    }
}
