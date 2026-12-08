import Foundation
import Observation

/// The LearnHarness server this device talks to. Stored on the device only
/// (UserDefaults); the same key backs the Settings › LearnHarness field.
@MainActor
@Observable
final class ServerStore {
	static let defaultsKey = "serverURL"

	/// The validated server origin, or nil when none is set or the stored
	/// value is invalid.
	private(set) var url: URL?
	/// A stored value that failed validation (e.g. typed in the Settings app).
	private(set) var invalidValue: String?

	init() {
		reload()
	}

	/// Re-reads UserDefaults, picking up edits made in the Settings app.
	func reload() {
		let raw = (UserDefaults.standard.string(forKey: Self.defaultsKey) ?? "")
			.trimmingCharacters(in: .whitespacesAndNewlines)
		var nextURL: URL?
		var nextInvalid: String?
		if !raw.isEmpty {
			switch ServerAddress.parse(raw) {
			case .success(let parsed): nextURL = parsed
			case .failure: nextInvalid = raw
			}
		}
		if nextURL != url { url = nextURL }
		if nextInvalid != invalidValue { invalidValue = nextInvalid }
	}

	func save(_ newURL: URL) {
		UserDefaults.standard.set(newURL.absoluteString, forKey: Self.defaultsKey)
		reload()
	}
}

enum ServerAddressError: Error, Equatable {
	case empty
	case notHTTPS
	case invalid
	case notJustAnAddress

	var message: String {
		switch self {
		case .empty: "Enter your server's address."
		case .notHTTPS: "The address must start with https://. Use `tailscale serve` to get one."
		case .invalid: "That isn't a valid address."
		case .notJustAnAddress: "Enter just the server's address, without a path, query, or sign-in details."
		}
	}
}

enum ServerAddress {
	/// Accepts `https://host[:port][/]`, adding `https://` to a bare host.
	/// Returns the origin with a trailing slash, e.g. `https://box.tail1234.ts.net/`.
	static func parse(_ input: String) -> Result<URL, ServerAddressError> {
		var text = input.trimmingCharacters(in: .whitespacesAndNewlines)
		guard !text.isEmpty else { return .failure(.empty) }
		if !text.contains("://") { text = "https://" + text }
		guard let parts = URLComponents(string: text), let scheme = parts.scheme?.lowercased() else {
			return .failure(.invalid)
		}
		guard scheme == "https" else { return .failure(.notHTTPS) }
		guard let host = parts.host, !host.isEmpty, !host.contains(" ") else { return .failure(.invalid) }
		guard parts.user == nil, parts.password == nil, parts.query == nil, parts.fragment == nil,
			  parts.path.isEmpty || parts.path == "/" else {
			return .failure(.notJustAnAddress)
		}
		var origin = URLComponents()
		origin.scheme = "https"
		origin.host = host.lowercased()
		origin.port = parts.port == 443 ? nil : parts.port
		origin.path = "/"
		guard let url = origin.url else { return .failure(.invalid) }
		return .success(url)
	}

	/// Same scheme, host and port as the server.
	static func isSameOrigin(_ candidate: URL, as server: URL) -> Bool {
		candidate.scheme?.lowercased() == "https"
			&& candidate.host()?.lowercased() == server.host()?.lowercased()
			&& (candidate.port ?? 443) == (server.port ?? 443)
	}
}
