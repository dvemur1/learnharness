import SwiftUI

/// Why the server's page didn't load.
enum LoadFailure: Equatable {
	/// The request never got an answer (offline, Tailscale off, wrong address).
	case network(String)
	/// The server answered with a gateway error, e.g. `tailscale serve`
	/// while the dev server isn't running.
	case status(Int)

	var detail: String {
		switch self {
		case .network(let description): description
		case .status(let code): "The server answered with HTTP \(code). Is `npm run dev` running?"
		}
	}
}

struct UnreachableView: View {
	let serverURL: URL
	let failure: LoadFailure
	let retry: () -> Void
	let changeServer: () -> Void

	var body: some View {
		VStack(spacing: 20) {
			Image(systemName: "wifi.exclamationmark")
				.font(.system(size: 48))
				.foregroundStyle(.secondary)
			Text("Can't reach server")
				.font(.title2.bold())
				.accessibilityIdentifier("unreachable-title")
			Text(serverURL.host() ?? serverURL.absoluteString)
				.font(.callout.monospaced())
				.foregroundStyle(.secondary)
			Text(failure.detail)
				.font(.callout)
				.multilineTextAlignment(.center)
			Text("Check that Tailscale is connected on this device and that the server is running.")
				.font(.footnote)
				.foregroundStyle(.secondary)
				.multilineTextAlignment(.center)
			VStack(spacing: 12) {
				Button(action: retry) {
					Text("Retry").frame(maxWidth: .infinity)
				}
				.buttonStyle(.borderedProminent)
				.accessibilityIdentifier("retry-button")
				Button(action: changeServer) {
					Text("Change server").frame(maxWidth: .infinity)
				}
				.buttonStyle(.bordered)
				.accessibilityIdentifier("change-server-button")
			}
			.controlSize(.large)
			.padding(.top, 8)
		}
		.padding(32)
		.frame(maxWidth: 480)
		.frame(maxWidth: .infinity, maxHeight: .infinity)
		.background(Color(uiColor: .systemBackground))
	}
}
