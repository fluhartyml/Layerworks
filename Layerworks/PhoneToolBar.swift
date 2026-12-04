//
//  PhoneToolBar.swift
//  Layerworks
//
//  REM: 2026-12-01 19:48 (Grok's answer to the 16e blocker; his "yes go ahead with the
//  simulators" 19:5x). Apple's .bottomBar never appears inside DocumentGroup's document view
//  (a known SwiftUI bug, no Apple fix published), so on the iPhone 16e held upright the
//  .automatic toolbar showed only Move and Selection, with 16 tools in "…".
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

/// The tool bar under the canvas on an upright iPhone without a hinge: the frequent tools as
/// Apple's palette Picker, the rest in a system Menu. The chosen tool is always in the palette.
struct PhoneToolBar: View {
    @ObservedObject var editor: EditorState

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

    @PreviewVisibility private var previewVisible

    var body: some View {
        VStack(spacing: 0) {
            zoomRow
            Divider()
            toolRow
        }
    }

    // REM: 2026-12-02 14:06 HIS RULING (via Grok): "the zoom blue text should be above the tool
    // box touching the canvas". Apple's standard buttons, 44 pt targets, in the same bar as the
    // tools, first so the row sits against the canvas's bottom edge. Not a new bar.
    private var zoomRow: some View {
        HStack(spacing: 0) {
            zoomButton("Zoom Out", "minus.magnifyingglass") { editor.zoomOut() }
            Button { editor.fit() } label: {
                Text(editor.zoomText).monospacedDigit().frame(minWidth: 56, minHeight: 44)
            }
            .accessibilityLabel("Fit to Window")
            .accessibilityValue(editor.zoomText)
            .accessibilityIdentifier("Zoom level")
            zoomButton("Zoom In", "plus.magnifyingglass") { editor.zoomIn() }
            zoomButton("Fit Width", "arrow.left.and.right") { editor.fitWidth() }
            Toggle(isOn: $previewVisible) {
                Label("Floating Preview", systemImage: "photo.on.rectangle").labelStyle(.iconOnly)
                    .frame(minWidth: 44, minHeight: 44)
            }
            .toggleStyle(.button)
            .frame(maxWidth: .infinity)
            zoomButton("Canvas Focus", "arrow.up.left.and.arrow.down.right") { editor.toggleFocusMode() }
        }
        .buttonStyle(.borderless)
        .padding(.horizontal)
    }

    private func zoomButton(_ title: String, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol).labelStyle(.iconOnly).frame(minWidth: 44, minHeight: 44)
        }
        .frame(maxWidth: .infinity)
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

            Menu {
                Picker("More Tools", selection: selection) {
                    ForEach(Tool.allCases.filter { !paletteTools.contains($0) }) { tool in
                        Label { Text(tool.title) } icon: { ToolIcon(tool: tool) }
                            .tag(tool)
                    }
                }
                .pickerStyle(.inline)
            } label: {
                Label("More Tools", systemImage: "ellipsis")
                    .labelStyle(.iconOnly)
                    .frame(minWidth: 44, minHeight: 44)
            }
            .accessibilityLabel("More Tools")
        }
        .padding(.horizontal)
        .padding(.vertical, 4)
    }
}
#endif
