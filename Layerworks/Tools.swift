//
//  Tools.swift
//  Layerworks
//
//  Created by Michael Fluharty on 11/25/26.
//

import SwiftUI
import UniformTypeIdentifiers

// REM: 2026-12-01 HIS RULINGS (16:39 / 16:41 via Grok): "apple needs to be the tie breaker NOT me";
// nothing under the canvas. The two-row tool box under the canvas (locked 2026-11-25) is RETIRED:
// every tool is an Apple toolbar item (ToolItemButton), laid out by the system on each device.
// The chosen tool is drawn prominent; on the Mac, hover shows its name. The icons are Image Producer's
// HYBRID strip (see REM on `asset`): SF Symbols, plus Text and Image's own art byte for byte.
// Only finished tools are in the box (his rule: no placeholders) — each step-4 slice adds its own.

enum Tool: String, CaseIterable, Identifiable {
    case canvas, palette, bucket, move, selection, mask, pen, eraser, eyedropper, text, symbol, image, playground, layer, cutout, lasso, adjust, camera
    var id: String { rawValue }

    var title: String {
        switch self {
        case .canvas: "Canvas"
        case .palette: "Palette"
        case .move: "Move"
        case .selection: "Selection"
        case .mask: "Mask"
        case .lasso: "Magic Lasso"
        case .layer: "Layer"
        case .cutout: "Remove Background"
        case .playground: "Image Playground"
        case .adjust: "Adjust"
        case .camera: "Camera"
        case .bucket: "Paint Bucket"
        case .pen: "Pen"
        case .eraser: "Eraser"
        case .eyedropper: "Eyedropper"
        case .text: "Text"
        case .symbol: "Symbol"
        case .image: "Image"
        }
    }

    // REM: HYBRID TOOL BOX — his call 2026-08-21 in Image Producer (commit 55fb54a), after seeing
    // all three strips side by side: "commit the hybrid please". Only Text (the Aa book — "i like
    // the book behind the Aa") and Image (a caricature of a good friend of his) keep hand-drawn
    // art; every other tool is an SF Symbol. Layerworks first copied the pre-hybrid images —
    // his word 2026-11-26: "theyre not supposed to be images, the images are stale leftovers".
    // Never swap these two out for consistency; they stand out on purpose.
    /// The two tools that keep hand-drawn art; every other tool uses its SF Symbol.
    var asset: String? {
        switch self {
        case .text: "FontBook"
        case .image: "PhotoTool"
        default: nil
        }
    }
}

// REM: Blueprint 074 — the single-letter tool keys are LOCKED (his rulings 005/005a, 11-04:
// "lock the letters in they look relatable to the command"). No modifier on purpose: he uses
// Sticky Keys, and a switch user can send one key. They are ordinary menu key equivalents in
// the Tools menu (Apple's way), not a custom key interceptor. Z was Image Producer's Zoom TOOL;
// Layerworks zooms from the View menu and the zoom panel, so Z stays reserved, unassigned.
extension Tool {
    var letter: Character {
        switch self {
        case .canvas: "c"; case .palette: "k"; case .move: "m"; case .selection: "s"
        case .mask: "q"; case .bucket: "b"; case .pen: "p"; case .eraser: "e"
        case .eyedropper: "i"; case .text: "t"; case .symbol: "y"; case .image: "g"
        case .playground: "a"; case .layer: "l"; case .cutout: "r"; case .lasso: "w"
        case .adjust: "j"; case .camera: "h"
        }
    }

    /// The name VoiceOver, Voice Control and bots use. REM 074: the canvas itself is "Canvas",
    /// so its tool is "Canvas Tool" (Image Producer's name, which bots already depend on).
    var accessibilityName: String { self == .canvas ? "Canvas Tool" : title }

    /// Hover text: "Paint Bucket (B)".
    var helpWithLetter: String { "\(title) (\(letter.uppercased()))" }
}

/// The Tools menu: every tool with its single letter.
struct ToolCommands: Commands {
    @FocusedObject private var editor: EditorState?
    var body: some Commands {
        CommandMenu("Tools") {
            ForEach(Tool.allCases) { tool in
                Button(tool.title) {
                    editor?.tool = tool
                    editor?.status = "\(tool.title) tool"
                }
                .keyboardShortcut(KeyEquivalent(tool.letter), modifiers: [])
                .disabled(editor == nil)
            }
        }
    }
}

extension Tool {
    /// Image Producer's SF Symbol for each tool (its EditorTools.systemImage, name for name).
    var symbol: String {
        switch self {
        case .canvas: "photo.artframe"
        case .palette: "paintpalette"
        case .move: "arrow.up.and.down.and.arrow.left.and.right"
        case .bucket: "drop.fill"
        case .pen: "pencil.tip"
        case .eraser: "eraser.fill"
        case .eyedropper: "eyedropper"
        case .text: "textformat"
        case .symbol: "star.fill"
        case .image: "photo"
        case .playground: "apple.image.playground"
        case .selection: "rectangle.dashed"
        case .mask: "theatermasks"
        case .lasso: "lasso.badge.sparkles"
        case .layer: "square.3.layers.3d.middle.filled"
        case .cutout: "person.and.background.dotted"
        case .adjust: "slider.horizontal.3"
        case .camera: "photo.stack"
        }
    }

    /// The symbol as shown: the capture tool turns into film.stack in Animation mode
    /// (his confirmation 2026-12-01 15:26, via Grok).
    func symbol(animating: Bool) -> String {
        self == .camera && animating ? "film.stack" : symbol
    }
}

/// A tool's icon: Text and Image keep their hand-drawn art (the hybrid strip); every other tool
/// is its SF Symbol.
struct ToolIcon: View {
    let tool: Tool
    @AppStorage("lw.cam.animate") private var animating = false
    var body: some View {
        if let asset = tool.asset {
            Image(asset).resizable().scaledToFit().frame(width: 24, height: 24)
        } else {
            Image(systemName: tool.symbol(animating: animating))
        }
    }
}

/// One tool as an Apple toolbar item. The chosen tool is drawn prominent (Apple's own button
/// style) and carries the Selected trait; on the Mac, hover shows its name and letter.
struct ToolItemButton: View {
    let tool: Tool
    @ObservedObject var editor: EditorState

    var body: some View {
        let chosen = editor.tool == tool
        let button = Button {
            editor.tool = tool
            editor.status = "\(tool.title) tool"
        } label: {
            // REM 074: a Mac toolbar item takes its accessible name from the Label text, not from
            // .accessibilityLabel, so the text is the locked bot name ("Canvas Tool", never the
            // canvas's own "Canvas"). UI test 2026-12-01 caught the clash.
            Label { Text(tool.accessibilityName) } icon: { ToolIcon(tool: tool) }
        }
        .help(tool.helpWithLetter)
        .accessibilityLabel(tool.accessibilityName)
        .accessibilityAddTraits(chosen ? .isSelected : [])
        #if os(macOS)
        // REM: 2026-12-04 HIS YES to build 46, Apple HIG Toolbars: "the system defines hover and
        // selection state appearances automatically." The chosen tool is a button-style Toggle, so
        // macOS draws the selection inside its group's capsule; borderedProminent pulled it out
        // into a capsule of its own.
        Toggle(isOn: Binding(get: { chosen }, set: { on in
            guard on else { return }
            editor.tool = tool
            editor.status = "\(tool.title) tool"
        })) {
            Label { Text(tool.accessibilityName) } icon: { ToolIcon(tool: tool) }
        }
        .toggleStyle(.button)
        .help(tool.helpWithLetter)
        .accessibilityLabel(tool.accessibilityName)
        .accessibilityAddTraits(chosen ? .isSelected : [])
        #else
        if chosen {
            button.buttonStyle(.borderedProminent)
        } else {
            button
        }
        #endif
    }
}

extension Tool {
    /// Which tools stay visible when the toolbar runs short (the Duo's side bar, a narrow
    /// window); the system's overflow holds the rest (HIG, Toolbars).
    @available(iOS 27.0, macOS 26.1, *)
    var visibilityPriority: ToolbarItemVisibilityPriority {
        // REM: his word 12-02 09:3x: "canvas palette mask and text are more important" — they
        // lead. His 09:4x: "the palette and paintdrop are related so why are they so far apart?" —
        // the Paint Bucket sits beside Palette and stays up front with it. Pen fills the rest.
        // REM: 2026-12-04 HIS WORD: "the featured tools are behind >>" — Image Playground, Remove
        // Background and Magic Lasso are the showcase, so they rise to high with his four.
        switch self {
        case .canvas, .palette, .bucket, .mask, .text, .pen, .playground, .cutout, .lasso: .high
        case .camera, .adjust, .eyedropper, .symbol: .low
        default: .automatic
        }
    }

    /// Toolbar order on first launch, before any customizing: his everyday tools, then the
    /// showcase, then the rest. Tool.allCases stays the menu and key order.
    static let toolbarOrder: [Tool] = [
        .canvas, .palette, .bucket, .pen, .eraser, .mask, .text,
        .playground, .cutout, .lasso,
        .layer, .move, .selection, .image, .eyedropper, .symbol, .adjust, .camera,
    ]

    /// REM: 2026-12-04 16:0x HIS ORDER, from the toolbar-order sheet he arranged: the Mac's
    /// first-launch toolbar, left to right, after View (Export, Share, Zoom, Hide Inspector).
    /// Each inner list is one group he made; a fixed gap between groups makes each its own
    /// capsule. The group names were Claude's labels on the sheet, not his ("i didnt rename the
    /// groups") — they are not shown in the app.
    /// REM: 2026-12-04 HIS YES to build 46: Apple HIG Toolbars, "Minimize the number of groups …
    /// aim for a maximum of three." His order is kept; his five tool groups merge into three.
    static let macToolGroups: [[Tool]] = [
        [.canvas, .layer, .camera, .image, .adjust, .mask, .playground, .cutout],
        [.eyedropper, .palette, .bucket, .pen, .eraser],
        [.text, .symbol, .move, .selection, .lasso],
    ]

    /// REM: 2026-12-04 HIS WORD: "not all shown tools are useful every day" and "lets also set up
    /// the first time you open layer works ever". These start in Customize Toolbar… instead of on
    /// the bar; every one keeps its Tools-menu entry and its letter key, so nothing is lost.
    var showsByDefault: Bool {
        #if os(macOS)
        // REM: 2026-12-04 16:0x HIS ORDER (toolbar-order sheet): on the Mac every tool starts on
        // the bar — his Hidden list was empty. iPad / Duo keep the list below.
        return true
        #else
        return iosShowsByDefault
        #endif
    }

    private var iosShowsByDefault: Bool {
        switch self {
        case .eyedropper, .symbol, .adjust, .camera: false
        default: true
        }
    }
}

/// Blueprint 029: the tool panel names the tool and the selected layer and holds that tool's
/// settings. ⓘ explains a setting.
struct ToolInspector: View {
    @ObservedObject var document: LayerworksDocument
    @ObservedObject var editor: EditorState
    /// REM: 2026-12-02 13:58 HIS WORD (via Grok): the Tool and Layer lines "can be vertical like two
    /// book spines". iOS has no vertical label, so on the upright iPhone the two names move to
    /// Apple's navigation subtitle under the document name and these rows step aside.
    var showsNames = true
    @Environment(\.undoManager) private var undoManager

    var body: some View {
        Form {
            if showsNames {
                Section {
                    LabeledContent {
                        Text(editor.tool.title).foregroundStyle(.primary).padding(.horizontal, 6).padding(.vertical, 2).background(Color.primary.opacity(0.07), in: Capsule())
                    } label: {
                        Text("Tool").foregroundStyle(.primary).padding(.horizontal, 6).padding(.vertical, 2).background(Color.primary.opacity(0.07), in: Capsule())
                    }
                        .accessibilityIdentifier("Current tool")
                    LabeledContent {
                        Text(document.layer(editor.selectedLayer)?.name ?? "None").foregroundStyle(.primary).padding(.horizontal, 6).padding(.vertical, 2).background(Color.primary.opacity(0.07), in: Capsule())
                    } label: {
                        Text("Layer").foregroundStyle(.primary).padding(.horizontal, 6).padding(.vertical, 2).background(Color.primary.opacity(0.07), in: Capsule())
                    }
                        .accessibilityIdentifier("Selected layer")
                }
            }
            switch editor.tool {
            case .canvas: CanvasToolView(document: document, editor: editor)
            case .palette: PaletteToolView(document: document, editor: editor)
            case .move: MoveToolView(document: document, editor: editor)
            case .selection: SelectionToolView(document: document, editor: editor)
            case .mask: MaskToolView(document: document, editor: editor)
            case .lasso: LassoToolView()
            case .layer: LayerToolView(document: document, editor: editor)
            case .adjust: AdjustToolView(document: document, editor: editor)
            case .playground: PlaygroundToolView(document: document, editor: editor)
            case .camera: CameraToolView(document: document, editor: editor)
            case .cutout: Section { RemoveBackgroundView(document: document, editor: editor) } header: { Text("Remove Background") }
            case .bucket: BucketToolView(document: document, editor: editor)
            case .pen: PenToolView(document: document, editor: editor)
            case .eraser: EraserToolView(document: document, editor: editor)
            case .eyedropper: EyedropperToolView(document: document, editor: editor)
            case .text: TextToolView(document: document, editor: editor)
            case .symbol: SymbolToolView(document: document, editor: editor)
            case .image: ImageToolView(document: document, editor: editor)
            }
        }
        .formStyle(.grouped)
        // REM: Amber 04.005 (LOCKED), Michael Dec 13: "Now im stuck in that 300 HIG is not being complied with" and "i had to swip up and force
        // REM: closed and reopened". A number field gets the number pad with a Done button above the keyboard, and dragging the list down
        // REM: closes it, so no screen traps you.
        .numberFieldEscapes()
        // 045: leaving the Move tool keeps the change.
        .onChange(of: editor.tool) { old, _ in
            if old == .move { editor.commitMove(document, undoManager: undoManager) }
        }
    }
}

extension View {
    /// REM: Amber 04.001 / 04.003 (Michael Dec 13): the Export sheet had "both a back arrow and Cancel". A document's back arrow leaks into
    /// sheets presented from it; a standard sheet has only its own buttons (HIG, Sheets).
    @ViewBuilder func noSheetBackArrow() -> some View {
        #if os(iOS)
        self.navigationBarBackButtonHidden(true)
        #else
        self
        #endif
    }
    /// The number pad on iPhone and iPad (letters are never offered for a number). The Mac has no on-screen keyboard.
    @ViewBuilder func numberKeyboard() -> some View {
        #if os(iOS)
        self.keyboardType(.numberPad)
        #else
        self
        #endif
    }

    /// A Done button above the keyboard, and a drag on the list closes the keyboard (Apple's pattern).
    @ViewBuilder func numberFieldEscapes() -> some View {
        #if os(iOS)
        self
            .scrollDismissesKeyboard(.interactively)
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") {
                        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                    }
                    .accessibilityIdentifier("Done typing")
                }
            }
        #else
        self
        #endif
    }
}

/// A short explanation behind an ⓘ.
struct InfoTip: View {
    let text: String
    @State private var shown = false
    var body: some View {
        Button { shown.toggle() } label: {
            Image(systemName: "info.circle")
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
            .buttonStyle(.borderless)
            .foregroundStyle(.primary)
            .accessibilityLabel("About this setting")
            .popover(isPresented: $shown) {
                Text(text).padding().frame(maxWidth: 280).fixedSize(horizontal: false, vertical: true)
            }
    }
}

// MARK: - Canvas tool (Blueprint 042 / 043)

/// Size presets grouped by job. Screen sizes are pixels; print sizes are inches at the
/// document's resolution.
struct CanvasPreset: Identifiable {
    enum Size { case pixels(Int, Int), inches(Double, Double) }
    let name: String
    let size: Size
    var id: String { name }

    func pixels(ppi: Int) -> (Int, Int) {
        switch size {
        case .pixels(let w, let h): (w, h)
        case .inches(let w, let h): (Int((w * Double(ppi)).rounded()), Int((h * Double(ppi)).rounded()))
        }
    }

    func label(ppi: Int) -> String {
        let (w, h) = pixels(ppi: ppi)
        let shape = w == h ? "square" : (w > h ? "landscape" : "portrait")
        switch size {
        case .pixels: return "\(name) — \(w) × \(h), \(shape)"
        case .inches(let iw, let ih):
            return "\(name) — \(Self.inch(iw)) × \(Self.inch(ih)) in, \(shape)"
        }
    }

    private static func inch(_ v: Double) -> String {
        v == v.rounded() ? String(Int(v)) : String(format: "%g", v)
    }

    static let groups: [(String, [CanvasPreset])] = [
        ("App Store Connect", [.init(name: "App icon", size: .pixels(1024, 1024)),
                               .init(name: "iPhone 6.9″ screenshot", size: .pixels(1320, 2868)),
                               .init(name: "iPad 13″ screenshot", size: .pixels(2064, 2752)),
                               .init(name: "Mac screenshot", size: .pixels(2880, 1800))]),
        ("Wallpapers", [.init(name: "iPhone", size: .pixels(1320, 2868)),
                        .init(name: "MacBook Air 15″", size: .pixels(2880, 1864)),
                        .init(name: "4K display", size: .pixels(3840, 2160))]),
        ("Social", [.init(name: "Square post", size: .pixels(1080, 1080)),
                    .init(name: "Portrait post", size: .pixels(1080, 1350)),
                    .init(name: "Story", size: .pixels(1080, 1920))]),
        ("Apple TV", [.init(name: "HD", size: .pixels(1920, 1080)),
                      .init(name: "4K", size: .pixels(3840, 2160)),
                      .init(name: "Top Shelf wide", size: .pixels(4640, 1440))]),
        ("Web ads", [.init(name: "Leaderboard", size: .pixels(728, 90)),
                     .init(name: "Medium rectangle", size: .pixels(300, 250)),
                     .init(name: "Skyscraper", size: .pixels(160, 600))]),
        ("Paper", [.init(name: "US Letter", size: .inches(8.5, 11)),
                   .init(name: "US Legal", size: .inches(8.5, 14)),
                   .init(name: "Tabloid", size: .inches(11, 17))]),
        ("Posters", [.init(name: "Poster 18 × 24", size: .inches(18, 24)),
                     .init(name: "Poster 24 × 36", size: .inches(24, 36))]),
        ("Signs & flyers", [.init(name: "Half-letter flyer", size: .inches(5.5, 8.5)),
                            .init(name: "Yard sign", size: .inches(24, 18))]),
        ("Event & stationery", [.init(name: "Postcard", size: .inches(6, 4)),
                                .init(name: "Business card", size: .inches(3.5, 2))]),
        ("Cards & envelopes", [.init(name: "Folded card 5 × 7", size: .inches(5, 7)),
                               .init(name: "A7 envelope", size: .inches(7.25, 5.25))]),
        ("Photo", [.init(name: "Photo 4 × 6", size: .inches(4, 6)),
                   .init(name: "Photo 5 × 7", size: .inches(5, 7)),
                   .init(name: "Photo 8 × 10", size: .inches(8, 10))]),
    ]
}

struct CanvasToolView: View {
    @ObservedObject var document: LayerworksDocument
    @ObservedObject var editor: EditorState
    @Environment(\.undoManager) private var undoManager
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var width = 0
    @State private var height = 0
    @AppStorage("lw.canvas.keepRatio") private var keepRatio = false
    /// Apply ends typing, so the next ⌘Z undoes the canvas, not the digits in the box.
    @FocusState private var typing: Bool

    var body: some View {
        Section {
            HStack {
                TextField("Resolution", value: Binding(get: { document.manifest.ppi },
                                                       set: { guard $0 != document.manifest.ppi else { return }
                                                              document.setPPI($0, undoManager: undoManager)
                                                              editor.status = "Resolution \(document.manifest.ppi) ppi" }),
                          format: .number)
                    .accessibilityLabel("Resolution")
                    .focused($typing)
                    .numberKeyboard()
                Text("ppi").foregroundStyle(.primary)
                InfoTip(text: "Pixels per inch when the picture is printed. 300 is standard for print — set it first, because print sizes are worked out from it.")
            }
        } header: {
            // The row already ends in "ppi"; no repeated "Resolution" heading (VoiceOver keeps it).
            EmptyView()
        }

        Section {
            Group {
                if dynamicTypeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("W").foregroundStyle(.primary)
                            TextField("Width", value: $width, format: .number).accessibilityLabel("Width").focused($typing).numberKeyboard()
                            Text("px").foregroundStyle(.primary)
                        }
                        HStack {
                            Text("H").foregroundStyle(.primary)
                            TextField("Height", value: $height, format: .number).accessibilityLabel("Height").focused($typing).numberKeyboard()
                            Text("px").foregroundStyle(.primary)
                        }
                    }
                } else {
                    HStack {
                        TextField("Width", value: $width, format: .number).accessibilityLabel("Width").focused($typing).numberKeyboard()
                        Text("×")
                        TextField("Height", value: $height, format: .number).accessibilityLabel("Height").focused($typing).numberKeyboard()
                        Text("px").foregroundStyle(.primary)
                    }
                }
            }
            .onChange(of: width) { old, new in
                if keepRatio, old > 0, new != document.manifest.canvasWidth {
                    height = max(1, Int((Double(new) * Double(document.manifest.canvasHeight)
                                         / Double(max(document.manifest.canvasWidth, 1))).rounded()))
                }
            }
            Toggle("Keep proportions", isOn: $keepRatio).accessibilityLabel("Keep proportions")
            ViewThatFits(in: .horizontal) {
                HStack {
                    Button("Apply Size") { apply(width, height) }
                        .disabled(width == document.manifest.canvasWidth && height == document.manifest.canvasHeight)
                        .buttonStyle(.borderless)
                        .frame(minHeight: 44)
                    Spacer()
                    Button("Swap Width and Height") { apply(document.manifest.canvasHeight, document.manifest.canvasWidth) }
                        .disabled(document.manifest.canvasWidth == document.manifest.canvasHeight)
                        .buttonStyle(.borderless)
                        .frame(minHeight: 44)
                        .help("Landscape ↔ portrait. A square does not change.")
                }
                VStack(alignment: .leading, spacing: 4) {
                    Button("Apply Size") { apply(width, height) }
                        .disabled(width == document.manifest.canvasWidth && height == document.manifest.canvasHeight)
                        .buttonStyle(.borderless)
                        .frame(minHeight: 44)
                    Button("Swap Width and Height") { apply(document.manifest.canvasHeight, document.manifest.canvasWidth) }
                        .disabled(document.manifest.canvasWidth == document.manifest.canvasHeight)
                        .buttonStyle(.borderless)
                        .frame(minHeight: 44)
                        .help("Landscape ↔ portrait. A square does not change.")
                }
            }
            Menu("Size Presets") {
                ForEach(CanvasPreset.groups, id: \.0) { group in
                    Section(group.0) {
                        ForEach(group.1) { preset in
                            Button(preset.label(ppi: document.manifest.ppi)) {
                                let (w, h) = preset.pixels(ppi: document.manifest.ppi)
                                apply(w, h)
                            }
                        }
                    }
                }
            }
        } header: { Text("Size").foregroundStyle(.primary) }
        .onAppear(perform: sync)
        .onChange(of: document.manifest.canvasWidth) { _, _ in sync() }
        .onChange(of: document.manifest.canvasHeight) { _, _ in sync() }
    }

    private func sync() {
        width = document.manifest.canvasWidth
        height = document.manifest.canvasHeight
    }

    private func apply(_ w: Int, _ h: Int) {
        typing = false
        document.resizeCanvas(width: w, height: h, undoManager: undoManager)
        sync()
        editor.canvasSize = CGSize(width: w, height: h)
        editor.fit()
        editor.status = "Canvas is \(document.manifest.canvasWidth) × \(document.manifest.canvasHeight)"
    }
}

// MARK: - Palette tool (Blueprint 044)

struct PaletteToolView: View {
    @ObservedObject var document: LayerworksDocument
    @ObservedObject var editor: EditorState
    @Environment(\.undoManager) private var undoManager
    @State private var exporting = false
    @State private var importing = false

    private var colors: [String] { document.manifest.palette }
    private var index: Int { min(editor.colorIndex, colors.count - 1) }

    var body: some View {
        Section {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 44), spacing: 6)], spacing: 6) {
                ForEach(colors.indices, id: \.self) { i in
                    Button {
                        editor.colorIndex = i
                        editor.status = "Color \(colors[i])"
                    } label: {
                        RoundedRectangle(cornerRadius: 6)
                            .fill(Color(cgColor: Compositor.cgColor(hex: colors[i]) ?? CGColor(gray: 0, alpha: 1)))
                            .frame(width: 44, height: 44)
                            .overlay(RoundedRectangle(cornerRadius: 6)
                                .strokeBorder(i == index ? Color.accentColor : .secondary.opacity(0.4),
                                              lineWidth: i == index ? 3 : 1))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Color \(i + 1), \(colors[i])")
                    .accessibilityAddTraits(i == index ? .isSelected : [])
                }
            }
            // Apple's own color picker changes the chosen swatch (044: no custom wheel).
            ColorPicker("Change Color", selection: Binding(
                get: { Color(cgColor: Compositor.cgColor(hex: colors[index]) ?? CGColor(gray: 0, alpha: 1)) },
                set: { set(index, to: $0) }), supportsOpacity: false)
            HStack {
                Button("Add Color") {
                    document.setPalette(colors + [colors[index]], undoManager: undoManager)
                    editor.colorIndex = colors.count - 1
                    editor.status = "Added a color"
                }
                .disabled(colors.count >= Palette.maximum)
                .buttonStyle(.borderless)
                Spacer()
                Button("Remove") {
                    var next = colors
                    next.remove(at: index)
                    document.setPalette(next, undoManager: undoManager)
                    editor.colorIndex = max(0, index - 1)
                    editor.status = "Removed a color"
                }
                .disabled(colors.count <= Palette.minimum)
                .buttonStyle(.borderless)
            }
        } header: { Text("Colors") }

        Section {
            Button("Save Palette…") { exporting = true }
            Button("Load Palette…") { importing = true }
        }
        .fileExporter(isPresented: $exporting,
                      document: PaletteDocument(file: PaletteFile(name: "Palette", colors: colors)),
                      contentType: .iconPalette, defaultFilename: "Palette") { result in
            if case .success = result { editor.status = "Palette saved" }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.iconPalette]) { result in
            guard case .success(let url) = result else { return }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            if let data = try? Data(contentsOf: url),
               let file = try? JSONDecoder().decode(PaletteFile.self, from: data) {
                document.setPalette(file.colors, undoManager: undoManager)
                editor.status = "Palette loaded"
            } else {
                editor.status = "That palette file couldn't be read"
            }
        }
    }

    private func set(_ i: Int, to color: Color) {
        let r = color.resolve(in: EnvironmentValues())
        let hex = String(format: "#%02X%02X%02X",
                         Int((min(max(r.red, 0), 1) * 255).rounded()),
                         Int((min(max(r.green, 0), 1) * 255).rounded()),
                         Int((min(max(r.blue, 0), 1) * 255).rounded()))
        var next = colors
        next[i] = hex
        document.setPalette(next, undoManager: undoManager)
        editor.status = "Color \(i + 1) is now \(hex)"
    }
}

extension UTType {
    /// Image Producer's palette file (.iconpalette). Imported: both apps read and write it.
    static let iconPalette = UTType(importedAs: "com.nightgard.Image-Producer.palette", conformingTo: .json)
}

struct PaletteDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.iconPalette] }
    var file: PaletteFile

    init(file: PaletteFile) { self.file = file }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else { throw CocoaError(.fileReadCorruptFile) }
        file = try JSONDecoder().decode(PaletteFile.self, from: data)
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return FileWrapper(regularFileWithContents: try encoder.encode(file))
    }
}
