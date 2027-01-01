-- PATCH NOTES (English)
-- This version retains the original FFmpeg-based MKV/MKA download pipeline.
-- Without FFmpeg, preload is skipped and the original URL is preserved.
-- URL rules for exclude_expand, exclude_preload, preload_first and keep_faults
-- support youtube, non-youtube, direct and domain names where applicable.
-- Rules can be combined with commas, for example: direct,example.com.
-- single_download=no keeps the existing parallel-download preference.
-- stall_timeout=300 is recommended in ytdl_preload.conf; this does not
-- change the Lua default or eliminate false stall detection while FFmpeg
-- remuxes/merges without changes to monitored file sizes.
-- max_retries=2 allows up to two retries after the initial attempt.
-- Do not add inline comments after option values in the .conf file.
-- Keep a backup before replacing the active script.

----------------------
-- #example ytdl_preload.conf
-- # make sure lines do not have trailing whitespace
-- # ytdl_opt has no sanity check and should be formatted exactly how it would appear in yt-dlp CLI, they are split into a key/value pair on whitespace
-- # at least on Windows, do not escape '\' in temp, just use a single one for each divider

-- temp=D:\ytdl
-- keep_faults=direct
-- clear_cache_on_exit=no
-- clear_cache_on_startup=yes
-- cache_max_age=3600
-- single_download=no
-- preload_first=yes
-- preload_ahead=3  # URL 2, 3, 4 after the selected item; 1 = original behavior
-- remove_previous=10
-- exclude_expand=
-- exclude_preload=
-- url_patterns=^https?://,^ftps?://
-- wait_timeout=0
-- max_duration=0
-- retry_stalled=yes
-- stall_timeout=120
-- max_retries=2
-- check_ffmpeg=yes
-- ffmpeg_path=ffmpeg
-- osd_notifications=yes
-- ytdl_opt1=--audio-multistreams
-- ytdl_opt2=--video-multistreams
-- ytdl_opt3=-N 5
-- ytdl_opt4=--postprocessor-args "Merger:-disposition:v:1 0 -disposition:a:1 0"
-- ytdl_opt5=--sub-langs en.*,id.*,ja.*
-- ytdl_opt#=etc

-- # keep_faults options:
-- #   no / false     -> remove all failed entries (default)
-- #   yes / true     -> keep all failed entries as original URLs
-- #   direct         -> keep failed direct media links (.mp4, .mkv, .webm, .m3u8, .mpd, .mp3, etc.), remove other failed URLs
-- #   non-youtube    -> keep all failed non-YouTube URLs, remove failed YouTube URLs
-- #   direct,youtube -> combine multiple rules separated by commas (e.g., direct,non-youtube)

-- # remove_previous=10: keep 10 previous entries cached; older entries revert to original URLs.
-- # 0 disables restoration and deletion. Only cache files owned by this session are deleted.
-- # single_download options:
-- #   no / false                  -> parallel download (.mkv + .mka) unless format has >1 '+' (default)
-- #   yes / true                  -> single yt-dlp process (download & mux into .mkv) for all URLs
-- #   non-youtube                 -> single process for all non-YouTube URLs
-- #   youtube                     -> single process for YouTube URLs
-- #   direct                      -> single process for direct media links
-- #   domain1.com,domain2.com     -> single process for matching domains/subdomains (can be combined with rules above)

-- # preload_first options:
-- #   no / false     -> stream URL 1 normally while preloading URL 2+ (default)
-- #   yes / true     -> download URL 1 (or first item of playlist URL 1) to cache before starting playback

-- #example mpv.conf (optional format & language preferences)
-- # ytdl-format=bv[language^=ja]+bv[language^=id]+ba[language^=ja]+ba[language^=id]/bv+ba[language^=ja]+ba[language^=id]/bv+ba[language^=ja]/bv+ba[language^=id]/bv*+ba[format_id!*=drc]/bv*+ba/b
-- # alang=ja,jpn,id,ind,en,eng
-- # vlang=ja,jpn,id,ind,en,eng
-- # slang=id,ind,en,eng,ja,ja

local pathSep = package.config:sub(1, 1)
local platform_is_windows = (pathSep == "\\")
local nextIndex
local caught = true
local is_modifying_playlist = false
local ytdl = ""
local utils = require("mp.utils")
local options = require("mp.options")

local function is_true(val)
	if val == nil then return false end
	local s = tostring(val):lower()
	return s == "true" or s == "yes"
end

local function is_false(val)
	if val == nil then return false end
	local s = tostring(val):lower()
	return s == "false" or s == "no"
end

local default_temp_base = platform_is_windows and (os.getenv("TEMP") or "C:\\temp") or "/tmp"
default_temp_base = default_temp_base:gsub("[/\\]+$", "") .. pathSep .. "ytdl"

local opts = {
	temp = default_temp_base,
	format = "",
	keep_faults = tostring(mp.get_opt(mp.get_script_name() .. "-keep_faults") or "false"),
	clear_cache_on_exit = "false",
	clear_cache_on_startup = "true",
	cache_max_age = 3600, -- minimum file age in seconds before deletion on startup/exit (default 3600 = 1 hour)
	exclude_expand = "",
	exclude_preload = "",
	url_patterns = "^https?://,^ftps?://",
	wait_timeout = 0, -- wait timeout in seconds (default 0 = unlimited)
	max_duration = 0, -- maximum video duration in seconds to preload (default 0 = unlimited)
	osd_notifications = "true", -- show OSD notifications when preload finishes or fails (yes/no)
	single_download = "false", -- download and mux video+audio in a single yt-dlp process into one .mkv instead of parallel .mkv + .mka (yes/no/non-youtube/domains)
	preload_first = "false", -- preload selected item before playback
	preload_ahead = 1, -- number of following playlist entries to preload sequentially (1..20)
	remove_previous = 10, -- 0 disables; restore cached entries older than N positions to original URLs
	retry_stalled = "yes", -- retry only when progress stalls
	stall_timeout = 120, -- seconds without progress
	max_retries = 2, -- additional attempts after initial attempt
	check_ffmpeg = "yes", -- detect ffmpeg before using remux/merge
	ffmpeg_path = "ffmpeg" -- executable name or full path
}
local toggleFaults = ""
local togglePreloadFirst = ""
for i = 1, 99 do
	opts["ytdl_opt" .. i] = ""
end
options.read_options(opts, mp.get_script_name())

local direct_media_exts = {
	mp4 = true, mkv = true, webm = true, mov = true, avi = true, flv = true,
	wmv = true, m4v = true, ts = true, m2ts = true, mpg = true, mpeg = true,
	["3gp"] = true, ogv = true, m3u8 = true, mpd = true,
	mp3 = true, m4a = true, aac = true, flac = true, opus = true, ogg = true,
	oga = true, wav = true, wma = true, mka = true
}

local function is_direct_media_url(url)
	if not url or url == "" then return false end
	local clean = url:match("^([^?#]+)"):lower()
	local ext = clean:match("%.([a-z0-9]+)$")
	if ext and direct_media_exts[ext] then
		return true
	end
	return false
end

local function is_youtube_url(url)
	if not url or url == "" then return false end
	local host = url:match("^[%a][%w%+%-%.]*://([^/:?#]+)") or url:match("^([^/:?#]+)") or ""
	host = host:lower()
	return host == "youtube.com" or host:sub(-12) == ".youtube.com"
		or host == "youtu.be" or host:sub(-9) == ".youtu.be"
		or host == "youtube-nocookie.com" or host:sub(-21) == ".youtube-nocookie.com"
end

local function extract_host(url)
	if not url or url == "" then return "" end
	local host = url:match("^[%a][%w%+%-%.]*://([^/:?#]+)")
	if not host then
		host = url:match("^([^/:?#]+)")
	end
	return (host or ""):lower()
end

-- Shared URL rule matcher: yes/no, youtube, non-youtube, direct, domain/subdomain.
-- Domain matches are host-boundary aware (example.com also matches a.example.com).
local function matches_url_rules(url, rules)
    if not url or url == "" then return false end
    local raw = tostring(rules or ""):lower()
    local host = extract_host(url)
    local youtube = is_youtube_url(url)
    local direct = is_direct_media_url(url)
    for token in raw:gmatch("[^,%s]+") do
        if token == "yes" or token == "true" or token == "all" then
            return true
        elseif token == "no" or token == "false" or token == "none" or token == "off" then
            -- Explicit negative tokens never match, other comma-separated rules still can.
        elseif (token == "youtube" or token == "yt") and youtube then
            return true
        elseif (token == "non-youtube" or token == "nonyoutube" or token == "non_youtube" or token == "other") and not youtube then
            return true
        elseif (token == "direct" or token == "direct_link" or token == "direct-link" or token == "media") and direct then
            return true
        else
            local domain = token:gsub("^[%a][%w+%.%-]*://", ""):gsub("/.*$", ""):gsub(":%d+$", ""):gsub("%.$", "")
            if domain:find("%.", 1) and (host == domain or
                (#host > #domain and host:sub(-(#domain + 1)) == "." .. domain)) then
                return true
            end
        end
    end
    return false
end

local function get_raw_keep_faults()
	if toggleFaults ~= "" then
		return toggleFaults
	end
	local opt_keep = mp.get_opt(mp.get_script_name() .. "-keep_faults")
	if opt_keep ~= nil then
		return tostring(opt_keep)
	end
	return tostring(opts.keep_faults or "false")
end

local function should_keep_fault(url)
	local raw = get_raw_keep_faults():lower():gsub("^%s+", ""):gsub("%s+$", "")
	if raw == "" or raw == "false" or raw == "no" or raw == "none" then
		return false
	end
	if raw == "true" or raw == "yes" or raw == "all" then
		return true
	end

	if matches_url_rules(url, raw) then return true end
	local is_direct = is_direct_media_url(url)
	local is_yt = is_youtube_url(url)

	for token in raw:gmatch("[^,%s]+") do
		if token == "true" or token == "yes" or token == "all" then
			return true
		elseif (token == "direct" or token == "direct_link" or token == "direct-link" or token == "media") and is_direct then
			return true
		elseif (token == "non-youtube" or token == "nonyoutube" or token == "non_youtube" or token == "other") and not is_yt then
			return true
		elseif (token == "youtube" or token == "yt") and is_yt then
			return true
		end
	end

	return false
end

local function should_single_download(url)
	local raw = tostring(mp.get_opt(mp.get_script_name() .. "-single_download") or opts.single_download or "false")
	raw = raw:lower():gsub("^%s+", ""):gsub("%s+$", "")
	if raw == "" or raw == "false" or raw == "no" or raw == "none" then
		return false
	end
	if raw == "true" or raw == "yes" or raw == "all" then
		return true
	end

	local is_yt = is_youtube_url(url)
	local is_direct = is_direct_media_url(url)
	local host = extract_host(url)

	for token in raw:gmatch("[^,%s]+") do
		if token == "true" or token == "yes" or token == "all" then
			return true
		elseif (token == "non-youtube" or token == "nonyoutube" or token == "non_youtube" or token == "other") and not is_yt then
			return true
		elseif (token == "youtube" or token == "yt") and is_yt then
			return true
		elseif (token == "direct" or token == "direct_link" or token == "direct-link" or token == "media") and is_direct then
			return true
		else
			local clean_dom = token:gsub("^[%a][%w%+%-%.]*://", ""):gsub("/.*$", "")
			if clean_dom ~= "" and (host == clean_dom or (#host > #clean_dom and host:sub(-(#clean_dom + 1)) == "." .. clean_dom)) then
				return true
			end
		end
	end

	return false
end

local function notify_osd(msg_text, duration_sec)
	local raw_osd = mp.get_opt(mp.get_script_name() .. "-osd_notifications") or opts.osd_notifications
	if is_true(raw_osd) then
		mp.osd_message(msg_text, duration_sec or 3)
	end
end

if opts.temp == nil or opts.temp == "" then
	opts.temp = default_temp_base
end
opts.temp = opts.temp:gsub("[/\\]+$", "")

local additionalOpts = {}
for i = 1, 99 do
	local key = "ytdl_opt" .. i
	if opts[key] and opts[key] ~= "" then
		additionalOpts[key] = opts[key]
	end
end
-- Safe cache directory fallback for Windows and Unix.
local function unsafe_cache_dir(path)
    if type(path) ~= "string" or path == "" then return true end
    local normalized = path:gsub("\\", "/"):gsub("/+$", "")
    if normalized == "" or normalized == "." or normalized == ".." then return true end
    if normalized:match("^[A-Za-z]:$") then return true end
    if normalized:match("^[A-Za-z]:[^/]") then return true end -- drive-relative path
    if normalized:match("^//[^/]+/[^/]+$") then return true end -- UNC share root
    if normalized:match("^//[^/]+$") then return true end
    if not platform_is_windows and normalized:sub(1, 1) ~= "/" then return true end
    if platform_is_windows and not normalized:match("^[A-Za-z]:/") and not normalized:match("^//") then return true end
    return false
end

local function safe_cache_fallback()
    local base
    if platform_is_windows then
        base = os.getenv("TEMP") or os.getenv("TMP")
        if not base or unsafe_cache_dir(base) then
            base = os.getenv("LOCALAPPDATA")
        end
        if not base or unsafe_cache_dir(base) then return nil end
    else
        base = os.getenv("TMPDIR") or "/tmp"
        if unsafe_cache_dir(base) then base = "/tmp" end
    end
    local fallback = base:gsub("[/\\]+$", "") .. pathSep .. "ytdl"
    if unsafe_cache_dir(fallback) then return nil end
    return fallback
end

local unsafe_temp_disabled = false
local original_temp = opts.temp
if unsafe_cache_dir(opts.temp) then
    local fallback = safe_cache_fallback()
    if fallback then
        opts.temp = fallback
        print("[ytdl_preload] Unsafe temp " .. tostring(original_temp) .. "; fallback " .. fallback)
    else
        unsafe_temp_disabled = true
        print("[ytdl_preload] No safe temp directory available; preload disabled")
    end
end

local cachePath = mp.command_native({"expand-path", opts.temp})
if type(cachePath) ~= "string" or cachePath == "" then
    unsafe_temp_disabled = true
    cachePath = ""
end

local restrictFilenames = platform_is_windows and "--windows-filenames" or "--no-windows-filenames"
local chaptersByID = {}
local chaptersByPath = {}
local urlCacheIndex = {}
local destination
-- Track replacements by mpv playlist entry ID, not by mutable playlist index.
local restoredEntries = {}
local cacheOwners = {}
local pendingCacheDeletes = {}
local function playlist_items()
    local list = mp.get_property_native("playlist")
    return type(list) == "table" and list or {}
end
local function entry_key(entry)
    return entry and entry.id and tostring(entry.id) or nil
end
local function remove_previous_limit()
    local raw = mp.get_opt(mp.get_script_name() .. "-remove_previous")
    if raw == nil then raw = opts.remove_previous end
    local n = tonumber(raw) or 0
    if n ~= n or n < 0 then return 0 end
    return math.min(100000, math.floor(n))
end

local AudioDownloadHandle = nil
local VideoDownloadHandle = nil
local JsonDownloadHandle = nil

--from ytdl_hook
local function time_to_secs(time_string)
	local ret
	local a, b, c = time_string:match("(%d+):(%d%d?):(%d%d)")
	if a ~= nil then
		ret = (a * 3600 + b * 60 + c)
	else
		a, b = time_string:match("(%d%d?):(%d%d)")
		if a ~= nil then
			ret = (a * 60 + b)
		end
	end
	return ret
end

local function extract_chapters(data, video_length)
	local ret = {}
	for line in data:gmatch("[^\r\n]+") do
		local time = time_to_secs(line)
		if time and (time < video_length) then
			table.insert(ret, { time = time, title = line })
		end
	end
	table.sort(ret, function(a, b)
		return a.time < b.time
	end)
	return ret
end

local function build_chapters(data_json)
	local list = {}
	if not data_json then return list end
	if data_json.chapters then
		for i = 1, #data_json.chapters do
			local chapter = data_json.chapters[i]
			local title = chapter.title or ""
			if title == "" then
				title = string.format("Chapter %02d", i)
			end
			table.insert(list, { time = chapter.start_time, title = title })
		end
	elseif data_json.description ~= nil and data_json.duration ~= nil then
		list = extract_chapters(data_json.description, data_json.duration)
	end
	return list
end

local o = {
	ytdl_path = "",
}
local paths_to_search = { "yt-dlp", "yt-dlp_x86" }

options.read_options(o, "ytdl_hook")

local separator = platform_is_windows and ";" or ":"
if o.ytdl_path:match("[^" .. separator .. "]") then
	paths_to_search = {}
	for path in o.ytdl_path:gmatch("[^" .. separator .. "]+") do
		table.insert(paths_to_search, path)
	end
end

local function exec(args)
	local ret = mp.command_native({
		name = "subprocess",
		args = args,
		capture_stdout = true,
		capture_stderr = true,
		playback_only = false
	})
	return ret.status, ret.stdout, ret, ret.killed_by_us
end

local function findYTDLP()
	local msg = require("mp.msg")
	local hookPath = mp.get_property_native("user-data/mpv/ytdl/path")
	if hookPath then
		ytdl = hookPath
		msg.verbose("Found youtube-dl at user-data/mpv/ytdl/path: " .. ytdl)
		return
	end
	for _, path in pairs(paths_to_search) do
		local exesuf = platform_is_windows and not path:lower():match("%.exe$") and ".exe" or ""
		local ytdl_cmd = mp.find_config_file(path .. exesuf)
		if ytdl_cmd then
			msg.verbose("Found youtube-dl at: " .. ytdl_cmd)
			ytdl = ytdl_cmd
			break
		else
			msg.verbose("No youtube-dl found with path " .. path .. exesuf .. " in config directories")
			local command = {path, "--version"}
			local _, _, result, _ = exec(command)
			if result.error_string == "init" then
				msg.verbose("youtube-dl with path " .. path .. exesuf .. " not found in PATH or not enough permissions")
			else
				msg.verbose("Found youtube-dl with path " .. path .. exesuf .. " in PATH")
				ytdl = path
				break
			end
		end
	end
end
--end ytdl_hook
-- ffmpeg is required by this script's fixed .mkv/.mka output pipeline.
-- Without it, skip preloading and let mpv/ytdl_hook play the original URL.
local ffmpeg_available = true
if is_true(opts.check_ffmpeg) then
	local ffmpeg_bin = tostring(mp.get_opt(mp.get_script_name() .. "-ffmpeg_path") or opts.ffmpeg_path or "ffmpeg"):gsub('^"(.*)"$', '%1')
	if platform_is_windows and ffmpeg_bin:lower() ~= "ffmpeg"
		and not ffmpeg_bin:lower():match("%.exe$") then
		ffmpeg_bin = ffmpeg_bin .. ".exe"
	end
	local status, _, result = exec({ffmpeg_bin, "-version"})
	ffmpeg_available = (status == 0 and result ~= nil and result.error_string ~= "init")
	if not ffmpeg_available then
		print("[ytdl_preload] ffmpeg not found: remux-video and single-process merge disabled; original URLs retained")
	end
end

local title = ""
local cleanTitle = ""
destination = ""
local fAudio = ""
local dvID = ""
local waits = 0
local waiter
local nextFile = ""
local autoReferer = ""
local autoRefererOrigin = ""
local videoDone = false
local audioDone = false
local downloadFailed = false
local downloadSession = 0
local stallWatchdog
local stallLastChange = os.time()
local stallLastBytes = -1
local stallRetries = {}
local failedUrls = {}

-- State for preload_first
local preloading_first = false
local first_load_hook = nil
local first_url_handled = ""

local function release_first_hook()
	preloading_first = false
	if first_load_hook then
		local h = first_load_hook
		first_load_hook = nil
		h:cont()
	end
end

local generic_ids = {
	video = true,
	index = true,
	stream = true,
	playlist = true,
	master = true,
	manifest = true,
	watch = true,
	embed = true,
	media = true,
	play = true,
	default = true,
	file = true,
	download = true
}

local function hash_url(str)
	local h = 5381
	for i = 1, #str do
		h = ((h * 33) + str:byte(i)) % 4294967296
	end
	return string.format("%08x", h)
end

local function is_generic_id(id)
	if not id or id == "" then return true end
	local clean = tostring(id):lower():gsub("^%s+", ""):gsub("%s+$", "")
	if #clean < 3 or generic_ids[clean] then
		return true
	end
	return false
end

-- Prefer the episode-specific identifier for series entries.
local function preferred_media_id(info, fallback_url)
	if type(info) == "table" then
		local episode_id = info.episode_id
		if episode_id ~= nil and tostring(episode_id) ~= "" and not is_generic_id(episode_id) then
			return tostring(episode_id)
		end
		if info.id ~= nil and not is_generic_id(info.id) then
			return tostring(info.id)
		end
	end
	return hash_url(fallback_url or "")
end

local function snapshot_cache_files()
	local snap = {}
	local entries = utils.readdir(cachePath, "files")
	if entries then
		for _, entry in ipairs(entries) do
			snap[entry] = true
		end
	end
	return snap
end

local function cleanup_new_orphan_files(before_snap)
    if unsafe_temp_disabled then return end
	-- A directory-wide snapshot is not proof of ownership: other scripts can write here.
	-- Do not delete files created by another subprocess or player.
	return
end

local function reset_preload_state()
	if stallWatchdog then stallWatchdog:kill() end
	nextIndex = nil
	nextFile = ""
	caught = true
	title = ""
	cleanTitle = ""
	destination = ""
	fAudio = ""
	dvID = ""
	videoDone = false
	audioDone = false
	downloadFailed = false
end

local function deletePreload(file, has_ext)
    if unsafe_temp_disabled then return end
	if not file or file == "" then return end
	_, file = utils.split_path(file)
	if has_ext then
		file = file:gsub("%.[^%.]+$", "")
	end

	local entries = utils.readdir(cachePath, "files")
	if entries then
		local prefix = file .. "."
		local prefixLen = #prefix
		for _, entry in ipairs(entries) do
			if entry:sub(1, prefixLen) == prefix then
				os.remove(cachePath .. pathSep .. entry)
			end
		end
	end
end

local function abort_downloads()
	if stallWatchdog then stallWatchdog:kill() end
	downloadSession = downloadSession + 1
	if waiter then
		waiter:kill()
	end
	waits = 0
	if JsonDownloadHandle then
		mp.abort_async_command(JsonDownloadHandle)
		JsonDownloadHandle = nil
	end
	if AudioDownloadHandle then
		mp.abort_async_command(AudioDownloadHandle)
		AudioDownloadHandle = nil
	end
	if VideoDownloadHandle then
		mp.abort_async_command(VideoDownloadHandle)
		VideoDownloadHandle = nil
	end
end

local function build_fallback_opts()
	local fallback_opts = {}
	local active_ref = mp.get_property("referrer")
	if active_ref == nil or active_ref == "" then
		active_ref = autoReferer
	end
	if active_ref and active_ref ~= "" then
		table.insert(fallback_opts, "referrer=%" .. #active_ref .. "%" .. active_ref)
	end
	if cleanTitle and cleanTitle ~= "" then
		local clean_disp = cleanTitle:gsub("%s*%[[^%]]*%]$", "")
		if clean_disp ~= "" then
			table.insert(fallback_opts, "force-media-title=%" .. #clean_disp .. "%" .. clean_disp)
		end
	end
	return table.concat(fallback_opts, ",")
end

local function replace_playlist_entry(idx, url, load_opts)
	if not idx then return false, false end
	local count = tonumber(mp.get_property("playlist-count")) or 0
	if idx < 0 or idx >= count then
		return false, false
	end

	local current_pos = tonumber(mp.get_property("playlist-pos")) or -1
	local playing_pos = tonumber(mp.get_property("playlist-playing-pos")) or -1
	local was_active = (idx == current_pos or idx == playing_pos)

	is_modifying_playlist = true
	mp.command_native({
		name = "loadfile",
		url = url,
		flags = "insert-at",
		index = idx,
		options = load_opts or ""
	})
	mp.commandv("playlist-remove", idx + 1)
	if was_active then
		if preloading_first then
			release_first_hook()
		end
		mp.commandv("playlist-play-index", idx)
	end
	is_modifying_playlist = false
	return true, was_active
end

-- Restore only inactive entries; never call playlist-play-index here.
local function restore_old_entries()
    local limit = remove_previous_limit()
    if limit == 0 or unsafe_temp_disabled or is_modifying_playlist or preloading_first then return end
    local pos = tonumber(mp.get_property("playlist-pos"))
    if not pos or pos < 0 then return end
    local playing = tonumber(mp.get_property("playlist-playing-pos")) or pos
    local list = playlist_items()
    local cutoff = pos - limit
    if cutoff <= 0 then return end
    for i = 1, math.min(cutoff, #list) do
        local idx = i - 1
        local item = list[i]
        local key = entry_key(item)
        local record = key and restoredEntries[key]
        if record and idx ~= playing and idx ~= pos and item.filename == record.cached then
            -- Never restore a file being downloaded or currently played.
            local active_download = (not caught and destination == record.base)
            local active_path = mp.get_property("path") or ""
            if not active_download and active_path ~= record.cached then
                is_modifying_playlist = true
                local ok = mp.command_native({name = "loadfile", url = record.url,
                    flags = "insert-at", index = idx, options = ""})
                if ok and ok.status ~= "error" then
                    mp.commandv("playlist-remove", idx + 1)
                    restoredEntries[key] = nil
                    -- Defer deletion until the playlist no longer references this cache.
                    pendingCacheDeletes[record.base] = true
                end
                is_modifying_playlist = false
            end
        end
    end
end

local function delete_restored_cache()
    if unsafe_temp_disabled then return end
    local list = playlist_items()
    local playing_path = mp.get_property("path") or ""
    for base in pairs(pendingCacheDeletes) do
        if cacheOwners[base] and base ~= destination and playing_path:sub(1, #base + 1) ~= base .. "." then
            local in_use = false
            for _, item in ipairs(list) do
                local filename = item.filename or ""
                if filename:sub(1, #base + 1) == base .. "." then in_use = true; break end
            end
            for _, record in pairs(restoredEntries) do
                if record.base == base then in_use = true; break end
            end
            if not in_use then
                local dir, name = utils.split_path(base)
                if dir == cachePath .. pathSep then
                    local entries = utils.readdir(cachePath, "files") or {}
                    for _, file in ipairs(entries) do
                        if file:sub(1, #name + 1) == name .. "." then
                            os.remove(cachePath .. pathSep .. file)
                        end
                    end
                    cacheOwners[base] = nil
                    pendingCacheDeletes[base] = nil
                    for url, cached in pairs(urlCacheIndex) do
                        if cached == name then urlCacheIndex[url] = nil end
                    end
                end
            end
        end
    end
end

local function schedule_previous_cleanup()
    mp.add_timeout(0, function()
        restore_old_entries()
        delete_restored_cache()
    end)
end

local DL
local continue_queue

-- Unified fault handler honoring keep_faults rules (no, yes, direct, non-youtube, etc.)
local function apply_fault_policy(reason_msg, pre_snapshot)
	if downloadFailed then return end
	downloadFailed = true

	local target_idx = nextIndex
	local target_url = nextFile
	local fallback_opts_str = build_fallback_opts()

	if target_url and target_url ~= "" then
		failedUrls[target_url] = true
	end

	abort_downloads()
	if pre_snapshot then
		cleanup_new_orphan_files(pre_snapshot)
	end
	if title ~= "" then
		deletePreload(title, false)
	end
	if dvID ~= "" then
		chaptersByID[dvID] = nil
	end
	if destination ~= "" then
		chaptersByPath[destination .. ".mkv"] = nil
	end

	if target_url then stallRetries[target_url] = nil end
	local keep = should_keep_fault(target_url)
	local reason = reason_msg or "Download error"
	local current_entry = target_idx and mp.get_property("playlist/" .. target_idx .. "/filename")

	if not keep then
		if target_idx ~= nil and current_entry == target_url then
			print("removing faulty video (entry number: " .. (target_idx + 1) .. ", reason: " .. reason .. ") from playlist")
			notify_osd("Preload failed (" .. reason .. "): Removed entry", 4)
			local current_pos = tonumber(mp.get_property("playlist-pos")) or -1
			local playing_pos = tonumber(mp.get_property("playlist-playing-pos")) or -1
			local was_active = (target_idx == current_pos or target_idx == playing_pos)
			local count_before = tonumber(mp.get_property("playlist-count")) or 0

			reset_preload_state()
			is_modifying_playlist = true
			mp.commandv("playlist-remove", target_idx)
			if was_active then
				if preloading_first then
					release_first_hook()
				end
				if count_before > 1 then
					local next_play_idx = math.min(target_idx, count_before - 2)
					if next_play_idx >= 0 then
						mp.commandv("playlist-play-index", next_play_idx)
					end
				end
			end
			is_modifying_playlist = false
			DL()
		else
			notify_osd("Preload failed (" .. reason .. ")", 4)
			if preloading_first then
				release_first_hook()
			end
			reset_preload_state()
		end
	else
		print("keeping faulty video (entry number: " .. tostring((target_idx or -1) + 1) .. ", reason: " .. reason .. ") as URL")
		notify_osd("Preload failed (" .. reason .. "): Keeping original URL", 4)
		if target_idx ~= nil and current_entry == target_url and fallback_opts_str ~= "" then
			replace_playlist_entry(target_idx, target_url, fallback_opts_str)
		elseif preloading_first then
			release_first_hook()
		end
		reset_preload_state()
		continue_queue()
	end
end

local function resolve_playlist_entry_url(entry, base_url, origin, ie_key)
	if not entry then return nil end
	local raw_url = entry.webpage_url or entry.url
	if not raw_url or raw_url == "" then
		return nil
	end

	-- Already a complete scheme URL (http://, https://, etc.)
	if raw_url:match("^[%a][%w%+%-%.]*://") then
		return raw_url
	end

	-- Protocol-relative URL (https://example.com)
	if raw_url:sub(1, 2) == "//" then
		local scheme = (base_url and base_url:match("^([%a][%w%+%-%.]*):")) or "https"
		return scheme .. ":" .. raw_url
	end

	-- Site-specific raw ID reconstruction when yt-dlp --flat-playlist omits full URL
	local extractor = tostring(ie_key or entry.ie_key or ""):lower()
	if not raw_url:find("[/%.%?&=]") then
		if extractor:find("youtube") then
			return "https://www.youtube.com/watch?v=" .. raw_url
		elseif extractor:find("bilibili") then
			if raw_url:match("^BV") then
				return "https://www.bilibili.com/video/" .. raw_url
			elseif raw_url:match("^av%d+") then
				return "https://www.bilibili.com/video/" .. raw_url
			elseif raw_url:match("^ep%d+") or raw_url:match("^ss%d+") then
				return "https://www.bilibili.com/bangumi/play/" .. raw_url
			end
		elseif extractor:find("nico") then
			if raw_url:match("^[a-z][a-z]%d+") then
				return "https://www.nicovideo.jp/watch/" .. raw_url
			end
		elseif extractor:find("vimeo") and raw_url:match("^%d+$") then
			return "https://vimeo.com/" .. raw_url
		elseif extractor:find("dailymotion") and raw_url:match("^[a-zA-Z0-9]+$") then
			return "https://www.dailymotion.com/video/" .. raw_url
		elseif extractor:find("twitch") and raw_url:match("^%d+$") then
			return "https://www.twitch.tv/videos/" .. raw_url
		end
		-- Reject bare unresolved IDs without path/query separators so we don't produce broken root URLs
		return nil
	end

	-- Relative path resolution against origin or base directory
	if origin and origin ~= "" then
		if raw_url:sub(1, 1) == "/" then
			return origin .. raw_url
		elseif base_url and base_url ~= "" then
			local base_dir = base_url:gsub("[?#].*$", "")
			if not base_dir:match("/$") then
				base_dir = base_dir:gsub("[^/]+$", "")
			end
			return base_dir .. raw_url
		end
	end

	return nil
end

local function get_sub_files(base_destination)
	local dir, base_name = utils.split_path(base_destination)
	local entries = utils.readdir(dir, "files")
	if not entries then return "" end

	local subs = {}
	local sub_exts = { vtt = true, srt = true, ass = true, ssa = true, lrc = true }
	local prefix = base_name .. "."
	local prefix_len = #prefix

	for _, entry in ipairs(entries) do
		if entry:sub(1, prefix_len) == prefix then
			local ext = entry:match("%.([^%.]+)$")
			if ext and sub_exts[ext:lower()] then
				local full_sub = dir .. entry
				table.insert(subs, "sub-file=%" .. #full_sub .. "%" .. full_sub)
			end
		end
	end

	if #subs > 0 then
		return table.concat(subs, ",") .. ","
	end
	return ""
end

local function format_osd_title(raw_str)
	if not raw_str or raw_str == "" then return "" end
	local trimmed = raw_str:gsub("%s*%[[^%]]*%]$", "")
	if trimmed == "" then trimmed = raw_str end
	if #trimmed > 65 then
		return trimmed:sub(1, 62) .. "..."
	end
	return trimmed
end

local function extract_video_id(url)
	if not url or url == "" then return nil end
	local id = url:match("[?&]v=([a-zA-Z0-9_%-]+)")
		or url:match("youtu%.be/([a-zA-Z0-9_%-]+)")
		or url:match("/shorts/([a-zA-Z0-9_%-]+)")
		or url:match("/embed/([a-zA-Z0-9_%-]+)")
	return id
end

local function find_cached_media(target_title, video_id)
	local entries = utils.readdir(cachePath, "files")
	if not entries then return nil, false end

	if target_title and target_title ~= "" then
		local mkv_info = utils.file_info(cachePath .. pathSep .. target_title .. ".mkv")
		if mkv_info and mkv_info.size and mkv_info.size > 0 and not utils.file_info(cachePath .. pathSep .. target_title .. ".temp.mkv") and not utils.file_info(cachePath .. pathSep .. target_title .. ".temp.mka") then
			local mka_info = utils.file_info(cachePath .. pathSep .. target_title .. ".mka")
			local has_mka = (mka_info ~= nil and mka_info.size ~= nil and mka_info.size > 0)
			return target_title, has_mka
		end
	end

	if video_id and video_id ~= "" and not is_generic_id(video_id) then
		local suffix = "[" .. video_id .. "].mkv"
		local suffix_len = #suffix
		for _, entry in ipairs(entries) do
			if #entry > suffix_len and entry:sub(-suffix_len) == suffix then
				local base = entry:gsub("%.mkv$", "")
				local mkv_info = utils.file_info(cachePath .. pathSep .. entry)
				if mkv_info and mkv_info.size and mkv_info.size > 0 and not utils.file_info(cachePath .. pathSep .. base .. ".temp.mkv") and not utils.file_info(cachePath .. pathSep .. base .. ".temp.mka") then
					local mka_info = utils.file_info(cachePath .. pathSep .. base .. ".mka")
					local has_mka = (mka_info ~= nil and mka_info.size ~= nil and mka_info.size > 0)
					return base, has_mka
				end
			end
		end
	end

	return nil, false
end

local function load_files(dtitle, fdestination, has_audio, is_from_cache)
	local audio = ""
	if has_audio then
		local audio_path = fdestination .. ".mka"
		audio = "audio-file=%" .. #audio_path .. "%" .. audio_path .. ","
	elseif fAudio ~= "" then
		print("---could not find mka after wait, audio may be missing---")
	end

	local subs = get_sub_files(fdestination)

	if waiter then
		waiter:kill()
	end
	waits = 0
	local rawTitle = (cleanTitle ~= "" and cleanTitle or dtitle)
	local displayTitle = rawTitle:gsub("%s*%[[^%]]*%]$", "")
	if displayTitle == "" then
		displayTitle = rawTitle
	end

	local target_mkv = fdestination .. ".mkv"
	if dvID ~= "" and chaptersByID[dvID] then
		chaptersByPath[target_mkv] = chaptersByID[dvID]
	end
	if nextFile and nextFile ~= "" then
		urlCacheIndex[nextFile] = dtitle
	end

	local was_first = preloading_first
	if nextFile ~= "" then stallRetries[nextFile] = nil end
	local opts_str = audio .. subs .. "force-media-title=%" .. #displayTitle .. "%" .. displayTitle .. ",demuxer-max-back-bytes=1MiB,demuxer-max-bytes=3MiB,ytdl=no,script-opt=ytdl_preload-id=" .. dvID
	local source_url = nextFile
    local replaced, switched_live = replace_playlist_entry(nextIndex, target_mkv, opts_str)
    if replaced and source_url and source_url ~= "" then
        local item = playlist_items()[nextIndex + 1]
        local key = entry_key(item)
        if key then
            restoredEntries[key] = {url = source_url, base = fdestination, cached = target_mkv}
            cacheOwners[fdestination] = true
        end
    end

	if replaced then
		if was_first then
			notify_osd("Playing preloaded URL 1: " .. format_osd_title(displayTitle), 3)
		elseif switched_live then
			notify_osd("Switched to preloaded file: " .. format_osd_title(displayTitle), 3)
		elseif is_from_cache then
			notify_osd("Loaded from cache: " .. format_osd_title(displayTitle), 3)
		else
			notify_osd("Preload complete: " .. format_osd_title(displayTitle), 3)
		end
	else
		if was_first then
			release_first_hook()
		end
		print("---skipped playlist replacement: entry no longer exists---")
	end

	reset_preload_state()
	if switched_live or was_first then
		DL()
	else
		continue_queue()
	end
end

local function handle_download_failure(reason_msg)
	apply_fault_policy(reason_msg, nil)
end

local parsed_timeout = tonumber(opts.wait_timeout)
local max_waits = (parsed_timeout == nil or parsed_timeout <= 0) and 0 or math.max(1, math.floor(parsed_timeout / 0.25))

waiter = mp.add_periodic_timer(0.25, function()
	if downloadFailed then return end
	if destination == "" then
		waiter:kill()
		waits = 0
		return
	end
	waits = waits + 1
	local video_file_exists = utils.file_info(destination .. ".mkv") ~= nil
	local audio_file_exists = (fAudio == "") or (utils.file_info(destination .. ".mka") ~= nil)

	local video_ready = video_file_exists and videoDone
	local audio_ready = (fAudio == "") or (audio_file_exists and audioDone)

	if video_ready and audio_ready then
		load_files(title, destination, fAudio ~= "", false)
	elseif max_waits > 0 and waits >= max_waits then
		print("---preload timeout reached, aborting---")
		handle_download_failure("Timeout")
	end
end, true)

-- Stall detection: monitors metadata phase and output file growth.
-- Two retries means up to three attempts total.
local function stalled_bytes()
	if destination == "" then return 0 end
	local total = 0
	for _, ext in ipairs({".mkv", ".mka", ".temp.mkv", ".temp.mka", ".info.json"}) do
		local info = utils.file_info(destination .. ext)
		if info and info.size then total = total + info.size end
	end
	return total
end

stallWatchdog = mp.add_periodic_timer(1, function()
	if caught or downloadFailed or nextFile == "" then
		stallWatchdog:kill()
		return
	end
	local bytes = stalled_bytes()
	if bytes ~= stallLastBytes then
		stallLastBytes = bytes
		stallLastChange = os.time()
		return
	end
	local timeout = tonumber(mp.get_opt(mp.get_script_name() .. "-stall_timeout") or opts.stall_timeout) or 120
	if timeout <= 0 then return end
	if os.time() - stallLastChange < timeout then return end
	local url = nextFile
	local index = nextIndex
	local max_retry = tonumber(mp.get_opt(mp.get_script_name() .. "-max_retries") or opts.max_retries) or 2
	max_retry = math.max(0, math.min(2, math.floor(max_retry)))
	local count = stallRetries[url] or 0
	local enabled_retry = mp.get_opt(mp.get_script_name() .. "-retry_stalled") or opts.retry_stalled
	if not is_true(enabled_retry) or count >= max_retry then
		stallWatchdog:kill()
		apply_fault_policy("Stalled download", nil)
		return
	end
	if index == nil or mp.get_property("playlist/" .. index .. "/filename") ~= url then
		stallWatchdog:kill()
		return
	end
	stallRetries[url] = count + 1
	print(string.format("[ytdl_preload] Stalled URL retry %d/%d: %s", count + 1, max_retry, url))
	notify_osd("Preload stalled, retry " .. (count + 1) .. "/" .. max_retry, 3)
	abort_downloads()
	if title ~= "" then deletePreload(title, false) end
	if dvID ~= "" then chaptersByID[dvID] = nil end
	reset_preload_state()
	mp.add_timeout(0.1, function()
		if mp.get_property("playlist/" .. index .. "/filename") == url then
			DL()
		elseif preloading_first then
			release_first_hook()
		end
	end)
end, true)

--from ytdl_hook
mp.add_hook("on_preloaded", 10, function()
	local path = mp.get_property("path") or ""
	if string.find(path, cachePath, 1, true) then
		local file_opts = mp.get_property_native("file-local-options/script-opt")
		local id = ""
		if type(file_opts) == "table" then
			id = file_opts["ytdl_preload-id"] or ""
		elseif type(file_opts) == "string" then
			id = file_opts:match("ytdl_preload%-id=([^,]+)") or ""
		end
		if id == "" then
			id = mp.get_opt("ytdl_preload-id") or ""
		end

		local saved_chapters = chaptersByPath[path] or (id ~= "" and chaptersByID[id])
		if saved_chapters and next(saved_chapters) ~= nil then
			mp.set_property_native("chapter-list", saved_chapters)
			mp.set_property_native("user-data/stucker/chapters", saved_chapters)
		end
		chaptersByPath[path] = nil
		if id ~= "" then
			chaptersByID[id] = nil
		end
	end
end)
--end ytdl_hook

local function split_cli_args(str)
	local args = {}
	local i = 1
	local len = #str
	while i <= len do
		while i <= len and str:sub(i, i):match("%s") do
			i = i + 1
		end
		if i > len then break end
		local buf = {}
		local quote = nil
		while i <= len do
			local c = str:sub(i, i)
			if quote then
				if c == quote then
					quote = nil
				else
					table.insert(buf, c)
				end
			else
				if c == '"' or c == "'" then
					quote = c
				elseif c:match("%s") then
					break
				else
					table.insert(buf, c)
				end
			end
			i = i + 1
		end
		table.insert(args, table.concat(buf))
	end
	return args
end

-- Derive yt-dlp's ffmpeg directory from the configured executable.
-- Keep explicit --ffmpeg-location from ytdl_opt or ytdl-raw-options authoritative.
local function configured_ffmpeg_location()
	local configured = tostring(mp.get_opt(mp.get_script_name() .. "-ffmpeg_path") or opts.ffmpeg_path or "ffmpeg")
	configured = configured:gsub('^"(.*)"$', '%1')
	if configured == "" or configured:lower() == "ffmpeg" or configured:lower() == "ffmpeg.exe" then return nil end
	local directory = configured:match("^(.*)[/\\][^/\\]+$")
	if not directory or directory == "" then return nil end
	return directory
end

local function has_ffmpeg_location(args)
	for _, value in ipairs(args) do
		if value == "--ffmpeg-location" or value:match("^%-%-ffmpeg%-location=") then
			return true
		end
	end
	return false
end

local function addOPTS(old, fdrop)
	local has_referer = false
	for i = 1, 99 do
		local opt = mp.get_opt(mp.get_script_name() .. "-ytdl_opt" .. i)
		if opt ~= nil then
			additionalOpts["ytdl_opt" .. i] = opt
		else
			additionalOpts["ytdl_opt" .. i] = opts["ytdl_opt" .. i] or ""
		end
	end
	for i = 1, 99 do
		local v = additionalOpts["ytdl_opt" .. i]
		if v and v ~= "" then
			if v:match("^%-%-referer") or v:match("[Rr]eferer:") then
				has_referer = true
			end
			local eq_key, eq_val = v:match("^(%-%-?[^=%s]+)=(.+)$")
			if eq_key and eq_val then
				if not fdrop or (eq_key ~= "-f" and eq_key ~= "--format") then
					eq_val = eq_val:gsub('^"(.*)"$', '%1'):gsub("^'(.*)'$", "%1")
					table.insert(old, eq_key)
					table.insert(old, eq_val)
				end
			else
				local tokens = split_cli_args(v)
				local skip_next = false
				for idx, tok in ipairs(tokens) do
					if skip_next then
						skip_next = false
					elseif fdrop and (tok == "-f" or tok == "--format") then
						skip_next = true
					elseif not fdrop or (not tok:match("^%-f=") and not tok:match("^%-%-format=")) then
						table.insert(old, tok)
					end
				end
			end
		end
	end

	local raw_opts = mp.get_property_native("ytdl-raw-options")
	if raw_opts and type(raw_opts) == "table" then
		local sorted_keys = {}
		for k in pairs(raw_opts) do
			if k ~= "" then
				table.insert(sorted_keys, k)
			end
		end
		table.sort(sorted_keys)
		for _, k in ipairs(sorted_keys) do
			local v = raw_opts[k]
			if k == "referer" or (k:match("^add%-headers?") and tostring(v):match("[Rr]eferer:")) then
				has_referer = true
			end
			if v ~= nil and v ~= "" then
				table.insert(old, "--" .. k .. "=" .. tostring(v))
			else
				table.insert(old, "--" .. k)
			end
		end
	end

	if not has_referer then
		local ref = mp.get_property("referrer")
		if not ref or ref == "" then
			local headers = mp.get_property_native("http-header-fields")
			if headers and type(headers) == "table" then
				for _, h in ipairs(headers) do
					ref = h:match("^[Rr]eferer:%s*(.+)$")
					if ref and ref ~= "" then
						break
					end
				end
			end
		end
		if (not ref or ref == "") and autoReferer ~= "" then
			ref = autoReferer
		end
		if ref and ref ~= "" then
			table.insert(old, "--referer")
			table.insert(old, ref)
		end
	end

	local location = configured_ffmpeg_location()
	if location and not has_ffmpeg_location(old) then
		table.insert(old, "--ffmpeg-location")
		table.insert(old, location)
	end
	return old
end

local lastEnabledOpt = mp.get_opt("enable_ytdl_preload")
local enabled = not is_false(lastEnabledOpt)

local lastExpandOpt = mp.get_opt("expand_playlist_preload")
local expandPlaylist = not is_false(lastExpandOpt)

local function is_domain_in_list(url, opt_key)
    local override = mp.get_opt(mp.get_script_name() .. "-" .. opt_key)
    if override == nil then override = mp.get_opt(opt_key) end
    local rules = override ~= nil and override or opts[opt_key]
    return matches_url_rules(url, rules)
end

local function should_preload_first(url)
	-- Otomatis no (false) jika domain masuk ke exclude_preload
	if is_domain_in_list(url, "exclude_preload") then
		return false
	end

	local raw = togglePreloadFirst
	if raw == "" then
		local opt_val = mp.get_opt(mp.get_script_name() .. "-preload_first")
		raw = (opt_val ~= nil) and tostring(opt_val) or tostring(opts.preload_first or "false")
	end
	raw = raw:lower():gsub("^%s+", ""):gsub("%s+$", "")

	if raw == "" or raw == "false" or raw == "no" or raw == "none" then
		return false
	end
	if raw == "true" or raw == "yes" or raw == "all" then
		return true
	end

	return matches_url_rules(url, raw)
end

local function rename_generic_files(old_base, new_base)
	if old_base == new_base then return old_base end
	local entries = utils.readdir(cachePath, "files")
	if not entries then return old_base end
	local moves = {}
	local prefix = old_base .. "."
	for _, entry in ipairs(entries) do
		if entry:sub(1, #prefix) == prefix then
			local src = cachePath .. pathSep .. entry
			local dst = cachePath .. pathSep .. new_base .. entry:sub(#prefix + 1)
			if utils.file_info(dst) then return old_base end
			table.insert(moves, {src = src, dst = dst})
		end
	end
	if #moves == 0 then return old_base end
	local done = {}
	for _, move in ipairs(moves) do
		if not os.rename(move.src, move.dst) then
			for i = #done, 1, -1 do os.rename(done[i].dst, done[i].src) end
			return old_base
		end
		table.insert(done, move)
	end
	return new_base
end

local function download_files(_, result, _, pre_snapshot)
	JsonDownloadHandle = nil
	if not result then
		apply_fault_policy("Metadata subprocess error", pre_snapshot)
		return
	end
	if result.killed_by_us then
		cleanup_new_orphan_files(pre_snapshot)
		print("killed")
		return
	end

	local current_next = nextIndex and mp.get_property("playlist/" .. nextIndex .. "/filename")
	if not nextIndex or current_next ~= nextFile then
		cleanup_new_orphan_files(pre_snapshot)
		if preloading_first then
			release_first_hook()
		end
		reset_preload_state()
		return
	end

	local stderr_str = result.stderr or ""
	local stdout_str = result.stdout or ""
	local json = utils.parse_json(stdout_str)

	if (result.status ~= nil and result.status ~= 0) or stderr_str:find("ERROR:") then
		print((stderr_str:gsub("%s+$", "")))
		local reason = "Metadata error"
		if stderr_str:lower():find("unsupported url") then
			reason = "Unsupported URL"
		elseif stderr_str:match("HTTP Error (%d+)") then
			reason = "HTTP " .. stderr_str:match("HTTP Error (%d+)")
		end
		apply_fault_policy(reason, pre_snapshot)
		return
	end

	if not json then
		print("failed to parse yt-dlp json output")
		apply_fault_policy("Unreadable metadata", pre_snapshot)
		return
	end

	local currentExpandOpt = mp.get_opt("expand_playlist_preload")
	if currentExpandOpt ~= lastExpandOpt then
		lastExpandOpt = currentExpandOpt
		expandPlaylist = not is_false(currentExpandOpt)
	end

	if json._type == "playlist" then
		cleanup_new_orphan_files(pre_snapshot)
		local check_url = json.webpage_url or nextFile or ""
		if not expandPlaylist or is_domain_in_list(check_url, "exclude_expand") then
			print("playlist detected (or excluded domain). abort preload")
			if preloading_first then
				release_first_hook()
			end
			reset_preload_state()
			return
		end

		if json.entries and #json.entries > 0 then
			local base_url = json.webpage_url or nextFile
			autoReferer = base_url
			autoRefererOrigin = base_url:match("^(https?://[^/]+)") or ""

			local resolved_entries = {}
			for _, entry in ipairs(json.entries) do
				local resolved = resolve_playlist_entry_url(entry, base_url, autoRefererOrigin, json.ie_key)
				if resolved then
					table.insert(resolved_entries, {
						url = resolved,
						title = entry.title
					})
				end
			end

			if #resolved_entries == 0 then
				print("playlist expansion yielded no valid entry URLs; falling back to native playback")
				if nextFile and nextFile ~= "" then
					failedUrls[nextFile] = true
				end
				if preloading_first then
					release_first_hook()
				end
				reset_preload_state()
				return
			end

			print("playlist detected. expanding " .. #resolved_entries .. " valid entries")
			local insert_pos = nextIndex
			local current_ref = mp.get_property("referrer") or ""
			local active_ref = (current_ref ~= "" and current_ref) or autoReferer

			is_modifying_playlist = true
			for _, item in ipairs(resolved_entries) do
				local load_opts = {}
				if item.title and item.title ~= "" then
					table.insert(load_opts, "force-media-title=%" .. #item.title .. "%" .. item.title)
				end
				if active_ref and active_ref ~= "" then
					table.insert(load_opts, "referrer=%" .. #active_ref .. "%" .. active_ref)
				end

				mp.command_native({
					name = "loadfile",
					url = item.url,
					flags = "insert-at",
					index = insert_pos,
					options = table.concat(load_opts, ",")
				})
				insert_pos = insert_pos + 1
			end

			mp.commandv("playlist-remove", insert_pos)
			is_modifying_playlist = false
			reset_preload_state()
			DL()
		else
			print("empty playlist detected. abort preload")
			if preloading_first then
				release_first_hook()
			end
			reset_preload_state()
		end
		return
	end

	local max_dur = tonumber(opts.max_duration) or 0
	if max_dur > 0 and json.duration and tonumber(json.duration) and tonumber(json.duration) > max_dur then
		cleanup_new_orphan_files(pre_snapshot)
		print(string.format("---skipping preload: video duration (%.0fs) exceeds max_duration (%ds)---", tonumber(json.duration), max_dur))
		if nextFile and nextFile ~= "" then
			failedUrls[nextFile] = true
		end
		if preloading_first then
			release_first_hook()
		end
		reset_preload_state()
		return
	end

	local req_dl = json.requested_downloads and json.requested_downloads[1]
	if not req_dl or not req_dl.filename or not req_dl.infojson_filename then
		print("missing download metadata from yt-dlp")
		apply_fault_policy("Missing download metadata", pre_snapshot)
		return
	end

	local raw_dest = string.match(req_dl.filename, "(.+)%.[^%.]+$") or req_dl.filename
	local _, raw_title = utils.split_path(raw_dest)
	local infojson_path = req_dl.infojson_filename

	-- Disambiguate generic IDs/titles (e.g., index [index]) using URL hash so distinct URLs never collide
	if is_generic_id(json.episode_id or json.id) and nextFile and nextFile ~= "" then
		local url_tag = hash_url(nextFile)
		local unique_title = raw_title .. " [" .. url_tag .. "]"
		raw_title = rename_generic_files(raw_title, unique_title)
		infojson_path = cachePath .. pathSep .. raw_title .. ".info.json"
		dvID = url_tag
	else
		dvID = preferred_media_id(json, nextFile)
	end

	title = raw_title
	destination = cachePath .. pathSep .. title
	cleanTitle = json.title or title
	chaptersByID[dvID] = build_chapters(json)
	if nextFile and nextFile ~= "" then
		urlCacheIndex[nextFile] = title
	end

	local has_temp_mkv = utils.file_info(cachePath .. pathSep .. title .. ".temp.mkv") ~= nil
	local has_temp_mka = utils.file_info(cachePath .. pathSep .. title .. ".temp.mka") ~= nil
	if not has_temp_mkv and not has_temp_mka then
		local cached_base, cached_has_mka = find_cached_media(title, dvID)
		if cached_base then
			print("cache hit! loading existing preloaded file without re-downloading: " .. cached_base)
			fAudio = cached_has_mka and "cached" or ""
			load_files(cached_base, cachePath .. pathSep .. cached_base, cached_has_mka, true)
			return
		end
	end

	os.remove(cachePath .. pathSep .. title .. ".mkv")
	os.remove(cachePath .. pathSep .. title .. ".temp.mkv")
	os.remove(cachePath .. pathSep .. title .. ".mka")
	os.remove(cachePath .. pathSep .. title .. ".temp.mka")

	local fVideo = json.format_id or ""
	fAudio = ""
	videoDone = false
	audioDone = true
	downloadFailed = false

	if fVideo == "" then
		print("no format_id returned by yt-dlp")
		apply_fault_policy("No video format found", pre_snapshot)
		return
	end

	local currentSession = downloadSession
	local _, plus_count = fVideo:gsub("%+", "")
	local target_url = json.webpage_url or nextFile or ""
	local use_single_process = should_single_download(target_url) or (plus_count > 1)

	if use_single_process then
		-- Single yt-dlp process mode (sequential download & merge into a single .mkv file)
		fAudio = ""
		audioDone = true
		local args = {
			ytdl,
			"--no-continue",
			"--force-overwrites",
			"-f", fVideo,
			"--merge-output-format", "mkv",
			restrictFilenames,
			"--no-playlist",
			"--no-part",
			"-o", cachePath .. pathSep .. title .. ".mkv",
			"--load-info-json", infojson_path
		}
		args = addOPTS(args, true)
		VideoDownloadHandle = mp.command_native_async({
			name = "subprocess",
			args = args,
			playback_only = false
		}, function(_, res, _)
			if currentSession ~= downloadSession then return end
			VideoDownloadHandle = nil
			if not res or res.killed_by_us or res.status ~= 0 then
				handle_download_failure("Download/Merge error")
			else
				videoDone = true
			end
		end)
	else
		-- Parallel mode (separate .mkv video + .mka audio downloads)
		if plus_count == 1 then
			fAudio = string.match(fVideo, "%+([^/]+)") or ""
			fVideo = string.match(fVideo, "([^/+]+)%+") or fVideo
			if fAudio ~= "" then
				audioDone = false
				local args = {
					ytdl,
					"--no-continue",
					"--force-overwrites",
					"-q",
					"-f", fAudio,
					"--remux-video", "mka",
					restrictFilenames,
					"--no-playlist",
					"--no-part",
					"-o", cachePath .. pathSep .. title .. ".audio.%(ext)s",
					"--load-info-json", infojson_path
				}
				args = addOPTS(args, true)
				AudioDownloadHandle = mp.command_native_async({
					name = "subprocess",
					args = args,
					playback_only = false
				}, function(_, res, _)
					if currentSession ~= downloadSession then return end
					AudioDownloadHandle = nil
					if not res or res.killed_by_us or res.status ~= 0 then
						handle_download_failure("Audio error")
					else
						os.rename(cachePath .. pathSep .. title .. ".audio.mka", cachePath .. pathSep .. title .. ".mka")
						audioDone = true
					end
				end)
			end
		end

		local args = {
			ytdl,
			"--no-continue",
			"--force-overwrites",
			"-f", fVideo,
			"--remux-video", "mkv",
			restrictFilenames,
			"--no-playlist",
			"--no-part",
			"-o", cachePath .. pathSep .. title .. ".video.%(ext)s",
			"--load-info-json", infojson_path
		}
		args = addOPTS(args, true)
		VideoDownloadHandle = mp.command_native_async({
			name = "subprocess",
			args = args,
			playback_only = false
		}, function(_, res, _)
			if currentSession ~= downloadSession then return end
			VideoDownloadHandle = nil
			if not res or res.killed_by_us or res.status ~= 0 then
				handle_download_failure("Video error")
			else
				os.rename(cachePath .. pathSep .. title .. ".video.mkv", cachePath .. pathSep .. title .. ".mkv")
				videoDone = true
			end
		end)
	end

	waits = 0
	stallLastBytes = -1
	stallLastChange = os.time()
	waiter:resume()
end

local function get_preload_ahead()
	local raw = mp.get_opt(mp.get_script_name() .. "-preload_ahead")
	if raw == nil then raw = opts.preload_ahead end
	local n = tonumber(raw) or 1
	if n ~= n then n = 1 end
	return math.max(1, math.min(20, math.floor(n)))
end

local function is_preload_candidate(url)
	if not url or url == "" or failedUrls[url] then return false end
	if is_domain_in_list(url, "exclude_preload") then return false end
	local clean = (url:match("^([^?#]+)") or ""):lower()
	if clean:match("%.zip$") or clean:match("%.rar$") or clean:match("%.7z$") or clean:match("%.cb[zr]$") then return false end
	for pat in opts.url_patterns:gmatch("[^,]+") do
		if url:match(pat) then return true end
	end
	return false
end

continue_queue = function()
	if not preloading_first and get_preload_ahead() > 1 then
		mp.add_timeout(0, function() if not preloading_first then DL() end end)
	end
end

DL = function()
	if not ffmpeg_available then
		if preloading_first then release_first_hook() end
		return
	end
    if unsafe_temp_disabled then
        if preloading_first then release_first_hook() end
        return
    end
	local currentEnabledOpt = mp.get_opt("enable_ytdl_preload")
	if currentEnabledOpt ~= lastEnabledOpt then
		lastEnabledOpt = currentEnabledOpt
		enabled = not is_false(currentEnabledOpt)
	end

	local index = tonumber(mp.get_property("playlist-pos"))
	local count = tonumber(mp.get_property("playlist-count"))
	if not index or not count or index < 0 then
		if preloading_first then release_first_hook() end
		return
	end

	local target_idx
	if preloading_first then
		target_idx = index
	else
		if count <= 1 then return end
		local depth = get_preload_ahead()
		local loop_playlist = mp.get_property("loop-playlist")
		local loop_enabled = loop_playlist == "inf" or loop_playlist == "force"
		for offset = 1, math.min(depth, count - 1) do
			local candidate = index + offset
			if candidate >= count then
				if loop_enabled then candidate = candidate % count else break end
			end
			if candidate ~= index then
				local url = mp.get_property("playlist/" .. candidate .. "/filename")
				if is_preload_candidate(url) then
					target_idx = candidate
					break
				end
			end
		end
		if not target_idx then return end
	end

	local nextItem = mp.get_property("playlist/" .. target_idx .. "/filename")
	local is_supported = false
	if nextItem then
		for pat in opts.url_patterns:gmatch("[^,]+") do
			if nextItem:match(pat) then
				is_supported = true
				break
			end
		end
	end
	if not enabled or not is_supported then
		if preloading_first then release_first_hook() end
		return
	end

	if failedUrls[nextItem] then
		if preloading_first then release_first_hook() end
		return
	end

	if autoRefererOrigin ~= "" and (nextItem:match("^(https?://[^/]+)") or ""):lower() ~= autoRefererOrigin:lower() then
		autoReferer = ""
		autoRefererOrigin = ""
	end

	local cleanPath = nextItem:match("^([^?#]+)")
	if cleanPath then
		cleanPath = cleanPath:lower()
		if cleanPath:match("%.zip$") or cleanPath:match("%.rar$") or cleanPath:match("%.7z$") or cleanPath:match("%.cb[zr]$") then
			if preloading_first then release_first_hook() end
			return
		end
	end

	if is_domain_in_list(nextItem, "exclude_preload") then
		print("preload disabled for excluded domain: " .. nextItem)
		if preloading_first then release_first_hook() end
		return
	end

	-- If already preloading this exact target entry, keep running
	if not caught and nextIndex == target_idx and nextFile == nextItem then
		return
	end

	-- If queue shifted or target URL changed mid-preload, cancel stale preload and start fresh
	if not caught and (nextIndex ~= target_idx or nextFile ~= nextItem) then
		abort_downloads()
		local is_ready = (title ~= "") and videoDone and (fAudio == "" or audioDone)
		if title ~= "" and not is_ready then
			deletePreload(title, false)
		end
		if dvID ~= "" and not is_ready then
			chaptersByID[dvID] = nil
		end
		reset_preload_state()
	end

	nextIndex = target_idx
	nextFile = nextItem
	downloadFailed = false
	if nextFile and caught then
		caught = false

		local mapped_base = urlCacheIndex[nextFile]
		local quick_id = extract_video_id(nextFile)
		if mapped_base or quick_id then
			local cached_base, cached_has_mka = find_cached_media(mapped_base, quick_id)
			if cached_base then
				local has_temp = utils.file_info(cachePath .. pathSep .. cached_base .. ".temp.mkv") ~= nil
					or utils.file_info(cachePath .. pathSep .. cached_base .. ".temp.mka") ~= nil
				if not has_temp then
					print("fast cache hit! loading directly: " .. cached_base)
					local info_path = cachePath .. pathSep .. cached_base .. ".info.json"
					local info_f = io.open(info_path, "r")
					if info_f then
						local raw_json = info_f:read("*a")
						info_f:close()
						local parsed = utils.parse_json(raw_json)
						if parsed then
							cleanTitle = parsed.title or cached_base
							dvID = preferred_media_id(parsed, nextFile)
							chaptersByID[dvID] = build_chapters(parsed)
						end
					end
					if dvID == "" then dvID = quick_id or "" end
					fAudio = cached_has_mka and "cached" or ""
					load_files(cached_base, cachePath .. pathSep .. cached_base, cached_has_mka, true)
					return
				end
			end
		end

		mp.enable_messages("info")
		if ytdl == "" then
			findYTDLP()
		end
		local pre_snapshot = snapshot_cache_files()
		local args = {
			ytdl,
			"--dump-single-json",
			"--write-info-json",
			"--write-subs",
			"--no-simulate",
			"--skip-download",
			restrictFilenames,
			"--flat-playlist",
			"--parse-metadata", "%(episode_id,id)s:%(id)s",
			"--no-part",
			"-o", cachePath .. pathSep .. "%(title)s [%(id)s].%(ext)s",
			nextFile
		}
		args = addOPTS(args, false)
		local getFormat = true
		for _, v in pairs(args) do
			if v == "-f" or v == "--format" or v:match("^%-%-format=") or v:match("^%-f=") then
				getFormat = false
			end
		end
		local opt_format = mp.get_opt(mp.get_script_name() .. "-format")
		local raw_format = (opt_format ~= nil) and opt_format or opts.format
		local current_format = (raw_format ~= nil and raw_format ~= "") and raw_format or mp.get_property("ytdl-format")
		if getFormat and current_format ~= nil and current_format ~= "" then
			table.insert(args, "-f")
			table.insert(args, current_format)
		end

		downloadSession = downloadSession + 1
		stallLastBytes = -1
		stallLastChange = os.time()
		if is_true(mp.get_opt(mp.get_script_name() .. "-retry_stalled") or opts.retry_stalled) then stallWatchdog:resume() end
		local currentSession = downloadSession

		JsonDownloadHandle = mp.command_native_async({
			name = "subprocess",
			args = args,
			capture_stdout = true,
			capture_stderr = true,
			playback_only = false
		}, function(suc, res, err)
			if currentSession ~= downloadSession then return end
			download_files(suc, res, err, pre_snapshot)
		end)
	end
end

mp.add_hook("on_load", 10, function(hook)
	if not ffmpeg_available then return end
	if not enabled then
		return
	end

	-- All selected playlist entries are eligible, regardless of index.
	-- This works with uosc, playlistmanager and native mpv selection.
	local pos = tonumber(mp.get_property("playlist-pos"))
	if not pos or pos < 0 then return end

	local path = mp.get_property("path") or ""
	-- Match cache directory prefix, not an arbitrary substring.
	local is_cached_path = path:sub(1, #cachePath + 1) == cachePath .. pathSep
	if path == "" or is_cached_path or path == first_url_handled then
		return
	end

	if not should_preload_first(path) then
		return
	end

	first_url_handled = path
	preloading_first = true
	first_load_hook = hook
	hook:defer()
	notify_osd("Preloading selected playlist entry before playback...", 4)
	DL()
end)

mp.add_hook("on_unload", 50, function()
	-- Permit selecting the same URL again after unloading it.
	first_url_handled = ""
	if is_modifying_playlist then return end

	if preloading_first then
		release_first_hook()
	end

	local next_target_url = (nextIndex ~= nil) and mp.get_property("playlist/" .. nextIndex .. "/filename") or nil

	if not caught and nextIndex ~= nil and next_target_url == nextFile then
		return
	end

	abort_downloads()
	local is_ready = (title ~= "") and videoDone and (fAudio == "" or audioDone)
	if title ~= "" and not is_ready then
		deletePreload(title, false)
	end
	if dvID ~= "" and not is_ready then
		chaptersByID[dvID] = nil
	end
	reset_preload_state()
end)

mp.observe_property("playlist-count", "number", function(_, count)
	if is_modifying_playlist or preloading_first then return end
	if count and count > 1 then
		DL()
	end
end)

mp.observe_property("playlist-pos", "number", function(_, pos)
	if is_modifying_playlist or preloading_first then return end
	if pos and pos >= 0 then
        schedule_previous_cleanup()
		DL()
	end
end)

mp.register_event("file-loaded", function()
    schedule_previous_cleanup()
    DL()
end)

local function clearCacheDir(mode)
    if unsafe_temp_disabled then return end
	local entries = utils.readdir(cachePath, "files")
	if entries then
		for _, entry in ipairs(entries) do
			if mode == "json" then
				if entry:lower():match("%.json$") then
					os.remove(cachePath .. pathSep .. entry)
				end
			else
				os.remove(cachePath .. pathSep .. entry)
			end
		end
	end
end

local function clearExpiredCache()
    if unsafe_temp_disabled then return end
	local entries = utils.readdir(cachePath, "files")
	if not entries then return end
	local now = os.time()
	local raw_age = mp.get_opt(mp.get_script_name() .. "-cache_max_age") or opts.cache_max_age
	local min_age_seconds = tonumber(raw_age) or 3600

	for _, entry in ipairs(entries) do
		local full_path = cachePath .. pathSep .. entry
		local info = utils.file_info(full_path)
		local playing = mp.get_property("path") or ""
		local active = destination ~= "" and full_path:sub(1, #destination + 1) == destination .. "."
		if info and info.mtime and (now - info.mtime) > min_age_seconds and full_path ~= playing and not active then
			os.remove(full_path)
		end
	end
end

mp.register_event("shutdown", function()
	if preloading_first then
		release_first_hook()
	end
	abort_downloads()

	local is_ready = (title ~= "") and videoDone and (fAudio == "" or audioDone)
	if title ~= "" and not is_ready then
		deletePreload(title, false)
	end
	chaptersByID = {}
	chaptersByPath = {}
	urlCacheIndex = {}

	local raw_opt = mp.get_opt(mp.get_script_name() .. "-clear_cache_on_exit") or opts.clear_cache_on_exit
	local clear_opt = tostring(raw_opt):lower()

	if clear_opt == "all" or is_true(clear_opt) then
		clearCacheDir("all")
		return
	elseif clear_opt == "json" then
		clearCacheDir("json")
	end

	clearExpiredCache()
end)

local startup_opt = mp.get_opt(mp.get_script_name() .. "-clear_cache_on_startup") or opts.clear_cache_on_startup
if is_true(startup_opt) and not unsafe_temp_disabled then
	clearExpiredCache()
	os.remove(cachePath .. pathSep .. "temp.files")
end

mp.add_key_binding("Y", "toggle_ytdl_preload", function()
	enabled = not enabled
	if enabled == true then
		failedUrls = {}
		DL()
	end
	mp.osd_message("enable_ytdl_preload=" .. tostring(enabled))
end)

mp.add_key_binding("Alt+y", "toggle_expand_playlist", function()
	expandPlaylist = not expandPlaylist
	mp.osd_message("expand_playlist_preload=" .. tostring(expandPlaylist))
end)

mp.add_key_binding("Alt+p", "toggle_preload_first", function()
	local current_path = mp.get_property("path") or ""
	local next_state = not should_preload_first(current_path)
	togglePreloadFirst = tostring(next_state)
	mp.osd_message("preload_first=" .. tostring(togglePreloadFirst))
end)

local fault_modes = { "false", "direct", "non-youtube", "true" }
mp.add_key_binding("Ctrl+f", "toggle_keep_faults", function()
	local current = get_raw_keep_faults():lower()
	local next_mode = "direct"
	for i, mode in ipairs(fault_modes) do
		if current == mode then
			next_mode = fault_modes[(i % #fault_modes) + 1]
			break
		end
	end
	toggleFaults = next_mode
	mp.osd_message("keep_faults=" .. tostring(toggleFaults))
end)
