//
//  LayerworksApp.swift
//  Layerworks
//
//  Created by Michael Fluharty on 11/25/26.
//

import SwiftUI
#if canImport(AppKit)
import AppKit
#endif

// REM: Blueprint 012 / 019 / 020 — no custom Welcome window. On the Mac, DocumentGroup's own
// Open window is the front door; on iPhone and iPad, Apple's document launch screen (018).
// Recents come from the system: File ▸ Open Recent and the Dock menu (017).

@main
struct LayerworksApp: App {
    init() {
        #if os(macOS)
        // REM: his word 2026-12-04 18:1x / yes 19:2x — "if you dont rename untitled … do not
        // automatically save a file named untitled and … dont let the user quit unless they have
        // saved as or delete the draft". Apple's own switch for this is System Settings ▸ Desktop
        // & Dock ▸ "Ask to keep changes when closing documents" (NSCloseAlwaysConfirmsChanges).
        // Set here in Layerworks' own defaults only, so it never changes his other apps. With it
        // on, an Untitled drawing lives in the system's hidden autosave folder (never his folders)
        // and closing or quitting shows Apple's Save / Delete / Cancel alert. Mac only: iPhone and
        // iPad always save new documents themselves.
        UserDefaults.standard.set(true, forKey: "NSCloseAlwaysConfirmsChanges")
        // 075: `Layerworks --command job.json` runs a job with no window, then exits.
        CommandMode.runIfRequested()
        #endif
    }

    var body: some Scene {
        DocumentGroup(newDocument: { LayerworksDocument() }) { file in
            ContentView(document: file.document)
        }
        // REM: a usable first window on the MacBook Air (1440 × 932): room for the canvas and a
        // Layers / History list you can work in. The user can resize; the system remembers it.
        // REM: 2026-12-04 HIS YES ("code them please") — at 1200 wide with the inspector open, the
        // Mac UI test found Paint Bucket behind >>. Apple HIG Toolbars: "avoid layouts that cause
        // toolbar items to overflow by default." 1320 still fits the Air's 1440-point screen.
        .defaultSize(width: 1320, height: 780)
        .commands {
            #if os(macOS)
            SaveCommands()
            AboutCommand()
            #endif
            ZoomCommands()
            HistoryCommands()
            AdjustCommands()
            ExportCommands()
            StoryboardCommands()
            ImportVideoCommands()
            ToolCommands()
            #if os(macOS)
            ImportFromDevicesCommands()
            #endif
            #if os(macOS)
            NewFromImportCommand()
            #endif
            InspectorCommands()
        }
        #if os(macOS)
        Settings { CommandSettingsView() }
        #endif
        // Michael 2026-12-19: Apple's native layers glyph, large and centered in the open space
        // above the native "Layerworks" title on the document launch screen. The title stays
        // Apple's own; the overlay draws only the glyph.
        // DocumentGroupLaunchScene is iOS 18+, so it is gated and the iOS 17.0 floor stays.
        #if os(iOS)
        if #available(iOS 18.0, *) {
            DocumentGroupLaunchScene("Layerworks") {
                NewDocumentButton("Create Document")
            } overlayAccessoryView: { geometry in
                LaunchLayersGlyph(geometry: geometry)
            }
        }
        #endif
    }
}

#if os(iOS)
/// Apple's square.3.layers.3d.top.filled SF Symbol, hierarchical in the accent color,
/// centered above the native "Layerworks" title, clear of the top bezel.
@available(iOS 18.0, *)
struct LaunchLayersGlyph: View {
    let geometry: DocumentLaunchGeometryProxy

    var body: some View {
        let frame = geometry.frame
        // Measured on the unfolded Duo: the native title starts about 24% down the screen.
        // Center the glyph in the open space between the status bar and the title.
        let landscape = frame.width > frame.height
        let titleTop = frame.height * 0.238
        // Portrait: approved placement on the unfolded Duo, kept as is.
        // Landscape (unfolded Duo side by side): the title sits in the left half, so the
        // glyph goes above it there, clear of the top edge (the portrait y clipped it).
        let y = landscape ? frame.height * 0.25 : max(120, (72 + titleTop) / 2) - 82
        let x = landscape ? frame.width * 0.254 : frame.midX
        Image(systemName: "square.3.layers.3d.top.filled")
            .symbolRenderingMode(.hierarchical)
            .foregroundStyle(Color.accentColor)
            .font(.system(size: 96, weight: .regular))
            .accessibilityHidden(true)
            .position(x: x, y: y)
            // The overlay spans the launch screen; let taps reach Create Document underneath.
            .allowsHitTesting(false)
    }
}
#endif

/// Blueprint 029 — zoom and canvas focus in Apple's View menu, with the usual shortcuts
/// (⌘= / ⌘− / ⌘0 like Preview and Safari; ⌘9 fits the width). On iPad they work from a
/// hardware keyboard. Each acts on the front window only.
struct ZoomCommands: Commands {
    @FocusedObject private var editor: EditorState?

    var body: some Commands {
        CommandGroup(after: .toolbar) {
            Button("Zoom In") { editor?.zoomIn() }
                .keyboardShortcut("=")
            Button("Zoom Out") { editor?.zoomOut() }
                .keyboardShortcut("-")
            Button("Actual Size") { editor?.actualSize() }
                .keyboardShortcut("0")
            Button("Fit Width") { editor?.fitWidth() }
                .keyboardShortcut("9")
            Button("Fit to Window") { editor?.fit() }
                .keyboardShortcut("0", modifiers: [.command, .shift])
            Button(editor?.focusMode == true ? "Exit Canvas Focus" : "Canvas Focus") {
                editor?.toggleFocusMode()
            }
            .keyboardShortcut("f", modifiers: [.command, .shift])
            Divider()
        }
    }
}

#if os(macOS)
/// M5 (Grok 12-01): Apple's own About panel, with the commit under the version and build
/// (his standing order: every build shows its commit number).
struct AboutCommand: Commands {
    var body: some Commands {
        CommandGroup(replacing: .appInfo) {
            Button("About Layerworks") {
                NSApp.orderFrontStandardAboutPanel(options: [
                    .credits: NSAttributedString(string: "Commit \(BuildStamp.commit) · built \(BuildStamp.built)")
                ])
            }
        }
    }
}

/// Blueprint 027 (kept on his 2026-10-11 word: "save as better be just save as and not require
/// all those key combos"): Save As… sits in plain sight at ⇧⌘S and Duplicate is off the menu.
/// Rename…, Move To… and Apple's Revert To items stay (Blueprint 003: Versions, not custom
/// revert markers). Each item sends Apple's own NSDocument action, so nothing is reinvented.
struct SaveCommands: Commands {
    var body: some Commands {
        CommandGroup(replacing: .saveItem) {
            Button("Save") { send(#selector(NSDocument.save(_:))) }
                .keyboardShortcut("s")
            Button("Save As…") { send(#selector(NSDocument.saveAs(_:))) }
                .keyboardShortcut("s", modifiers: [.command, .shift])
            Button("Rename…") { send(#selector(NSDocument.rename(_:))) }
            Button("Move To…") { send(#selector(NSDocument.move(_:))) }
            Divider()
            Menu("Revert To") {
                Button("Last Saved Version") { send(#selector(NSDocument.revertToSaved(_:))) }
                Button("Browse All Versions…") { send(#selector(NSDocument.browseVersions(_:))) }
            }
        }
    }

    private func send(_ action: Selector) {
        NSApp.sendAction(action, to: nil, from: nil)
    }
}
#endif

/// File ▸ Optimize History and Purge History… (his lock 2026-11-25 13:11: "History's ⋯ menu
/// becomes separate Optimize and Purge buttons (and File menu items)").
struct HistoryCommands: Commands {
    @FocusedObject private var editor: EditorState?
    @FocusedObject private var document: LayerworksDocument?

    var body: some Commands {
        CommandGroup(after: .saveItem) {
            Divider()
            Button("Optimize History") {
                if let editor, let document { editor.optimize(document, undoManager: nil) }
            }
            .disabled(document == nil)
            Button("Purge History…") { editor?.askPurge = true }
                .disabled(document == nil || (document?.history.count ?? 0) < 2)
        }
    }
}
