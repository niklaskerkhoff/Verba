import AppKit
import SwiftUI
import VerbaCore

/// Shows the dictation bar and owns the current `DictationSession`.
@MainActor
final class BarController {
    private let panel = BarPanel()
    private var hostingView: SizingHostingView<BarView>?
    private(set) var model: BarModel?
    private let services: AppServices
    var onOpenSettings: () -> Void = {}

    /// Distance of the bar from the bottom of the screen's visible frame.
    private let bottomMargin: CGFloat = 40

    init(services: AppServices) {
        self.services = services
        panel.onCommand = { [weak self] command in self?.handle(command) }
        panel.onKeyChange = { [weak self] isKey in self?.keyChanged(isKey) }
    }

    /// The bar shows whether it has keyboard focus (Esc and Enter only reach
    /// it then). Coming back to the bar re-reads the focused text field: the
    /// panel never activates Verba, so the frontmost app is still the one the
    /// user clicked last, and that field is where the text should go.
    private func keyChanged(_ isKey: Bool) {
        guard let model else { return }
        model.isKey = isKey
        guard isKey else { return }
        let trigger: FocusLog.Trigger = model.hasBeenKey ? .clickBack : .barShown
        model.hasBeenKey = true
        let target = FocusLog.shared.captureTarget(trigger: trigger, session: model.logID)
        if target.app != nil {
            model.session.updateTarget(target)
        }
    }

    var isOpen: Bool { model != nil }

    /// The global hotkey: opens the bar; while recording it acts like Enter.
    func hotkeyPressed() {
        guard let model else {
            open()
            return
        }
        if model.session.isRecording {
            model.session.handleEnter()
        }
        panel.makeKeyAndOrderFront(nil)
    }

    func open() {
        // Capture the target before the bar is shown.
        let logID = UUID()
        let target = FocusLog.shared.captureTarget(trigger: .hotkey, session: logID)
        let services = services
        let inserter = PanelHidingInserter(base: PasteboardTextInserter()) { [weak self] in
            self?.hidePanelForInsertion()
        }
        let session = DictationSession(
            target: target,
            audioSource: services.makeAudioSource(),
            history: services.history,
            processor: { services.makeProcessor() },
            inserter: inserter,
            noteWriter: services.noteWriter,
            liveTranscriber: services.makeLivePreview()
        )
        let model = BarModel(session: session, services: services, logID: logID)
        model.openSettings = { [weak self] in self?.onOpenSettings() }
        session.onFinish = { [weak self] session in
            FocusLog.shared.logOutcome(session: session, logID: logID)
            self?.close()
            self?.services.purgeHistory()
        }
        self.model = model

        show(model)
        services.prepareModels()
        Task { await startRecording(model) }
    }

    private func startRecording(_ model: BarModel) async {
        if AppEnvironment.uiTestAudioURL == nil {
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
        }
        guard self.model === model else { return }
        model.session.start()
    }

    private func handle(_ command: BarPanel.Command) {
        guard let model else { return }
        switch command {
        case .escape:
            model.escape()
        case .enter:
            if model.notice != nil, model.session.phase == .idle {
                model.session.cancel()
            } else {
                model.session.handleEnter()
            }
        case .saveNote:
            model.session.handleSaveNote()
        }
    }

    private func show(_ model: BarModel) {
        let view = BarView(model: model)
        let hostingView = SizingHostingView(rootView: view)
        hostingView.sizingOptions = [.intrinsicContentSize]
        hostingView.onSizeChange = { [weak self] in self?.layoutPanel() }
        self.hostingView = hostingView
        panel.contentView = hostingView
        layoutPanel(screen: Self.screenWithMouse())
        panel.alphaValue = 0
        panel.makeKeyAndOrderFront(nil)
        model.isKey = panel.isKeyWindow
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.15
            panel.animator().alphaValue = 1
        }
    }

    /// The paste must reach the target app, not the bar: hide the panel and
    /// give up key status before Cmd-V is sent.
    private func hidePanelForInsertion() {
        panel.orderOut(nil)
    }

    private func close() {
        model = nil
        let panel = panel
        guard panel.isVisible else {
            tearDown()
            return
        }
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.12
            panel.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            Task { @MainActor in self?.tearDown() }
        })
    }

    private func tearDown() {
        guard model == nil else { return }
        panel.orderOut(nil)
        panel.contentView = nil
        hostingView = nil
    }

    private var screen: NSScreen?

    private static func screenWithMouse() -> NSScreen? {
        NSScreen.screens.first { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) } ?? NSScreen.main
    }

    /// Sizes the panel to its content, anchored at the bottom center of the screen.
    private func layoutPanel(screen newScreen: NSScreen? = nil) {
        if let newScreen { screen = newScreen }
        guard let hostingView, let visible = (screen ?? NSScreen.main)?.visibleFrame else { return }
        let size = hostingView.fittingSize
        let origin = NSPoint(x: (visible.midX - size.width / 2).rounded(), y: visible.minY + bottomMargin)
        panel.setFrame(NSRect(origin: origin, size: size), display: true)
    }
}

/// Hides the bar before inserting, so Cmd-V goes to the target app.
struct PanelHidingInserter: TextInserting {
    let base: any TextInserting
    let hidePanel: @MainActor @Sendable () -> Void

    init(base: any TextInserting, hidePanel: @escaping @MainActor @Sendable () -> Void) {
        self.base = base
        self.hidePanel = hidePanel
    }

    func insert(_ text: String, into target: DictationTarget) async throws {
        await hidePanel()
        try await base.insert(text, into: target)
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
