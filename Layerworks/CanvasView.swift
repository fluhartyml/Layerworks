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
            .overlay { FloatingPreview(document: document) }
            .onAppear { update(viewport: proxy.size) }
            .onChange(of: proxy.size) { _, size in update(viewport: size) }
        }
        .onChange(of: document.manifest.canvasWidth) { _, _ in syncCanvasSize(); refitIfFitted() }
        .onChange(of: document.manifest.canvasHeight) { _, _ in syncCanvasSize(); refitIfFitted() }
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

/// REM: M4 (Grok 12-01) — on a phone-sized space (either size class compact: iPhone, closed or
/// landscape Duo) the preview sat over the work and read as a stray white square. There it has
/// its own switch that starts OFF; the wide setting (Mac, iPad) still starts on. Both persist.
@propertyWrapper
struct PreviewVisibility: DynamicProperty {
    @AppStorage("lw.preview.visible") private var wide = true
    @AppStorage("lw.preview.visible.compact") private var compact = false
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
    @PreviewVisibility private var visible
    @AppStorage("lw.preview.corner") private var cornerRaw = Corner.bottomTrailing.rawValue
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

    /// Longest side of the preview, in points.
    private static let maxSide: CGFloat = 160

    var body: some View {
        if visible {
            GeometryReader { proxy in
                let corner = Corner(rawValue: cornerRaw) ?? .bottomTrailing
                CanvasPicture(document: document)
                    .frame(width: size.width, height: size.height)
                    .border(.separator)
                    .shadow(radius: 4)
                    .padding(12)
                    .offset(drag)
                    .gesture(
                        DragGesture()
                            .onChanged { drag = $0.translation }
                            .onEnded { value in
                                cornerRaw = nearest(to: value, from: corner, in: proxy.size).rawValue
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
        let scale = min(1, Self.maxSide / max(w, h))
        return CGSize(width: w * scale, height: h * scale)
    }

    /// Where the preview's center landed decides the corner it snaps to.
    private func nearest(to value: DragGesture.Value, from corner: Corner, in area: CGSize) -> Corner {
        let startX = corner.isLeading ? size.width / 2 + 12 : area.width - size.width / 2 - 12
        let startY = corner.isTop ? size.height / 2 + 12 : area.height - size.height / 2 - 12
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
