----------------------
-- #example ytdl_preload.conf
-- # make sure lines do not have trailing whitespace
-- # ytdl_opt has no sanity check and should be formatted exactly how it would appear in yt-dlp CLI, they are split into a key/value pair on whitespace
-- # at least on Windows, do not escape '\' in temp, just use a single one for each divider

-- temp=C:\tmp\ytdl
-- keep_faults=no
-- clear_cache_on_exit=json
-- clear_cache_on_startup=no
-- ytdl_opt1=-N 5
-- ytdl_opt2=--sub-langs en.*
-- ytdl_opt#=etc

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
	keep_faults = tostring(mp.get_opt(mp.get_script_name().."_keep_faults") or "false"),
	clear_cache_on_exit = "false",
	clear_cache_on_startup = "false",
	exclude_expand = "",
	exclude_preload = "",
	url_patterns = "^https?://,^ftps?://",
	wait_timeout = 20 -- batas waktu tunggu dalam detik (default 20 detik)
}
local toggleFaults = ""
for i = 1, 99 do
	opts["ytdl_opt"..i] = ""
end
options.read_options(opts, mp.get_script_name())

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
local videoDone = false
local audioDone = false

local function abort_downloads()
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

local function load_files(dtitle, fdestination, has_audio)
	local audio = ""
	if has_audio then
		local audio_path = fdestination .. ".mka"
		audio = "audio-file=%" .. #audio_path .. "%" .. audio_path .. ","
	elseif fAudio ~= "" then
		print("---could not find mka after wait, audio may be missing---")
	end
	waiter:kill()
	waits = 0
	local rawTitle = (cleanTitle ~= "" and cleanTitle or dtitle)
	local displayTitle = rawTitle:gsub("%s*%[[^%]]*%]$", "")
	if displayTitle == "" then
		displayTitle = rawTitle
	end
	local opts_str = audio .. "force-media-title=%" .. #displayTitle .. "%" .. displayTitle .. ",demuxer-max-back-bytes=1MiB,demuxer-max-bytes=3MiB,ytdl=no,script-opt=ytdl_preload-id=" .. dvID
	replace_playlist_entry(nextIndex, fdestination .. ".mkv", opts_str)
	caught = true
	title = ""
	cleanTitle = ""
	fAudio = ""
end

local function errorHandler(event)
	if event.prefix == mp.get_script_name() then
		if string.find(event.text, "fragment not found") or string.find(event.text, "Unable to download video") or string.find(event.text, "aria2c exited") or string.find(event.text, "ffmpeg exited") then
			print("error while downloading, reverting to url")
			mp.unregister_event(errorHandler)
			waiter:kill()
			waits = 0
			skipInitial = false
			abort_downloads()
			replace_playlist_entry(nextIndex, nextFile, build_fallback_opts())
			caught = true
		end
	end
end

local max_waits = math.max(1, math.floor((tonumber(opts.wait_timeout) or 20) / 0.25))

waiter = mp.add_periodic_timer(0.25, function()
	waits = waits + 1
	local video_file_exists = utils.file_info(destination .. ".mkv") ~= nil
	local audio_file_exists = (fAudio == "") or (utils.file_info(destination .. ".mka") ~= nil)

	-- Pastikan file ada DAN proses unduhan selesai (atau file mulai terisi jika streaming progresif)
	local video_ready = video_file_exists and videoDone
	local audio_ready = (fAudio == "") or (audio_file_exists and audioDone)

	if video_ready and audio_ready then
		mp.unregister_event(errorHandler)
		load_files(title, destination, fAudio ~= "")
	elseif waits >= max_waits then
		mp.unregister_event(errorHandler)
		if video_file_exists then
			-- Jika timeout tercapai namun file video sudah mulai terunduh sebagian, tetap muat
			load_files(title, destination, audio_file_exists and fAudio ~= "")
		else
			print("---could not find mkv after wait, reverting to url---")
			waiter:kill()
			waits = 0
			abort_downloads()
			replace_playlist_entry(nextIndex, nextFile, build_fallback_opts())
			caught = true
		end
	end
end, true)

--from ytdl_hook
mp.add_hook("on_preloaded", 10, function()
	local path = mp.get_property("path") or ""
	if string.find(path, cachePath, 1, true) then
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
			local key, val = v:match("^(%S+)%s+(.+)$")
			if key and val then
				if not fdrop or (key ~= "-f" and key ~= "--format") then
					table.insert(old, key)
					val = val:gsub('^"(.*)"$', '%1')
					table.insert(old, val)
				end
			else
				if not fdrop or (not v:match("^%-f=") and not v:match("^%-%-format=")) then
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

local function is_domain_in_list(url, opt_key)
	if not url or url == "" then return false end
	local list = opts[opt_key] or ""
	local opt_val = mp.get_opt(opt_key) or mp.get_opt(mp.get_script_name() .. "-" .. opt_key)
	if opt_val and opt_val ~= "" then
		list = list ~= "" and (list .. "," .. opt_val) or opt_val
	end
	for domain in list:gmatch("[^,%s]+") do
		local escaped = domain:gsub("([%.%+%-%*%?%[%]%^%$%(%)%%])", "%%%1")
		if url:find(escaped) then
			return true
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
	if current_next ~= nextFile then
		caught = true
		return
	end

	local json = utils.parse_json(result.stdout or "")

	if result.stderr ~= "" and result.stderr:find("ERROR") then
		print((result.stderr:gsub("%s+$", "")))
		if result.stderr:lower():find("unsupported url") then
			caught = true
			return
		end
		local keep = opts.keep_faults
		if toggleFaults ~= "" then
			keep = toggleFaults
		elseif mp.get_opt("ytdl_preload_keep_faults") ~= nil then
			keep = tostring(mp.get_opt("ytdl_preload_keep_faults"))
		end
		if not is_true(keep) then
			print("removing faulty video (entry number: " .. (nextIndex + 1) .. ") from playlist")
			is_modifying_playlist = true
			mp.commandv("playlist-remove", nextIndex)
			is_modifying_playlist = false
		else
			print("keeping faulty video (entry number: " .. (nextIndex + 1) .. ") as URL")
		end
		caught = true
		return
	end

	if not json then
		print("failed to parse yt-dlp json output")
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
			caught = true
			return
		end

		if json.entries and #json.entries > 0 then
			print("playlist detected. expanding " .. #json.entries .. " entries")
			local base_url = json.webpage_url or nextFile
			autoReferer = base_url
			local origin = base_url:match("^(https?://[^/]+)")
			local insert_pos = nextIndex

			is_modifying_playlist = true
			for _, entry in ipairs(json.entries) do
				local entry_url = entry.webpage_url or entry.url
				if entry_url then
					if not entry_url:find("://") and origin then
						if entry_url:sub(1, 1) == "/" then
							entry_url = origin .. entry_url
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
			caught = true
			DL()
		else
			print("empty playlist detected. abort preload")
			caught = true
		end
		return
	end

	local req_dl = json.requested_downloads and json.requested_downloads[1]
	if not req_dl or not req_dl.filename or not req_dl.infojson_filename then
		print("missing download metadata from yt-dlp")
		caught = true
		return
	end

	destination = string.match(req_dl.filename, "(.+)%.[^%.]+$") or req_dl.filename
	_, title = utils.split_path(destination)
	cleanTitle = json.title or title
	table.insert(filesToDelete, title)

	dvID = json.id or tostring(os.time())
	chaptersByID[dvID] = build_chapters(json)

	local fVideo = json.format_id or ""
	fAudio = ""
	videoDone = false
	audioDone = true

	if fVideo == "" then
		print("no format_id returned by yt-dlp")
		caught = true
		return
	end

	if fVideo:find("+", 1, true) then
		fAudio = string.match(fVideo, "%+([^/]+)") or ""
		fVideo = string.match(fVideo, "([^/+]+)%+") or fVideo
		if fAudio ~= "" then
			audioDone = false
			local args = {
				ytdl,
				"--no-continue",
				"-q",
				"-f", fAudio,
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
			}, function()
				AudioDownloadHandle = nil
				audioDone = true
			end)
		end
	end

	local args = {
		ytdl,
		"--fixup", "never",
		"--no-continue",
		"-f", fVideo,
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
	}, function()
		VideoDownloadHandle = nil
		videoDone = true
	end)

	waits = 0
	waiter:resume()
	mp.register_event("log-message", errorHandler)
end

DL = function()
	mp.unregister_event(errorHandler)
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
		mp.enable_messages("info")
		if ytdl == "" then
			findYTDLP()
		end
		local args = {
			ytdl,
			"--print-to-file", "playlist:%(filename)s", cachePath .. pathSep .. "temp.files",
			"--dump-single-json",
			"--write-info-json",
			"--write-subs",
			"--no-simulate",
			"--skip-download",
			restrictFilenames,
			"--flat-playlist",
			"--no-part",
			"-o", cachePath .. pathSep .. "%(title)s.%(ext)s",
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
		JsonDownloadHandle = mp.command_native_async({
			name = "subprocess",
			args = args,
			capture_stdout = true,
			capture_stderr = true,
			playback_only = false
		}, function(...) download_files(...) end)
	end
end

mp.add_hook("on_unload", 50, function()
	if is_modifying_playlist then return end
	waiter:kill()
	waits = 0
	abort_downloads()
	mp.unregister_event(errorHandler)
	caught = true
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

	local raw_opt = mp.get_opt(mp.get_script_name() .. "-clear_cache_on_exit") or opts.clear_cache_on_exit
	local clear_opt = tostring(raw_opt):lower()

	if clear_opt == "all" or is_true(clear_opt) then
		clearCacheDir("all")
		return
	elseif clear_opt == "json" then
		clearCacheDir("json")
	end

	local should_delete_now = is_false(clear_opt)
	local tempFile = cachePath .. pathSep .. "temp.files"

	if should_delete_now then
		local ftd = io.open(tempFile, "r")
		if ftd then
			for line in ftd:lines() do
				if line:find("%.NA%s?$") then
					deletePreload(line, true)
				end
			end
			ftd:close()
		end
	end

	local ftd = io.open(tempFile, "a")
	if ftd then
		for _, v in pairs(filesToDelete) do
			ftd:write(v .. "\n")
			if should_delete_now then
				deletePreload(v, false)
			end
		end
		ftd:close()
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
				local has_na = clean_line:find("%.NA$") ~= nil
				deletePreload(clean_line, has_na)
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
		toggleFaults = tostring(mp.get_opt(mp.get_script_name() .. "_keep_faults") or opts.keep_faults)
	end
	if is_true(toggleFaults) then
		toggleFaults = "false"
	else
		toggleFaults = "true"
	end
	mp.osd_message("keep_faults=" .. tostring(toggleFaults))
end)
