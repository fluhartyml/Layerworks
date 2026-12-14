//
//  CanvasView.swift
//  Layerworks
//
//  Created by Michael Fluharty on 11/25/26.
//

import SwiftUI
import UniformTypeIdentifiers

// REM: Blueprint 029 — the canvas. It scrolls both ways (drag to pan on iPhone and iPad, scroll
// on the Mac), pinches to zoom, and on the Mac Option-double-click zooms out and
// Shift-Option-double-click returns to 100%. A canvas smaller than the window sits centered.
// Until the layer model lands (step 3) the picture is the canvas's white ground.

struct CanvasView: View {
    @ObservedObject var document: LayerworksDocument
    @ObservedObject var editor: EditorState
    @Environment(\.undoManager) private var undoManager
    @State private var pinchBase: CGFloat?
    #if os(iOS)
    /// REM: Amber 04.004: zoom is the standard pinch; the percentage shows briefly on the canvas, and a double tap fits.
    @State private var showZoomBadge = false
    #endif
    @PreviewVisibility private var previewVisible
    #if os(macOS)
    @FocusState private var canvasFocused: Bool
    #endif

    var body: some View {
        GeometryReader { proxy in
            ScrollView([.horizontal, .vertical]) {
                CanvasPicture(document: document)
                    .frame(width: pixelWidth * editor.zoom, height: pixelHeight * editor.zoom)
                    .accessibilityIdentifier("Canvas picture")
                    .overlay { OnionSkin(document: document) }
                    .overlay { CanvasInteraction(document: document, editor: editor) }
                    .overlay { if editor.tool == .move { MoveOverlay(document: document, editor: editor) } }
                    .overlay { SelectMaskOverlay(document: document, editor: editor) }
                    .shadow(color: .black.opacity(0.25), radius: 2)
                    .padding(EditorState.margin)
                    .frame(minWidth: proxy.size.width, minHeight: proxy.size.height)
                    .contentShape(Rectangle())
                    #if os(macOS)
                    .simultaneousGesture(optionDoubleClicks)
                    // 074: a click on the canvas leaves any text box, so the tool letters work
                    // (a new window starts with the Width box active).
                    .simultaneousGesture(TapGesture().onEnded { canvasFocused = true })
                    #endif
            }
            .scrollIndicators(.automatic)
            .simultaneousGesture(pinch)
            #if os(iOS)
            // Double tap fits the picture; with a drawing tool a double tap is drawing, so only the Canvas tool takes it.
            .simultaneousGesture(TapGesture(count: 2).onEnded { if editor.tool == .canvas { editor.fit() } })
            .overlay(alignment: .top) {
                if showZoomBadge {
                    Text(editor.zoomText)
                        .font(.headline).monospacedDigit()
                        .padding(.horizontal, 14).padding(.vertical, 6)
                        .background(.regularMaterial, in: Capsule())
                        .padding(.top, 12)
                        .accessibilityHidden(true)
                        .transition(.opacity)
                        .allowsHitTesting(false)
                }
            }
            .animation(.easeInOut(duration: 0.2), value: showZoomBadge)
            .onChange(of: editor.zoom) { _, _ in showZoomBadge = true }
            .task(id: editor.zoom) {
                try? await Task.sleep(for: .seconds(1.2))
                showZoomBadge = false
            }
            #endif
            #if os(macOS)
            // 047: with the Selection tool and the canvas focused, Edit ▸ Copy / Paste / Delete act
            // on the picture; text fields keep their own Copy and Paste.
            // 074: always focusable, so the single-letter tool keys reach the editor.
            .focusable()
            .focused($canvasFocused)
            .focusEffectDisabled()
            .onCopyCommand { editor.tool == .selection ? SelectionActions.providers(document, editor) : [] }
            .onPasteCommand(of: [.image, .png, .tiff]) { _ in
                if editor.tool == .selection { SelectionActions.paste(document, editor, undoManager) }
            }
            .onDeleteCommand { if editor.tool == .selection { SelectionActions.clear(document, editor, undoManager) } }
            #endif
            .background(Color.gray.opacity(0.15))
            .overlay { FloatingPreview(document: document, zoom: editor.zoom) }
            .onAppear { update(viewport: proxy.size) }
            .onChange(of: proxy.size) { _, size in update(viewport: size) }
        }
        .onChange(of: document.manifest.canvasWidth) { _, _ in syncCanvasSize(); refitIfFitted() }
        .onChange(of: document.manifest.canvasHeight) { _, _ in syncCanvasSize(); refitIfFitted() }
        .onChange(of: previewVisible) { _, _ in refitIfFitted() }
    }

    private var pixelWidth: CGFloat { CGFloat(max(document.manifest.canvasWidth, 1)) }
    private var pixelHeight: CGFloat { CGFloat(max(document.manifest.canvasHeight, 1)) }

    private func syncCanvasSize() {
        editor.canvasSize = CGSize(width: pixelWidth, height: pixelHeight)
    }

    private func update(viewport: CGSize) {
        editor.viewport = viewport
        syncCanvasSize()
        refitIfFitted()
    }

    // REM: M3 (Grok 12-01) — the old code fitted ONCE, at the first size it saw, before the bars
    // below the canvas loaded in; on the open Duo the picture was then cut off at the bottom and
    // never refitted. Now it refits on every size change until the person zooms by hand.
    private func refitIfFitted() {
        guard editor.isFitted, editor.viewport.width > 0, editor.viewport.height > 0 else { return }
        editor.previewShown = previewVisible
        editor.fitWhole()
    }

    private var pinch: some Gesture {
        MagnifyGesture()
            .onChanged { value in
                let base = pinchBase ?? editor.zoom
                pinchBase = base
                editor.pinch(to: base * value.magnification)
            }
            .onEnded { _ in
                pinchBase = nil
                editor.pinchEnded()
            }
    }

    #if os(macOS)
    private var optionDoubleClicks: some Gesture {
        TapGesture(count: 2).modifiers([.option, .shift]).onEnded { editor.actualSize() }
            .exclusively(before: TapGesture(count: 2).modifiers(.option).onEnded { editor.zoomOut() })
    }
    #endif
}

/// The picture itself: the visible layers, bottom to top, over a checkerboard where it is
/// clear (blank Light / Dark floors are clear until the paint bucket fills them).
struct CanvasPicture: View {
    @ObservedObject var document: LayerworksDocument

    var body: some View {
        ZStack {
            Checkerboard()
            if let image = document.rendered {
                Image(decorative: image, scale: 1)
                    .resizable()
                    .interpolation(.none)
            }
        }
        .onAppear { if document.rendered == nil { document.render() } }
        .accessibilityElement()
            .accessibilityLabel("Canvas")
            .accessibilityValue("\(document.manifest.canvasWidth) by \(document.manifest.canvasHeight) pixels")
    }
}

/// The standard "this part is clear" pattern, drawn at a fixed screen size.
struct Checkerboard: View {
    var body: some View {
        Canvas { ctx, size in
            let cell: CGFloat = 8
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.white))
            var y: CGFloat = 0, row = 0
            while y < size.height {
                var x: CGFloat = row.isMultiple(of: 2) ? 0 : cell
                while x < size.width {
                    ctx.fill(Path(CGRect(x: x, y: y, width: cell, height: cell)),
                             with: .color(Color(white: 0.85)))
                    x += cell * 2
                }
                y += cell; row += 1
            }
        }
    }
}

/// REM: M4 (Grok 12-01) gave phone-sized spaces their own switch, first starting OFF.
/// REM: 2026-12-01 17:36 HIS WORD (via Grok): "the PiP was supposed to be prepositional" — don't
/// turn it off; it is a movable overlay that snaps to a corner, like system picture-in-picture.
/// The phone switch now starts ON (new key, so build 31's stored "off" does not carry over).
@propertyWrapper
struct PreviewVisibility: DynamicProperty {
    @AppStorage("lw.preview.visible") private var wide = true
    @AppStorage("lw.preview.shown.compact") private var compact = true
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var h
    @Environment(\.verticalSizeClass) private var v
    private var isCompact: Bool { h == .compact || v == .compact }
    #else
    private var isCompact: Bool { false }
    #endif

    var wrappedValue: Bool {
        get { isCompact ? compact : wide }
        nonmutating set { if isCompact { compact = newValue } else { wide = newValue } }
    }
    var projectedValue: Binding<Bool> {
        Binding(get: { wrappedValue }, set: { wrappedValue = $0 })
    }
}

/// Blueprint 029: the floating preview — a real-size copy of the picture (scaled down only when
/// it would not fit), draggable to any corner. Its switch is in the Zoom panel; it stays where
/// it was put across launches (his rule: every setting persists).
struct FloatingPreview: View {
    @ObservedObject var document: LayerworksDocument
    /// The canvas's zoom, so the preview knows where the picture is and can start off it.
    var zoom: CGFloat = 1
    @PreviewVisibility private var visible
    // Grok 17:36: remember its corner per size class. Wide (Mac, iPad) starts bottom right;
    // phone-sized starts top right, away from the bottom tool bar and the inspector.
    @AppStorage("lw.preview.corner") private var cornerWide = Corner.bottomTrailing.rawValue
    // REM: Grok's Duo screen-space notes 2026-12-02 13:10 (HIS real Duo, open): the preview started
    // ON the picture (side by side: ~90 pt of it over the canvas). Phone-sized spaces now start in
    // AUTO ("" = not placed by hand yet): the corner of the widest free strip beside the picture,
    // shrunk to fit it, never under 56 pt. Where no strip holds 56 pt it keeps the top-right corner
    // at full size — still draggable, still hideable. A drag stores a real corner, as before.
    // New key, so a corner remembered before this build does not block the auto start.
    @AppStorage("lw.preview.corner.compact.v2") private var cornerCompact = ""
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var h
    @Environment(\.verticalSizeClass) private var v
    private var isCompact: Bool { h == .compact || v == .compact }
    #else
    private var isCompact: Bool { false }
    #endif
    private var cornerRaw: String {
        get { isCompact ? cornerCompact : cornerWide }
        nonmutating set { if isCompact { cornerCompact = newValue } else { cornerWide = newValue } }
    }
    @State private var drag: CGSize = .zero

    enum Corner: String, CaseIterable {
        case topLeading, topTrailing, bottomLeading, bottomTrailing
        var alignment: Alignment {
            switch self {
            case .topLeading: .topLeading
            case .topTrailing: .topTrailing
            case .bottomLeading: .bottomLeading
            case .bottomTrailing: .bottomTrailing
            }
        }
        var isLeading: Bool { self == .topLeading || self == .bottomLeading }
        var isTop: Bool { self == .topLeading || self == .topTrailing }
    }

    /// Longest side of the preview, in points. On a phone-sized space 160 covered a third of
    /// the canvas (16e layout check 19:54), so there it is 96 — still a real-size thumbnail.
    private var maxSide: CGFloat { isCompact ? 96 : 160 }
    private static let pad: CGFloat = 12
    private static let smallest: CGFloat = 56

    /// Where the preview goes and how big: the stored corner, or in auto the free strip's corner.
    private func placement(in area: CGSize) -> (corner: Corner, scale: CGFloat) {
        if let stored = Corner(rawValue: cornerRaw) { return (stored, 1) }
        let full = size
        let pictureW = CGFloat(max(document.manifest.canvasWidth, 1)) * zoom
        let pictureH = CGFloat(max(document.manifest.canvasHeight, 1)) * zoom
        // The picture is centered in the canvas area; these are the free strips beside it.
        let side = max(0, (area.width - pictureW) / 2 - Self.pad) / full.width
        let below = max(0, (area.height - pictureH) / 2 - Self.pad) / full.height
        let best = min(1, max(side, below))
        guard best * max(full.width, full.height) >= Self.smallest else { return (.topTrailing, 1) }
        return side >= below ? (.topTrailing, best) : (.bottomTrailing, best)
    }

    var body: some View {
        if visible {
            GeometryReader { proxy in
                let place = placement(in: proxy.size)
                let corner = place.corner
                CanvasPicture(document: document)
                    .frame(width: size.width * place.scale, height: size.height * place.scale)
                    .border(.separator)
                    .shadow(radius: 4)
                    .padding(Self.pad)
                    .offset(drag)
                    .gesture(
                        DragGesture()
                            .onChanged { drag = $0.translation }
                            .onEnded { value in
                                cornerRaw = nearest(to: value, from: corner, scale: place.scale, in: proxy.size).rawValue
                                drag = .zero
                            }
                    )
                    .accessibilityElement()
                    .accessibilityLabel("Floating preview")
                    .accessibilityHint("Drag to another corner")
                    .accessibilityActions {
                        ForEach(Corner.allCases, id: \.self) { c in
                            Button("Move to \(name(c))") { cornerRaw = c.rawValue }
                        }
                    }
                    // The preview alone takes drags; the rest of the canvas stays free for tools.
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: corner.alignment)
            }
        }
    }

    private var size: CGSize {
        let w = CGFloat(max(document.manifest.canvasWidth, 1))
        let h = CGFloat(max(document.manifest.canvasHeight, 1))
        let scale = min(1, maxSide / max(w, h))
        return CGSize(width: w * scale, height: h * scale)
    }

    /// Where the preview's center landed decides the corner it snaps to.
    private func nearest(to value: DragGesture.Value, from corner: Corner, scale: CGFloat, in area: CGSize) -> Corner {
        let w = size.width * scale, h = size.height * scale
        let startX = corner.isLeading ? w / 2 + Self.pad : area.width - w / 2 - Self.pad
        let startY = corner.isTop ? h / 2 + Self.pad : area.height - h / 2 - Self.pad
        let x = startX + value.translation.width
        let y = startY + value.translation.height
        switch (x < area.width / 2, y < area.height / 2) {
        case (true, true): return .topLeading
        case (false, true): return .topTrailing
        case (true, false): return .bottomLeading
        case (false, false): return .bottomTrailing
        }
    }

    private func name(_ c: Corner) -> String {
        switch c {
        case .topLeading: "top left"
        case .topTrailing: "top right"
        case .bottomLeading: "bottom left"
        case .bottomTrailing: "bottom right"
        }
    }
}
