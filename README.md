# mpv-ytdl-preload

An `mpv` Lua script that automatically preloads the next video in your playlist using `yt-dlp`. By downloading and caching upcoming playlist items in the background while the current video plays, playback transitions become seamless without buffering delays.

---

## Features

* **Parallel or Single-Process Downloads**: Downloads video (`.mkv`) and audio (`.mka`) streams concurrently for maximum speed, or muxes them in a single `yt-dlp` process (`single_download=yes`) for multi-stream compatibility.
* **Smart Local Caching**: Automatically detects already-cached files by title or video ID to prevent redundant downloads.
* **Playlist Expansion**: Expands playlist URLs directly into the `mpv` queue while preserving titles and HTTP referrers.
* **Chapter & Subtitle Support**: Extracts video chapters from JSON metadata or descriptions and automatically attaches downloaded subtitles (`.vtt`, `.srt`, `.ass`, `.ssa`, `.lrc`).
* **Domain & Duration Filtering**: Exclude specific domains from playlist expansion or preloading, and skip videos exceeding a configurable duration threshold.
* **Automatic Cleanup**: Configurable cache cleanup on `mpv` startup or exit, plus automatic removal of incomplete temporary files.

---

## Requirements

* **[mpv](https://mpv.io/)** media player
* **[yt-dlp](https://github.com/yt-dlp/yt-dlp)** installed in your system `PATH` or inside your `mpv` configuration directory
* **FFmpeg** (required by `yt-dlp` for remuxing and merging streams)

---

## Installation

1. Copy `ytdl_preload.lua` into your `mpv` `scripts/` folder:
   * **Windows**: `%APPDATA%\mpv\scripts\ytdl_preload.lua`
   * **Linux / macOS**: `~/.config/mpv/scripts/ytdl_preload.lua`
2. Copy `ytdl_preload.conf` into your `mpv` `script-opts/` folder:
   * **Windows**: `%APPDATA%\mpv\script-opts\ytdl_preload.conf`
   * **Linux / macOS**: `~/.config/mpv/script-opts/ytdl_preload.conf`

---

## Configuration (`ytdl_preload.conf`)

Ensure lines do **not** contain trailing whitespace. On Windows, use a single backslash (`\`) for directory separators.

| Option | Default | Description |
| :--- | :--- | :--- |
| `temp` | System temp dir | Base temporary directory used to store preloaded media files. |
| `subdir` | `ytdl` | Subdirectory appended inside `temp` (leave empty to store directly in `temp`). |
| `format` | `""` | Custom `yt-dlp` format selector. Falls back to `mpv`'s `ytdl-format` if empty. |
| `keep_faults` | `no` | Keep failed entries in the playlist as raw URLs (`yes`) or remove them (`no`). |
| `clear_cache_on_exit` | `no` | Clean cache when `mpv` closes (`yes`/`all`, `json` for metadata only, or `no`). |
| `clear_cache_on_startup` | `yes` | Delete watched cache files from the previous session when `mpv` starts (`yes`/`no`). |
| `single_download` | `no` | Download and merge video + audio in a single `yt-dlp` process (`yes`/`no`). |
| `exclude_expand` | `""` | Comma-separated domains excluded from automatic playlist expansion. |
| `exclude_preload` | `""` | Comma-separated domains excluded from preloading. |
| `url_patterns` | `^https?://,^ftps?://` | Comma-separated Lua patterns defining valid URLs eligible for preloading. |
| `wait_timeout` | `30` | Maximum seconds to wait for a preload to complete (`0` = unlimited). |
| `max_duration` | `1800` | Maximum video duration in seconds allowed to preload (`1800` = 30 mins, `0` = unlimited). |
| `osd_notifications` | `yes` | Display on-screen notifications when preloads finish, load from cache, or fail (`yes`/`no`). |
| `ytdl_opt1` .. `ytdl_opt99` | `""` | Pass raw CLI flags directly to `yt-dlp` (e.g., `-N 5`, `--sub-langs en.*,id.*`). |

### Example `mpv.conf` Integration

You can pair `ytdl_preload` with format and track language preferences in your `mpv.conf`:

```ini
ytdl-format=bv[language^=ja]+bv[language^=id]+ba[language^=ja]+ba[language^=id]/bv+ba[language^=ja]+ba[language^=id]/bv+ba[language^=ja]/bv+ba[language^=id]/bv*+ba[format_id!*=drc]/bv*+ba/b
alang=ja,jpn,id,ind,en,eng
vlang=ja,jpn,id,ind,en,eng
slang=id,ind,en,eng,ja,jpn
```

---

## Default Keybindings

| Key | Command | Description |
| :--- | :--- | :--- |
| `Y` | `toggle_ytdl_preload` | Enable or disable preloading during playback (also resets failed URL history). |
| `Alt+y` | `toggle_expand_playlist` | Toggle automatic playlist URL expansion on or off. |
| `Ctrl+f` | `toggle_keep_faults` | Toggle whether failed entries remain in the playlist or get removed. |

To customize keybindings, add them to your `input.conf`:

```ini
# Example custom bindings in input.conf
# y script-binding toggle_ytdl_preload
# Alt+p script-binding toggle_expand_playlist
```

---

## Credits & Acknowledgments

* Based on the original **[ytdl-preload](https://github.com/bitingsock/ytdl-preload)** script by **[bitingsock](https://github.com/bitingsock)**.
* Chapter extraction and `yt-dlp` binary discovery logic adapted from `mpv`'s built-in **[ytdl_hook.lua](https://github.com/mpv-player/mpv/blob/master/player/lua/ytdl_hook.lua)**.

---

## License

This project is open-source and distributed under the **MIT License**.
