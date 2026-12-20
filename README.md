# ytdl_preload for mpv

A Lua script for `mpv` that preloads the next item in your queue or playlist in the background using `yt-dlp`, enabling instant, buffer-free transitions between videos.

## Key Features
* **Automatic Background Preloading:** Downloads video, audio, subtitles, and chapters for the upcoming entry as soon as the queue has more than one item.
* **Multi-URL & Playlist Support:** Works seamlessly for sequential individual URLs (`URL 1`, `URL 2`, `URL 3`, etc.) as well as automatic playlist expansion for YouTube and non-YouTube sites (Bilibili, Niconico, Vimeo, Dailymotion, Twitch, etc.).
* **Flexible Fault Handling (`keep_faults`):** Automatically removes broken links while allowing you to keep direct media links (`.mp4`, `.mkv`, `.m3u8`, etc.) or specific domains for native playback fallback.
* **Fast Cache Hit & Live Switch:** Instantly loads already cached files without re-downloading, and seamlessly switches to the local file if you skip to the next track right as preloading finishes.
* **Automatic Cache Cleanup:** Removes expired files based on `cache_max_age` on startup or exit.

## Installation
1. Copy `ytdl_preload.lua` into your `mpv` `scripts` directory:
   * **Windows:** `%APPDATA%\mpv\scripts\ytdl_preload.lua`
   * **Linux / macOS:** `~/.config/mpv/scripts/ytdl_preload.lua`
2. Copy `ytdl_preload.conf` into your `mpv` `script-opts` directory:
   * **Windows:** `%APPDATA%\mpv\script-opts\ytdl_preload.conf`
   * **Linux / macOS:** `~/.config/mpv/script-opts/ytdl_preload.conf`
3. Ensure `yt-dlp` and `ffmpeg` are available in your system `PATH` or `mpv` configuration folder.

## Configuration (`script-opts/ytdl_preload.conf`)

| Option | Default | Description |
| :--- | :--- | :--- |
| `temp` | `%TEMP%` / `/tmp` | Directory where preloaded files are stored. |
| `subdir` | `ytdl` | Subfolder inside `temp` (leave empty to disable). |
| `keep_faults` | `false` | Policy when preload fails (`no`, `yes`, `direct`, `non-youtube`, `youtube`, or comma-separated combinations). |
| `clear_cache_on_startup` | `true` | Delete cached files older than `cache_max_age` when `mpv` starts. |
| `clear_cache_on_exit` | `false` | Cleanup behavior on exit (`no`, `yes`/`all`, or `json`). |
| `cache_max_age` | `3600` | Maximum age of cached files in seconds before automatic removal. |
| `single_download` | `no` | Download and mux video+audio in a single `yt-dlp` process (`yes`) or parallel `.mkv` + `.mka` (`no`). |
| `exclude_expand` | `""` | Comma-separated list of domains excluded from automatic playlist expansion. |
| `exclude_preload` | `""` | Comma-separated list of domains skipped during preloading. |
| `url_patterns` | `^https?://,^ftps?://` | Regex patterns for URL protocols supported for preloading. |
| `wait_timeout` | `30` | Download wait timeout in seconds (`0` = unlimited). |
| `max_duration` | `1800` | Maximum video duration in seconds allowed for preloading (`0` = unlimited). |
| `osd_notifications` | `true` | Display on-screen status notifications when preloading finishes or fails (`yes`/`no`). |
| `ytdl_opt1` .. `ytdl_opt99` | `""` | Additional CLI arguments passed directly to `yt-dlp`. |

### `keep_faults` Examples
* `keep_faults=no` — Remove all failed URLs from the queue (default).
* `keep_faults=yes` — Keep all failed URLs so `mpv` can attempt native playback.
* `keep_faults=direct` — Keep failed direct media links (`.mp4`, `.mkv`, `.webm`, `.m3u8`, `.mpd`, `.mp3`, `.flac`, etc.), while removing broken webpage/YouTube URLs.
* `keep_faults=non-youtube` — Keep all failed non-YouTube URLs and remove failed YouTube URLs.
* `keep_faults=direct,youtube` — Combine multiple rules using commas.

### Example `mpv.conf` (Optional)
```ini
ytdl-format=bv[language^=ja]+bv[language^=id]+ba[language^=ja]+ba[language^=id]/bv+ba[language^=ja]+ba[language^=id]/bv+ba[language^=ja]/bv+ba[language^=id]/bv*+ba[format_id!*=drc]/bv*+ba/b
alang=ja,jpn,id,ind,en,eng
vlang=ja,jpn,id,ind,en,eng
slang=id,ind,en,eng,ja,ja
```

## Keybindings
* **`Y`** — Toggle `ytdl_preload` on/off (and reset the failed URLs list).
* **`Alt+y`** — Toggle automatic playlist expansion (`expand_playlist_preload`).
* **`Ctrl+f`** — Cycle through `keep_faults` modes (`false` -> `direct` -> `non-youtube` -> `true`).
