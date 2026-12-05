import SwiftUI
import WebKit

/// A small app with different kinds of input areas. The UI tests let Verba
/// insert text into it and check the result.
@main
struct VerbaTestHostApp: App {
    var body: some Scene {
        WindowGroup("Verba Test Host") {
            TestHostView()
                .frame(width: 520, height: 520)
        }
        .windowResizability(.contentSize)
    }
}

struct TestHostView: View {
    @State private var nativeText = ""
    @State private var webText = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Native text field")
                .font(.headline)
            TextField("Type here", text: $nativeText)
                .textFieldStyle(.roundedBorder)
                .accessibilityIdentifier("nativeField")
            Text(nativeText)
                .accessibilityIdentifier("nativeValue")

            Text("Web textarea")
                .font(.headline)
            WebTextArea(text: $webText)
                .frame(height: 90)
                .border(.separator)
                .accessibilityIdentifier("webArea")
            Text(webText)
                .accessibilityIdentifier("webValue")

            Text("Non-editable area")
                .font(.headline)
            ReadOnlyTextView(text: "This text cannot be edited.")
                .frame(height: 60)
                .border(.separator)
                .accessibilityIdentifier("readOnlyArea")
        }
        .padding(20)
    }
}

/// A `<textarea>` in a WKWebView; its value is mirrored to SwiftUI.
struct WebTextArea: NSViewRepresentable {
    @Binding var text: String

    func makeCoordinator() -> Coordinator { Coordinator(text: $text) }

    func makeNSView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.userContentController.add(context.coordinator, name: "value")
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.loadHTMLString("""
        <html><body style="margin:0">
        <textarea id="area" aria-label="Web textarea" style="width:100%;height:84px;font:14px -apple-system"
          oninput="window.webkit.messageHandlers.value.postMessage(this.value)"></textarea>
        </body></html>
        """, baseURL: nil)
        return webView
    }

    func updateNSView(_ nsView: WKWebView, context: Context) {}

    final class Coordinator: NSObject, WKScriptMessageHandler {
        let text: Binding<String>
        init(text: Binding<String>) { self.text = text }

        func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
            text.wrappedValue = message.body as? String ?? ""
        }
    }
}

/// A selectable but not editable NSTextView (AXTextArea with a read-only value).
struct ReadOnlyTextView: NSViewRepresentable {
    let text: String

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSTextView.scrollableTextView()
        if let textView = scrollView.documentView as? NSTextView {
            textView.string = text
            textView.isEditable = false
            textView.isSelectable = true
            textView.setAccessibilityIdentifier("readOnlyTextView")
        }
        return scrollView
    }

    func updateNSView(_ nsView: NSScrollView, context: Context) {}
}
