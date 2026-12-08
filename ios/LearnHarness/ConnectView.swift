import SwiftUI

struct ConnectView: View {
	let initialText: String
	let storedValueIsInvalid: Bool
	let canCancel: Bool
	let connect: (URL) -> Void
	let cancel: () -> Void

	@State private var text = ""
	@State private var error: String?
	@FocusState private var focused: Bool

	var body: some View {
		NavigationStack {
			Form {
				Section {
					TextField("https://your-machine.your-tailnet.ts.net", text: $text)
						.keyboardType(.URL)
						.textContentType(.URL)
						.textInputAutocapitalization(.never)
						.autocorrectionDisabled()
						.submitLabel(.go)
						.focused($focused)
						.onSubmit(submit)
						.accessibilityIdentifier("server-url-field")
				} header: {
					Text("Server address")
				} footer: {
					VStack(alignment: .leading, spacing: 8) {
						if let error {
							Text(error)
								.foregroundStyle(.red)
								.accessibilityIdentifier("server-url-error")
						}
						Text("Your LearnHarness server over Tailscale, served with HTTPS by `tailscale serve`. The address is stored only on this device; change it later in Settings › LearnHarness.")
					}
				}
				Section {
					Button("Connect", action: submit)
						.disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
						.accessibilityIdentifier("connect-button")
				}
			}
			.navigationTitle("Connect to server")
			.toolbar {
				if canCancel {
					ToolbarItem(placement: .cancellationAction) {
						Button("Cancel", action: cancel)
					}
				}
			}
		}
		.onAppear {
			text = initialText
			if storedValueIsInvalid, case .failure(let problem) = ServerAddress.parse(initialText) {
				error = "The address in Settings can't be used. \(problem.message)"
			}
			focused = initialText.isEmpty
		}
	}

	private func submit() {
		switch ServerAddress.parse(text) {
		case .success(let url):
			error = nil
			connect(url)
		case .failure(let problem):
			error = problem.message
		}
	}
}
