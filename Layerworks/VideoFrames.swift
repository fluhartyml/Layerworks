//
//  VideoFrames.swift
//  Layerworks
//
//  REM: Promo-video goal, step 1 of 4 (his yes 2026-12-01: "yes start on import video as frames").
//  REM: His end goal: "use the promo video from app store connect as our endgoal. i would like to
//  REM: make promo videos or gif animations".
//  REM: His "yes build it that way" (2026-12-01) to Claude's plan: a video comes in as Storyboard
//  REM: (Camera) frames, one card per frame, NOT one layer per frame (a 12 s video at 30 fps would be
//  REM: ~360 layers). Layers live inside a frame (step 2). Animated GIFs keep one layer per frame.
//  REM: His word: "sound is low priority dont cut it out" — the video's sound is not imported; the
//  REM: Storyboard soundtrack is left exactly as it is.
//
//  File ▸ Import Video as Frames… (⇧⌘I) and a button in the Camera tool's Lightbox open one sheet.
//  The frames are added after any frames already there, in one undo step, and the Lightbox speed
//  is set to the rate you chose so Play runs at the video's real speed.
//

import AVFoundation
import SwiftUI
import UniformTypeIdentifiers

/// Reads a video and makes still frames from it.
nonisolated enum VideoFrames {
    struct Info: Sendable {
        var seconds: Double
        var width: Int
        var height: Int
    }

    /// Length and upright pixel size of the video's picture.
    static func info(_ url: URL) async throws -> Info {
        let asset = AVURLAsset(url: url)
        let duration = try await asset.load(.duration)
        guard let track = try await asset.loadTracks(withMediaType: .video).first else {
            throw VideoImportError.noPicture
        }
        let (size, transform) = try await track.load(.naturalSize, .preferredTransform)
        let upright = size.applying(transform)
        return Info(seconds: max(duration.seconds, 0),
                    width: Int(abs(upright.width).rounded()), height: Int(abs(upright.height).rounded()))
    }

    /// How many frames `fps` gives for a video `seconds` long (at least one).
    static func count(seconds: Double, fps: Int) -> Int {
        max(1, Int((seconds * Double(fps)).rounded(.down)))
    }

    /// Frame `index` at `fps`, upright, exactly at its time (no nearby-keyframe shortcut).
    static func frame(_ generator: AVAssetImageGenerator, index: Int, fps: Int) async throws -> CGImage {
        let time = CMTime(value: CMTimeValue(index), timescale: CMTimeScale(fps))
        return try await generator.image(at: time).image
    }

    static func generator(_ url: URL) -> AVAssetImageGenerator {
        let g = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        g.appliesPreferredTrackTransform = true
        g.requestedTimeToleranceBefore = .zero
        g.requestedTimeToleranceAfter = .zero
        return g
    }

    /// The picture scaled to fit the canvas, centered, never stretched; the margins stay clear.
    static func fit(_ image: CGImage, width: Int, height: Int) -> CGImage? {
        if image.width == width && image.height == height { return image }
        guard let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        let scale = min(Double(width) / Double(image.width), Double(height) / Double(image.height))
        let w = Double(image.width) * scale, h = Double(image.height) * scale
        ctx.interpolationQuality = .high
        ctx.draw(image, in: CGRect(x: (Double(width) - w) / 2, y: (Double(height) - h) / 2, width: w, height: h))
        return ctx.makeImage()
    }
}

enum VideoImportError: LocalizedError {
    case noPicture
    var errorDescription: String? { "That file has no video picture to make frames from." }
}

/// File ▸ Import Video as Frames…
struct ImportVideoCommands: Commands {
    @FocusedObject private var editor: EditorState?
    var body: some Commands {
        CommandGroup(after: .importExport) {
            Button("Import Video as Frames…") { editor?.importingVideo = true }
                .keyboardShortcut("i", modifiers: [.command, .shift])
                .disabled(editor == nil)
        }
    }
}

/// The one sheet: choose a video, choose how many frames per second to keep, import.
struct ImportVideoSheet: View {
    @ObservedObject var document: LayerworksDocument
    @ObservedObject var editor: EditorState
    @Environment(\.undoManager) private var undoManager
    @Environment(\.dismiss) private var dismiss
    @AppStorage("lw.cam.fps") private var lightboxFPS = 8.0
    @AppStorage("lw.cam.animate") private var animate = false
    @AppStorage("lw.video.fps") private var fps = 10.0

    @State private var choosing = false
    @State private var copy: URL?
    @State private var name = ""
    @State private var info: VideoFrames.Info?
    @State private var matchCanvas = true
    @State private var progress: (done: Int, total: Int)?
    @State private var work: Task<Void, Never>?
    @State private var errorMessage: String?

    private var total: Int { info.map { VideoFrames.count(seconds: $0.seconds, fps: Int(fps)) } ?? 0 }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Button(info == nil ? "Choose Video…" : "Choose a Different Video…") { choosing = true }
                        .disabled(progress != nil)
                    if let info {
                        LabeledContent("Video", value: name)
                        LabeledContent("Length", value: String(format: "%.1f seconds", info.seconds))
                        LabeledContent("Size", value: "\(info.width) × \(info.height)")
                    }
                }
                if info != nil {
                    Section {
                        HStack {
                            Text("Frames per second")
                            Slider(value: $fps, in: 1...30, step: 1).accessibilityLabel("Frames per second")
                            Text("\(Int(fps))").monospacedDigit().frame(width: 32)
                        }
                        .disabled(progress != nil)
                        Text("\(total) frames").accessibilityIdentifier("Video frame count")
                        if let info, info.width != document.manifest.canvasWidth || info.height != document.manifest.canvasHeight {
                            Toggle("Make the canvas \(info.width) × \(info.height)", isOn: $matchCanvas)
                                .disabled(progress != nil)
                        }
                    } footer: {
                        Text(document.manifest.frames.isEmpty
                             ? "Each frame becomes a card in the Storyboard. The video's sound isn't brought in."
                             : "The frames go after the \(document.manifest.frames.count) frames already here. The video's sound isn't brought in.")
                    }
                }
                if let progress {
                    Section {
                        ProgressView(value: Double(progress.done), total: Double(max(progress.total, 1))) {
                            Text("Making frame \(progress.done) of \(progress.total)")
                        }
                    }
                }
            }
            .formStyle(.grouped)
            .noSheetBackArrow()
.navigationTitle("Import Video as Frames")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { work?.cancel(); finish() }
                        .keyboardShortcut(.cancelAction)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Import") { start() }
                        .keyboardShortcut(.defaultAction)
                        .disabled(info == nil || progress != nil)
                }
            }
        }
        // REM: M2 (Grok 12-01) — a minimum size is for the Mac window only; on iPhone and iPad
        // the system sizes the sheet, so nothing runs off a 390-pt screen.
        #if os(macOS)
        .frame(minWidth: 420, minHeight: 360)
        #endif
        .fileImporter(isPresented: $choosing, allowedContentTypes: [.movie]) { result in
            guard case .success(let url) = result else { return }
            Task { await choose(url) }
        }
        .alert("Couldn't Import the Video", isPresented: Binding(
            get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
        .onAppear { if info == nil { choosing = true } }
        .onDisappear { work?.cancel(); removeCopy() }
    }

    /// Works on a private copy, so the original is only read once and never touched.
    private func choose(_ url: URL) async {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        removeCopy()
        let dest = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
            .appendingPathComponent(url.lastPathComponent)
        do {
            try FileManager.default.createDirectory(at: dest.deletingLastPathComponent(), withIntermediateDirectories: true)
            try FileManager.default.copyItem(at: url, to: dest)
            copy = dest
            name = url.deletingPathExtension().lastPathComponent
            info = try await VideoFrames.info(dest)
            matchCanvas = document.manifest.frames.isEmpty
        } catch {
            info = nil
            errorMessage = error.localizedDescription
        }
    }

    private func start() {
        guard let copy, let info else { return }
        let rate = Int(fps), count = total
        if matchCanvas && (info.width != document.manifest.canvasWidth || info.height != document.manifest.canvasHeight) {
            document.resizeCanvas(width: info.width, height: info.height, undoManager: undoManager)
        }
        let w = document.manifest.canvasWidth, h = document.manifest.canvasHeight
        let label = name
        progress = (0, count)
        work = Task {
            let generator = VideoFrames.generator(copy)
            var made: [AnimFrame] = []
            do {
                for i in 0..<count {
                    try Task.checkCancellation()
                    let raw = try await VideoFrames.frame(generator, index: i, fps: rate)
                    let png = await Task.detached(priority: .userInitiated) {
                        VideoFrames.fit(raw, width: w, height: h).flatMap(Compositor.pngData)
                    }.value
                    guard let png else { continue }
                    let key = document.store(png)
                    let layer = Layer(name: "\(label) — Frame \(i + 1)", role: .content, image: key)
                    made.append(AnimFrame(layers: [layer], image: key))
                    progress = (i + 1, count)
                }
            } catch is CancellationError {
                return
            } catch {
                errorMessage = error.localizedDescription
                progress = nil
                return
            }
            guard !made.isEmpty else {
                errorMessage = "No frames could be read from that video."
                progress = nil
                return
            }
            document.setFrames(document.manifest.frames + made, title: "Import Video", undoManager: undoManager)
            lightboxFPS = Double(rate)
            animate = true
            editor.status = "Imported \(made.count) frames from “\(label)” at \(rate) per second. Press Play or open the Storyboard."
            finish()
        }
    }

    private func finish() {
        progress = nil
        editor.importingVideo = false
        dismiss()
    }

    private func removeCopy() {
        if let copy { try? FileManager.default.removeItem(at: copy.deletingLastPathComponent()) }
        copy = nil
    }
}
