# SimpleIPTVRoku

A Roku SceneGraph channel for watching IPTV playlists. It downloads an M3U
playlist, groups channels by `group-title`, shows each channel with its logo and
plays the stream in a 960x540 window while the list stays visible.

This project was forked from sudo97 and extended with additional containers
(MP4, MKV, etc.).

## Sideloading

Enable developer mode on the Roku and sideload the packaged ZIP:

https://www.howtogeek.com/290787/how-to-enable-developer-mode-and-sideload-roku-apps/

Build a fresh package with:

```sh
./scripts/build.sh
```

The resulting `SimpleIPTVRoku.zip` contains only the runtime package:
`manifest`, `source/`, `components/`, `images/`, `feeds.json`, `mx.m3u`.

## Playlists

The default playlist is the iptv-org Mexico feed
(`https://iptv-org.github.io/iptv/countries/mx.m3u`). If it cannot be reached,
the app tries the iptv-org mirrors and finally the bundled copy in `mx.m3u`.

On launch, and whenever you press **Options (★)**, the app opens the playlist
picker. The picker also contains:

- **Search channels...** — filters the loaded playlist by channel or section name.
- **Show favorites** / **Add to favorites** — favorites are stored in the registry.
- **Show history** — the last 50 played channels.
- **Back** closes the picker and keeps the current channels.

Back on the channel list, with no picker/dialog/filter open, exits the app. Back
inside a search/favorites/history view returns to the full playlist.

### Named playlists (`feeds.json`)

URLs are defined once in `feeds.json`:

```json
[
  { "id": "mexico", "name": "Mexico", "url": "https://iptv-org.github.io/iptv/countries/mx.m3u", "mode": "main" },
  { "id": "movies", "name": "Movies", "url": "https://iptv-org.github.io/iptv/categories/movies.m3u", "mode": "movies" }
]
```

`id` is optional and stable; `name` is what the picker shows. `mode` is optional:

- `"main"` (default): loads the URL as the main playlist.
- `"movies"`: loads the URL as the movies/extra playlist.
- `"both"`: loads the URL as main and keeps the extra playlist.

Unknown modes are treated as `"main"`. `Mexico` and `Movies` are also used as
last-resort URLs if `feeds.json` is missing or invalid.

If a playlist fails to load, the error dialog offers **Retry**, **Change URL**
(keyboard editor with `OK (Main)`, `Movies Only` and `Feeds...` buttons) and
**Use Mexico**.

### M3U support

The parser supports:

- `#EXTINF` with quoted or unquoted `tvg-logo`, `group-title` and `tvg-id`.
- Titles containing commas (the title starts after the first comma outside quotes).
- `#EXTGRP` groups.
- `#EXTVLCOPT:http-user-agent=...` and `#EXTVLCOPT:http-referrer=...`.
- URL suffixes such as `...m3u8|User-Agent=Mozilla&Referer=https://example.com`.
- `x-tvg-url` / `url-tvg` (stored for future EPG support).

Duplicate URLs are ignored. Logos are read from `tvg-logo`; if missing or
failing to load, `images/Image-not-found.png` is used.

## Playback layout

The Video node is a SceneGraph `Group`, so its window is expressed in the same
scene/design coordinates as the rest of the UI. The UI is authored at
1920x1080 and `uiRoot` is scaled at startup to the device's current design
resolution (HD or FHD). `applyVideoWindow()` applies the same `uiScale` to the
Video node window, so the 960x540 box stays aligned on 720p and 1080p devices.

The window is applied at startup, before playback, and on user actions/state
changes. It is deliberately **not** rewritten every frame: doing that can
recreate the video surface on some devices and make the picture look
zoomed/cropped. The Video node is clipped to its window when the firmware
exposes `clippingRect`, and an opaque frame surrounds the window in list mode.

Controls:

- **Right** enters full screen (the channel list is hidden).
- **Left** or **Back** returns to the list and restores the 960x540 box.
- **Options (★)** opens the playlist picker.

## Security and legal notes

- Only `http://` and `https://` playlist/channel URLs are accepted.
- HTTPS transfers enable peer and host verification.
- Playlist downloads have a 12-second per-URL timeout and an 8 MB size limit.
- Per-channel `User-Agent`/`Referer` headers from the playlist are applied to
  the video request through the ContentNode `HttpHeaders` field.
- The app only plays streams provided by the user or by third-party feeds. It
  does not host or verify the legality of that content. Review the terms and
  copyright status of any playlist before distributing or publishing the app.

## Repository hygiene

- `SimpleIPTVRoku.zip` is the only distributable package.
- `scripts/build.sh` rebuilds it reproducibly.
- `.gitignore` excludes build leftovers.
