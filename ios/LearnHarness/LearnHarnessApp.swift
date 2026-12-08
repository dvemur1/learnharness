import SwiftUI

@main
struct LearnHarnessApp: App {
	@State private var server = ServerStore()

	var body: some Scene {
		WindowGroup {
			RootView()
				.environment(server)
		}
	}
}

/// Connect screen until a server is set; then the web app, with the
/// "can't reach server" screen over it whenever a load fails.
struct RootView: View {
	@Environment(ServerStore.self) private var server
	@Environment(\.scenePhase) private var scenePhase
	@State private var editing = false
	@State private var failure: LoadFailure?
	@State private var reloadToken = 0

	var body: some View {
		Group {
			if let url = server.url, !editing {
				ZStack {
					WebView(
						serverURL: url,
						reloadToken: reloadToken,
						onFailure: { failure = $0 },
						onLoaded: { failure = nil }
					)
					.ignoresSafeArea()
					if let failure {
						UnreachableView(
							serverURL: url,
							failure: failure,
							retry: {
								self.failure = nil
								reloadToken += 1
							},
							changeServer: { editing = true }
						)
					}
				}
			} else {
				ConnectView(
					initialText: server.url?.absoluteString ?? server.invalidValue ?? "",
					storedValueIsInvalid: server.url == nil && server.invalidValue != nil,
					canCancel: server.url != nil,
					connect: { url in
						server.save(url)
						failure = nil
						editing = false
						reloadToken += 1
					},
					cancel: { editing = false }
				)
			}
		}
		// The Settings app can change the address while we're in the background.
		.onChange(of: scenePhase) { _, phase in
			if phase == .active { server.reload() }
		}
		.onChange(of: server.url) { _, _ in failure = nil }
	}
}
