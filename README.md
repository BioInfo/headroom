# Headroom

A native macOS menu-bar app that shows how much you have left on each of your AI coding subscriptions.

![Headroom in the menu bar](assets/menubar.png)

Claude, Codex, Grok, GLM (z.ai), MiniMax, Kimi, OpenCode Go, and Mistral each have a usage dashboard on their site. Headroom reads each one's usage meter and puts what you have left, plus reset countdowns, in your menu bar.

![The popover, light and dark](assets/popover.png)

The popover follows your macOS Light or Dark appearance.

## Providers

All providers are optional and toggle on/off in Settings. The defaults need little or no setup.

| Provider | What it reads | Setup |
|---|---|---|
| **Claude** | `api.anthropic.com` OAuth usage (5h + weekly windows) | None. Reads your Claude Code login. |
| **Codex** | ChatGPT backend usage (5h + weekly) | None. Reads your Codex/ChatGPT login. |
| **MiniMax** | Coding-plan token windows | Paste your coding-plan key once. |
| **GLM (z.ai)** | Coding-plan prompt + token limits | A key, or log in once in a browser window. |
| **Kimi** | Coding-plan quota (5h + plan window) | Paste your coding-plan key once. |
| **Grok** | SuperGrok / Grok Build weekly credit allowance | None. Reads the Grok CLI's local token. |
| **OpenCode Go** | Go plan limits (5h + weekly + monthly) | Paste your OpenCode API key once. |
| **Mistral** | Included API and Vibe credit for the billing period | Paste a Mistral org-admin API key once. |

Don't see a tool you pay for? **[Request a provider](https://github.com/BioInfo/headroom/issues/new?template=provider-request.yml).**

## The menu bar

The menu-bar icon is a chef hat gauge. It fills bottom-up and goes olive → amber → terracotta → rust as your tightest meter climbs. You choose what it tracks in Settings → Appearance:

- **Tightest meter** (default): one hat for the hottest window across all enabled providers.
- **Specific providers (up to 3)**: a multi-metric bar, one hat + % per provider, side by side.
- **Hat only**: just the hat, no number.

On fixed windows (Claude/Codex/MiniMax/Kimi), a small tick shows where an even pace would be, so you can see when you're ahead of it.

## Install

With [Homebrew](https://brew.sh):

```sh
brew install --cask bioinfo/tap/headroom
```

Or download the zip from the [latest release](https://github.com/BioInfo/headroom/releases/latest), unzip it and move Headroom to Applications. You need macOS 14 or later on an Apple silicon Mac. The app is signed and notarized, and it updates itself.

### Build from source

Requires a recent Swift toolchain.

```sh
git clone https://github.com/BioInfo/headroom.git
cd headroom
./scripts/build-app.sh release
open Headroom.app
```

Or run the engine on its own:

```sh
swift run headroom usage --json   # current usage across providers
swift run headroom doctor         # collector health + live readings
```

## How it works

- **Local-first.** Claude and Codex read the OAuth token their own CLIs already store. MiniMax/GLM take a key you paste in, stored in Headroom's keychain entry. Headroom only talks to each provider's usage endpoint.
- **Web providers never expose a token.** GLM and Kimi run the dashboard's usage `fetch` inside a hidden, logged-in `WKWebView`. The session cookie or token stays in the webview. Headroom sees only the parsed numbers.
- **No telemetry.** There's no cloud service and no account. Settings live in `UserDefaults`. Usage history is a small local store for the trend view.
- **Non-destructive refresh.** A failed poll keeps the last good reading, dimmed and marked "as of <when>".

Settings also covers a configurable refresh interval, refresh-on-wake, launch-at-login, and threshold notifications (75/90/95%, off by default).

![Settings: providers, appearance, notifications](assets/settings.png)

## Usage history

A local trend view: per-day token totals from Claude and Codex logs, a 30-day utilization sparkline for every provider, an export to CSV or JSON, and a "Resets" timeline of every capped window.

![Usage history: trend, heatmap, totals](assets/history.png)

## Architecture

One SwiftPM package, three targets:

- `HeadroomKit`: schema, the `Collector` protocol, and every provider collector. Headless and testable.
- `headroom`: the CLI (`usage`, `doctor`). The engine, runnable on its own.
- `Headroom.app`: the SwiftUI `MenuBarExtra` that polls HeadroomKit and renders the gauges.

Each provider is one collector conforming to `Collector`, normalizing into a shared `ProviderUsage` schema. To add one, see [`docs/PROVIDERS.md`](docs/PROVIDERS.md) for the per-provider capture format.

## License

Code is [MIT](LICENSE). Part of the [Claudelicious](https://github.com/BioInfo/claudelicious) family, a set of Claude tools with a shared cookbook look.
