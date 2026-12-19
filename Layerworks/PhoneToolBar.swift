//
//  PhoneToolBar.swift
//  Layerworks
//
//  REM: 2026-12-01 19:48 (Grok's answer to the 16e blocker; his "yes go ahead with the
//  simulators" 19:5x). Apple's .bottomBar never appears inside DocumentGroup's document view
//  (a known SwiftUI bug, no Apple fix published), so on the iPhone 16e held upright the
//  .automatic toolbar showed only Move and Selection, with 16 tools in "…".
//  REM: Amber 04.003 / 04.004 (LOCKED, Michael Dec 13): "The main page does not comply with HIG because the layers and whats in
//  that last section is so cramped"; "I discouage a dot dot dot menu when ever it is allowed by HIG". 2026-12-14: the zoom row and the
//  "More Tools" ellipsis menu are gone; the bar is the palette plus a plainly named Tools button, over plainly named Layers, History,
//  Size and Export buttons. Layers, History, Size and Tools each open Apple's standard sheet (pull to half or full height).
//  Grok's step 3: on a compact-width, regular-height iPhone WITHOUT a hinge, the tools go in a
//  bottom .safeAreaBar as Apple's palette Picker plus a system Menu for the rest. It never shows
//  on the Duo (his 16:39 ruling: tools on the SIDE of the canvas there, never under it).
//  REM: Apple's long-term answer is the PencilKit tool picker (WWDC24 10214); that is its own
//  batch, after checking on the Duo that it docks beside the canvas.
//

#if os(iOS)
import SwiftUI
import UIKit

/// Tells whether this window sits on a device with a hinge (iPhone Duo), using Apple's
/// UIHingeInteraction (iOS 27.1). His rule: the Duo is told apart by its hinge, not its width.
struct HingeReader: UIViewRepresentable {
    // REM: nil = not heard yet. The phone bar waits for an answer, so the Duo never shows the
    // 16e bar while the hinge report is on its way (Grok's risk 3, seen on the Duo sim 12-02).
    @Binding var hasHinge: Bool?

    func makeUIView(context: Context) -> HingeProbeView {
        let view = HingeProbeView(frame: .zero)
        view.isUserInteractionEnabled = false
        view.report = { now in
            if hasHinge != now { hasHinge = now }
        }
        return view
    }

    func updateUIView(_ uiView: HingeProbeView, context: Context) {}
}

/// Holds Apple's UIHingeInteraction and re-arms it when the view joins a window, so the first
/// report comes when the picture opens rather than at the next rotation.
final class HingeProbeView: UIView {
    var report: ((Bool) -> Void)?
    private var interaction: UIInteraction?

    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard window != nil else { return }
        if #available(iOS 27.1, *) {
            if let old = interaction { removeInteraction(old) }
            let hinge = UIHingeInteraction { [weak self] _, update in
                self?.report?(update.hinge != nil)
            }
            addInteraction(hinge)
            interaction = hinge
        } else {
            report?(false)
        }
    }
}

/// The sheets the bottom bar opens on an upright iPhone.
enum PhoneSheet: String, Identifiable {
    case layers, history, size, tools
    var id: String { rawValue }
    var title: String {
        switch self {
        case .layers: "Layers"
        case .history: "History"
        case .size: "Size"
        case .tools: "Tools"
        }
    }
}

/// The bottom of an upright iPhone without a hinge: the frequent tools as Apple's palette Picker
/// and a plainly named Tools button, over Layers, History, Size and Export. No "…" menu.
struct PhoneToolBar: View {
    @ObservedObject var editor: EditorState
    @Binding var sheet: PhoneSheet?

    private var paletteTools: [Tool] {
        // REM: 2026-12-04 the Mac's toolbar priorities changed (showcase tools went high); the
        // upright iPhone keeps its six — a change lands only on the device he names (Mac).
        var tools: [Tool] = [.canvas, .palette, .bucket, .mask, .text, .pen]
        if !tools.contains(editor.tool) { tools.append(editor.tool) }
        return tools
    }

    private var selection: Binding<Tool> {
        Binding(get: { editor.tool }, set: { tool in
            editor.tool = tool
            editor.status = "\(tool.title) tool"
        })
    }

    var body: some View {
        VStack(spacing: 0) {
            Divider()
            toolRow
            Divider()
            actionRow
        }
    }

    private var toolRow: some View {
        HStack(spacing: 8) {
            Picker("Tools", selection: selection) {
                ForEach(paletteTools) { tool in
                    // Icons only: the names were cut off ("Sel…", "Pai…", layout check 19:54).
                    Label { Text(tool.title) } icon: { ToolIcon(tool: tool) }
                        .labelStyle(.iconOnly)
                        .accessibilityLabel(tool.accessibilityName)
                        .tag(tool)
                }
            }
            .pickerStyle(.palette)
            .labelsHidden()

            Button { sheet = .tools } label: {
                Text("Tools")
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .frame(minHeight: 44)
            }
            .buttonStyle(.borderless)
            .foregroundStyle(.primary)
            .accessibilityIdentifier("All Tools")
        }
        .padding(.horizontal)
        .padding(.vertical, 4)
    }

    private var actionRow: some View {
        HStack(spacing: 0) {
            actionButton("Layers", "square.3.layers.3d") { sheet = .layers }
            actionButton("History", "clock.arrow.circlepath") { sheet = .history }
            actionButton("Size", "aspectratio") { sheet = .size }
            actionButton("Export", "square.and.arrow.up.on.square") { editor.exporting = true }
        }
        .padding(.horizontal, 8)
    }

    private func actionButton(_ title: String, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Image(systemName: symbol).imageScale(.large)
                Text(title)
                    .font(.caption)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .padding(.horizontal, 2)
            .frame(maxWidth: .infinity, minHeight: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .foregroundStyle(.primary)
        .accessibilityLabel(title)
    }
}

/// What a bottom-bar button opens: Apple's standard sheet, pulled to half or full height, with the
/// canvas above it still usable at half height.
struct PhoneSheetView: View {
    let kind: PhoneSheet
    @ObservedObject var document: LayerworksDocument
    @ObservedObject var editor: EditorState
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            content
                .noSheetBackArrow()
.navigationTitle(kind.title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
                }
        }
        .presentationDetents([.medium, .large])
        .presentationBackgroundInteraction(.enabled(upThrough: .medium))
        // Purge History asks from the editor window; the sheet steps aside first.
        .onChange(of: editor.askPurge) { _, now in if now { dismiss() } }
    }

    @ViewBuilder private var content: some View {
        switch kind {
        case .layers: LayersPanel(document: document, editor: editor)
        case .history: HistoryPanel(document: document, editor: editor)
        case .size:
            Form { CanvasToolView(document: document, editor: editor) }
                .formStyle(.grouped)
                .numberFieldEscapes()
        case .tools:
            List(Tool.allCases) { tool in
                Button {
                    editor.tool = tool
                    editor.status = "\(tool.title) tool"
                    dismiss()
                } label: {
                    HStack {
                        Label { Text(tool.title) } icon: { ToolIcon(tool: tool) }
                        Spacer()
                        if editor.tool == tool { Image(systemName: "checkmark").foregroundStyle(.tint) }
                    }
                    .contentShape(Rectangle())
                }
                .foregroundStyle(.primary)
                .accessibilityLabel(tool.accessibilityName)
            }
        }
    }
}

/// Vertical tool rail docked beside the canvas on iPhone Duo (folded and unfolded, portrait and
/// landscape). Keeps tools in a vertical bar beside the canvas (never under it) and keeps All Tools,
/// Export, and Inspector directly reachable so iOS 27.1 never collapses them into a "…" overflow menu.
struct DuoToolRail: View {
    @ObservedObject var editor: EditorState
    @Binding var sheet: PhoneSheet?
    @Binding var showInspector: Bool
    /// iPad keeps Hide Inspector in its top bar, so its rail leaves the toggle out.
    var showsInspectorToggle = true

    private var railTools: [Tool] {
        var tools: [Tool] = [.canvas, .palette, .bucket, .mask, .text, .pen, .playground, .cutout, .lasso]
        if !tools.contains(editor.tool) { tools.insert(editor.tool, at: 0) }
        return tools
    }

    var body: some View {
        VStack(spacing: 6) {
            ScrollView(.vertical) {
                VStack(spacing: 6) {
                    ForEach(railTools) { tool in
                        let chosen = editor.tool == tool
                        Button {
                            editor.tool = tool
                            editor.status = "\(tool.title) tool"
                        } label: {
                            ToolIcon(tool: tool)
                                .frame(width: 44, height: 44)
                                .contentShape(Rectangle())
                                .background(chosen ? Color.accentColor.opacity(0.2) : Color.clear,
                                            in: RoundedRectangle(cornerRadius: 10))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10)
                                        .stroke(chosen ? Color.accentColor : Color.clear, lineWidth: 1.5)
                                )
                        }
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                        .buttonStyle(.plain)
                        .foregroundStyle(chosen ? Color.accentColor : Color.primary)
                        .accessibilityLabel(tool.accessibilityName)
                        .accessibilityAddTraits(chosen ? .isSelected : [])
                    }
                }
                .padding(.vertical, 6)
            }
            .scrollIndicators(.hidden)

            Divider()

            Button { sheet = .tools } label: {
                Image(systemName: "square.grid.2x2")
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
            .buttonStyle(.plain)
            .foregroundStyle(.primary)
            .accessibilityIdentifier("All Tools")
            .accessibilityLabel("All Tools")

            Button { editor.exporting = true } label: {
                Image(systemName: "square.and.arrow.up.on.square")
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
            .buttonStyle(.plain)
            .foregroundStyle(.primary)
            .accessibilityIdentifier("Export")
            .accessibilityLabel("Export")

            if showsInspectorToggle {
            Button { showInspector.toggle() } label: {
                Image(systemName: "sidebar.trailing")
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
                    .background(showInspector ? Color.accentColor.opacity(0.2) : Color.clear,
                                in: RoundedRectangle(cornerRadius: 10))
            }
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
            .buttonStyle(.plain)
            .foregroundStyle(showInspector ? Color.accentColor : Color.primary)
            .accessibilityLabel(showInspector ? "Hide Inspector" : "Show Inspector")
            .accessibilityAddTraits(showInspector ? .isSelected : [])
            }
        }
        .padding(.vertical, 4)
        .frame(width: 56)
        .background(.bar)
    }
}
#endif
