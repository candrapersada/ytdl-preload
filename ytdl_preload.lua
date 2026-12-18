----------------------
-- #example ytdl_preload.conf
-- # make sure lines do not have trailing whitespace
-- # ytdl_opt has no sanity check and should be formatted exactly how it would appear in yt-dlp CLI, they are split into a key/value pair on whitespace
-- # at least on Windows, do not escape '\' in temp, just use a single one for each divider

-- temp=C:\tmp\ytdl
-- keep_faults=no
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

local opts = {
	temp = platform_is_windows and os.getenv("TEMP") or "/tmp",
	format = "",
	keep_faults = false,
	clear_cache_on_exit = false,
	exclude_expand = "",
	exclude_preload = "",
	url_patterns = "^https?://,^ftps?://"
}

local toggleFaults = nil
for i = 1, 99 do
	opts["ytdl_opt" .. i] = ""
end

if opts.temp == nil or opts.temp == "" then
	opts.temp = platform_is_windows and "C:\\temp\\ytdl" or "/tmp/ytdl"
else
	opts.temp = opts.temp .. pathSep .. "ytdl"
end

options.read_options(opts, mp.get_script_name())

local additionalOpts = {}
for k, v in pairs(opts) do
	if k:find("ytdl_opt%d+") and v ~= "" then
		additionalOpts[k] = v
	end
end
local cachePath = mp.command_native({ "expand-path", opts.temp })

local restrictFilenames = platform_is_windows and "--windows-filenames" or "--no-windows-filenames"
local json = {}
local filesToDelete = {}
local AudioDownloadHandle = {}
local VideoDownloadHandle = {}
local JsonDownloadHandle = {}

-- from ytdl_hook
local o = {
	exclude = "",
	try_ytdl_first = false,
	use_manifests = false,
	all_formats = false,
	force_all_formats = true,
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
			local command = { path, "--version" }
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
-- end ytdl_hook

local title = ""
local cleanTitle = ""
local destination = ""
local video_ext = "mkv"
local audio_ext = "mka"
local fVideo = ""
local fAudio = ""
local dvID = ""
local nextFile = ""
local autoReferer = ""

local video_done = false
local audio_done = false
local download_failed = false

-- Mencari indeks aktual URL jika posisi playlist bergeser saat unduhan berjalan
local function resolve_target_index(expected_idx, target_url)
	local count = tonumber(mp.get_property("playlist-count")) or 0
	if expected_idx and expected_idx >= 0 and expected_idx < count then
		if mp.get_property("playlist/" .. expected_idx .. "/filename") == target_url then
			return expected_idx
		end
	end
	for i = 0, count - 1 do
		if mp.get_property("playlist/" .. i .. "/filename") == target_url then
			return i
		end
	end
	return nil
end

local function replace_playlist_entry(idx, target_url, new_url, load_opts)
	local actual_idx = resolve_target_index(idx, target_url)
	if not actual_idx then
		return
	end
	is_modifying_playlist = true
	mp.command_native({
		name = "loadfile",
		url = new_url,
		flags = "insert-at",
		index = actual_idx,
		options = load_opts or ""
	})
	mp.commandv("playlist-remove", actual_idx + 1)
	is_modifying_playlist = false
end

local preloaded_info = {}

local function load_files(dtitle, fdestination, has_audio)
	local audio = ""
	if has_audio then
		local audio_path = fdestination .. "." .. audio_ext
		audio = "audio-file=%" .. #audio_path .. "%" .. audio_path .. ","
	elseif fAudio ~= "" then
		print("---could not find audio file after download, audio may be missing---")
	end

	local rawTitle = (cleanTitle ~= "" and cleanTitle or dtitle)
	local displayTitle = rawTitle:gsub("%s*%[[^%]]*%]$", "")
	if displayTitle == "" then
		displayTitle = rawTitle
	end

	local vid_path = fdestination .. "." .. video_ext
	local active_ref = mp.get_property("referrer") or ""
	if active_ref == "" and autoReferer ~= "" then
		active_ref = autoReferer
	end

	if nextFile and nextFile ~= "" then
		preloaded_info[vid_path] = {
			url = nextFile,
			referer = active_ref
		}
	end

	local opts_str = audio .. "force-media-title=%" .. #displayTitle .. "%" .. displayTitle .. ",demuxer-max-back-bytes=1MiB,demuxer-max-bytes=3MiB,ytdl=no,script-opt=ytdl_preload-id=" .. dvID
	replace_playlist_entry(nextIndex, nextFile, vid_path, opts_str)
	caught = true
	title = ""
	cleanTitle = ""
	fAudio = ""
	autoReferer = ""
end

local function revert_to_url()
	if download_failed then return end
	download_failed = true
	print("error while downloading, reverting to url")
	mp.abort_async_command(AudioDownloadHandle)
	mp.abort_async_command(VideoDownloadHandle)
	local fallback_opts = ""
	if autoReferer ~= "" then
		fallback_opts = "referrer=%" .. #autoReferer .. "%" .. autoReferer
	end
	replace_playlist_entry(nextIndex, nextFile, nextFile, fallback_opts)
	caught = true
	autoReferer = ""
end

local function check_all_done()
	if download_failed or not video_done or not audio_done then
		return
	end
	local has_audio = (fAudio ~= "") and (utils.file_info(destination .. "." .. audio_ext) ~= nil)
	if utils.file_info(destination .. "." .. video_ext) ~= nil then
		load_files(title, destination, has_audio)
	else
		revert_to_url()
	end
end

mp.add_hook("on_load", 10, function()
	local path = mp.get_property("path") or ""
	local info = preloaded_info[path]
	if info then
		mp.set_property("user-data/ytdl_preload/url", info.url or "")
		if info.referer and info.referer ~= "" then
			mp.set_property("user-data/ytdl_preload/referer", info.referer)
			mp.set_property("file-local-options/referrer", info.referer)
		else
			mp.del_property("user-data/ytdl_preload/referer")
		end
	else
		mp.del_property("user-data/ytdl_preload/url")
		mp.del_property("user-data/ytdl_preload/referer")
	end
end)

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
local enabled = lastEnabledOpt ~= "false"

local lastExpandOpt = mp.get_opt("expand_playlist_preload")
local expandPlaylist = lastExpandOpt ~= "false"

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

local function download_files(success, result, error)
	if result.killed_by_us then
		print("killed")
		caught = true
		return
	end

	json = utils.parse_json(result.stdout or "")

	if result.stderr ~= "" and result.stderr:find("ERROR") then
		print((result.stderr:gsub("%s+$", "")))
		if result.stderr:lower():find("unsupported url") then
			caught = true
			autoReferer = ""
			return
		end
		local keep = opts.keep_faults
		if toggleFaults ~= nil then
			keep = toggleFaults
		elseif mp.get_opt("ytdl_preload_keep_faults") ~= nil then
			local opt_k = tostring(mp.get_opt("ytdl_preload_keep_faults")):lower()
			keep = (opt_k == "true" or opt_k == "yes")
		end
		local actual_idx = resolve_target_index(nextIndex, nextFile)
		if not keep and actual_idx then
			print("removing faulty video (entry number: " .. (actual_idx + 1) .. ") from playlist")
			is_modifying_playlist = true
			mp.commandv("playlist-remove", actual_idx)
			is_modifying_playlist = false
		else
			print("keeping faulty video as URL")
		end
		caught = true
		autoReferer = ""
		return
	end

	if not json then
		print("failed to parse yt-dlp json output")
		caught = true
		autoReferer = ""
		return
	end

	local currentExpandOpt = mp.get_opt("expand_playlist_preload")
	if currentExpandOpt ~= lastExpandOpt then
		lastExpandOpt = currentExpandOpt
		expandPlaylist = currentExpandOpt ~= "false"
	end

	if json._type == "playlist" then
		local check_url = json.webpage_url or nextFile or ""
		if not expandPlaylist or is_domain_in_list(check_url, "exclude_expand") then
			print("playlist detected (or excluded domain). abort preload")
			caught = true
			autoReferer = ""
			return
		end

		local actual_idx = resolve_target_index(nextIndex, nextFile)
		if json.entries and #json.entries > 0 and actual_idx then
			print("playlist detected. expanding " .. #json.entries .. " entries")
			local base_url = json.webpage_url or nextFile
			autoReferer = base_url
			local origin = base_url:match("^(https?://[^/]+)")
			local insert_pos = actual_idx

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
					if autoReferer ~= "" then
						table.insert(load_opts, "referrer=%" .. #autoReferer .. "%" .. autoReferer)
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
			autoReferer = ""
		end
		return
	end

	local req_dl = json.requested_downloads and json.requested_downloads[1]
	if not req_dl or not req_dl.filename or not req_dl.infojson_filename then
		print("missing download metadata from yt-dlp")
		caught = true
		autoReferer = ""
		return
	end

	destination = string.match(req_dl.filename, "(.+)%.[^%.]+$") or req_dl.filename
	_, title = utils.split_path(destination)
	cleanTitle = json.title or title
	table.insert(filesToDelete, title)

	dvID = json.id or ""
	fVideo = json.format_id or ""
	fAudio = ""

	-- Deteksi ekstensi aktual video & audio dari metadata requested_formats
	video_ext = req_dl.ext or json.ext or "mkv"
	audio_ext = "mka"
	if req_dl.requested_formats and #req_dl.requested_formats >= 2 then
		video_ext = req_dl.requested_formats[1].ext or video_ext
		audio_ext = req_dl.requested_formats[2].ext or audio_ext
	end

	if fVideo == "" then
		print("no format_id returned by yt-dlp")
		caught = true
		autoReferer = ""
		return
	end

	video_done = false
	audio_done = true
	download_failed = false

	if fVideo:find("+", 1, true) then
		fAudio = string.match(fVideo, "%+([^/]+)") or ""
		fVideo = string.match(fVideo, "([^/+]+)%+") or fVideo
		if fAudio ~= "" then
			audio_done = false
			local args = {
				ytdl,
				"--no-continue",
				"-q",
				"-f", fAudio,
				"--no-playlist",
				"-o", destination .. "." .. audio_ext,
				"--load-info-json", req_dl.infojson_filename
			}
			args = addOPTS(args, true)
			AudioDownloadHandle = mp.command_native_async({
				name = "subprocess",
				args = args,
				capture_stderr = true,
				playback_only = false
			}, function(dl_success, dl_result)
				if dl_result.killed_by_us then return end
				if not dl_success or dl_result.status ~= 0 then
					revert_to_url()
				else
					audio_done = true
					check_all_done()
				end
			end)
		end
	end

	local args = {
		ytdl,
		"--fixup", "never",
		"--no-continue",
		"-f", fVideo,
		"--no-playlist",
		"-o", destination .. "." .. video_ext,
		"--load-info-json", req_dl.infojson_filename
	}
	args = addOPTS(args, true)
	VideoDownloadHandle = mp.command_native_async({
		name = "subprocess",
		args = args,
		capture_stderr = true,
		playback_only = false
	}, function(dl_success, dl_result)
		if dl_result.killed_by_us then return end
		if not dl_success or dl_result.status ~= 0 then
			revert_to_url()
		else
			video_done = true
			check_all_done()
		end
	end)
end

DL = function()
	local currentEnabledOpt = mp.get_opt("enable_ytdl_preload")
	if currentEnabledOpt ~= lastEnabledOpt then
		lastEnabledOpt = currentEnabledOpt
		enabled = currentEnabledOpt ~= "false"
	end

	local index = tonumber(mp.get_property("playlist-pos"))
	local count = tonumber(mp.get_property("playlist-count"))
	if not index or not count or index < 0 or count <= 1 then
		return
	end

	if index == count - 1 then
		index = -1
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

mp.observe_property("playlist-count", "number", function(_, count)
	if is_modifying_playlist then return end
	if count and count > 1 then
		DL()
	end
end)

mp.register_event("file-loaded", DL)

local function deletePreload(file)
	if not file or file == "" then return end
	if file:find("%.NA%s?$") then
		file = file:gsub("%.NA%s?$", "")
		_, file = utils.split_path(file)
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

local function clearCacheDir()
	local entries = utils.readdir(cachePath, "files")
	if entries then
		for _, entry in ipairs(entries) do
			os.remove(cachePath .. pathSep .. entry)
		end
	end
end

mp.register_event("shutdown", function()
	mp.abort_async_command(AudioDownloadHandle)
	mp.abort_async_command(VideoDownloadHandle)
	mp.abort_async_command(JsonDownloadHandle)

	local clear_opt = mp.get_opt(mp.get_script_name() .. "-clear_cache_on_exit")
	local should_clear = opts.clear_cache_on_exit
	if clear_opt ~= nil then
		should_clear = (tostring(clear_opt):lower() == "true" or tostring(clear_opt):lower() == "yes")
	end
	if should_clear then
		clearCacheDir()
		return
	end

	local tempFile = cachePath .. pathSep .. "temp.files"
	local ftd = io.open(tempFile, "r")
	if ftd then
		for line in ftd:lines() do
			local base = line:gsub("%.[^%.]+$", "")
			local _, name = utils.split_path(base)
			if name and name ~= "" then
				deletePreload(name)
			end
		end
		ftd:close()
		local clearFtd = io.open(tempFile, "w")
		if clearFtd then
			clearFtd:close()
		end
	end

	for _, v in pairs(filesToDelete) do
		deletePreload(v)
	end
end)

local startupTempFile = cachePath .. pathSep .. "temp.files"
local ftd = io.open(startupTempFile, "r")
if ftd then
	for line in ftd:lines() do
		local base = line:gsub("%.[^%.]+$", "")
		local _, name = utils.split_path(base)
		if name and name ~= "" then
			deletePreload(name)
		end
	end
	ftd:close()
	local clearFtd = io.open(startupTempFile, "w")
	if clearFtd then
		clearFtd:close()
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
	if toggleFaults == nil then
		toggleFaults = opts.keep_faults
	end
	toggleFaults = not toggleFaults
	mp.osd_message("keep_faults=" .. tostring(toggleFaults))
end)
