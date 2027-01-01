<p align="center"><img src="design/enchanted-golden-apple.png" width="128" alt="Enchanted golden apple"></p>

# Notch Apple

A music-first island for the Mac notch, with coding-agent status, clipboard history and a file shelf. Based on [Boring Notch](https://github.com/TheBoredTeam/boring.notch).

[**Download for Apple Silicon**](https://github.com/leozh0u/notch-apple/releases/latest/download/Notch-Apple-arm64.dmg) · [Download for Intel](https://github.com/leozh0u/notch-apple/releases/latest/download/Notch-Apple-x86_64.dmg) · [All releases and source](https://github.com/leozh0u/notch-apple/releases)

Requires macOS 14 or later. This is an early preview, locally ad-hoc signed and **not notarised**. macOS may block the downloaded app on first launch; see [Apple's guidance](https://support.apple.com/guide/mac-help/open-a-mac-app-from-an-unknown-developer-mh40616/mac). No security-disabling terminal commands are required by this project.

## Use it

1. Open the DMG and drag **Notch Apple** into **Applications**.
2. Launch it, choose a music source, then hover over your notch.
3. Spotify is the default for new installs. Use **Start Spotify** when it is closed; it runs in the background, and macOS may ask for permission to control it. Apple Music, Now Playing and YouTube Music remain available in Settings.

The menu-bar icon opens Settings and Spotify. **Keep island open** pins the panel; the focus timer is a separate feature and closes the panel when started. Command-Shift-N toggles pinning while the app is active. Automatic updates are disabled; download a new release to update.

## What is here

- **Music:** artwork, playback progress, configurable controls and subtle playback bars. The bars animate with playback; they do not sample your audio or microphone. Spotify's favourite action is not supported.
- **Spotify library:** click the artwork or browse button to open a native mini browser for saved Albums, Liked Songs and Playlists. Search Songs or Albums, open an album or playlist's tracks, and play a song or the whole collection. Previous page and Next page browse bounded pages. This covers the core music library; Spotify remains the playback app, running hidden in the background. Song and collection selection use Spotify's [playback API](https://developer.spotify.com/documentation/web-api/reference/start-a-users-playback), with this Mac explicitly targeted. They do not open a Spotify link or window. Selecting a song shows a loading indicator while Spotify starts it; the current song turns green and its row switches between Pause and Resume. Playback checks the actual song and Mac device before reporting success. No WebView or embedded web player is used.
- **Focus timer:** drag a circular dial or type exact minutes and seconds, from 1 second to 12 hours. Pause, resume or end the session. It accounts for sleep and resets when the app quits. It does not block apps or websites.
- **Upcoming calendar:** the day, date and next two events from selected macOS calendars. To include Google Calendar, add your chosen Google account in **macOS Calendar → Add Account**, then use **Settings → Calendar → Connect Calendar** and select its calendars. This uses the macOS Calendar bridge, with no separate Google app connection or Gmail message access.
- **Shelf:** stage files and links, then open, drag out or share them. Dropped photos stay on Shelf and automatically copy as images, ready for **Command-V**. Right-click a photo and choose **Copy** to copy it again. **Clear All** empties Shelf and removes app-owned temporary copies, keeping original files and the copied image. Add files from Finder or use **Add files…**. Pasting onto a nearby iPhone uses [Apple's Universal Clipboard](https://support.apple.com/en-us/102430), with the same Apple Account, Wi-Fi, Bluetooth and Handoff enabled on both devices.
- **Agents:** each Claude Code and Codex session on this Mac, with its project and whether it is running, finished or waiting for you. Click one to bring its app forward. A still violet mark appears in the closed notch while one waits. Needs [hooks](#connect-coding-agents).
- **Recents:** recently copied text, links and images, and the last five apps you quit. Click to copy or reopen. Clipboard history is off until you turn it on, and records only while the Recents tab is on. It stays in memory, holds at most 25 items or 40 MB, and skips files, anything copied on another device, and items that password managers mark as private.
- **Menu-bar space:** the compact panel stays attached to the top edge using the original menu-overlay window level. There is one tab row, with no duplicate Shelf shortcut. Version 0.2.1 fixes the downward shift and broken hover introduced in 0.2.0.

Appearance settings choose the theme (midnight violet, enchanted gold or the macOS accent) and can turn off new recurring animations or the focus row. Calendar, mirror and system HUD access are optional and requested when used. The new music and idle-companion animations respect Reduce Motion.

## Connect coding agents

1. Open **Settings → Agents** and choose **Copy hooks for Claude Code** or **Copy hooks for Codex**.
2. Merge the copied text into the `hooks` section of `~/.claude/settings.json`, or into `~/.codex/hooks.json`. Back the file up first. Notch Apple never edits either file.
3. Codex skips new hooks until you review and trust them with `/hooks` or in its settings.

The hook is a short script, [agent-hook](boringNotch/agent-hook). It sends the session ID, subagent ID, status, project folder name, host app and process ID to a socket that only your user account can open. It does not send or store prompts, commands or file contents. It runs in the background, and stops at once when Notch Apple is not running. Clicking a session brings its app forward, not the exact window or tab. Notch Apple does not approve or deny agent requests.

## Connect the Spotify library

Playback controls work through the installed Spotify Mac app. Browsing your library also needs a Spotify developer app:

1. Create an app in the [Spotify developer dashboard](https://developer.spotify.com/dashboard) and register `http://127.0.0.1:8898/callback` as its redirect URI.
2. Paste your own Client ID into **Settings → Media → Spotify library**. A client secret is not needed.
3. Choose **Connect Spotify**, finish sign-in in your browser and choose **Agree**. Return to the island to browse. If you lose the tab, **Continue in browser** reopens the current sign-in attempt.

The island shows whether it is waiting for browser sign-in, connecting to Spotify or saving the connection. Each step times out with a retry message. **Cancel** stops sign-in without removing an existing connection.

Spotify currently requires a Premium account for a development-mode app's owner and allows up to five authenticated users, each on the app's allowlist. See [Spotify's quota modes](https://developer.spotify.com/documentation/web-api/concepts/quota-modes). Public builds use your own Client ID rather than a shared developer app.

Sign-in uses [Authorization Code with PKCE](https://developer.spotify.com/documentation/web-api/tutorials/code-pkce-flow). Access and refresh tokens are stored in macOS Keychain. Library scopes are `user-library-read`, `playlist-read-private` and `playlist-read-collaborative`. Background song selection also requests `user-read-playback-state` and `user-modify-playback-state` to find this Mac and control playback. Existing library connections keep browsing access; choose **Enable background playback** in Media settings to approve the new permissions. **Disconnect Spotify** removes the saved connection. Library browsing does not add or remove favourites or edit playlists. If Spotify uses a different name for this Mac, refresh and select it under **Settings → Media → Playback device**. An unavailable or ambiguous Mac never falls back to another device. Preview updates may require reconnecting Spotify or granting Calendar access again.

## Resource use and privacy

Release builds use size optimisation. Artwork is downsampled before display; average-colour sampling is bounded. Artwork cache limits are 4 MiB in memory and 16 MiB on disk, rather than the inherited 50/100 MiB limits. Those are limits, not reserved allocations. Paused playback displays stop their recurring timelines; Spotify does not start the generic Now Playing helper stream.

Spotify library metadata is fetched one page at a time: up to 20 albums or playlists, 50 collection tracks, or 10 search results. Previous/Next offsets and API totals control paging; the browser replaces the current page instead of accumulating the whole library. Paging controls appear only for longer collections and show the current range.

Clipboard history and agent status are kept in memory only and are gone when the app quits.

There is no analytics service or account server. Spotify library requests go to Spotify; remote artwork is fetched from its source. Optional lyrics lookup sends the track/artist to a lyrics provider only when enabled. Calendar events are read locally through EventKit. Its scheduled event-boundary refresh runs only while the island is open and is cancelled when closed. Notch Apple stores no separate Google credentials. The inherited system HUD helper needs accessibility access for that feature. Ad-hoc preview builds retain the app sandbox and hardened runtime, with a library-validation exception for their bundled ad-hoc frameworks. Developer ID distribution should sign dependencies with one team instead. Public release assets include licence notices and matching source through each GitHub tag.

## Build and check

Use Xcode 26 or later. The upstream build instructions require macOS 15.6 or later; development and local UI verification used Xcode 27 on macOS 26.6.2. Intel binaries are cross-built; hardware coverage is recorded per release.

```sh
./scripts/test.sh
./scripts/test-artwork.sh
./scripts/test-shelf.sh
./scripts/test-agents.sh
./scripts/test-recents.sh
./scripts/test-spotify-library.sh
./scripts/test-spotify-playback.sh
python3 Tests/check-upcoming-calendar.py
./scripts/build-local.sh
open "build/Build/Products/Release/Notch Apple.app"
```

Without Xcode, the Command Line Tools can build a local Apple-silicon copy. Releases still need Xcode:

```sh
./scripts/build-without-xcode.py
open "build/clt/Notch Apple.app"
```

The first build resolves Swift packages. Set `NOTCH_APPLE_BUILD_DIR` to reuse another build cache. Source directories and Xcode targets retain upstream names to keep merges manageable. The icon's source and prompt are in [design/icon-provenance.md](design/icon-provenance.md).

## Origin and licence

Notch Apple modifications began on 15 October 2026, based on TheBoredTeam/boring.notch at `64b545929cf31681e09b5c375859c1eceeb733eb`. Original authorship and history are retained. See [README.upstream.md](README.upstream.md), [GPL v3](LICENSE) and [third-party notices](THIRD_PARTY_LICENSES). The original release workflows are preserved but disabled in `.github/upstream-workflows`.

Not affiliated with Apple, Mojang, Microsoft or TheBoredTeam. The golden apple artwork is an original Minecraft-inspired illustration, not an extracted game asset.
