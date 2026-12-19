----------------------
-- #example ytdl_preload.conf
-- # make sure lines do not have trailing whitespace
-- # ytdl_opt has no sanity check and should be formatted exactly how it would appear in yt-dlp CLI, they are split into a key/value pair on whitespace
-- # at least on Windows, do not escape '\' in temp, just use a single one for each divider

-- temp=D:\ytdl
-- subdir=
-- keep_faults=no
-- clear_cache_on_exit=no
-- clear_cache_on_startup=no
-- single_download=no
-- exclude_expand=
-- exclude_preload=
-- url_patterns=^https?://,^ftps?://
-- wait_timeout=45
-- max_duration=1800
-- osd_notifications=yes
-- ytdl_opt1=--audio-multistreams
-- ytdl_opt2=--video-multistreams
-- ytdl_opt3=-N 5
-- ytdl_opt4=--postprocessor-args "Merger:-disposition:v:1 0 -disposition:a:1 0"
-- ytdl_opt5=--sub-langs en.*,id.*,ja.*
-- ytdl_opt#=etc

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

local opts = {
	temp = platform_is_windows and os.getenv("TEMP") or "/tmp",
	subdir = "ytdl",
	format = "",
	keep_faults = tostring(mp.get_opt(mp.get_script_name() .. "-keep_faults") or "false"),
	clear_cache_on_exit = "false",
	clear_cache_on_startup = "false",
	exclude_expand = "",
	exclude_preload = "",
	url_patterns = "^https?://,^ftps?://",
	wait_timeout = 30, -- wait timeout in seconds (default 30 seconds, 0 = unlimited)
	max_duration = 1800, -- maximum video duration in seconds to preload (default 1800 seconds = 30 minutes, 0 = unlimited)
	osd_notifications = "true", -- show OSD notifications when preload finishes or fails (yes/no)
	single_download = "false" -- download and mux video+audio in a single yt-dlp process into one .mkv instead of parallel .mkv + .mka (yes/no)
}
local toggleFaults = ""
for i = 1, 99 do
	opts["ytdl_opt" .. i] = ""
end
options.read_options(opts, mp.get_script_name())

local function notify_osd(msg_text, duration_sec)
	local raw_osd = mp.get_opt(mp.get_script_name() .. "-osd_notifications") or opts.osd_notifications
	if is_true(raw_osd) then
		mp.osd_message(msg_text, duration_sec or 3)
	end
end

if opts.temp == nil or opts.temp == "" then
	opts.temp = platform_is_windows and "C:\\temp" or "/tmp"
end
opts.temp = opts.temp:gsub("[/\\]+$", "")

if opts.subdir ~= nil and opts.subdir ~= "" then
	local clean_subdir = opts.subdir:gsub("^[/\\]+", ""):gsub("[/\\]+$", "")
	if clean_subdir ~= "" and not opts.temp:lower():match("[/\\]" .. clean_subdir:lower():gsub("([%.%+%-%*%?%[%]%^%$%(%)%%])", "%%%1") .. "$") then
		opts.temp = opts.temp .. pathSep .. clean_subdir
	end
end

local additionalOpts = {}
for k, v in pairs(opts) do
	if k:match("^ytdl_opt%d+$") and v ~= "" then
		additionalOpts[k] = v
	end
end
local cachePath = mp.command_native({"expand-path", opts.temp})

local restrictFilenames = platform_is_windows and "--windows-filenames" or "--no-windows-filenames"
local chaptersByID = {}
local filesToDelete = {}
local watchedFiles = {}
local AudioDownloadHandle = nil
local VideoDownloadHandle = nil
local JsonDownloadHandle = nil
local skipInitial = false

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

local title = ""
local cleanTitle = ""
local destination = ""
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
local failedUrls = {}
local activePreloadBase = ""

local function deletePreload(file, has_ext)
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
	if not active_ref or active_ref == "" then
		active_ref = autoReferer
	end
	if active_ref and active_ref ~= "" then
		table.insert(fallback_opts, "referrer=%" .. #active_ref .. "%" .. active_ref)
	end
	return table.concat(fallback_opts, ",")
end

local function replace_playlist_entry(idx, url, load_opts)
	if not idx then return end
	local count = tonumber(mp.get_property("playlist-count")) or 0
	if idx < 0 or idx >= count then
		return
	end
	is_modifying_playlist = true
	mp.command_native({
		name = "loadfile",
		url = url,
		flags = "insert-at",
		index = idx,
		options = load_opts or ""
	})
	mp.commandv("playlist-remove", idx + 1)
	is_modifying_playlist = false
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
		if mkv_info and mkv_info.size and mkv_info.size > 0 then
			local mka_info = utils.file_info(cachePath .. pathSep .. target_title .. ".mka")
			local has_mka = (mka_info ~= nil and mka_info.size ~= nil and mka_info.size > 0)
			return target_title, has_mka
		end
	end

	if video_id and video_id ~= "" then
		local suffix = "[" .. video_id .. "].mkv"
		local suffix_len = #suffix
		for _, entry in ipairs(entries) do
			if #entry > suffix_len and entry:sub(-suffix_len) == suffix then
				local base = entry:gsub("%.mkv$", "")
				local mkv_info = utils.file_info(cachePath .. pathSep .. entry)
				if mkv_info and mkv_info.size and mkv_info.size > 0 then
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
	local opts_str = audio .. subs .. "force-media-title=%" .. #displayTitle .. "%" .. displayTitle .. ",demuxer-max-back-bytes=1MiB,demuxer-max-bytes=3MiB,ytdl=no,script-opt=ytdl_preload-id=" .. dvID
	replace_playlist_entry(nextIndex, fdestination .. ".mkv", opts_str)

	if is_from_cache then
		notify_osd("Loaded from cache: " .. format_osd_title(displayTitle), 3)
	else
		notify_osd("Preload complete: " .. format_osd_title(displayTitle), 3)
	end

	nextIndex = nil
	caught = true
	title = ""
	cleanTitle = ""
	fAudio = ""
	activePreloadBase = ""
end

local function handle_download_failure(reason_msg)
	if downloadFailed then return end
	downloadFailed = true
	if nextFile and nextFile ~= "" then
		failedUrls[nextFile] = true
	end
	print("error while downloading, reverting to url")
	local label = format_osd_title(cleanTitle ~= "" and cleanTitle or title)
	local reason = reason_msg or "Download error"
	if label ~= "" then
		notify_osd("Preload failed (" .. reason .. "): " .. label, 4)
	else
		notify_osd("Preload failed (" .. reason .. "), falling back to URL", 4)
	end

	abort_downloads()
	if title ~= "" then
		deletePreload(title, false)
	end
	if dvID ~= "" then
		chaptersByID[dvID] = nil
	end
	replace_playlist_entry(nextIndex, nextFile, build_fallback_opts())
	nextIndex = nil
	caught = true
	title = ""
	cleanTitle = ""
	fAudio = ""
	activePreloadBase = ""
end

local parsed_timeout = tonumber(opts.wait_timeout)
local max_waits = (parsed_timeout == nil) and (30 / 0.25) or ((parsed_timeout <= 0) and 0 or math.max(1, math.floor(parsed_timeout / 0.25)))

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
		print("---preload timeout reached, aborting and reverting to url---")
		handle_download_failure("Timeout")
	end
end, true)

--from ytdl_hook
mp.add_hook("on_preloaded", 10, function()
	local path = mp.get_property("path") or ""
	if string.find(path, cachePath, 1, true) then
		local _, loaded_file = utils.split_path(path)
		local base_name = loaded_file:gsub("%.[^%.]+$", "")
		if base_name ~= "" then
			watchedFiles[base_name] = true
			table.insert(filesToDelete, base_name)
		end

		local id = mp.get_opt("ytdl_preload-id") or ""
		local saved_chapters = chaptersByID[id]
		if saved_chapters and next(saved_chapters) ~= nil then
			mp.set_property_native("chapter-list", saved_chapters)
			mp.set_property_native("user-data/stucker/chapters", saved_chapters)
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

local function addOPTS(old, fdrop)
	local has_referer = false
	for i = 1, 99 do
		local opt = mp.get_opt(mp.get_script_name() .. "-ytdl_opt" .. i)
		if opt ~= nil then
			additionalOpts["ytdl_opt" .. i] = opt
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
		for k, v in pairs(raw_opts) do
			if k ~= "" then
				if k == "referer" or (k:match("^add%-headers?") and tostring(v):match("[Rr]eferer:")) then
					has_referer = true
				end
				table.insert(old, "--" .. k)
				if v ~= "" then
					table.insert(old, v)
				end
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

	return old
end

local lastEnabledOpt = mp.get_opt("enable_ytdl_preload")
local enabled = not is_false(lastEnabledOpt)

local lastExpandOpt = mp.get_opt("expand_playlist_preload")
local expandPlaylist = not is_false(lastExpandOpt)

local DL

local function extract_host(url)
	if not url or url == "" then return "" end
	local host = url:match("^[%a][%w%+%-%.]*://([^/:?#]+)")
	if not host then
		host = url:match("^([^/:?#]+)")
	end
	return (host or ""):lower()
end

local function is_domain_in_list(url, opt_key)
	if not url or url == "" then return false end
	local list = opts[opt_key] or ""
	local opt_val = mp.get_opt(opt_key) or mp.get_opt(mp.get_script_name() .. "-" .. opt_key)
	if opt_val and opt_val ~= "" then
		list = list ~= "" and (list .. "," .. opt_val) or opt_val
	end
	local host = extract_host(url)
	for domain in list:gmatch("[^,%s]+") do
		local clean_dom = domain:lower():gsub("^[%a][%w%+%-%.]*://", ""):gsub("/.*$", "")
		if clean_dom ~= "" then
			if host == clean_dom or (#host > #clean_dom and host:sub(-(#clean_dom + 1)) == "." .. clean_dom) then
				return true
			end
		end
	end
	return false
end

local function download_files(_, result, _)
	JsonDownloadHandle = nil
	if result.killed_by_us then
		print("killed")
		return
	end

	local current_next = nextIndex and mp.get_property("playlist/" .. nextIndex .. "/filename")
	if not nextIndex or current_next ~= nextFile then
		nextIndex = nil
		caught = true
		return
	end

	local json = utils.parse_json(result.stdout or "")

	if result.stderr and result.stderr ~= "" and result.stderr:find("ERROR") then
		print((result.stderr:gsub("%s+$", "")))
		if nextFile and nextFile ~= "" then
			failedUrls[nextFile] = true
		end
		if result.stderr:lower():find("unsupported url") then
			notify_osd("Preload failed: Unsupported URL", 4)
			nextIndex = nil
			caught = true
			return
		end
		local keep = opts.keep_faults
		local opt_keep = mp.get_opt(mp.get_script_name() .. "-keep_faults")
		if toggleFaults ~= "" then
			keep = toggleFaults
		elseif opt_keep ~= nil then
			keep = tostring(opt_keep)
		end
		if not is_true(keep) then
			print("removing faulty video (entry number: " .. (nextIndex + 1) .. ") from playlist")
			notify_osd("Preload failed: Removed faulty entry from playlist", 4)
			is_modifying_playlist = true
			mp.commandv("playlist-remove", nextIndex)
			is_modifying_playlist = false
		else
			print("keeping faulty video (entry number: " .. (nextIndex + 1) .. ") as URL")
			notify_osd("Preload failed: Keeping original URL", 4)
		end
		nextIndex = nil
		caught = true
		return
	end

	if not json then
		print("failed to parse yt-dlp json output")
		notify_osd("Preload failed: Unreadable metadata", 4)
		if nextFile and nextFile ~= "" then
			failedUrls[nextFile] = true
		end
		nextIndex = nil
		caught = true
		return
	end

	local currentExpandOpt = mp.get_opt("expand_playlist_preload")
	if currentExpandOpt ~= lastExpandOpt then
		lastExpandOpt = currentExpandOpt
		expandPlaylist = not is_false(currentExpandOpt)
	end

	if json._type == "playlist" then
		local check_url = json.webpage_url or nextFile or ""
		if not expandPlaylist or is_domain_in_list(check_url, "exclude_expand") then
			print("playlist detected (or excluded domain). abort preload")
			nextIndex = nil
			caught = true
			return
		end

		if json.entries and #json.entries > 0 then
			print("playlist detected. expanding " .. #json.entries .. " entries")
			local base_url = json.webpage_url or nextFile
			autoReferer = base_url
			autoRefererOrigin = base_url:match("^(https?://[^/]+)") or ""
			local insert_pos = nextIndex

			is_modifying_playlist = true
			for _, entry in ipairs(json.entries) do
				local entry_url = entry.webpage_url or entry.url
				if entry_url then
					if not entry_url:find("://") and autoRefererOrigin ~= "" then
						if entry_url:sub(1, 1) == "/" then
							entry_url = autoRefererOrigin .. entry_url
						else
							entry_url = base_url:gsub("[^/]+$", "") .. entry_url
						end
					end

					local load_opts = {}
					if entry.title and entry.title ~= "" then
						table.insert(load_opts, "force-media-title=%" .. #entry.title .. "%" .. entry.title)
					end
					local current_ref = mp.get_property("referrer") or ""
					local active_ref = (current_ref ~= "" and current_ref) or autoReferer
					if active_ref and active_ref ~= "" then
						table.insert(load_opts, "referrer=%" .. #active_ref .. "%" .. active_ref)
					end

					mp.command_native({
						name = "loadfile",
						url = entry_url,
						flags = "insert-at",
						index = insert_pos,
						options = table.concat(load_opts, ",")
					})
					insert_pos = insert_pos + 1
				end
			end

			mp.commandv("playlist-remove", insert_pos)
			is_modifying_playlist = false
			nextIndex = nil
			caught = true
			DL()
		else
			print("empty playlist detected. abort preload")
			nextIndex = nil
			caught = true
		end
		return
	end

	local max_dur = tonumber(opts.max_duration) or 0
	if max_dur > 0 and json.duration and tonumber(json.duration) and tonumber(json.duration) > max_dur then
		print(string.format("---skipping preload: video duration (%.0fs) exceeds max_duration (%ds)---", tonumber(json.duration), max_dur))
		if nextFile and nextFile ~= "" then
			failedUrls[nextFile] = true
		end
		nextIndex = nil
		caught = true
		return
	end

	local req_dl = json.requested_downloads and json.requested_downloads[1]
	if not req_dl or not req_dl.filename or not req_dl.infojson_filename then
		print("missing download metadata from yt-dlp")
		notify_osd("Preload failed: Missing download metadata", 4)
		if nextFile and nextFile ~= "" then
			failedUrls[nextFile] = true
		end
		nextIndex = nil
		caught = true
		return
	end

	destination = string.match(req_dl.filename, "(.+)%.[^%.]+$") or req_dl.filename
	_, title = utils.split_path(destination)
	activePreloadBase = title
	cleanTitle = json.title or title
	dvID = json.id or tostring(os.time())
	chaptersByID[dvID] = build_chapters(json)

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
		notify_osd("Preload failed: No video format found", 4)
		if nextFile and nextFile ~= "" then
			failedUrls[nextFile] = true
		end
		nextIndex = nil
		caught = true
		return
	end

	local currentSession = downloadSession
	local _, plus_count = fVideo:gsub("%+", "")
	local raw_single = mp.get_opt(mp.get_script_name() .. "-single_download") or opts.single_download
	local use_single_process = is_true(raw_single) or (plus_count > 1)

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
			"--load-info-json", req_dl.infojson_filename
		}
		args = addOPTS(args, true)
		VideoDownloadHandle = mp.command_native_async({
			name = "subprocess",
			args = args,
			playback_only = false
		}, function(_, res, _)
			if currentSession ~= downloadSession then return end
			VideoDownloadHandle = nil
			if res and not res.killed_by_us and res.status ~= 0 then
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
					"-o", cachePath .. pathSep .. title .. ".mka",
					"--load-info-json", req_dl.infojson_filename
				}
				args = addOPTS(args, true)
				AudioDownloadHandle = mp.command_native_async({
					name = "subprocess",
					args = args,
					playback_only = false
				}, function(_, res, _)
					if currentSession ~= downloadSession then return end
					AudioDownloadHandle = nil
					if res and not res.killed_by_us and res.status ~= 0 then
						handle_download_failure("Audio error")
					else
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
			"-o", cachePath .. pathSep .. title .. ".mkv",
			"--load-info-json", req_dl.infojson_filename
		}
		args = addOPTS(args, true)
		VideoDownloadHandle = mp.command_native_async({
			name = "subprocess",
			args = args,
			playback_only = false
		}, function(_, res, _)
			if currentSession ~= downloadSession then return end
			VideoDownloadHandle = nil
			if res and not res.killed_by_us and res.status ~= 0 then
				handle_download_failure("Video error")
			else
				videoDone = true
			end
		end)
	end

	waits = 0
	waiter:resume()
end

DL = function()
	local currentEnabledOpt = mp.get_opt("enable_ytdl_preload")
	if currentEnabledOpt ~= lastEnabledOpt then
		lastEnabledOpt = currentEnabledOpt
		enabled = not is_false(currentEnabledOpt)
	end

	local index = tonumber(mp.get_property("playlist-pos"))
	local count = tonumber(mp.get_property("playlist-count"))
	if not index or not count or index < 0 or count <= 1 then
		return
	end

	local loop_playlist = mp.get_property("loop-playlist")
	if index == count - 1 then
		if loop_playlist == "inf" or loop_playlist == "force" then
			index = -1
		else
			return
		end
	end

	local nextItem = mp.get_property("playlist/" .. (index + 1) .. "/filename")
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
		return
	end

	if failedUrls[nextItem] then
		return
	end

	if autoRefererOrigin ~= "" and not nextItem:find(autoRefererOrigin, 1, true) then
		autoReferer = ""
		autoRefererOrigin = ""
	end

	local cleanPath = nextItem:match("^([^?#]+)")
	if cleanPath then
		cleanPath = cleanPath:lower()
		if cleanPath:match("%.zip$") or cleanPath:match("%.rar$") or cleanPath:match("%.7z$") or cleanPath:match("%.cb[zr]$") then
			return
		end
	end

	if is_domain_in_list(nextItem, "exclude_preload") then
		print("preload disabled for excluded domain: " .. nextItem)
		return
	end

	nextIndex = index + 1
	nextFile = nextItem
	if nextFile and caught then
		caught = false

		local quick_id = extract_video_id(nextFile)
		if quick_id then
			local cached_base, cached_has_mka = find_cached_media(nil, quick_id)
			if cached_base then
				local has_temp = utils.file_info(cachePath .. pathSep .. cached_base .. ".temp.mkv") ~= nil
					or utils.file_info(cachePath .. pathSep .. cached_base .. ".temp.mka") ~= nil
				if not has_temp then
					print("fast cache hit by video ID! loading directly: " .. cached_base)
					local info_path = cachePath .. pathSep .. cached_base .. ".info.json"
					local info_f = io.open(info_path, "r")
					if info_f then
						local raw_json = info_f:read("*a")
						info_f:close()
						local parsed = utils.parse_json(raw_json)
						if parsed then
							cleanTitle = parsed.title or cached_base
							dvID = parsed.id or quick_id
							chaptersByID[dvID] = build_chapters(parsed)
						end
					end
					if dvID == "" then dvID = quick_id end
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
		local args = {
			ytdl,
			"--dump-single-json",
			"--write-info-json",
			"--write-subs",
			"--no-simulate",
			"--skip-download",
			restrictFilenames,
			"--flat-playlist",
			"--no-part",
			"-o", cachePath .. pathSep .. "%(title)s [%(id)s].%(ext)s",
			nextFile
		}
		args = addOPTS(args, false)
		local getFormat = true
		for _, v in pairs(args) do
			if v == "-f" or v == "--format" then
				getFormat = false
			end
		end
		local current_format = (opts.format ~= nil and opts.format ~= "") and opts.format or mp.get_property("ytdl-format")
		if getFormat and current_format ~= nil and current_format ~= "" then
			table.insert(args, "-f")
			table.insert(args, current_format)
		end

		downloadSession = downloadSession + 1
		local currentSession = downloadSession

		JsonDownloadHandle = mp.command_native_async({
			name = "subprocess",
			args = args,
			capture_stdout = true,
			capture_stderr = true,
			playback_only = false
		}, function(...)
			if currentSession ~= downloadSession then return end
			download_files(...)
		end)
	end
end

mp.add_hook("on_unload", 50, function()
	if is_modifying_playlist then return end
	local unloading_path = mp.get_property("path") or ""
	local _, unloading_file = utils.split_path(unloading_path)
	local unloading_base = unloading_file:gsub("%.[^%.]+$", "")

	-- Only abort/delete if the active preload is NOT for the currently playing/transitioning file
	if activePreloadBase ~= "" and unloading_base == activePreloadBase then
		return
	end

	abort_downloads()
	if title ~= "" and not videoDone and not watchedFiles[title] then
		deletePreload(title, false)
	end
	if dvID ~= "" and not videoDone then
		chaptersByID[dvID] = nil
	end
	nextIndex = nil
	caught = true
	title = ""
	cleanTitle = ""
	destination = ""
	fAudio = ""
	activePreloadBase = ""
end)

mp.observe_property("playlist-count", "number", function()
	if is_modifying_playlist then return end
	if skipInitial == true then
		DL()
	else
		skipInitial = true
	end
end)

mp.register_event("file-loaded", DL)

local function clearCacheDir(mode)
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

mp.register_event("shutdown", function()
	abort_downloads()

	if title ~= "" and not videoDone then
		deletePreload(title, false)
	end

	local raw_opt = mp.get_opt(mp.get_script_name() .. "-clear_cache_on_exit") or opts.clear_cache_on_exit
	local clear_opt = tostring(raw_opt):lower()
	local tempFile = cachePath .. pathSep .. "temp.files"

	local all_entries = utils.readdir(cachePath, "files")
	if all_entries then
		for _, entry in ipairs(all_entries) do
			if entry:lower():match("%.temp%.[^%.]+$") then
				os.remove(cachePath .. pathSep .. entry)
			end
		end
	end

	if clear_opt == "all" or is_true(clear_opt) then
		clearCacheDir("all")
		os.remove(tempFile)
		return
	elseif clear_opt == "json" then
		clearCacheDir("json")
	end

	local startup_opt = mp.get_opt(mp.get_script_name() .. "-clear_cache_on_startup") or opts.clear_cache_on_startup
	if is_true(startup_opt) then
		local ftd = io.open(tempFile, "a")
		if ftd then
			for _, v in pairs(filesToDelete) do
				ftd:write(v .. "\n")
			end
			ftd:close()
		end
	elseif clear_opt == "json" then
		os.remove(tempFile)
	end
end)

local startup_opt = mp.get_opt(mp.get_script_name() .. "-clear_cache_on_startup") or opts.clear_cache_on_startup
if is_true(startup_opt) then
	local startupTempFile = cachePath .. pathSep .. "temp.files"
	local ftd = io.open(startupTempFile, "r")
	if ftd then
		for line in ftd:lines() do
			local clean_line = line:gsub("%s+$", "")
			if clean_line ~= "" then
				deletePreload(clean_line, false)
			end
		end
		ftd:close()
		local clearFtd = io.open(startupTempFile, "w")
		if clearFtd then
			clearFtd:close()
		end
	end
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

mp.add_key_binding("Ctrl+f", "toggle_keep_faults", function()
	if toggleFaults == "" then
		toggleFaults = tostring(mp.get_opt(mp.get_script_name() .. "-keep_faults") or opts.keep_faults)
	end
	if is_true(toggleFaults) then
		toggleFaults = "false"
	else
		toggleFaults = "true"
	end
	mp.osd_message("keep_faults=" .. tostring(toggleFaults))
end)
