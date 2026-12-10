# LearnHarness for iOS

A SwiftUI app that shows your own LearnHarness server in a WKWebView, reached
over Tailscale. It has no server or account of its own; the server address is
entered in the app and stored only on the device.

## Server setup

On the machine that runs LearnHarness (with Tailscale installed and logged in):

```sh
npm run plugins:setup
LH_ALLOWED_HOSTS=<machine>.<tailnet>.ts.net npm run dev
```

In another terminal, serve the dev server over HTTPS on your tailnet:

```sh
tailscale serve --bg http://localhost:3000
```

`--bg` keeps it running after the terminal closes (`tailscale serve reset`
stops it). Forward to `localhost`, not a bare port: `next dev -H localhost`
may listen only on IPv6 `[::1]` (macOS does this), while `tailscale serve 3000`
forwards to `127.0.0.1` and answers 502. On the Mac app, the CLI is
`/Applications/Tailscale.app/Contents/MacOS/Tailscale`.

`tailscale serve` prints the address, `https://<machine>.<tailnet>.ts.net`.
Put that host name, without `https://` or a port, in `LH_ALLOWED_HOSTS`
(comma-separated for several). The server uses it for its API host check and
for Next's `allowedDevOrigins`.

HTTPS matters: iOS only allows the microphone (dictation) on HTTPS pages, so
the app accepts `https://` addresses only.

## Using the app

1. Install Tailscale on the iPhone or iPad and connect it to the same tailnet.
2. Open LearnHarness, enter `https://<machine>.<tailnet>.ts.net`, and tap
   Connect.
3. To change the address later, use **Settings › LearnHarness › Address**.

If the page doesn't load, or `tailscale serve` answers 502/503/504 because the
dev server is down, the app shows **Can't reach server** with **Retry** and
**Change server**.

What the app handles:

- **Safe areas:** the page stays clear of the notch/Dynamic Island and the home
  indicator; the strips around it take the page's background color.
- **Keyboard:** the page shrinks to sit above the keyboard, so the composer
  stays visible.
- **Files:** upload fields (notes import, theme import) open the iOS file
  picker. Folder import isn't available on iOS, and chat attachments stay
  path-only as in any browser.
- **Microphone:** iOS asks once; after that the app grants the microphone to
  your server only.
- **Links:** anything outside your server opens in Safari.

Not supported in the app yet: subscription sign-in (it opens a popup tab) and
the plugin authoring-skill download.

## Building

Open `LearnHarness.xcodeproj` in Xcode 26 or later (the app icon is an Icon
Composer file) and run the `LearnHarness` scheme. iOS 17 or later.

Revyl simulator builds use the `preview` profile in `.revyl/config.yaml`:

```sh
cd ios
revyl build --build-profile preview --platform ios --remote
```
