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
    @Binding var hasHinge: Bool

    func makeUIView(context: Context) -> UIView {
        let view = UIView(frame: .zero)
        view.isUserInteractionEnabled = false
        if #available(iOS 27.1, *) {
            let binding = $hasHinge
            let interaction = UIHingeInteraction { _, update in
                let now = update.hinge != nil
                if binding.wrappedValue != now { binding.wrappedValue = now }
            }
            view.addInteraction(interaction)
        }
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {}
}

/// The tool bar under the canvas on an upright iPhone without a hinge: the frequent tools as
/// Apple's palette Picker, the rest in a system Menu. The chosen tool is always in the palette.
struct PhoneToolBar: View {
    @ObservedObject var editor: EditorState

    private var paletteTools: [Tool] {
        var tools = Tool.allCases.filter { $0.visibilityPriority == .high }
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
