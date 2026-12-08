import SwiftUI
import UIKit
import WebKit

/// The LearnHarness web app in a WKWebView.
struct WebView: UIViewControllerRepresentable {
	let serverURL: URL
	/// Bumped by Retry and Connect to force a fresh load.
	let reloadToken: Int
	let onFailure: (LoadFailure) -> Void
	let onLoaded: () -> Void

	func makeUIViewController(context: Context) -> WebViewController {
		let controller = WebViewController()
		controller.onFailure = onFailure
		controller.onLoaded = onLoaded
		controller.load(serverURL, token: reloadToken)
		return controller
	}

	func updateUIViewController(_ controller: WebViewController, context: Context) {
		controller.onFailure = onFailure
		controller.onLoaded = onLoaded
		controller.load(serverURL, token: reloadToken)
	}
}

final class WebViewController: UIViewController, WKNavigationDelegate, WKUIDelegate {
	var onFailure: (LoadFailure) -> Void = { _ in }
	var onLoaded: () -> Void = {}

	private let webView: WKWebView
	private var serverURL: URL?
	private var loadedToken: Int?
	private var backgroundObservation: NSKeyValueObservation?

	init() {
		let configuration = WKWebViewConfiguration()
		configuration.allowsInlineMediaPlayback = true
		webView = WKWebView(frame: .zero, configuration: configuration)
		super.init(nibName: nil, bundle: nil)
	}

	@available(*, unavailable)
	required init?(coder: NSCoder) {
		fatalError("init(coder:) is not used")
	}

	override func viewDidLoad() {
		super.viewDidLoad()
		view.backgroundColor = .systemBackground

		webView.navigationDelegate = self
		webView.uiDelegate = self
		webView.allowsBackForwardNavigationGestures = true
		webView.isInspectable = true
		// The web view already sits inside the safe area and above the
		// keyboard; don't let its scroll view inset the page a second time.
		webView.scrollView.contentInsetAdjustmentBehavior = .never
		webView.translatesAutoresizingMaskIntoConstraints = false
		view.addSubview(webView)

		// Safe areas: the page stays clear of the notch/Dynamic Island and the
		// home indicator. Keyboard: the bottom follows the keyboard's top (the
		// guide falls back to the safe area when the keyboard is hidden), so the
		// page re-lays out above it and the composer stays visible.
		let safe = view.safeAreaLayoutGuide
		NSLayoutConstraint.activate([
			webView.topAnchor.constraint(equalTo: safe.topAnchor),
			webView.leadingAnchor.constraint(equalTo: safe.leadingAnchor),
			webView.trailingAnchor.constraint(equalTo: safe.trailingAnchor),
			webView.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor),
		])

		// Fill the strips outside the safe area with the page's own
		// background, so light and dark themes both look continuous.
		backgroundObservation = webView.observe(\.underPageBackgroundColor, options: [.initial, .new]) { [weak self] webView, _ in
			MainActor.assumeIsolated {
				self?.view.backgroundColor = webView.underPageBackgroundColor
			}
		}
	}

	/// Loads the server when it changed or a reload was requested.
	func load(_ url: URL, token: Int) {
		guard url != serverURL || token != loadedToken else { return }
		serverURL = url
		loadedToken = token
		webView.load(URLRequest(url: url))
	}

	// MARK: - Navigation

	func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
		let url = navigationAction.request.url
		let isMainFrame = navigationAction.targetFrame?.isMainFrame ?? true
		// Only top-level navigations leave the app; frames inside the page
		// (embeds, sandboxed plugin frames) load as usual.
		if isMainFrame, let url, shouldOpenOutside(url) {
			UIApplication.shared.open(url)
			decisionHandler(.cancel)
			return
		}
		decisionHandler(.allow)
	}

	func webView(_ webView: WKWebView, decidePolicyFor navigationResponse: WKNavigationResponse, decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
		if navigationResponse.isForMainFrame,
		   let response = navigationResponse.response as? HTTPURLResponse,
		   [502, 503, 504].contains(response.statusCode) {
			decisionHandler(.cancel)
			onFailure(.status(response.statusCode))
			return
		}
		decisionHandler(.allow)
	}

	func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
		onLoaded()
	}

	func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
		report(error)
	}

	func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
		report(error)
	}

	func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
		webView.reload()
	}

	// MARK: - New windows and microphone

	/// `target="_blank"` and `window.open`: same-origin pages load in place,
	/// anything else opens in Safari.
	func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
		if let url = navigationAction.request.url {
			if shouldOpenOutside(url) {
				UIApplication.shared.open(url)
			} else if url.scheme == "https" {
				webView.load(navigationAction.request)
			}
		}
		return nil
	}

	/// Dictation: grant the microphone to the configured server only. iOS
	/// itself still asks once (NSMicrophoneUsageDescription).
	func webView(_ webView: WKWebView, requestMediaCapturePermissionFor origin: WKSecurityOrigin, initiatedByFrame frame: WKFrameInfo, type: WKMediaCaptureType, decisionHandler: @escaping (WKPermissionDecision) -> Void) {
		guard type == .microphone, let serverURL else {
			decisionHandler(.deny)
			return
		}
		let fromServer = origin.protocol == "https"
			&& origin.host.lowercased() == serverURL.host()?.lowercased()
			&& (origin.port == 0 ? 443 : origin.port) == (serverURL.port ?? 443)
		decisionHandler(fromServer ? .grant : .deny)
	}

	// MARK: - Helpers

	/// Anything that isn't the server (other sites, mailto:, tel:) opens
	/// outside the app. about:, blob: and data: stay in the page.
	private func shouldOpenOutside(_ url: URL) -> Bool {
		guard let serverURL else { return false }
		switch url.scheme?.lowercased() {
		case "about", "blob", "data", "javascript", nil: return false
		case "https": return !ServerAddress.isSameOrigin(url, as: serverURL)
		default: return true
		}
	}

	private func report(_ error: Error) {
		let error = error as NSError
		// Cancelled loads and loads we stopped ourselves aren't failures.
		if error.domain == NSURLErrorDomain && error.code == NSURLErrorCancelled { return }
		if error.domain == "WebKitErrorDomain" && error.code == 102 { return } // frame load interrupted (our cancel)
		onFailure(.network(error.localizedDescription))
	}
}
