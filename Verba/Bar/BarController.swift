import AppKit
import SwiftUI
import VerbaCore

/// Shows the dictation bar and owns the current `DictationSession`.
@MainActor
final class BarController {
    private let panel = BarPanel()
    private var hostingView: SizingHostingView<BarView>?
    private(set) var model: BarModel?
    private let history: HistoryStore
    private let makeAudioSource: () -> AudioSource
    var onOpenSettings: () -> Void = {}
    /// Called after a session finished and the bar closed.
    var onSessionFinished: (DictationSession) -> Void = { _ in }

    /// Distance of the bar from the bottom of the screen's visible frame.
    private let bottomMargin: CGFloat = 48

    init(history: HistoryStore, makeAudioSource: @escaping () -> AudioSource) {
        self.history = history
        self.makeAudioSource = makeAudioSource
        panel.onCommand = { [weak self] command in self?.handle(command) }
    }

    var isOpen: Bool { model != nil }

    func hotkeyPressed() {
        if model != nil {
            panel.makeKeyAndOrderFront(nil)
            return
        }
        open()
    }

    func open() {
        // Capture the target before the bar is shown.
        let target = FocusReader.captureTarget()
        let session = DictationSession(target: target, audioSource: makeAudioSource(), history: history)
        let model = BarModel(session: session)
        model.openSettings = { [weak self] in self?.onOpenSettings() }
        session.onFinish = { [weak self] session in self?.sessionFinished(session) }
        self.model = model

        show(model)
        Task { await startRecording(model) }
    }

    private func startRecording(_ model: BarModel) async {
        switch Permissions.microphone {
        case .authorized:
            break
        case .notDetermined:
            guard await Permissions.requestMicrophone() else {
                model.notice = .microphoneDenied
                return
            }
        case .denied:
            model.notice = .microphoneDenied
            return
        }
        guard self.model === model else { return }
        model.session.start()
    }

    private func handle(_ command: BarPanel.Command) {
        guard let model else { return }
        switch command {
        case .escape:
            if model.notice != nil, !model.session.isRecording, !model.session.isFinished {
                // Nothing was recorded (e.g. missing permission): just close.
                model.session.cancel()
            } else {
                model.session.cancel()
            }
        case .enter, .saveNote:
            break
        }
    }

    private func sessionFinished(_ session: DictationSession) {
        close()
        onSessionFinished(session)
    }

    private func show(_ model: BarModel) {
        let view = BarView(model: model)
        let hostingView = SizingHostingView(rootView: view)
        hostingView.sizingOptions = [.intrinsicContentSize]
        hostingView.onSizeChange = { [weak self] in self?.layoutPanel() }
        self.hostingView = hostingView
        panel.contentView = hostingView
        layoutPanel()
        panel.alphaValue = 0
        panel.makeKeyAndOrderFront(nil)
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.15
            panel.animator().alphaValue = 1
        }
    }

    private func close() {
        model = nil
        let panel = panel
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.12
            panel.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            Task { @MainActor in
                guard let self, self.model == nil else { return }
                panel.orderOut(nil)
                panel.contentView = nil
                self.hostingView = nil
            }
        })
    }

    /// Sizes the panel to its content, anchored at the bottom center of the screen.
    private func layoutPanel() {
        guard let hostingView else { return }
        let size = hostingView.fittingSize
        let screen = NSScreen.screens.first { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) } ?? NSScreen.main
        guard let visible = screen?.visibleFrame else { return }
        let origin = NSPoint(x: (visible.midX - size.width / 2).rounded(), y: visible.minY + bottomMargin)
        panel.setFrame(NSRect(origin: origin, size: size), display: true)
    }
}

/// NSHostingView that reports changes of its intrinsic size.
final class SizingHostingView<Content: View>: NSHostingView<Content> {
    var onSizeChange: (() -> Void)?

    override func invalidateIntrinsicContentSize() {
        super.invalidateIntrinsicContentSize()
        DispatchQueue.main.async { [weak self] in self?.onSizeChange?() }
    }
}
