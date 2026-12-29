import UIKit
import WebKit

/// Records the microphone from inside the keyboard. A keyboard cannot open the microphone
/// itself, but a web view it shows can, so a web view with nothing to see captures the audio
/// and hands it over as mono Float32 samples at the microphone's sample rate.
@MainActor
final class KeyboardMicrophoneCapture: NSObject {
    private enum MessageType: String {
        case ready
        case started
        case audio
        case stopped
        case interrupted
        case busy
        case failed
        case microphones
    }

    private static let messageHandlerName = "capture"

    var onStarted: (() -> Void)?
    var onAudio: ((_ samples: Data, _ sampleRate: Double) -> Void)?
    var onStopped: (() -> Void)?
    /// Called when a call or another app's audio cut the capture off; the audio handed over
    /// before then is all there is.
    var onInterrupted: (() -> Void)?
    /// Called when a capture cannot start because a call holds the microphone.
    var onBusy: (() -> Void)?
    var onFailure: (() -> Void)?

    private let mount: (UIView) -> Void
    private let microphoneSelection: KeyboardMicrophoneSelection
    private var webView: WKWebView?
    private var isPageReady = false
    private var isLoadingPage = false
    private var startsWhenPageIsReady = false

    /// - Parameters:
    ///   - mount: Adds the web view to the keyboard's view tree, where it must live to capture.
    ///   - microphoneSelection: Picks the microphone each capture asks for.
    init(mount: @escaping (UIView) -> Void, microphoneSelection: KeyboardMicrophoneSelection) {
        self.mount = mount
        self.microphoneSelection = microphoneSelection
    }

    /// Loads the capture page ahead of a tap. The page asks for the microphone only when a
    /// capture starts.
    func prepare() {
        guard !isPageReady else { return }
        loadPageIfNeeded()
    }

    func start() {
        guard isPageReady else {
            startsWhenPageIsReady = true
            loadPageIfNeeded()
            return
        }
        evaluate(startCaptureCall())
    }

    func stop() {
        startsWhenPageIsReady = false
        guard isPageReady else {
            onStopped?()
            return
        }
        evaluate("stopCapture()")
    }

    /// Stops any capture without reporting back.
    func cancel() {
        startsWhenPageIsReady = false
        guard isPageReady else { return }
        webView?.evaluateJavaScript("release(); 0")
    }

    /// Lets go of the web view, which ends any capture without reporting back.
    func unload() {
        startsWhenPageIsReady = false
        isPageReady = false
        isLoadingPage = false
        webView?.removeFromSuperview()
        webView = nil
    }

    private func loadPageIfNeeded() {
        guard !isLoadingPage else { return }
        isLoadingPage = true
        (webView ?? makeWebView()).load(URLRequest(url: KeyboardMicrophoneCaptureSchemeHandler.pageURL))
    }

    private func makeWebView() -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.allowsInlineMediaPlayback = true
        configuration.mediaTypesRequiringUserActionForPlayback = []
        configuration.setURLSchemeHandler(
            KeyboardMicrophoneCaptureSchemeHandler(),
            forURLScheme: KeyboardMicrophoneCaptureSchemeHandler.scheme
        )
        configuration.userContentController.add(
            KeyboardMicrophoneCaptureMessageRelay(self),
            name: Self.messageHandlerName
        )
        let webView = WKWebView(frame: CGRect(x: 0, y: 0, width: 1, height: 1), configuration: configuration)
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.isUserInteractionEnabled = false
        webView.isAccessibilityElement = false
        webView.alpha = 0.02
        self.webView = webView
        mount(webView)
        return webView
    }

    private func startCaptureCall() -> String {
        guard let id = microphoneSelection.preferredMicrophoneID,
              let encoded = try? JSONEncoder().encode(id),
              let argument = String(data: encoded, encoding: .utf8) else {
            return "startCapture(null)"
        }
        return "startCapture(\(argument))"
    }

    private func evaluate(_ call: String) {
        webView?.evaluateJavaScript("\(call); 0") { [weak self] _, error in
            guard error != nil else { return }
            self?.fail()
        }
    }

    private func fail() {
        isLoadingPage = false
        startsWhenPageIsReady = false
        onFailure?()
    }

    fileprivate func handleMessage(_ body: Any) {
        guard let message = body as? [String: Any],
              let rawType = message["type"] as? String,
              let type = MessageType(rawValue: rawType) else {
            return
        }

        switch type {
        case .ready:
            isPageReady = true
            isLoadingPage = false
            if startsWhenPageIsReady {
                startsWhenPageIsReady = false
                evaluate(startCaptureCall())
            }
        case .started:
            onStarted?()
        case .audio:
            guard let encodedSamples = message["samples"] as? String,
                  let samples = Data(base64Encoded: encodedSamples),
                  let sampleRate = message["sampleRate"] as? Double else {
                return
            }
            onAudio?(samples, sampleRate)
        case .microphones:
            guard let microphones = message["microphones"] as? [[String: Any]] else { return }
            microphoneSelection.remember(microphones.compactMap { microphone in
                guard let label = microphone["label"] as? String, let id = microphone["id"] as? String else {
                    return nil
                }
                return KeyboardMicrophoneSelection.Microphone(label: label, id: id)
            })
        case .stopped:
            onStopped?()
        case .interrupted:
            onInterrupted?()
        case .busy:
            isLoadingPage = false
            startsWhenPageIsReady = false
            onBusy?()
        case .failed:
            fail()
        }
    }
}

extension KeyboardMicrophoneCapture: WKNavigationDelegate {
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: any Error) {
        fail()
    }

    func webView(
        _ webView: WKWebView,
        didFailProvisionalNavigation navigation: WKNavigation!,
        withError error: any Error
    ) {
        fail()
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        isPageReady = false
        fail()
    }
}

extension KeyboardMicrophoneCapture: WKUIDelegate {
    func webView(
        _ webView: WKWebView,
        requestMediaCapturePermissionFor origin: WKSecurityOrigin,
        initiatedByFrame frame: WKFrameInfo,
        type: WKMediaCaptureType,
        decisionHandler: @escaping @MainActor (WKPermissionDecision) -> Void
    ) {
        decisionHandler(type == .microphone ? .grant : .deny)
    }
}

/// Keeps the web view's message handler from retaining the capture that owns the web view.
private final class KeyboardMicrophoneCaptureMessageRelay: NSObject, WKScriptMessageHandler {
    private weak var capture: KeyboardMicrophoneCapture?

    init(_ capture: KeyboardMicrophoneCapture) {
        self.capture = capture
    }

    func userContentController(
        _ userContentController: WKUserContentController,
        didReceive message: WKScriptMessage
    ) {
        capture?.handleMessage(message.body)
    }
}
