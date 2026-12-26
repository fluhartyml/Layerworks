//
//  ContentView.swift
//  Layerworks
//
//  Created by Michael Fluharty on 11/25/26.
//

import SwiftUI
#if canImport(UIKit)
import UIKit
#endif
import UniformTypeIdentifiers

// REM: Build step 2 (Blueprint 028–035) — the editor window on Apple's standard pieces from day
// one (028/008): the canvas is the document, and a standard .inspector holds the details.
// On a wide window the inspector is a column; on a compact width (iPhone 16e, closed Duo)
// SwiftUI presents the same inspector as a sheet — one adaptive layout, not four (007).
//
// REM: His rule — no placeholders, no dead buttons. Only what works today is on screen: zoom,
// canvas focus, floating preview, the status line and the canvas details. The two-row tool box
// arrives with the tools (step 4) and Layers / History with the layer model (step 3).
//
// REM: Blueprint 030 — no About button on the Mac toolbar: macOS already puts About Layerworks in
// the app menu, and it shows the build number. iPhone / iPad have no app menu, so since M5
// (2026-12-01) their toolbar carries an About button. Export and Share join the bar in step 6.

struct ContentView: View {
    @ObservedObject var document: LayerworksDocument
    @StateObject private var editor = EditorState()
    @Environment(\.undoManager) private var undoManager
    // Inspector defaults to ON automatically whenever a document opens (iPad, Duo, Mac);
    // the Hide/Show Inspector toggle stays available during the session.
    @State private var showInspectorWide = true
    @State private var showInspectorCompact = true
    @PreviewVisibility private var previewVisible
    #if os(iOS)
    @State private var showAbout = false
    @State private var phoneSheet: PhoneSheet?
    @Environment(\.horizontalSizeClass) private var horizontalSize
    @Environment(\.verticalSizeClass) private var verticalSize
    private var isCompactWidth: Bool { horizontalSize == .compact || verticalSize == .compact }
    private var isCompactHeight: Bool { verticalSize == .compact }
    /// The editor's own size, so a tall, narrow regular-width space can be told apart.
    @State private var editorSize: CGSize = .zero
    /// True while the software keyboard is on screen (see keyboardLayoutLatch).
    @State private var keyboardVisible = false
    // REM: Grok's Duo screen-space notes 2026-12-02 13:10 (measured on HIS real Duo, his 10:25 ask
    // "maximize and streamline screen real estate"): closed Duo upright is regular width, 669 × 951
    // pt, so Apple's inspector column took 300 pt (45%) and covered the right of a picture that was
    // fitted to the full width — the "tall checker". Decided by SPACE, not device: when the space is
    // taller than wide and a 300 pt column would leave the canvas under 60% of the width, the
    // inspector goes under the canvas, as in a compact width. iPad 11"/13" upright keep the column
    // (300 of 820+ pt); the open Duo side by side is wide, so it is unchanged.
    /// REM: 2026-12-21 keyboard bug (App Review rejected 1.0 (55)): the software keyboard shrinks this
    /// view's height, so on the folded Duo (669 × 951 pt) the space turned wider than tall while a
    /// field was being tapped. isTallNarrow then flipped, the inspector moved from under the canvas
    /// to beside it, and the tool settings were rebuilt — the cursor flashed and the keyboard closed
    /// (then bounced back). While the keyboard is up the last answer from before it opened is kept,
    /// so the layout never changes just because someone is typing.
    @State private var tallNarrowBeforeKeyboard = false
    private var isTallNarrowNow: Bool {
        editorSize.height > editorSize.width && editorSize.width > 0 && 300 / editorSize.width > 0.4
    }
    private var isTallNarrow: Bool {
        keyboardVisible ? tallNarrowBeforeKeyboard : isTallNarrowNow
    }
    /// The inspector sits in the window under (or beside) the canvas instead of Apple's column.
    private var inspectorInWindow: Bool { isCompactWidth || isTallNarrow }
    /// Same keyboard latch for "compact height": a keyboard can turn a regular height compact on a
    /// short screen held sideways, which would swap the stacked layout for the side-by-side one.
    @State private var compactHeightBeforeKeyboard = false
    private var layoutCompactHeight: Bool {
        keyboardVisible ? compactHeightBeforeKeyboard : isCompactHeight
    }
    // Grok 19:48: the upright iPhone with no hinge gets the bottom tool bar; the Duo never does.
    @State private var hasHinge: Bool? = nil
    private var isDuo: Bool { hasHinge == true }
    private var usesDuoToolRail: Bool { isDuo && !editor.focusMode }
    /// iPad (regular width and height, no hinge): the tools sit in the same vertical rail beside
    /// the canvas as on the Duo, so the top bar holds only Export, Share, Zoom, Hide Inspector and
    /// About and iPadOS never gathers items behind its overflow button (Michael discourages
    /// overflow menus wherever the HIG allows; shakedown 2026-12-19 found one on the 13-inch iPad).
    private var usesPadToolRail: Bool {
        UIDevice.current.userInterfaceIdiom == .pad && hasHinge == false
            && horizontalSize == .regular && verticalSize == .regular && !editor.focusMode
    }
    private var usesSideToolRail: Bool { usesDuoToolRail || usesPadToolRail }

    private var usesPhoneToolBar: Bool {
        horizontalSize == .compact && verticalSize == .regular && hasHinge == false && !editor.focusMode
    }
    #else
    private var isCompactWidth: Bool { false }
    private var isCompactHeight: Bool { false }
    private var inspectorInWindow: Bool { false }
    private var isDuo: Bool { false }
    private var usesDuoToolRail: Bool { false }
    private var usesPadToolRail: Bool { false }
    private var usesPhoneToolBar: Bool { false }
    private var layoutCompactHeight: Bool { false }
    #endif
    /// REM: 2026-12-02 14:15 (his real Duo, closed portrait, via Grok): the same two rows sat
    /// above Layers / History there too. Whenever the inspector sits in the window under the
    /// canvas, the names go to the subtitle.
    private var namesInSubtitle: Bool { inspectorInWindow }
    #if os(iOS)
    private var phoneSubtitle: String {
        "\(editor.tool.title) · \(document.layer(editor.selectedLayer)?.name ?? "No Layer")"
    }
    #endif

    private var showInspector: Bool {
        get { inspectorInWindow ? showInspectorCompact : showInspectorWide }
        nonmutating set { if inspectorInWindow { showInspectorCompact = newValue } else { showInspectorWide = newValue } }
    }

    var body: some View {
        // REM: 2026-12-01 HIS RULINGS (16:39, 16:41 via Grok): nothing is stacked under the canvas —
        // "the space under the canvas is the most valuable space" — and Apple is the tie-breaker.
        // The hand-built two-row tool box, the zoom row and the status line are retired on every
        // device. Tools and zoom are Apple's toolbar items, so the system lays them out per size
        // class: the window toolbar on the Mac, the bottom toolbar on iPhone and iPad, and on the
        // SIDE of the canvas on the iPhone Duo (HIG, Designing for iPhone Duo).
        //
        // REM: on a compact width (iPhone, the Duo) Apple's .inspector becomes a SHEET, and on the
        // Duo simulator that sheet covered the side toolbar and the bottom of the canvas (layout
        // check 2026-12-01 16:56). So in a compact width the same inspector content sits in the
        // window UNDER the canvas (his 16:39 ruling: "underneath the canvas"), beside the
        // system's side toolbar; in a regular width it is Apple's inspector column.
        // Compact height (iPhone sideways): no room under the canvas, so the inspector sits
        // beside it (Grok 15:38 plan: "keep the canvas visible beside tool settings").
        let stack = (layoutCompactHeight || (isDuo && !inspectorInWindow))
            ? AnyLayout(HStackLayout(spacing: 0))
            : AnyLayout(VStackLayout(spacing: 0))
        HStack(spacing: 0) {
            #if os(iOS)
            if usesSideToolRail {
                DuoToolRail(editor: editor,
                            sheet: $phoneSheet,
                            showInspector: Binding(get: { showInspector }, set: { showInspector = $0 }),
                            showsInspectorToggle: !usesPadToolRail)
                Divider()
            }
            #endif
            stack {
                CanvasView(document: document, editor: editor)
                    .overlay(alignment: .topLeading) {
                        // Focus mode keeps one way back on screen (iPhone has no menu bar).
                        if editor.focusMode {
                            Button { editor.toggleFocusMode() } label: {
                                Label("Exit Canvas Focus", systemImage: "arrow.down.right.and.arrow.up.left")
                                    .labelStyle(.iconOnly)
                                    .frame(width: 44, height: 44)
                            }
                            .buttonStyle(.borderless)
                            .background(.regularMaterial, in: Circle())
                            .help("Exit Canvas Focus")
                            .padding(12)
                        }
                    }
                if (inspectorInWindow || isDuo) && (showInspector || usesPhoneToolBarAnywhere) && !editor.focusMode {
                    Divider()
                    if usesPhoneToolBarAnywhere {
                        // REM: Amber 04.003: Layers and History moved to the bottom bar's sheets; the tool's settings stay
                        // under the canvas, uncramped.
                        ToolInspector(document: document, editor: editor, showsNames: false)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        // One InspectorColumn for both Duo placements (beside the canvas when wide,
                        // under it when tall and narrow) so a placement change never rebuilds the
                        // tool settings and drops a text field's keyboard focus.
                        let beside = isDuo && !inspectorInWindow
                        InspectorColumn(document: document, editor: editor, showsNames: !namesInSubtitle,
                                        alternates: inspectorInWindow && !beside)
                            .frame(width: beside ? 300 : nil)
                            .frame(maxWidth: beside ? 300 : (layoutCompactHeight ? 320 : .infinity), maxHeight: .infinity)
                    }
                }
            }
        }
        #if os(iOS)
        .phoneBottomBar(visible: usesPhoneToolBar) {
            PhoneToolBar(editor: editor, sheet: $phoneSheet)
        }
        .background { HingeReader(hasHinge: $hasHinge) }
        // REM: his 12-02 13:58 "two book spines": on the upright iPhone the tool and layer names sit
        // in Apple's navigation subtitle, not in two rows above Layers / History.
        .iosNavigationSubtitle(namesInSubtitle ? phoneSubtitle : "")
        // Keep Apple's native DocumentGroup navigation bar (Back, Share, Zoom) visible on iOS.
        // Canvas Focus does not hide the navigation bar, so this stays visible in Focus Mode too.
        .toolbar(.visible, for: .navigationBar)
        #else
        .navigationSubtitle(editor.status)
        #endif
        .inspector(isPresented: inspectorBinding) {
            InspectorColumn(document: document, editor: editor)
            .inspectorColumnWidth(min: 260, ideal: 300, max: 400)
        }
        #if os(iOS)
        // Measured OUTSIDE the inspector column (its width included), so opening the column can't
        // change the answer and flip the layout back and forth.
        .onGeometryChange(for: CGSize.self) { $0.size } action: { editorSize = $0 }
        .keyboardLayoutLatch(visible: $keyboardVisible)
        // Remember the layout answers while no keyboard is up, so they can be held while it is.
        .onChange(of: editorSize, initial: true) { _, _ in
            if !keyboardVisible { tallNarrowBeforeKeyboard = isTallNarrowNow }
        }
        .onChange(of: verticalSize, initial: true) { _, _ in
            if !keyboardVisible { compactHeightBeforeKeyboard = isCompactHeight }
        }
        .onChange(of: keyboardVisible) { _, up in
            if !up {
                tallNarrowBeforeKeyboard = isTallNarrowNow
                compactHeightBeforeKeyboard = isCompactHeight
            }
        }
        #endif
        // REM: 2026-12-04 15:5x HIS WORD: featured tools were hidden behind >> and "not all shown
        // tools are useful every day" → Apple's customizable toolbar (Customize Toolbar…: right-click
        // the toolbar or View ▸ Customize Toolbar…), and a first-launch default led by the showcase
        // tools. Every item has a stable id so the system remembers his arrangement.
        .toolbar(id: "editor") {
            // 030: on the document bar, Export and Share (About is in the Mac's app menu).
            // REM: Amber 04.004: on the upright iPhone, Export lives in the bottom bar; the top keeps the one Share button.
            if !usesPhoneToolBarAnywhere && !isDuo {
                ToolbarItem(id: "export") {
                    Button { editor.exporting = true } label: { Label("Export", systemImage: "square.and.arrow.up.on.square") }
                        .help("Export… (⌘E)")
                }
            }
            ToolbarItem(id: "share", placement: topItemPlacement) {
                ShareLink(item: SharedPicture(manifest: document.manifest, blobs: document.blobs),
                          preview: SharePreview("Layerworks Picture")) {
                    Label("Share", systemImage: "square.and.arrow.up")
                }
                .help("Share a PNG of the picture")
            }
            // REM: Amber 04.004: the zoom row left the phone bar (pinch and double-tap now); this menu stays for Floating Preview and
            // Canvas Focus, which have no other home.
            if !editor.focusMode {
                ToolbarItem(id: "zoom", placement: topItemPlacement) { zoomMenu }
            }
            if !usesPhoneToolBarAnywhere && !isDuo {
                ToolbarItem(id: "inspector") {
                    Button {
                        showInspector.toggle()
                    } label: {
                        Label(showInspector ? "Hide Inspector" : "Show Inspector",
                              systemImage: "sidebar.trailing")
                    }
                    .help(showInspector ? "Hide Inspector" : "Show Inspector")
                    .disabled(editor.focusMode)
                }
                .withHighVisibilityPriority()
            }
            #if os(iOS)
            // M5: the build and commit, one tap away (the Mac has Layerworks ▸ About). On the upright iPhone it sits in the zoom menu, so
            // the top bar is only Share and Zoom and iOS adds no "…" overflow button (Amber 04.004).
            if !usesPhoneToolBarAnywhere && !isDuo {
                ToolbarItem(id: "about") {
                    Button { showAbout = true } label: { Label("About Layerworks", systemImage: "info.circle") }
                }
            }
            #else
            // Blueprint 029: every action is reported. REM: 2026-12-04 HIS YES to build 46 — on the
            // Mac the report is the window's subtitle (Apple's standard place), not a toolbar pill:
            // Apple HIG Toolbars lists title, navigation and actions only, and says "avoid layouts
            // that cause toolbar items to overflow by default" (build 45's growing pill could).
            // Kept from the pill: 2026-12-02 14:05 HIS WORD (via Grok) "I hate truncated sentences",
            // and 12-04 16:2x "the text inside should fit the width so its one line".
            #endif
            if !editor.focusMode && !usesPhoneToolBarAnywhere && !isDuo && !usesPadToolRail {
                // Every tool is its own labeled toolbar item (Text and Image keep their art, his
                // 16:28 ruling). Frequent tools have high visibility priority, so when space runs
                // short the system's own overflow holds the rare ones — no custom More menu.
                #if os(macOS)
                // REM: 2026-12-04 HIS ORDER (Tool.macToolGroups): a fixed gap opens each group so
                // the system draws every group as its own capsule. Mac only — iPad / Duo unchanged.
                ForEach(Tool.macToolGroups.indices, id: \.self) { g in
                    if #available(macOS 26.0, *) {
                        ToolbarSpacer(.fixed, placement: Self.toolPlacement)
                    }
                    ForEach(Tool.macToolGroups[g]) { tool in
                        ToolbarItem(id: "tool.\(tool.rawValue)", placement: Self.toolPlacement) {
                            ToolItemButton(tool: tool, editor: editor)
                        }
                        .defaultCustomization(tool.showsByDefault ? .visible : .hidden)
                        .withVisibilityPriority(for: tool)
                    }
                }
                #else
                ForEach(Tool.toolbarOrder) { tool in
                    ToolbarItem(id: "tool.\(tool.rawValue)", placement: Self.toolPlacement) {
                        ToolItemButton(tool: tool, editor: editor)
                    }
                    .defaultCustomization(tool.showsByDefault ? .visible : .hidden)
                    .withVisibilityPriority(for: tool)
                }
                #endif
            }
        }
        #if os(iOS)
        .sheet(isPresented: $showAbout) { AboutSheet() }
        .sheet(item: $phoneSheet) { PhoneSheetView(kind: $0, document: document, editor: editor) }
        #endif
        .focusedSceneObject(editor)
        .focusedSceneObject(document)
        // 074: the single-letter tool keys. The Tools menu shows them (Apple's key equivalents),
        // but SwiftUI on the Mac never delivered an UNMODIFIED menu key from the focused canvas
        // (robot test, 2026 NOV 25), so the same letters are also taken here, with Apple's
        // onKeyPress. While a text box is being edited (the Mac's field editor is first responder)
        // the letters are typing and are left alone — the robot test proves it.
        .onKeyPress(phases: .down) { press in
            #if os(macOS)
            if NSApp.keyWindow?.firstResponder is NSText { return .ignored }
            #endif
            guard press.modifiers.subtracting([.capsLock]).isEmpty, let c = press.characters.first,
                  let tool = Tool.allCases.first(where: { $0.letter == Character(c.lowercased()) }) else { return .ignored }
            editor.tool = tool
            editor.status = "\(tool.title) tool"
            return .handled
        }
        .sheet(isPresented: $editor.exporting) { ExportSheet(document: document, editor: editor) }
        .sheet(isPresented: $editor.storyboarding) { StoryboardSheet(document: document, editor: editor) }
        .sheet(isPresented: $editor.importingVideo) { ImportVideoSheet(document: document, editor: editor) }
        .onChange(of: editor.printing) { _, now in
            guard now else { return }
            editor.printing = false
            PrintPicture.run(document, editor)
        }
        .overlay { if editor.playing { LightboxPlayer(document: document, editor: editor) } }
        #if os(macOS)
        // 058: on the Mac, Apple's File ▸ Import from iPhone (Take Photo / Scan) drops into a new layer.
        .importsItemProviders([.image]) { providers in
            guard let p = providers.first else { return false }
            _ = p.loadDataRepresentation(for: .image) { data, _ in
                guard let data, let image = ContentRender.picture(data: data) else { return }
                Task { @MainActor in
                    if let id = document.addPicture(image, name: "Photo", above: editor.selectedLayer,
                                                    replacing: false, undoManager: undoManager) {
                        editor.selectedLayer = id
                        editor.status = "Added a photo from iPhone"
                    }
                }
            }
            return true
        }
        #endif
        // Undo / History can remove the selected layer; something is always selected (036).
        .onChange(of: document.manifest.layers) { _, layers in
            if !layers.contains(where: { $0.id == editor.selectedLayer }) {
                editor.selectedLayer = layers.last { $0.role == .content && $0.isVisible }?.id ?? layers.last?.id
            }
        }
        // REM: 2026-12-22 macOS shakedown — looking at an earlier History step says
        // "Looking at …" in the window subtitle, but Undo / Redo (⌘Z / ⇧⌘Z) move the History
        // cursor without going through the History list, so the subtitle stayed stuck on
        // "Looking at “Original”". Whenever the cursor moves while the subtitle is one of those
        // History-look messages, it is rewritten for the step now on screen.
        .onChange(of: document.cursor) { _, cursor in
            let s = editor.status
            guard s == "Back to the newest step" || (s.hasPrefix("Looking at “") && s.hasSuffix("”")),
                  document.history.indices.contains(cursor) else { return }
            editor.status = cursor == document.history.count - 1
                ? "Back to the newest step" : "Looking at “\(document.history[cursor].title)”"
        }
        .confirmationDialog("Purge History?", isPresented: $editor.askPurge, titleVisibility: .visible) {
            Button("Purge History", role: .destructive) {
                document.purgeHistory(undoManager: undoManager)
                editor.status = "History purged; the picture is kept"
            }
        } message: { Text("The picture is kept. Every History step is erased. This can't be undone.") }
        .onAppear { editor.status = "Opened a \(document.manifest.canvasWidth) × \(document.manifest.canvasHeight) canvas" }
        .alert(document.skippedOnOpen == 1 ? "1 Part Couldn't Be Opened" : "\(document.skippedOnOpen) Parts Couldn't Be Opened",
               isPresented: Binding(get: { document.skippedOnOpen > 0 },
                                    set: { if !$0 { document.skippedOnOpen = 0 } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("This Image Producer picture has parts Layerworks can't read yet, so they aren't on the canvas. The other layers opened normally.")
        }
    }

    // REM: .bottomBar never appeared in the document view on the Duo simulator (layout check
    // 2026-12-01 17:49), so the tools share the main toolbar, which the Duo places on the side.
    static let toolPlacement: ToolbarItemPlacement = .automatic

    /// REM: Amber 04.004: on the upright iPhone the two top items (Share, Zoom) sit in the bar itself; left to .automatic, iOS gathered
    /// them behind a "…" button, which Michael discourages wherever the HIG allows.
    private var topItemPlacement: ToolbarItemPlacement {
        #if os(iOS)
        (usesPhoneToolBarAnywhere || isDuo) ? .topBarTrailing : .automatic
        #else
        .automatic
        #endif
    }

    /// The upright 16e carries its tools in PhoneToolBar instead (PhoneToolBar.swift).
    private var usesPhoneToolBarAnywhere: Bool {
        #if os(iOS)
        usesPhoneToolBar
        #else
        false
        #endif
    }

    /// Zoom in Apple's toolbar as one menu (it was a row under the canvas): the label shows the
    /// level; Fit to Window brings back the sticky fit.
    private var zoomMenu: some View {
        Menu {
            Button("Zoom In", systemImage: "plus.magnifyingglass") { editor.zoomIn() }
            Button("Zoom Out", systemImage: "minus.magnifyingglass") { editor.zoomOut() }
            Button("Actual Size", systemImage: "1.magnifyingglass") { editor.actualSize() }
            Button("Fit Width", systemImage: "arrow.left.and.right") { editor.fitWidth() }
            Button("Fit to Window", systemImage: "aspectratio") { editor.fit() }
            Divider()
            Toggle(isOn: $previewVisible) { Label("Floating Preview", systemImage: "photo.on.rectangle") }
            Button("Canvas Focus", systemImage: "arrow.up.left.and.arrow.down.right") { editor.toggleFocusMode() }
            #if os(iOS)
            if usesPhoneToolBarAnywhere || isDuo {
                Divider()
                Button("About Layerworks", systemImage: "info.circle") { showAbout = true }
            }
            #endif
        } label: {
            Label("Zoom \(editor.zoomText)", systemImage: "magnifyingglass")
        }
        .help("Zoom")
        .accessibilityIdentifier("Zoom level")
        .accessibilityLabel("Zoom level")
        .accessibilityValue(editor.zoomText)
    }

    /// Focus mode hides the inspector without forgetting whether it was open.
    private var inspectorBinding: Binding<Bool> {
        Binding(get: { showInspector && !editor.focusMode && !inspectorInWindow && !isDuo },
                set: { if !editor.focusMode { showInspector = $0 } })
    }
}

struct StatusMessage: View {
    @ObservedObject var editor: EditorState
    var body: some View {
        Text(editor.status)
            .accessibilityIdentifier("Status")
            .accessibilityLabel("Status")
            .accessibilityValue(editor.status)
    }
}

#if os(iOS)
/// The About sheet on iPhone and iPad (M5): name, version, build and commit.
struct AboutSheet: View {
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text("Layerworks").foregroundStyle(.primary).padding(.horizontal, 6).padding(.vertical, 2).background(Color.primary.opacity(0.07), in: Capsule())
                    LabeledContent("Version", value: BuildStamp.version)
                    LabeledContent("Build", value: BuildStamp.buildNumber)
                    LabeledContent("Commit", value: BuildStamp.commit)
                    LabeledContent("Built", value: BuildStamp.built)
                }
            }
            .formStyle(.grouped)
            .noSheetBackArrow()
.navigationTitle("About Layerworks")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
#endif

#Preview {
    ContentView(document: LayerworksDocument())
}

/// The inspector: tool settings over Layers / History.
struct InspectorColumn: View {
    @ObservedObject var document: LayerworksDocument
    @ObservedObject var editor: EditorState
    var showsNames = true
    /// REM: 2026-12-22 (Michael, folded Duo portrait): "does apple usually let you touch one and it
    /// alternates taking the whole sheet?" When the inspector sits UNDER the canvas, Tool, Layers and
    /// History were stacked in halves, which clipped the tool settings at the top and left half a
    /// layer row at the bottom. There, one segmented control lets Tool, Layers and History take
    /// turns owning the whole space. The side column (Duo / phone sideways) and the iPad / Mac
    /// inspector column keep the stacked split.
    var alternates = false
    @State private var shownPanel = InspectorPanel.tool

    enum InspectorPanel: String, CaseIterable {
        case tool = "Tool", layers = "Layers", history = "History"
    }

    var body: some View {
    // The tool's settings over Layers / History. On the Mac, Apple's split view lets the
    // person drag the divider; the tool panel starts with most of the height so its
    // settings are on screen.
    #if os(macOS)
    VSplitView {
        ToolInspector(document: document, editor: editor)
            .frame(minHeight: 200, idealHeight: 460)
        LayersAndHistory(document: document, editor: editor)
            .frame(minHeight: 180, idealHeight: 260)
    }
    #elseif os(iOS)
    if alternates {
        VStack(spacing: 0) {
            Picker("Inspector", selection: $shownPanel) {
                ForEach(InspectorPanel.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .accessibilityIdentifier("Inspector panel")
            Divider()
            switch shownPanel {
            case .tool:
                ToolInspector(document: document, editor: editor, showsNames: showsNames)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .layers:
                LayersPanel(document: document, editor: editor)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .history:
                HistoryPanel(document: document, editor: editor)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    } else {
    // Tool settings and Layers / History share the height evenly; neither can be squeezed
    // out (the Duo layout check, 2026-12-01, found the tool settings at zero height).
    VStack(spacing: 0) {
        ToolInspector(document: document, editor: editor, showsNames: showsNames)
            .frame(minHeight: 110, maxHeight: .infinity)
        Divider()
        LayersAndHistory(document: document, editor: editor)
            .frame(minHeight: 110, maxHeight: .infinity)
    }
    }
    #else
    // Tool settings and Layers / History share the height evenly; neither can be squeezed
    VStack(spacing: 0) {
        ToolInspector(document: document, editor: editor, showsNames: showsNames)
            .frame(minHeight: 110, maxHeight: .infinity)
        Divider()
        LayersAndHistory(document: document, editor: editor)
            .frame(minHeight: 110, maxHeight: .infinity)
    }
    #endif
    }
}

private extension CustomizableToolbarContent {
    @ToolbarContentBuilder
    func withHighVisibilityPriority() -> some CustomizableToolbarContent {
        if #available(iOS 27.0, macOS 26.1, *) {
            self.visibilityPriority(.high)
        } else {
            self
        }
    }

    @ToolbarContentBuilder
    func withVisibilityPriority(for tool: Tool) -> some CustomizableToolbarContent {
        if #available(iOS 27.0, macOS 26.1, *) {
            self.visibilityPriority(tool.visibilityPriority)
        } else {
            self
        }
    }
}

#if os(iOS)
/// Reports whether the software keyboard is on screen, and remembers the layout answers from just
/// before it opened (keyboard bug, 2026-12-21). Standard UIKit keyboard notifications.
private extension View {
    func keyboardLayoutLatch(visible: Binding<Bool>) -> some View {
        modifier(KeyboardLayoutLatch(visible: visible))
    }
}

private struct KeyboardLayoutLatch: ViewModifier {
    @Binding var visible: Bool
    func body(content: Content) -> some View {
        content
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
                if !visible { visible = true }
            }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardDidHideNotification)) { _ in
                if visible { visible = false }
            }
    }
}
#endif

#if os(iOS)
private extension View {
    @ViewBuilder
    func phoneBottomBar<Bar: View>(visible: Bool, @ViewBuilder content: @escaping () -> Bar) -> some View {
        if #available(iOS 26.0, *) {
            self.safeAreaBar(edge: .bottom) {
                if visible { content() }
            }
        } else {
            self.safeAreaInset(edge: .bottom, spacing: 0) {
                if visible {
                    content()
                        .background(.bar)
                }
            }
        }
    }

    @ViewBuilder
    func iosNavigationSubtitle(_ subtitle: String) -> some View {
        if #available(iOS 26.0, *) {
            self.navigationSubtitle(subtitle)
        } else {
            self
        }
    }
}
#endif
