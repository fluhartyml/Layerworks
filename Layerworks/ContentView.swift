//
//  ContentView.swift
//  Layerworks
//
//  Created by Michael Fluharty on 11/25/26.
//

import SwiftUI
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
    // Every setting and pane state persists across launches (his rule).
    @AppStorage("lw.inspector.visible") private var showInspectorWide = true
    // REM: iPhone only (idiom .phone) — there the inspector is a sheet over the whole window, and
    // a new picture opened with the canvas and tool box hidden under it (found 2026 NOV 25 by a
    // Simulator drag test: the stroke landed on the Layers list). On iPhone it starts closed and
    // opens as a half sheet with the canvas above still usable. Mac and iPad are unchanged.
    @AppStorage("lw.inspector.visible.phone") private var showInspectorPhone = false
    @State private var showAbout = false

    private var isPhone: Bool {
        #if os(iOS)
        UIDevice.current.userInterfaceIdiom == .phone
        #else
        false
        #endif
    }

    private var showInspector: Bool {
        get { isPhone ? showInspectorPhone : showInspectorWide }
        nonmutating set { if isPhone { showInspectorPhone = newValue } else { showInspectorWide = newValue } }
    }

    var body: some View {
        VStack(spacing: 0) {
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
            if !editor.focusMode {
                if isPhone {
                    // M6: on iPhone (the Duo included) the tools are in Apple's toolbar, and the
                    // status shares the zoom row — one thin row under the canvas instead of four.
                    Divider()
                    ZoomPanel(editor: editor, showsStatus: true)
                } else {
                    Divider()
                    ToolBox(editor: editor)
                    Divider()
                    ZoomPanel(editor: editor)
                    Divider()
                    StatusLine(editor: editor)
                }
            }
        }
        .inspector(isPresented: inspectorBinding) {
            InspectorColumn(document: document, editor: editor)
            .inspectorColumnWidth(min: 260, ideal: 300, max: 400)
            // Only matters where the inspector is a sheet (iPhone): half height first, the canvas
            // above it keeps working.
            .presentationDetents([.medium, .large])
            .presentationBackgroundInteraction(.enabled(upThrough: .medium))
        }
        .toolbar {
            // 030: on the document bar, Export and Share only (About is in the app menu).
            ToolbarItem {
                Button { editor.exporting = true } label: { Label("Export", systemImage: "square.and.arrow.up.on.square") }
                    .help("Export… (⌘E)")
            }
            ToolbarItem {
                ShareLink(item: SharedPicture(manifest: document.manifest, blobs: document.blobs),
                          preview: SharePreview("Layerworks Picture")) {
                    Label("Share", systemImage: "square.and.arrow.up")
                }
                .help("Share a PNG of the picture")
            }
            ToolbarItem {
                Button {
                    showInspector.toggle()
                } label: {
                    Label(showInspector ? "Hide Inspector" : "Show Inspector",
                          systemImage: "sidebar.trailing")
                }
                .help(showInspector ? "Hide Inspector" : "Show Inspector")
                .disabled(editor.focusMode)
            }
            #if os(iOS)
            // M5: the build and commit, one tap away (the Mac has Layerworks ▸ About).
            ToolbarItem {
                Button { showAbout = true } label: { Label("About Layerworks", systemImage: "info.circle") }
            }
            // REM: M6 (Grok 12-01; his 15:10 "why dont you ever follow apples human interface
            // guidelines?") — on iPhone the tools live in Apple's bottom toolbar, each a labeled
            // item, so the system lays them out: along the bottom in portrait, and on the SIDE on
            // the iPhone Duo (HIG, Designing for iPhone Duo). This replaces the Oct 4 Image
            // Producer ruling of a two-row tool box under the canvas, on iPhone only (his 11-21
            // word: the HIG wins). iPad and Mac keep the two-row tool box.
            if isPhone && !editor.focusMode {
                ToolbarItemGroup(placement: .bottomBar) {
                    ForEach(Tool.allCases) { tool in
                        Toggle(isOn: Binding(get: { editor.tool == tool },
                                             set: { on in
                                                 guard on else { return }
                                                 editor.tool = tool
                                                 editor.status = "\(tool.title) tool"
                                             })) {
                            Label { Text(tool.title) } icon: { ToolIcon(tool: tool) }
                        }
                        .toggleStyle(.button)
                        .accessibilityLabel(tool.accessibilityName)
                    }
                }
            }
            #endif
        }
        .sheet(isPresented: $showAbout) { AboutSheet() }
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
        .confirmationDialog("Purge History?", isPresented: $editor.askPurge, titleVisibility: .visible) {
            Button("Purge History", role: .destructive) {
                document.purgeHistory(undoManager: undoManager)
                editor.status = "History purged; the picture is kept"
            }
        } message: { Text("The picture is kept. Every History step is erased. This can't be undone.") }
        .onAppear { editor.status = "Opened a \(document.manifest.canvasWidth) × \(document.manifest.canvasHeight) canvas" }
    }

    /// Focus mode hides the inspector without forgetting whether it was open.
    private var inspectorBinding: Binding<Bool> {
        Binding(get: { showInspector && !editor.focusMode },
                set: { if !editor.focusMode { showInspector = $0 } })
    }
}

/// Blueprint 029: the Zoom panel — zoom out, the tappable zoom level (back to 100%), zoom in,
/// fit width, canvas focus, and the floating-preview switch.
struct ZoomPanel: View {
    @ObservedObject var editor: EditorState
    /// iPhone: the status message rides in this row instead of a row of its own.
    var showsStatus = false
    @PreviewVisibility private var previewVisible

    var body: some View {
        HStack(spacing: 4) {
            panelButton("Zoom Out", "minus.magnifyingglass") { editor.zoomOut() }
            Button(editor.zoomText) { editor.actualSize() }
                .buttonStyle(.borderless)
                .monospacedDigit()
                .frame(minWidth: 64, minHeight: 44)
                .contentShape(Rectangle())
                .help("Back to 100%")
                .accessibilityLabel("Zoom level")
                .accessibilityValue(editor.zoomText)
                .accessibilityHint("Returns to 100%")
            panelButton("Zoom In", "plus.magnifyingglass") { editor.zoomIn() }
            panelButton("Fit Width", "arrow.left.and.right") { editor.fitWidth() }
            panelButton("Fit to Window", "aspectratio") { editor.fit() }
            if showsStatus {
                StatusMessage(editor: editor)
                    .font(.callout)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity)
            } else {
                Spacer(minLength: 0)
            }
            // M4: not "pip" — to Apple users that means Picture in Picture.
            Toggle(isOn: $previewVisible) {
                Label("Preview", systemImage: "photo.on.rectangle")
            }
            .toggleStyle(.button)
            .frame(minHeight: 44)
            .help("Floating preview")
            .accessibilityLabel("Floating preview")
            .onChange(of: previewVisible) { _, on in
                editor.status = on ? "Floating preview on" : "Floating preview off"
            }
            panelButton("Canvas Focus", "arrow.up.left.and.arrow.down.right") { editor.toggleFocusMode() }
        }
        .labelStyle(.iconOnly)
        .padding(.horizontal, 8)
    }

    private func panelButton(_ title: String, _ symbol: String,
                             action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .help(title)
    }
}

/// Blueprint 029: the status line along the bottom reports every action.
/// REM: M5 (Grok 12-01, his yes 16:0x) — the build line moved off the editing screen. His
/// standing order (every build shows its commit number) is kept one tap away: the Mac's
/// Layerworks ▸ About Layerworks, and the About button on the iPhone / iPad toolbar.
struct StatusLine: View {
    @ObservedObject var editor: EditorState

    var body: some View {
        StatusMessage(editor: editor)
            .frame(maxWidth: .infinity, alignment: .leading)
            .font(.callout)
            .lineLimit(1)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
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

/// The About sheet on iPhone and iPad (M5): name, version, build and commit.
struct AboutSheet: View {
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent("Version", value: BuildStamp.version)
                    LabeledContent("Build", value: BuildStamp.buildNumber)
                    LabeledContent("Commit", value: BuildStamp.commit)
                    LabeledContent("Built", value: BuildStamp.built)
                } header: { Text("Layerworks") }
            }
            .formStyle(.grouped)
            .navigationTitle("About Layerworks")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

#Preview {
    ContentView(document: LayerworksDocument())
}

/// The inspector: tool settings over Layers / History.
struct InspectorColumn: View {
    @ObservedObject var document: LayerworksDocument
    @ObservedObject var editor: EditorState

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
    #else
    VStack(spacing: 0) {
        ToolInspector(document: document, editor: editor)
            .frame(maxHeight: .infinity)
        Divider()
        LayersAndHistory(document: document, editor: editor)
            .frame(minHeight: 280)
    }
    #endif
    }
}
