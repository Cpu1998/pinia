import AVFoundation
import SwiftUI
import UIKit
import WebKit

struct PianoStudioView: View {
    @State private var error: String?
    @State private var reload = 0

    var body: some View {
        StudioWebView { error = $0 }
            .id(reload)
            .overlay {
                if let error {
                    ContentUnavailableView {
                        Label("无法打开琴间", systemImage: "music.note.list")
                    } description: {
                        Text(error)
                    } actions: {
                        Button("重试") {
                            self.error = nil
                            reload += 1
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    .background(.background)
                }
            }
    }
}

private struct StudioWebView: UIViewControllerRepresentable {
    let onError: (String) -> Void

    func makeUIViewController(context: Context) -> StudioViewController {
        StudioViewController(onError: onError)
    }

    func updateUIViewController(_ controller: StudioViewController, context: Context) {}

    static func dismantleUIViewController(_ controller: StudioViewController, coordinator: ()) {
        controller.shutDown()
    }
}

@MainActor
private final class StudioViewController: UIViewController, WKNavigationDelegate, WKScriptMessageHandler {
    private let onError: (String) -> Void
    private let microphone = PianoMicrophone()
    private var server: StudioServer?
    private var microphoneSession: Int?
    private var webView: WKWebView!

    init(onError: @escaping (String) -> Void) {
        self.onError = onError
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { return nil }

    override func loadView() {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .default()
        configuration.mediaTypesRequiringUserActionForPlayback = []
        configuration.userContentController.add(self, name: "pianoPad")
        webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = self
        view = webView
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        let notifications = NotificationCenter.default
        notifications.addObserver(self, selector: #selector(backgrounded),
                                  name: UIApplication.didEnterBackgroundNotification, object: nil)
        notifications.addObserver(self, selector: #selector(audioInterrupted(_:)),
                                  name: AVAudioSession.interruptionNotification, object: nil)
        let resources: Bundle
        #if SWIFT_PACKAGE
        resources = .module
        #else
        resources = .main
        #endif
        guard let root = resources.url(forResource: "Studio", withExtension: nil),
              FileManager.default.fileExists(atPath: root.appendingPathComponent("index.html").path) else {
            DispatchQueue.main.async { [weak self] in self?.onError("安装包缺少自动指法资源，请重新构建应用。") }
            return
        }

        do {
            let server = try StudioServer(root: root)
            self.server = server
            server.start(onReady: { [weak self] in
                self?.webView.load(URLRequest(url: StudioServer.url))
            }, onFailure: { [weak self] in self?.onError($0) })
        } catch {
            let message = error.localizedDescription
            DispatchQueue.main.async { [weak self] in self?.onError(message) }
        }
    }

    func shutDown() {
        stopMicrophone()
        NotificationCenter.default.removeObserver(self)
        webView?.configuration.userContentController.removeScriptMessageHandler(forName: "pianoPad")
        webView?.navigationDelegate = nil
        webView?.stopLoading()
        server = nil
    }

    @objc private func backgrounded() { stopMicrophone() }

    @objc private func audioInterrupted(_ notification: Notification) {
        guard notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt ==
            AVAudioSession.InterruptionType.began.rawValue else { return }
        stopMicrophone()
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.frameInfo.isMainFrame, StudioServer.owns(message.frameInfo.request.url),
              let body = message.body as? [String: Any], let action = body["action"] as? String else { return }

        switch action {
        case "start":
            guard let session = body["session"] as? Int else { return }
            stopMicrophone()
            microphoneSession = session
            guard UIApplication.shared.applicationState == .active else { stopMicrophone(); return }
            microphone.startListening(onLevel: { [weak self] level in
                self?.emitInput("level", session: session, values: ["value": level])
            }, onPitch: { [weak self] midi in
                self?.emitInput("pitch", session: session, values: ["value": midi])
            }, onError: { [weak self] message in
                guard let self, self.microphoneSession == session else { return }
                self.emitInput("error", session: session, values: ["message": message])
                self.microphoneSession = nil
            }, onStarted: { [weak self] in
                self?.emitInput("started", session: session)
            })
        case "stop":
            if let session = body["session"] as? Int, microphoneSession == session { stopMicrophone() }
        case "export":
            shareFile(body)
        default: break
        }
    }

    private func emitInput(_ type: String, session: Int, values: [String: Any] = [:]) {
        guard microphoneSession == session, StudioServer.owns(webView.url) else { return }
        var event = values
        event["type"] = type
        event["session"] = session
        guard let json = try? JSONSerialization.data(withJSONObject: event) else { return }
        let data = String(decoding: json, as: UTF8.self)
        webView.evaluateJavaScript("window.dispatchEvent(new CustomEvent('pianopad:input', { detail: \(data) }))")
    }

    private func stopMicrophone() {
        guard let session = microphoneSession else { return }
        microphone.stopListening()
        emitInput("stopped", session: session)
        microphoneSession = nil
    }

    private func shareFile(_ body: [String: Any]) {
        guard let name = body["name"] as? String, !name.isEmpty,
              let encoded = body["data"] as? String, let data = Data(base64Encoded: encoded),
              presentedViewController == nil else { return }
        let safeName = name.replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "\\", with: "_")
        guard ["musicxml", "mxl", "xml", "json"].contains((safeName as NSString).pathExtension.lowercased()) else { return }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let file = folder.appendingPathComponent(safeName)
            try data.write(to: file, options: .atomic)
            let sheet = UIActivityViewController(activityItems: [file], applicationActivities: nil)
            sheet.popoverPresentationController?.sourceView = view
            sheet.popoverPresentationController?.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 1, height: 1)
            sheet.completionWithItemsHandler = { _, _, _, _ in try? FileManager.default.removeItem(at: folder) }
            present(sheet, animated: true)
        } catch {
            try? FileManager.default.removeItem(at: folder)
            let alert = UIAlertController(title: "无法导出文件", message: error.localizedDescription, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "好", style: .default))
            present(alert, animated: true)
        }
    }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        let url = action.request.url
        if StudioServer.owns(url), action.targetFrame != nil {
            decisionHandler(.allow)
        } else {
            decisionHandler(.cancel)
            if action.navigationType == .linkActivated, let url, url.scheme == "https" {
                UIApplication.shared.open(url)
            }
        }
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        if (error as NSError).code != NSURLErrorCancelled { onError(error.localizedDescription) }
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        stopMicrophone()
        webView.load(URLRequest(url: StudioServer.url))
    }
}
