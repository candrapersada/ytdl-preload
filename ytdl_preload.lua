@ECHO OFF
SET GITHUB_TOKEN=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
for /f "tokens=4-5 delims=. " %%i in ('ver') do set VERSION=%%i.%%j
for /f "tokens=2 delims=[]" %%i in ('ver') do (
    for /f "tokens=2,3 delims=. " %%a in ("%%i") do (
        set "os_ver=%%a.%%b"
        set "os_build=%%c"
    )
)

SET PATHBIN=%USERPROFILE%\.ei
IF "%VERSION%" == "6.1" IF EXIST "%PROGRAMFILES%\VxKex\KexCfg.exe" (
"%PROGRAMFILES%\VxKex\KexCfg.exe" /EXE:"%PATHBIN%\deno.exe" /ENABLE:1

"%PROGRAMFILES%\VxKex\KexCfg.exe" /EXE:"%CMDER_ROOT%\bin\dra.exe" /ENABLE:1

"%PROGRAMFILES%\VxKex\KexCfg.exe" /EXE:"%CMDER_ROOT%\opt\mpvbeta\mpv.exe" /ENABLE:1

"%PROGRAMFILES%\VxKex\KexCfg.exe" /EXE:"%PATHBIN%\ei.exe" /ENABLE:1
"%PROGRAMFILES%\VxKex\KexCfg.exe" /EXE:"%PATHBIN%\aria2c.exe" /ENABLE:1
"%PROGRAMFILES%\VxKex\KexCfg.exe" /EXE:"%PATHBIN%\ffmpeg.exe" /ENABLE:1
"%PROGRAMFILES%\VxKex\KexCfg.exe" /EXE:"%PATHBIN%\ffplay.exe" /ENABLE:1
"%PROGRAMFILES%\VxKex\KexCfg.exe" /EXE:"%PATHBIN%\ffprobe.exe" /ENABLE:1
"%PROGRAMFILES%\VxKex\KexCfg.exe" /EXE:"%PATHBIN%\crud-path.exe" /ENABLE:1
"%PROGRAMFILES%\VxKex\KexCfg.exe" /EXE:"%PATHBIN%\rclone.exe" /ENABLE:1
"%PROGRAMFILES%\VxKex\KexCfg.exe" /EXE:"%USERPROFILE%\mpv\mpv.exe" /ENABLE:1
) ELSE (
EXIT
)

IF NOT EXIST "%CMDER_ROOT%" SET CMDER_ROOT=%USERPROFILE%\Cmder
REM SET CMDER_ROOT=%USERPROFILE%\Cmder
REM IF NOT EXIST "%CMDER_ROOT%\bin" SETX CMDER_ROOT "%CMDER_ROOT%"&& SETX ConEmuDir "%CMDER_ROOT%\vendor\conemu-maximus5"
IF NOT EXIST "%CMDER_ROOT%\bin" SETX CMDER_ROOT "%CMDER_ROOT%"

SET YTDLPCONFIG=%USERPROFILE%\.yt-dlp&& IF EXIST "%APPDATA%\yt-dlp" rmdir /s /q "%APPDATA%\yt-dlp"
REM SET YTDLPCONFIG=%APPDATA%\yt-dlp&& IF EXIST "%USERPROFILE%\.yt-dlp" rmdir /s /q "%USERPROFILE%\.yt-dlp"

for /f "delims=" %%F in ('where scoop 2^>nul') do if exist "%%~dpFcmder.exe" if exist "%USERPROFILE%\Cmder" rmdir /s /q "%USERPROFILE%\Cmder"
for /f "delims=" %%F in ('where scoop 2^>nul') do if exist "%%~dpFcmder.exe" GOTO SCOOPCMDER
IF NOT EXIST "%CMDER_ROOT%" goto nextcmder
echo:      Do you want to sure to Remove CMDER_ROOT and Path?
echo:      [Y] Yes  [N] No
choice /n /t 30 /d n
IF %ERRORLEVEL% EQU 2 (goto :next)
IF %ERRORLEVEL% EQU 1 call crud-path remove "%CMDER_ROOT%" && REG delete "HKCU\Environment" /F /V "CMDER_ROOT" && REG delete "HKCU\Environment" /F /V "ConEmuDir"
rmdir /s /q "%CMDER_ROOT%"
rmdir /s /q "%YTDLPCONFIG%"
exit
:next
echo:      Do you want to sure to Update Cmder?
echo:      [Y] Yes  [N] No
choice /n /t 10 /d n
IF %ERRORLEVEL% EQU 2 (GOTO :SCOOPCMDER)
IF %ERRORLEVEL% EQU 1 rmdir /s /q "%CMDER_ROOT%\vendor"
:SCOOPCMDER
:nextcmder
IF NOT EXIST "%CMDER_ROOT%\opt\mpvbeta" SET copysync=copy&& (GOTO :SCOOPCMDER)
echo:      Do you want to sure to Backup to zip and update sync?
echo:      [Y] Yes  [N] No
choice /n /t 30 /d y
IF %ERRORLEVEL% EQU 2 SET copysync=copy --max-age 2000d&& (GOTO :SCOOPCMDER)
IF %ERRORLEVEL% EQU 1 SET copysync=sync&& SET RcloneBackup=1
echo:      Do you want to sure to autoshutdown
echo:      [Y] Yes  [N] No
choice /n /t 30 /d n
IF %ERRORLEVEL% EQU 2 (GOTO :SCOOPCMDER)
IF %ERRORLEVEL% EQU 1 SET shutdownpc=shutdown /s /f /t 0
ECHO %shutdownpc%
CALL shutdown /s /f /t 36000
:SCOOPCMDER
IF NOT DEFINED shutdownpc IF DEFINED RcloneBackup IF EXIST "%CMDER_ROOT%\bin" del /q "%CMDER_ROOT%\bin\*.exe" "%CMDER_ROOT%\bin\*.old" "%CMDER_ROOT%\bin\*.json" "%CMDER_ROOT%\bin\*.shim" 2>nul
where uv >nul 2>&1|| IF NOT DEFINED shutdownpc choice /c yn /t 30 /d n /m "Do you want to sure to install uv?"
IF %ERRORLEVEL% EQU 2 echo No
IF %ERRORLEVEL% EQU 1 IF NOT DEFINED shutdownpc echo Yes&& SET UV_NO_CACHE=1
IF DEFINED UV_NO_CACHE ECHO uv
IF EXIST "%CMDER_ROOT%\opt\mpvbeta\portable_config" ECHO rclone %copysync% && timeout /t 5 /nobreak

for /f "delims=" %%F in ('where dra 2^>nul') do set drawin=%%F

"%PATHBIN%\ei.exe" upgrade 2>nul || IF NOT EXIST "%PATHBIN%\ei.exe" powershell -ExecutionPolicy Bypass -c "irm https://raw.githubusercontent.com/easy-install/easy-install/main/install.ps1 | iex"
where ei >nul 2>&1|| SET "PATH=%PATH%;%PATHBIN%"

IF NOT EXIST "%CMDER_ROOT%\vendor" "%PATHBIN%\ei" --retry 5 --skip-path --dir "%CMDER_ROOT%" https://github.com/cmderdev/cmder/releases/latest/download/cmder_mini.zip
IF NOT EXIST "%CMDER_ROOT%\vendor" "%PATHBIN%\ei" --retry 5 --skip-path --dir "%CMDER_ROOT%" https://github.com/cmderdev/cmder/releases/latest/download/cmder_nogit.zip
IF NOT EXIST "%CMDER_ROOT%\vendor" "%PATHBIN%\ei" --retry 5 --skip-path --dir "%CMDER_ROOT%" https://github.com/cmderdev/cmder/releases/latest/download/cmder_conemu_nogit.zip
IF NOT EXIST "%CMDER_ROOT%\vendor" "%PATHBIN%\ei" --retry 5 --skip-path --dir "%CMDER_ROOT%" https://github.com/cmderdev/cmder/releases/latest/download/cmder_full.7z

where ventoy2disk VentoyVlnk >nul 2>&1&& IF EXIST "%CMDER_ROOT%\opt\Ventoy" rmdir /s /q "%CMDER_ROOT%\opt\Ventoy"
where ventoy2disk VentoyVlnk >nul 2>&1|| "%PATHBIN%\ei" --retry 5 --skip-path --dir "%CMDER_ROOT%\opt\Ventoy" ventoy/Ventoy

REM "%PATHBIN%\ei" --retry 5 --skip-path --dir "%CMDER_ROOT%\bin\bin" "https://github.com/ip7z/7zip" --name 7z2600-extra.7z

REM "%PATHBIN%\ei" --retry 5 config dir "%CMDER_ROOT%\bin"

REM for /f "delims=" %%F in ('where wt 2^>nul^| sort /r 2^>nul') do IF EXIST "%%F" for /f "delims=" %%F in ('where Cmder 2^>nul^| sort /r 2^>nul') do IF EXIST "%%F" crud-path remove "%CMDER_ROOT%"

where wt cmder.shim >nul 2>&1
IF %ERRORLEVEL% equ 0 (
where cmder >nul 2>&1&& crud-path remove "%CMDER_ROOT%" >nul
) ELSE (
where cmder >nul 2>&1|| (
IF "%VERSION%" == "6.1" (
SETX Path "%CMDER_ROOT%"
) ELSE (
crud-path add "%CMDER_ROOT%"
)
)
)

IF EXIST "%drawin%" IF EXIST "%CMDER_ROOT%\bin\dra.exe" del "%CMDER_ROOT%\bin\dra.exe"
IF NOT EXIST "%drawin%" "%PATHBIN%\ei" --retry 5 --skip-path --dir "%CMDER_ROOT%\bin" "https://github.com/devmatteini/dra"
IF EXIST "%CMDER_ROOT%\bin\dra.exe" SET drawin=%CMDER_ROOT%\bin\dra.exe
REM where anikoto >nul 2>&1|| "%PATHBIN%\ei" --retry 5 --skip-path --alias anikoto --dir "%CMDER_ROOT%\bin" "https://github.com/testingbetaversion/anikoto"
REM where anikoto >nul 2>&1&& IF EXIST "%CMDER_ROOT%\bin\anikoto.exe" del "%CMDER_ROOT%\bin\anikoto.exe"
IF NOT EXIST "%CMDER_ROOT%\bin" mkdir "%CMDER_ROOT%\bin"
"%drawin%" download --automatic --install --output "%CMDER_ROOT%\bin" ayoisaiah/f2
IF EXIST "%CMDER_ROOT%\opt\AdGuardHome" IF NOT EXIST "%CMDER_ROOT%\opt\AdGuardHome\AdGuardHome.exe" "%drawin%" download --automatic --install --output "%CMDER_ROOT%\opt\AdGuardHome" AdguardTeam/AdGuardHome

SET RCLONE_CONFIG=%CMDER_ROOT%\opt\rclone\rclone.conf
IF NOT DEFINED RCLONE_CONFIG IF EXIST "%CMDER_ROOT%\opt\rclone" rmdir /s /q "%CMDER_ROOT%\opt\rclone"
IF EXIST "%PATHBIN%\rclone.exe" move "%PATHBIN%\rclone.exe" "%CMDER_ROOT%\bin\rclone*.exe">nul 2>&1
where rclone >nul 2>&1&& IF EXIST "%CMDER_ROOT%\bin\rclone.exe" del "%CMDER_ROOT%\bin\rclone*.exe"
where rclone.exe >nul 2>&1|| "%CMDER_ROOT%\bin\rclone.exe" selfupdate 2>nul&& move "%CMDER_ROOT%\bin\rclone.exe" "%PATHBIN%\rclone.exe">nul 2>&1|| IF NOT EXIST "%PATHBIN%\rclone.exe" "%drawin%" download --automatic --install --output "%PATHBIN%" rclone/rclone|| IF NOT EXIST "%PATHBIN%\rclone.exe" "%PATHBIN%\ei" --retry 5 "https://downloads.rclone.org/rclone-current-windows-amd64.zip" --dir "%PATHBIN%"&& rclone delete "%PATHBIN%" --include "*.{txt,html,1}"
IF EXIST "%CMDER_ROOT%\bin\rclone.exe" move "%CMDER_ROOT%\bin\rclone.exe" "%PATHBIN%\rclone.exe">nul 2>&1

REM for /f "delims=" %%F in ('where rclone 2^>nul') do ECHO "%%~dpf2.exe"

REM for /f "delims=" %%F in ('where rclone 2^>nul') do IF EXIST "%%~dpFf2.exe" ECHO "%%~dpf2.exe"

rem SET RCLONE_DRIVE_USE_TRASH=FALSE
SET remote=MEGADrive
SET remote2=mydrive

REM SET RCLONE_CONFIG_MEGADRIVE_TYPE=mega&& SET RCLONE_CONFIG_MEGADRIVE_USER=candrapersada@gmail.com&& SET RCLONE_CONFIG_MYDRIVE_TYPE=webdav&& SET RCLONE_CONFIG_MYDRIVE_USER=candra&& SET RCLONE_CONFIG_MYDRIVE_URL=https://webdav.mydrive.ch&& SET RCLONE_CONFIG_PDRIVE_TYPE=protondrive&& SET RCLONE_CONFIG_PDRIVE_USERNAME=candrapersada@gmail.com
REM call rclone about MEGADrive: >nul 2>&1|| rclone config update MEGADrive pass 6by0wq2s
REM call rclone about Pdrive: >nul 2>&1|| rclone config update Pdrive pass 6by0wq2s
REM call rclone about mydrive: >nul 2>&1|| rclone config update mydrive pass candra

call "%PATHBIN%\ei" https://github.com/ahaoboy/crud-path >nul 2>&1|| GOTO BACKRCLONEHOME
call rclone about MEGADrive: >nul 2>&1|| rclone config create MEGADrive mega user candrapersada@gmail.com pass 6by0wq2s
call rclone about Pdrive: >nul 2>&1|| rclone config create Pdrive protondrive username candrapersada@gmail.com password 6by0wq2s
call rclone about mydrive: >nul 2>&1|| rclone config create mydrive webdav user candra pass candra url https://webdav.mydrive.ch

call rclone about Gdrive: >nul 2>&1&& SET GDRIVE= "Anime Gdrive=Gdrive:Anime"|| call rclone config create Gdrive drive config_is_local=false
REM call rclone about Gdrive: >nul 2>&1&& SET GDRIVE= "Anime Gdrive=Gdrive:Anime"
:BACKRCLONEHOME
call rclone about mydrive: >nul 2>&1|| EXIT
REM IF NOT DEFINED shutdownpc IF EXIST "%CMDER_ROOT%\config\profile.d\CMDERRCLONE.bat" CALL "%CMDER_ROOT%\config\profile.d\CMDERRCLONE.bat"
IF EXIST "%CMDER_ROOT%" (
IF DEFINED RCLONE_CONFIG ECHO SET RCLONE_CONFIG=%RCLONE_CONFIG%
REM ECHO SET RCLONE_CONFIG_GDRIVE_TYPE=drive
REM ECHO SET RCLONE_CONFIG_Multcloud_TYPE=combine& ECHO SET RCLONE_CONFIG_MULTCLOUD_UPSTREAMS="Anime MEGADrive=MEGADrive:Rclone/Anime" "Rclone MEGADrive=MEGADrive:Rclone" Anime-m3u=mydrive:Rclone/Anime "Anime Proton Drive=Pdrive:Rclone/Anime"%GDRIVE%
ECHO SET RCLONE_CONFIG_Multcloud_TYPE=combine& ECHO SET RCLONE_CONFIG_MULTCLOUD_UPSTREAMS="Anime MEGADrive=MEGADrive:Rclone/Anime" "Rclone MEGADrive=MEGADrive:Rclone" Anime-m3u=mydrive:Rclone/Anime/Anime-m3u ANIMEIN-m3u=mydrive:Rclone/Anime/ANIMEIN-m3u "Anime Proton Drive=Pdrive:Rclone/Anime"%GDRIVE%
ECHO SET RCLONE_CONFIG_Multcloudnomega_TYPE=combine& ECHO SET RCLONE_CONFIG_MULTCLOUDNOMEGA_UPSTREAMS=Anime-m3u=mydrive:Rclone/Anime/Anime-m3u ANIMEIN-m3u=mydrive:Rclone/Anime/ANIMEIN-m3u "Anime Proton Drive=Pdrive:Rclone/Anime"%GDRIVE%

REM ECHO IF EXIST "%PROGRAMFILES(X86)%\WinFsp" IF NOT EXIST "M:\" start "" /Min cmd /c call rclone mount Multcloud: M: --network-mode --volname Multcloud --links --no-console --vfs-cache-mode full --vfs-cache-min-free-space 500M --log-file "%TMP%\DriveMapperLog.txt"^^^|^^^| IF NOT EXIST "M:\" call rclone mount Multcloudnomega: M: --network-mode --volname Multcloudnomega --links --no-console --vfs-cache-mode full --vfs-cache-min-free-space 500M --log-file "%TMP%\DriveMapperLog.txt"^^^|^^^| IF NOT EXIST "M:\" net use M: "https://webdav.mydrive.ch/Rclone/Anime" /user:candra candra
ECHO IF EXIST "%PROGRAMFILES(X86)%\WinFsp" IF NOT EXIST "M:\" start "" /Min cmd /c call rclone mount Multcloud: M: --network-mode --volname Multcloud --links --no-console --vfs-cache-mode full --vfs-cache-min-free-space 500M --log-file "%TMP%\DriveMapperLog.txt"^^^|^^^| IF NOT EXIST "M:\" call rclone mount Multcloudnomega: M: --network-mode --volname Multcloudnomega --links --no-console --vfs-cache-mode full --vfs-cache-min-free-space 500M --log-file "%TMP%\DriveMapperLog.txt"
REM ECHO IF NOT EXIST "%PROGRAMFILES(X86)%\WinFsp" IF NOT EXIST "M:\" start "" /Min cmd /c net use M: "https://webdav.mydrive.ch/Rclone/Anime" /user:candra candra
) > "%CMDER_ROOT%\config\profile.d\CMDERRCLONE.bat"
REM IF NOT DEFINED shutdownpc IF NOT DEFINED RCLONE_CONFIG_Multcloud_TYPE GOTO BACKRCLONEHOME

rclone lsd %remote%:Rclone 2>nul || SET remote=mydrive&& SET remote2=MEGADrive
rclone about %remote%:Rclone
echo %remote%:Rclone %remote2%:Rclone
timeout /t 30 /nobreak

REM IF DEFINED RcloneBackup IF NOT DEFINED shutdownpc rclone --progress bisync MEGADrive:Rclone --exclude "RcloneBrowser/**" --exclude "RetroArch/**" --exclude "*.{mkv,mp3,mp4,rar,reg,srt,xbel,xbel.lock,vtt,zip}" mydrive:Rclone --force --conflict-resolve path2 --conflict-loser delete --backup-dir1 MEGADrive:"Rclone Backup" 2>nul || rclone --progress bisync -v MEGADrive:Rclone --exclude "RcloneBrowser/**" --exclude "RetroArch/**" --exclude "*.{mkv,mp3,mp4,rar,reg,srt,xbel,xbel.lock,vtt,zip}" mydrive:Rclone --resync-mode path2 2>nul

REM SET rcloneinclude=--include "AdGuardHome.yaml" --include "clink.cmd" --include "**clink_portable/**" --include "aria2*.conf" --include "yt-dlp.conf" --include "cookies.txt" --include "recent.json" --include "/bin/*.bat" --include "**portable_config/*.conf" --include "**portable_config/*.bat" --include "**portable_config/settings.xml"

REM SET rcloneinclude=--include "AdGuardHome.yaml" --include "clink.cmd" --include "**clink_portable/**" --include "aria2*.conf" --include "yt-dlp.conf" --include "recent.json" --include "/bin/*.bat" --include "**portable_config/*.conf" --include "**portable_config/*.bat" --include "**portable_config/settings.xml"

SET rcloneinclude=--include "AdGuardHome.yaml" --include "clink.cmd" --include "**clink_portable/**" --include "aria2*.conf" --include "yt-dlp.conf" --include "**mpvbeta/portable_config/recent.json" --include "/bin/*.bat" --include "**mpvbeta/portable_config/input.conf" --include "**mpvbeta/portable_config/mpv.conf" --include "**mpvbeta/portable_config/*.bat"

IF DEFINED RcloneBackup IF NOT DEFINED shutdownpc IF EXIST "%CMDER_ROOT%" rclone sync --update --progress %remote%:Rclone/Cmder %rcloneinclude% "%CMDER_ROOT%"
IF EXIST "%CMDER_ROOT%\opt\mpvbeta" rclone %copysync% -v --update --progress "%CMDER_ROOT%" %rcloneinclude% %remote%:Rclone/Cmder --backup-dir "%remote%:Rclone/Cmder Backup" --dry-run&& timeout /t 10 /nobreak&& rclone %copysync% -v --update --progress "%CMDER_ROOT%" %rcloneinclude% %remote%:Rclone/Cmder&& timeout /t 5 /nobreak
IF NOT DEFINED RcloneBackup IF EXIST "%CMDER_ROOT%" rclone sync --update --progress %remote%:Rclone/Cmder %rcloneinclude% "%CMDER_ROOT%"

IF NOT DEFINED UV_TOOL_BIN_DIR SET UV_TOOL_BIN_DIR=%USERPROFILE%\.local\bin
IF EXIST "%UV_TOOL_BIN_DIR%\uv.exe" "%UV_TOOL_BIN_DIR%\uv.exe" self update --no-cache
IF DEFINED UV_NO_CACHE IF NOT EXIST "%UV_TOOL_BIN_DIR%\uv.exe" start "" /Min powershell -ExecutionPolicy ByPass -c "irm https://astral.sh/uv/install.ps1 | iex"&& timeout /t 70 /nobreak&& SET UVPYTHON=%UV_TOOL_BIN_DIR%\uv.exe&& SET "PATH=%PATH%;%UV_TOOL_BIN_DIR%"

for /f "delims=" %%F in ('where uv 2^>nul') do SET UVPYTHON=%%F

REM IF EXIST "%UV_TOOL_BIN_DIR%\yt-dlp.exe" IF NOT EXIST "%LOCALAPPDATA%\Python" "%UVPYTHON%" python upgrade --no-cache
IF EXIST "%UV_TOOL_BIN_DIR%\yt-dlp.exe" "%UVPYTHON%" python upgrade --no-cache
IF NOT EXIST "%ProgramFiles%\UniGetUI\UniGetUI.exe" IF NOT EXIST "%LOCALAPPDATA%\Programs\UniGetUI\UniGetUI.exe" IF EXIST "%UV_TOOL_BIN_DIR%\yt-dlp.exe" IF EXIST "%UVPYTHON%" "%UVPYTHON%" tool update --all --no-cache&& start "" /b cmd /c call "%UVPYTHON%" cache clean --force
EXIST "%UVPYTHON%" start "" /b cmd /c call "%UVPYTHON%" cache clean --force

SET UV_HTTP_TIMEOUT=600
IF EXIST "%PATHBIN%\aria2c.*" move "%PATHBIN%\aria2c.*" "%PATHBIN%\aria2cc.*" >nul 2>&1
where vcruntime140.dll >nul 2>&1&& where aria2c aria2-next >nul 2>&1|| IF NOT EXIST "%UV_TOOL_BIN_DIR%\aria2-next.exe" IF EXIST "%UVPYTHON%" "%UVPYTHON%" tool install aria2-next
where vcruntime140.dll >nul 2>&1&& where aria2c >nul 2>&1|| where aria2-next >nul 2>&1&& "%drawin%" download --select shim-x64.zip --install --output "%PATHBIN%\aria2c.exe" ScoopInstaller/Shim 2>nul && for /f %%F in ('where aria2-next 2^>nul ^| sort /r 2^>nul') do echo path = "%%F"> "%PATHBIN%\aria2c.shim"

where aria2c aria2-next >nul 2>&1|| IF "%VERSION%" == "6.1" "%drawin%" download --automatic --install --output "%PATHBIN%" aria2/aria2
where aria2c aria2-next >nul 2>&1|| "%PATHBIN%\ei" --retry 5 --dir "%PATHBIN%" AnInsomniacy/aria2-next --alias aria2c

where aria2c >nul 2>&1|| IF EXIST "%PATHBIN%\aria2cc.*" move "%PATHBIN%\aria2cc.*" "%PATHBIN%\aria2c.*" >nul 2>&1
IF EXIST "%PATHBIN%\aria2cc.*" del "%PATHBIN%\aria2cc.*" >nul 2>&1

REM "%CMDER_ROOT%\opt\uBlockDNS\ublockdns.exe" upgrade|| IF NOT EXIST "%CMDER_ROOT%\opt\uBlockDNS\ublockdns.exe" aria2c --allow-overwrite https://github.com/ugzv/ublockdnsclient/releases/latest/download/ublockdns-windows-amd64.exe --dir="%CMDER_ROOT%\opt\uBlockDNS" -o ublockdns.exe
REM IF %os_ver% lss 22000 "%PATHBIN%\ei" --skip-path --dir "%CMDER_ROOT%\bin" https://github.com/ugzv/ublockdnsclient/releases/latest/download/ublockdns-windows-amd64.exe --alias ublockdns
IF NOT %os_build% LSS 22000 IF EXIST "%CMDER_ROOT%\opt\gsudo" rmdir /s /q "%CMDER_ROOT%\opt\gsudo"
IF %os_build% LSS 22000 "%PATHBIN%\ei" --skip-path --dir "%CMDER_ROOT%\opt\gsudo" https://github.com/gerardog/gsudo/releases/latest/download/gsudo.portable.zip

where uv >nul 2>&1&& IF EXIST "%PATHBIN%\deno.exe" del "%PATHBIN%\deno*.exe" 
where deno >nul 2>&1&& IF NOT EXIST "%UV_TOOL_BIN_DIR%\yt-dlp.exe" IF EXIST "%UVPYTHON%" "%UVPYTHON%" tool install --with https://codeberg.org/Jembut-Foundation/yt-dlp-animein/archive/main.zip,https://github.com/Blu-Tiger/StreamingCommunity-yt-dlp-plugin/archive/refs/heads/main.zip "yt-dlp[default,curl-cffi]" --no-cache --force|| "%UVPYTHON%" tool install --with https://github.com/Blu-Tiger/StreamingCommunity-yt-dlp-plugin/archive/refs/heads/main.zip "yt-dlp[default,curl-cffi]" --no-cache --force&& SET "PATH=%PATH%;%UV_TOOL_BIN_DIR%"&& timeout /t 10 /nobreak
where deno >nul 2>&1|| IF NOT EXIST "%UV_TOOL_BIN_DIR%\deno.exe" IF EXIST "%UVPYTHON%" "%UVPYTHON%" tool install --with https://codeberg.org/Jembut-Foundation/yt-dlp-animein/archive/main.zip,https://github.com/Blu-Tiger/StreamingCommunity-yt-dlp-plugin/archive/refs/heads/main.zip --with-executables-from deno "yt-dlp[default,curl-cffi]" --no-cache --force|| "%UVPYTHON%" tool install --with https://github.com/Blu-Tiger/StreamingCommunity-yt-dlp-plugin/archive/refs/heads/main.zip --with-executables-from deno "yt-dlp[default,curl-cffi]" --no-cache --force&& SET "PATH=%PATH%;%UV_TOOL_BIN_DIR%"&& timeout /t 10 /nobreak

SET MPVBIN=%USERPROFILE%\mpv

REM IF EXIST "%MPVBIN%\mpv-register.bat" move "%MPVBIN%\mpv-register.bat" "%MPVBIN%\mpv-register.cmd" >nul 2>&1

REM where mpv-register.bat >nul 2>&1&& IF EXIST "%MPVBIN%\mpv.exe" "%MPVBIN%\mpv.exe" --unregister&& rmdir /s /q "%MPVBIN%"&& crud-path remove "%MPVBIN%"

REM IF EXIST "%MPVBIN%\mpv-register.cmd" move "%MPVBIN%\mpv-register.cmd" "%MPVBIN%\mpv-register.bat" >nul 2>&1&& IF DEFINED REMOVEMPV "%MPVBIN%\mpv.exe" --unregister&& rmdir /s /q "%MPVBIN%"&& crud-path remove "%MPVBIN%"


IF EXIST "%MPVBIN%\mpv.exe" move "%MPVBIN%\mpv.exe" "%TEMP%" >nul 2>&1&& where mpv.exe >nul 2>&1&& IF NOT EXIST "%MPVBIN%\mpv.exe" SET REMOVEMPV=1
IF EXIST "%TEMP%\mpv.exe" move "%TEMP%\mpv.exe" "%MPVBIN%" >nul 2>&1&& IF DEFINED REMOVEMPV "%MPVBIN%\mpv.exe" --unregister&& rmdir /s /q "%MPVBIN%"&& crud-path remove "%MPVBIN%"

IF EXIST "%MPVBIN%\updater.bat" IF EXIST "%MPVBIN%\vulkan-1.dll" rclone copy --ignore-times --progress "%MPVBIN%" "%TEMP%\mpv" --min-age 11d --include "*.dll"&& IF EXIST "%TEMP%\mpv\vulkan-1.dll" "%PATHBIN%\ei" --retry 5 --skip-path --dir "%TEMP%\mpv" mpv-player/mpv@git-release --regex "x86_64-pc-windows-msvc\.zip"&& move "%TEMP%\mpv\vulkan-1.dll" "%MPVBIN%" >nul 2>&1&& rmdir /s /q "%TEMP%\mpv" >nul 2>&1
IF EXIST "%MPVBIN%\updater.bat" rclone delete --progress "%MPVBIN%" --min-age 3M --include "mpv.exe" --include "*.dll"&& IF NOT EXIST "%MPVBIN%\mpv.exe" rclone delete --progress "%MPVBIN%" --exclude "portable_config/**"
IF EXIST "%MPVBIN%\mpv.exe" IF EXIST "%MPVBIN%\updater.bat" IF EXIST "%MPVBIN%\vulkan-1.dll" start "" /b cmd /c "%MPVBIN%\updater.bat"
IF NOT EXIST "%MPVBIN%\updater.bat" IF EXIST "%MPVBIN%\mpv.exe" rclone move --ignore-times --progress "%MPVBIN%" "%TEMP%\mpv" --min-age 9d --include "mpv.*"&& IF NOT EXIST "%MPVBIN%\mpv.exe" rclone move --progress "%MPVBIN%" "%TEMP%\mpv" --exclude "portable_config/**"&& rclone rmdirs "%MPVBIN%"
where mpv.exe >nul 2>&1|| where vcruntime140.dll >nul 2>&1&& "%PATHBIN%\ei" --retry 5 --dir "%MPVBIN%" mpv-player/mpv@git-release --regex "x86_64-pc-windows-msvc\.zip"&& IF NOT EXIST "%MPVBIN%\updater.bat" "%PATHBIN%\ei" --retry 5 --skip-path --dir "%MPVBIN%" https://github.com/zhongfly/mpv-winbuild --regex "mpv-x86_64-2.*\.7z"&& IF EXIST "%TEMP%\mpv" rmdir /s /q "%TEMP%\mpv" >nul 2>&1

where vcruntime140.dll >nul 2>&1&& IF EXIST "%MPVBIN%\mpv.exe" IF EXIST "%TEMP%\mpv\vulkan-1.dll" "%PATHBIN%\ei" --retry 5 --skip-path --dir "%MPVBIN%" mpv-player/mpv@git-release --regex "x86_64-pc-windows-msvc\.zip"&& IF NOT EXIST "%MPVBIN%\updater.bat" "%PATHBIN%\ei" --retry 5 --skip-path --dir "%MPVBIN%" https://github.com/zhongfly/mpv-winbuild --regex "mpv-x86_64-2.*\.7z"

REM where vcruntime140.dll >nul 2>&1&& IF EXIST "%MPVBIN%\mpv.exe" IF NOT EXIST "%MPVBIN%\vulkan-1.dll" "%PATHBIN%\ei" --retry 5 --dir "%MPVBIN%" mpv-player/mpv@git-release --regex "x86_64-pc-windows-msvc\.zip"&& IF NOT EXIST "%MPVBIN%\updater.bat" "%PATHBIN%\ei" --retry 5 --skip-path --dir "%MPVBIN%" https://github.com/zhongfly/mpv-winbuild --regex "mpv-x86_64-2.*\.7z"

where vcruntime140.dll >nul 2>&1&& where mpv.exe >nul 2>&1|| IF NOT EXIST "%MPVBIN%\mpv.exe" "%PATHBIN%\ei" --retry 5 --dir "%MPVBIN%" mpv-player/mpv@git-release --regex "x86_64-pc-windows-msvc\.zip"&& IF EXIST "%TEMP%\mpv\mpv.exe" rmdir /s /q "%TEMP%\mpv" >nul 2>&1
where mpv.exe >nul 2>&1|| IF NOT EXIST "%MPVBIN%\mpv.exe" "%PATHBIN%\ei" --retry 5 --dir "%MPVBIN%" mpv-player/mpv@git-release --regex "x86_64-w64-mingw32-full.zip"&& IF EXIST "%TEMP%\mpv\mpv.exe" rmdir /s /q "%TEMP%\mpv" >nul 2>&1|| IF EXIST "%TEMP%\mpv\mpv.exe" rclone move --delete-empty-src-dirs "%TEMP%\mpv" "%MPVBIN%"
where mpv.exe >nul 2>&1|| IF EXIST "%MPVBIN%\mpv.exe" SET "PATH=%PATH%;%MPVBIN%"
IF NOT EXIST "%MPVBIN%\mpv.exe" IF EXIST "%MPVBIN%" rmdir /s /q "%MPVBIN%"&& crud-path remove "%MPVBIN%"

for /f "delims=" %%F in ('where mpv 2^>nul') do set mpvwin=%%F
for %%I in (%mpvwin%) do set mpvwininstall=%%~dpIportable_config
IF EXIST "%mpvwininstall%" IF EXIST "%CMDER_ROOT%\opt\mpv" "%CMDER_ROOT%\opt\mpv\mpv" --unregister&& rmdir /s /q "%CMDER_ROOT%\opt\mpv"
IF EXIST "%MPVBIN%\mpv.exe" IF EXIST "%CMDER_ROOT%\opt\mpv" "%CMDER_ROOT%\opt\mpv\mpv" --unregister&& rmdir /s /q "%CMDER_ROOT%\opt\mpv"
IF EXIST "%CMDER_ROOT%\opt\mpv\updater.bat" IF EXIST "%CMDER_ROOT%\opt\mpv\vulkan-1.dll" rclone copy --ignore-times --progress "%CMDER_ROOT%\opt\mpv" "%TEMP%\mpv" --min-age 11d --include "*.dll"&& IF EXIST "%TEMP%\mpv\vulkan-1.dll" "%PATHBIN%\ei" --retry 5 --skip-path --dir "%TEMP%\mpv" mpv-player/mpv@git-release --regex "x86_64-pc-windows-msvc\.zip"&& move "%TEMP%\mpv\vulkan-1.dll" "%CMDER_ROOT%\opt\mpv" >nul 2>&1&& rmdir /s /q "%TEMP%\mpv" >nul 2>&1
IF EXIST "%CMDER_ROOT%\opt\mpv\updater.bat" rclone delete --progress "%CMDER_ROOT%\opt\mpv" --min-age 3M --include "mpv.exe" --include "*.dll"&& IF NOT EXIST "%CMDER_ROOT%\opt\mpv\mpv.exe" rclone delete --progress "%CMDER_ROOT%\opt\mpv" --exclude "portable_config/**"
IF EXIST "%CMDER_ROOT%\opt\mpv\mpv.exe" IF EXIST "%CMDER_ROOT%\opt\mpv\updater.bat" IF EXIST "%CMDER_ROOT%\opt\mpv\vulkan-1.dll" start "" /b cmd /c "%CMDER_ROOT%\opt\mpv\updater.bat"

IF NOT EXIST "%CMDER_ROOT%\opt\mpv\updater.bat" IF EXIST "%CMDER_ROOT%\opt\mpv\mpv.exe" rclone delete --progress "%CMDER_ROOT%\opt\mpv" --min-age 9d --include "mpv.*"&& IF NOT EXIST "%CMDER_ROOT%\opt\mpv\mpv.exe" rclone delete --progress "%CMDER_ROOT%\opt\mpv" --exclude "portable_config/**"&& rclone rmdirs "%CMDER_ROOT%\opt\mpv"

where vcruntime140.dll >nul 2>&1&& IF EXIST "%CMDER_ROOT%\opt" IF NOT EXIST "%mpvwininstall%" IF NOT EXIST "%MPVBIN%\mpv.exe" IF NOT EXIST "%CMDER_ROOT%\opt\mpv\mpv.exe" "%PATHBIN%\ei" --retry 5 --skip-path --dir "%CMDER_ROOT%\opt\mpv" mpv-player/mpv@git-release --regex "x86_64-pc-windows-msvc\.zip"&& IF NOT EXIST "%CMDER_ROOT%\opt\mpv\updater.bat" "%PATHBIN%\ei" --retry 5 --skip-path --dir "%CMDER_ROOT%\opt\mpv" https://github.com/zhongfly/mpv-winbuild --regex "mpv-x86_64-2.*\.7z"

where vcruntime140.dll >nul 2>&1&& IF EXIST "%CMDER_ROOT%\opt\mpv\mpv.exe" IF EXIST "%TEMP%\mpv\vulkan-1.dll" "%PATHBIN%\ei" --retry 5 --skip-path --dir "%CMDER_ROOT%\opt\mpv" mpv-player/mpv@git-release --regex "x86_64-pc-windows-msvc\.zip"&& IF EXIST "%TEMP%\mpv\vulkan-1.dll" rmdir /s /q "%TEMP%\mpv" >nul 2>&1&& IF NOT EXIST "%CMDER_ROOT%\opt\mpv\updater.bat" "%PATHBIN%\ei" --retry 5 --skip-path --dir "%CMDER_ROOT%\opt\mpv" https://github.com/zhongfly/mpv-winbuild --regex "mpv-x86_64-2.*\.7z"

REM where vcruntime140.dll >nul 2>&1&& IF EXIST "%CMDER_ROOT%\opt\mpv\mpv.exe" IF NOT EXIST "%CMDER_ROOT%\opt\mpv\vulkan-1.dll" "%PATHBIN%\ei" --retry 5 --skip-path --dir "%CMDER_ROOT%\opt\mpv" mpv-player/mpv@git-release --regex "x86_64-pc-windows-msvc\.zip"&& IF NOT EXIST "%CMDER_ROOT%\opt\mpv\updater.bat" "%PATHBIN%\ei" --retry 5 --skip-path --dir "%CMDER_ROOT%\opt\mpv" https://github.com/zhongfly/mpv-winbuild --regex "mpv-x86_64-2.*\.7z"

where vcruntime140.dll >nul 2>&1&& IF EXIST "%CMDER_ROOT%\opt" IF NOT EXIST "%mpvwininstall%" IF NOT EXIST "%MPVBIN%\mpv.exe" IF NOT EXIST "%CMDER_ROOT%\opt\mpv\mpv.exe" "%PATHBIN%\ei" --retry 5 --skip-path --dir "%CMDER_ROOT%\opt\mpv" mpv-player/mpv@git-release --regex "x86_64-pc-windows-msvc\.zip"
IF EXIST "%CMDER_ROOT%\opt" IF NOT EXIST "%mpvwininstall%" IF NOT EXIST "%MPVBIN%\mpv.exe" IF NOT EXIST "%CMDER_ROOT%\opt\mpv\mpv.exe" "%PATHBIN%\ei" --retry 5 --skip-path --dir "%CMDER_ROOT%\opt\mpv" mpv-player/mpv@git-release --regex "x86_64-w64-mingw32-full\.zip"

REM IF "%VERSION%" == "6.1" (
REM SET PATHBIN=%USERPROFILE%\.ei
REM ) ELSE (
REM IF EXIST "%MPVBIN%\yt-dlp.exe2" (
REM SET PATHBIN=%MPVBIN%
REM ) ELSE (
REM SET PATHBIN=%USERPROFILE%\.ei
REM )
REM )
REM SET MPVBIN=%USERPROFILE%\mpv

IF EXIST "%PATHBIN%\yt-dlp.exe" IF NOT "%VERSION%" == "6.1" move "%PATHBIN%\yt-dlp.exe" "%PATHBIN%\youtube-dl.exe">nul 2>&1
where yt-dlp.exe >nul 2>&1&& IF EXIST "%PATHBIN%\youtube-dl.exe" del "%PATHBIN%\youtube-dl.exe"
where yt-dlp.exe >nul 2>&1|| IF NOT "%VERSION%" == "6.1" "%PATHBIN%\youtube-dl.exe" --update --ignore-config --no-plugin-dirs --no-js-runtimes 2>nul|| IF NOT EXIST "%PATHBIN%\youtube-dl.exe" "%PATHBIN%\ei" --retry 5 --skip-path --dir "%PATHBIN%" https://github.com/yt-dlp/yt-dlp/releases/latest/download/yt-dlp.exe --alias youtube-dl
IF EXIST "%PATHBIN%\youtube-dl.exe" move "%PATHBIN%\youtube-dl.exe" "%PATHBIN%\yt-dlp.exe">nul 2>&1

IF "%VERSION%" == "6.1" "%PATHBIN%\yt-dlp.exe" --update --ignore-config --no-plugin-dirs --no-js-runtimes 2>nul|| "%PATHBIN%\ei" --retry 5 --dir "%PATHBIN%" "https://github.com/nicolaasjan/yt-dlp/releases/latest/download/yt-dlp_win7.exe" --alias yt-dlp

IF NOT "%VERSION%" == "6.1" IF EXIST "%PATHBIN%\deno.exe" move "%PATHBIN%\deno.exe" "%CMDER_ROOT%\bin\deno.exe">nul 2>&1
where deno >nul 2>&1&& IF EXIST "%CMDER_ROOT%\bin\deno.exe" del "%CMDER_ROOT%\bin\deno*.exe"
IF "%VERSION%" == "6.1" "%PATHBIN%\deno.exe" upgrade 2>nul|| IF NOT EXIST "%PATHBIN%\deno.exe" "%PATHBIN%\ei" --retry 5 --skip-path --dir "%PATHBIN%" https://github.com/denoland/deno/releases/latest/download/deno-x86_64-pc-windows-msvc.zip
where deno >nul 2>&1|| "%CMDER_ROOT%\bin\deno.exe" upgrade 2>nul|| IF NOT EXIST "%CMDER_ROOT%\bin\deno.exe" "%PATHBIN%\ei" --retry 5 --skip-path --dir "%CMDER_ROOT%\bin" https://github.com/denoland/deno/releases/latest/download/deno-x86_64-pc-windows-msvc.zip
IF EXIST "%CMDER_ROOT%\bin\deno.exe" move "%CMDER_ROOT%\bin\deno.exe" "%PATHBIN%\deno.exe">nul 2>&1

where uvx >nul 2>&1&& IF EXIST "%CMDER_ROOT%\bin\yt-dlp.exe" del /q "%CMDER_ROOT%\bin\yt-dlp.exe"
where uvx >nul 2>&1|| IF NOT "%VERSION%" == "6.1" "%CMDER_ROOT%\bin\yt-dlp.exe" --update --ignore-config --no-plugin-dirs --no-js-runtimes 2>nul|| IF NOT EXIST "%CMDER_ROOT%\bin\yt-dlp.exe" "%PATHBIN%\ei" --retry 5 --skip-path --dir "%CMDER_ROOT%\bin" "https://github.com/yt-dlp/yt-dlp-nightly-builds/releases/latest/download/yt-dlp.exe"

IF EXIST "%PATHBIN%\ffplay.exe" rclone delete --progress "%PATHBIN%" --include "ffplay.exe" --min-age 2M
IF EXIST "%PATHBIN%\ffmpeg.exe" IF NOT EXIST "%PATHBIN%\ffplay.exe" rclone delete --progress "%PATHBIN%" --min-age 3M --include "*.{exe.old,shim}" --include "ff*.exe"

REM where ffmpeg >nul 2>&1|| "%PATHBIN%\ei" --retry 5 --skip-path --dir "%PATHBIN%" https://github.com/mpv-easy/mpv-easy/releases/download/nightly/ffmpeg-windows.zip
where ffplay >nul 2>&1|| IF NOT EXIST "%CMDER_ROOT%\bin\ffplay.exe" "%drawin%" download --select ffmpeg-master-{tag}-win64-gpl.zip --install-file ffmpeg.exe --install-file ffplay.exe --install-file ffprobe.exe --output "%PATHBIN%" yt-dlp/FFmpeg-Builds|| "%PATHBIN%\ei" --retry 5 --skip-path --dir "%PATHBIN%" https://github.com/mpv-easy/mpv-easy/releases/download/nightly/ffmpeg-windows.zip

IF NOT DEFINED mpvwin for /f "delims=" %%F in ('where mpv 2^>nul') do set mpvwin=%%F
IF NOT DEFINED mpvwin IF EXIST "%CMDER_ROOT%\opt\mpv\mpv.exe" SET mpvwin="%CMDER_ROOT%\opt\mpv\mpv.exe"
IF NOT DEFINED mpvwin IF EXIST "%MPVBIN%\mpv.exe" SET mpvwin="%MPVBIN%\mpv.exe"
IF NOT EXIST "%mpvwininstall%" for %%I in (%mpvwin%) do set mpvwininstall=%%~dpIportable_config
REM IF EXIST "%mpvwininstall%" IF EXIST "%APPDATA%\mpv" rmdir /s /q "%APPDATA%\mpv" "%LOCALAPPDATA%\mpv"
REM IF NOT EXIST "%mpvwin%" IF EXIST "%APPDATA%\mpv" rmdir /s /q "%APPDATA%\mpv" "%LOCALAPPDATA%\mpv"
IF NOT EXIST "%mpvwininstall%" SET mpvwininstall=%APPDATA%\mpv
IF NOT EXIST "%mpvwin%" GOTO notmpvwin
ECHO "%mpvwin%"
ECHO "%mpvwininstall%"
IF DEFINED RcloneBackup IF NOT DEFINED shutdownpc IF EXIST "%mpvwin%" rclone sync --update --progress %remote%:Rclone/Cmder/opt/mpv/portable_config --include "recent.json" --include "*.bat" --include "input.conf" --include "/mpv*.conf" "%mpvwininstall%"
IF EXIST "%mpvwininstall%\scripts" rclone %copysync% --update --progress "%mpvwininstall%" --include "recent.json" --include "*.bat" --include "input.conf" --include "/mpv*.conf" %remote%:Rclone/Cmder/opt/mpv/portable_config
IF NOT DEFINED RcloneBackup IF EXIST "%mpvwin%" rclone sync --update --progress %remote%:Rclone/Cmder/opt/mpv/portable_config --include "recent.json" --include "*.bat" --include "input.conf" --include "/mpv*.conf" "%mpvwininstall%"
IF DEFINED shutdownpc IF NOT EXIST "%mpvwininstall%\scripts" IF EXIST "%mpvwin%" rclone sync --update --progress %remote%:Rclone/Cmder/opt/mpv/portable_config --include "recent.json" --include "*.bat" --include "input.conf" --include "/mpv*.conf" "%mpvwininstall%"
where aria2c
IF NOT DEFINED shutdownpc2 call "%mpvwininstall%\mpv-scripts-update-aria2.bat"

:notmpvwin

IF EXIST "%CMDER_ROOT%\opt\mpv.net\libmpv-2.dll" rclone delete "%CMDER_ROOT%\opt\mpv.net" --min-age 2M --include "libmpv-2.dll"

REM where mpvnet >nul 2>&1|| IF NOT "%VERSION%" == "6.1" IF NOT EXIST "%CMDER_ROOT%\opt\mpv.net\libmpv-2.dll" "%PATHBIN%\ei" --retry 5 --skip-path mpvnet-player/mpv.net --regex "portable-x64\.zip" --dir "%CMDER_ROOT%\opt" --alias mpv.net&& echo del "%CMDER_ROOT%\opt\mpv.net\libmpv-2.dll"

IF EXIST "%CMDER_ROOT%\opt\mpv.net\mpvnet.exe" IF NOT EXIST "%CMDER_ROOT%\opt\mpv.net\libmpv-2.dll" "%drawin%" download --select mpv-dev-x86_64-*.7z --output "%TEMP%\mpv-dev.7z" shinchiro/mpv-winbuild-cmake&& rclone --progress --ignore-times archive extract "%TEMP%\mpv-dev.7z" "%CMDER_ROOT%\opt\mpv.net" --include "libmpv-2.dll"&& del "%TEMP%\mpv-dev.7z"
IF EXIST "%CMDER_ROOT%\opt\mpv.net\mpvnet.exe" IF NOT EXIST "%CMDER_ROOT%\opt\mpv.net\libmpv-2.dll" "%drawin%" download --select mpv-dev-x86_64-*.7z --output "%TEMP%\mpv-dev.7z" shinchiro/mpv-winbuild-cmake&& rclone --progress --ignore-times archive extract "%TEMP%\mpv-dev.7z" "%CMDER_ROOT%\opt\mpv.net" --include "libmpv-2.dll"&& del "%TEMP%\mpv-dev.7z"
IF EXIST "%CMDER_ROOT%\opt\mpv.net\mpvnet.exe" IF NOT EXIST "%CMDER_ROOT%\opt\mpv.net\libmpv-2.dll" "%drawin%" download --select mpv-dev-x86_64-*.7z --output "%TEMP%\mpv-dev.7z" shinchiro/mpv-winbuild-cmake&& rclone --progress --ignore-times archive extract "%TEMP%\mpv-dev.7z" "%CMDER_ROOT%\opt\mpv.net" --include "libmpv-2.dll"&& del "%TEMP%\mpv-dev.7z"
IF EXIST "%CMDER_ROOT%\opt\mpv.net\mpvnet.exe" IF NOT EXIST "%CMDER_ROOT%\opt\mpv.net\libmpv-2.dll" rmdir /s /q "%CMDER_ROOT%\opt\mpv.net"

for /f "delims=" %%F in ('where mpvnet 2^>nul') do set mpvnetwin=%%F
for %%I in (%mpvnetwin%) do set mpvnetwininstall=%%~dpIportable_config
IF NOT EXIST "%mpvnetwininstall%" IF NOT EXIST "%mpvnetwin%" IF EXIST "%CMDER_ROOT%\opt\mpv.net\portable_config" SET mpvnetwininstall=%CMDER_ROOT%\opt\mpv.net\portable_config
IF EXIST "%mpvnetwininstall%" IF EXIST "%APPDATA%\mpv.net" rmdir /s /q "%APPDATA%\mpv.net"
REM IF NOT EXIST "%mpvnetwin%" IF EXIST "%APPDATA%\mpv.net" rmdir /s /q "%APPDATA%\mpv.net"
IF EXIST "%mpvnetwininstall%" IF EXIST "%LOCALAPPDATA%\mpv.net\scripts" IF EXIST "%CMDER_ROOT%\opt\mpv.net\mpvnet.exe" rmdir /s /q "%LOCALAPPDATA%\mpv.net"
REM IF NOT EXIST "%mpvnetwin%" IF EXIST "%LOCALAPPDATA%\mpv.net\scripts" rmdir /s /q "%LOCALAPPDATA%\mpv.net"
IF EXIST %PROGRAMFILES%\mpv.net IF NOT EXIST "%mpvnetwininstall%" SET mpvnetwininstall=%APPDATA%\mpv.net
where mpvnet.com >nul 2>&1&& IF NOT EXIST "%mpvnetwininstall%" SET mpvnetwininstall=%APPDATA%\mpv.net
where mpvnet.com >nul 2>&1|| where mpvnet.exe >nul 2>&1&& IF NOT EXIST "%mpvnetwininstall%" SET mpvnetwininstall=%LOCALAPPDATA%\mpv.net
IF NOT EXIST "%mpvnetwininstall%" IF NOT EXIST "%mpvnetwin%" IF EXIST "%CMDER_ROOT%\opt\mpv.net" SET mpvnetwininstall=%CMDER_ROOT%\opt\mpv.net\portable_config
IF NOT DEFINED mpvnetwininstall GOTO notmpvnetwin
IF EXIST "%mpvnetwin%" ECHO "%mpvnetwin%"
ECHO "%mpvnetwininstall%"
IF DEFINED RcloneBackup IF NOT DEFINED shutdownpc IF DEFINED mpvnetwininstall rclone sync --update --progress %remote%:Rclone/Cmder/opt/mpv.net/portable_config --include "recent.json" --include "*.bat" --include "input.conf" --include "mpv*.conf" --include "settings.xml" "%mpvnetwininstall%"
IF EXIST "%mpvnetwininstall%\scripts" rclone %copysync% --update --progress "%mpvnetwininstall%" --include "recent.json" --include "*.bat" --include "input.conf" --include "mpv*.conf" --include "settings.xml" %remote%:Rclone/Cmder/opt/mpv.net/portable_config
IF NOT DEFINED RcloneBackup IF DEFINED mpvnetwininstall rclone sync --update --progress %remote%:Rclone/Cmder/opt/mpv.net/portable_config --include "recent.json" --include "*.bat" --include "input.conf" --include "mpv*.conf" --include "settings.xml" "%mpvnetwininstall%"

IF NOT DEFINED shutdownpc2 IF EXIST "%mpvnetwininstall%\mpv-scripts-update-aria2.bat" call "%mpvnetwininstall%\mpv-scripts-update-aria2.bat"

:notmpvnetwin

IF EXIST "%CMDER_ROOT%\opt\mpvbeta\updater.bat" IF EXIST "%CMDER_ROOT%\opt\mpvbeta\vulkan-1.dll" rclone copy --ignore-times --progress "%CMDER_ROOT%\opt\mpvbeta" "%TEMP%\mpv" --min-age 11d --include "*.dll"&& IF EXIST "%TEMP%\mpv\vulkan-1.dll" "%PATHBIN%\ei" --retry 5 --skip-path --dir "%TEMP%\mpv" mpv-player/mpv@git-release --regex "x86_64-pc-windows-msvc\.zip"&& move "%TEMP%\mpv\vulkan-1.dll" "%CMDER_ROOT%\opt\mpvbeta" >nul 2>&1&& rmdir /s /q "%TEMP%\mpv" >nul 2>&1
IF EXIST "%CMDER_ROOT%\opt\mpvbeta\updater.bat" rclone delete --progress "%CMDER_ROOT%\opt\mpvbeta" --min-age 3M --include "mpv.exe" --include "*.dll"&& IF NOT EXIST "%CMDER_ROOT%\opt\mpvbeta\mpv.exe" rclone delete --progress "%CMDER_ROOT%\opt\mpvbeta" --exclude "portable_config/**"
REM IF NOT DEFINED shutdownpc IF EXIST "%CMDER_ROOT%\opt\mpvbeta\mpv.exe" IF EXIST "%CMDER_ROOT%\opt\mpvbeta\updater.bat" IF EXIST "%CMDER_ROOT%\opt\mpvbeta\vulkan-1.dll" start "" /Min cmd /c "%CMDER_ROOT%\opt\mpvbeta\updater.bat"
IF NOT DEFINED shutdownpc IF EXIST "%CMDER_ROOT%\opt\mpvbeta\mpv.exe" IF EXIST "%CMDER_ROOT%\opt\mpvbeta\updater.bat" IF EXIST "%CMDER_ROOT%\opt\mpvbeta\vulkan-1.dll" start "" /b cmd /c "%CMDER_ROOT%\opt\mpvbeta\updater.bat"
IF DEFINED shutdownpc IF EXIST "%CMDER_ROOT%\opt\mpvbeta\mpv.exe" IF EXIST "%CMDER_ROOT%\opt\mpvbeta\updater.bat" IF EXIST "%CMDER_ROOT%\opt\mpvbeta\vulkan-1.dll" cmd /c "%CMDER_ROOT%\opt\mpvbeta\updater.bat"

IF NOT EXIST "%CMDER_ROOT%\opt\mpvbeta\updater.bat" IF EXIST "%CMDER_ROOT%\opt\mpvbeta\mpv.exe" rclone move --ignore-times --progress "%CMDER_ROOT%\opt\mpvbeta" "%TEMP%\mpv" --min-age 9d --include "mpv.*"&& IF NOT EXIST "%CMDER_ROOT%\opt\mpvbeta\mpv.exe" rclone move --progress "%CMDER_ROOT%\opt\mpvbeta" "%TEMP%\mpv" --exclude "portable_config/**"&& rclone rmdirs "%CMDER_ROOT%\opt\mpvbeta"

REM IF NOT EXIST "%CMDER_ROOT%\opt\mpvbeta\mpv.com" IF EXIST "%mpvwin%" "%PATHBIN%\ei" --retry 5 --skip-path --dir "%CMDER_ROOT%\opt\mpvbeta" https://github.com/shinchiro/mpv-winbuild-cmake --regex "mpv-x86_64-2.*\.7z"

REM where vcruntime140.dll >nul 2>&1&& IF NOT EXIST "%CMDER_ROOT%\opt\mpvbeta\mpv.exe" IF NOT EXIST "%CMDER_ROOT%\opt\mpvbeta\vulkan-1.dll" "%PATHBIN%\ei" --retry 5 --skip-path --dir "%CMDER_ROOT%\opt\mpvbeta" mpv-player/mpv@git-release --regex "x86_64-pc-windows-msvc\.zip"&& rclone delete "%CMDER_ROOT%\opt\mpvbeta" --exclude "vulkan-1.dll" --exclude "portable_config/**"&& "%PATHBIN%\ei" --retry 5 --skip-path --dir "%CMDER_ROOT%\opt\mpvbeta" https://github.com/zhongfly/mpv-winbuild --regex "mpv-x86_64-2.*\.7z"

REM where vcruntime140.dll >nul 2>&1&& IF NOT EXIST "%CMDER_ROOT%\opt\mpvbeta\mpv.exe" IF NOT EXIST "%CMDER_ROOT%\opt\mpvbeta\vulkan-1.dll" "%PATHBIN%\ei" --retry 5 --skip-path --dir "%CMDER_ROOT%\opt\mpvbeta" mpv-player/mpv@git-release --regex "x86_64-pc-windows-msvc\.zip"&& IF NOT EXIST "%CMDER_ROOT%\opt\mpvbeta\updater.bat" "%PATHBIN%\ei" --retry 5 --skip-path --dir "%CMDER_ROOT%\opt\mpvbeta" https://github.com/zhongfly/mpv-winbuild --regex "mpv-x86_64-2.*\.7z"

where vcruntime140.dll >nul 2>&1&& IF EXIST "%CMDER_ROOT%\opt" IF NOT EXIST "%CMDER_ROOT%\opt\mpvbeta\mpv.exe" "%PATHBIN%\ei" --retry 5 --skip-path --dir "%CMDER_ROOT%\opt\mpvbeta" mpv-player/mpv@git-release --regex "x86_64-pc-windows-msvc\.zip"&& IF NOT EXIST "%CMDER_ROOT%\opt\mpvbeta\updater.bat" "%PATHBIN%\ei" --retry 5 --skip-path --dir "%CMDER_ROOT%\opt\mpvbeta" https://github.com/shinchiro/mpv-winbuild-cmake --regex "mpv-x86_64-2.*\.7z"&& IF EXIST "%TEMP%\mpv" rmdir /s /q "%TEMP%\mpv" >nul 2>&1

where vcruntime140.dll >nul 2>&1&& IF EXIST "%CMDER_ROOT%\opt\mpvbeta\mpv.exe" IF EXIST "%TEMP%\mpv\vulkan-1.dll" "%PATHBIN%\ei" --retry 5 --skip-path --dir "%CMDER_ROOT%\opt\mpvbeta" mpv-player/mpv@git-release --regex "x86_64-pc-windows-msvc\.zip"&& IF NOT EXIST "%CMDER_ROOT%\opt\mpvbeta\updater.bat" "%PATHBIN%\ei" --retry 5 --skip-path --dir "%CMDER_ROOT%\opt\mpvbeta" https://github.com/shinchiro/mpv-winbuild-cmake --regex "mpv-x86_64-2.*\.7z"

REM where vcruntime140.dll >nul 2>&1&& IF EXIST "%CMDER_ROOT%\opt\mpvbeta\mpv.exe" IF NOT EXIST "%CMDER_ROOT%\opt\mpvbeta\vulkan-1.dll" "%PATHBIN%\ei" --retry 5 --skip-path --dir "%CMDER_ROOT%\opt\mpvbeta" mpv-player/mpv@git-release --regex "x86_64-pc-windows-msvc\.zip"&& IF NOT EXIST "%CMDER_ROOT%\opt\mpvbeta\updater.bat" "%PATHBIN%\ei" --retry 5 --skip-path --dir "%CMDER_ROOT%\opt\mpvbeta" https://github.com/shinchiro/mpv-winbuild-cmake --regex "mpv-x86_64-2.*\.7z"

where vcruntime140.dll >nul 2>&1&& IF EXIST "%CMDER_ROOT%\opt" IF NOT EXIST "%CMDER_ROOT%\opt\mpvbeta\mpv.exe" "%PATHBIN%\ei" --retry 5 --skip-path --dir "%CMDER_ROOT%\opt\mpvbeta" mpv-player/mpv@git-release --regex "x86_64-pc-windows-msvc\.zip"&& IF EXIST "%TEMP%\mpv\mpv.exe" rmdir /s /q "%TEMP%\mpv" >nul 2>&1
IF EXIST "%CMDER_ROOT%\opt" IF NOT EXIST "%CMDER_ROOT%\opt\mpvbeta\mpv.exe" "%PATHBIN%\ei" --retry 5 --skip-path --dir "%CMDER_ROOT%\opt\mpvbeta" mpv-player/mpv@git-release --regex "x86_64-w64-mingw32-full\.zip"&& IF EXIST "%TEMP%\mpv\mpv.exe" rmdir /s /q "%TEMP%\mpv" >nul 2>&1|| IF EXIST "%TEMP%\mpv\mpv.exe" rclone move --delete-empty-src-dirs "%TEMP%\mpv" "%CMDER_ROOT%\opt\mpvbeta" >nul 2>&1

REM IF EXIST "%PATHBIN%" rmdir /s /q "%PATHBIN%"

IF EXIST "%CMDER_ROOT%" echo IF EXIST "%%CMDER_ROOT%%\opt\mpvbeta\mpv.exe" %%lib_path%% enhance_path "%%CMDER_ROOT%%\opt\mpvbeta"> "%CMDER_ROOT%\config\profile.d\mpv.bat"
IF EXIST "%CMDER_ROOT%\opt\mpv\mpv.exe" echo IF EXIST "%%CMDER_ROOT%%\opt\mpv\mpv.exe" SET "PATH=%%CMDER_ROOT%%\opt\mpv;%%PATH%%">> "%CMDER_ROOT%\config\profile.d\mpv.bat"
REM IF EXIST "%CMDER_ROOT%" echo IF EXIST "%%CMDER_ROOT%%\opt\mpvbeta\mpv.exe" SET "PATH=%%PATH%%;%%CMDER_ROOT%%\opt\mpvbeta">> "%CMDER_ROOT%\config\profile.d\mpv.bat"

IF EXIST "%CMDER_ROOT%" echo IF EXIST "%%CMDER_ROOT%%\opt\mpv.net\mpvnet.exe" %%lib_path%% enhance_path "%%CMDER_ROOT%%\opt\mpv.net">> "%CMDER_ROOT%\config\profile.d\mpv.bat"

IF EXIST "%CMDER_ROOT%\bin\yt-dlp.exe" echo doskey mpv=call yt-dlp --update --ignore-config --no-js-runtimes --no-plugin-dirs^^^& call mpv --ytdl-raw-options-append=no-js-runtimes= --script-opts-append=ytdl_preload-ytdl_opt22=--no-js-runtimes $*>> "%CMDER_ROOT%\config\profile.d\mpv.bat"

IF EXIST "%CMDER_ROOT%\bin\yt-dlp.exe" echo doskey yt-dlp="%CMDER_ROOT%\bin\yt-dlp.exe" --update --download-archive "%TEMP%\yt-dlp_temp\ytdl-archive.txt" $*>> "%CMDER_ROOT%\config\profile.d\mpv.bat"

IF EXIST "%CMDER_ROOT%" IF EXIST "%UVPYTHON%" echo IF EXIST "%UVPYTHON%" doskey yt-dlp=uvx --prerelease=allow --with "https://codeberg.org/Jembut-Foundation/yt-dlp-animein/archive/main.zip,https://github.com/Blu-Tiger/StreamingCommunity-yt-dlp-plugin/archive/refs/heads/main.zip" "yt-dlp[default,curl-cffi]" --download-archive "%TEMP%\yt-dlp_temp\ytdl-archive.txt" $*>> "%CMDER_ROOT%\config\profile.d\mpv.bat"

REM IF EXIST "%CMDER_ROOT%" IF EXIST "%UVPYTHON%" echo IF EXIST "%UVPYTHON%" doskey yt-dlp=uvx --prerelease=allow --with "yt-dlp[default,curl-cffi],https://github.com/yt-dlp-plugins/yt-dlp-animein/archive/main.zip,https://github.com/yt-dlp-plugins/yt-dlp-idlixku/archive/main.zip,https://github.com/yt-dlp-plugins/yt-dlp-animepahe/archive/main.zip,https://github.com/yt-dlp-plugins/yt-dlp-anikoto/archive/main.zip,https://github.com/kekkodance/yt-dlp-vixsrc/archive/master.zip" --from "https://github.com/hamza-siddiq/yt-dlp-page-stream/archive/refs/heads/main.zip" yt-dlp-page-stream --download-archive "%TEMP%\yt-dlp_temp\ytdl-archive.txt" $*>> "%CMDER_ROOT%\config\profile.d\mpv.bat"
REM IF EXIST "%CMDER_ROOT%" IF EXIST "%UVPYTHON%" echo IF EXIST "%UVPYTHON%" doskey mpv=uvx --prerelease=allow --with "yt-dlp[default,curl-cffi],https://github.com/yt-dlp-plugins/yt-dlp-animein/archive/main.zip,https://github.com/yt-dlp-plugins/yt-dlp-idlixku/archive/main.zip,https://github.com/yt-dlp-plugins/yt-dlp-animepahe/archive/main.zip,https://github.com/yt-dlp-plugins/yt-dlp-anikoto/archive/main.zip,https://github.com/kekkodance/yt-dlp-vixsrc/archive/master.zip" --from "https://github.com/hamza-siddiq/yt-dlp-page-stream/archive/refs/heads/main.zip" mpv.com --script-opts-append=ytdl_hook-ytdl_path=yt-dlp-page-stream $*>> "%CMDER_ROOT%\config\profile.d\mpv.bat"

IF EXIST "%CMDER_ROOT%" IF EXIST "%UVPYTHON%" echo IF EXIST "%UVPYTHON%" doskey mpvv=uvx --pre --with "https://codeberg.org/Jembut-Foundation/yt-dlp-animein/archive/main.zip,https://github.com/kekkodance/yt-dlp-vixsrc/archive/master.zip" --from "yt-dlp[default,curl-cffi]" mpv.com --ytdl-raw-options-append=no-js-runtimes= --script-opts-append=ytdl_preload-ytdl_opt22=--no-js-runtimes $*>> "%CMDER_ROOT%\config\profile.d\mpv.bat"
IF EXIST "%CMDER_ROOT%" IF EXIST "%UVPYTHON%" echo IF EXIST "%UVPYTHON%" doskey mpv=uvx --pre --with "https://codeberg.org/Jembut-Foundation/yt-dlp-animein/archive/main.zip,https://github.com/Blu-Tiger/StreamingCommunity-yt-dlp-plugin/archive/refs/heads/main.zip" --from "yt-dlp[default,curl-cffi]" mpv.com $*>> "%CMDER_ROOT%\config\profile.d\mpv.bat"

IF EXIST "%CMDER_ROOT%" IF EXIST "%UVPYTHON%" echo where mpvnet.com ^>nul 2^>^&1^&^& IF EXIST "%UVPYTHON%" doskey mpvnet=uvx --pre --with "https://codeberg.org/Jembut-Foundation/yt-dlp-animein/archive/main.zip,https://github.com/kekkodance/yt-dlp-vixsrc/archive/master.zip" --from "yt-dlp[default,curl-cffi]" mpvnet.com $*>> "%CMDER_ROOT%\config\profile.d\mpv.bat"

REM IF EXIST "%CMDER_ROOT%" IF EXIST "%UVPYTHON%" echo where mpvnet ^>nul 2^>^&1^&^& where mpvnet.com ^>nul 2^>^&1^|^| IF EXIST "%UVPYTHON%" doskey mpvnet=uvx --pre --with "https://github.com/yt-dlp-plugins/yt-dlp-animein/archive/main.zip,https://github.com/yt-dlp-plugins/yt-dlp-idlixku/archive/main.zip,https://github.com/yt-dlp-plugins/yt-dlp-animepahe/archive/main.zip,https://github.com/yt-dlp-plugins/yt-dlp-anikoto/archive/main.zip,https://github.com/kekkodance/yt-dlp-vixsrc/archive/master.zip" --from "yt-dlp[default,curl-cffi]" mpvnet $*>> "%CMDER_ROOT%\config\profile.d\mpv.bat"

IF NOT DEFINED shutdownpc IF EXIST "%CMDER_ROOT%\opt\mpvbeta\mpv.exe" call "%CMDER_ROOT%\opt\mpvbeta\portable_config\mpv-scripts-update-aria2.bat

REM IF EXIST "%YTDLPCONFIG%\plugins" rmdir /s /q "%YTDLPCONFIG%\plugins" >nul 2>&1
REM IF EXIST "%YTDLPCONFIG%\plugins" rclone delete "%YTDLPCONFIG%" --min-age 5d --rmdirs --include plugins/** >nul 2>&1
IF EXIST "%YTDLPCONFIG%\plugins" rclone delete "%YTDLPCONFIG%" --min-age 9d --rmdirs --exclude yt-dlp.conf >nul 2>&1

REM IF EXIST "%CMDER_ROOT%\bin\yt-dlp.exe" SET "PATH=%PATH%;%CMDER_ROOT%\bin"

IF NOT EXIST "%APPDATA%\uv\tools\yt-dlp\Lib\site-packages\yt_dlp_plugins\extractor\animein" IF NOT EXIST "%UV_TOOL_DIR%\yt-dlp\Lib\site-packages\yt_dlp_plugins\extractor\animein" start "" /b cmd /c call aria2c --allow-overwrite --force-sequential https://codeberg.org/Jembut-Foundation/yt-dlp-animein/raw/branch/main/yt_dlp_plugins/extractor/animein/__init__.py https://codeberg.org/Jembut-Foundation/yt-dlp-animein/raw/branch/main/yt_dlp_plugins/extractor/animein/animein.py https://codeberg.org/Jembut-Foundation/yt-dlp-animein/raw/branch/main/yt_dlp_plugins/extractor/animein/common.py --dir="%YTDLPCONFIG%\plugins\yt-dlp-animein\yt_dlp_plugins\extractor\animein"^|^| call aria2c --allow-overwrite --force-sequential https://github.com/yt-dlp-plugins/yt-dlp-animein/raw/refs/heads/main/yt_dlp_plugins/extractor/animein/__init__.py https://github.com/yt-dlp-plugins/yt-dlp-animein/raw/refs/heads/main/yt_dlp_plugins/extractor/animein/animein.py https://github.com/yt-dlp-plugins/yt-dlp-animein/raw/refs/heads/main/yt_dlp_plugins/extractor/animein/common.py --dir="%YTDLPCONFIG%\plugins\yt-dlp-animein\yt_dlp_plugins\extractor\animein"

REM start "" /b aria2c --allow-overwrite https://github.com/yt-dlp-plugins/yt-dlp-anikoto/archive/refs/heads/devel.zip --dir="%TEMP%" -o "yt-dlp-anikoto.zip"^&^& rclone --ignore-times archive extract "%TEMP%\yt-dlp-anikoto.zip" "%YTDLPCONFIG%\plugins" --include "*.py"

REM start "" /b aria2c --allow-overwrite --force-sequential https://github.com/de-code/yt-dlp-plugin-xgcartoon/raw/refs/heads/main/yt_dlp_plugins/extractor/olevod_plugin.py https://github.com/de-code/yt-dlp-plugin-xgcartoon/raw/refs/heads/main/yt_dlp_plugins/extractor/xgcartoon_plugin.py --dir="%YTDLPCONFIG%\plugins\yt-dlp-plugin-xgcartoon\yt_dlp_plugins\extractor"
REM aria2c --allow-overwrite --force-sequential https://github.com/de-code/yt-dlp-plugin-xgcartoon/raw/refs/heads/main/yt_dlp_plugins/extractor/xgcartoon_plugin.py --dir="%YTDLPCONFIG%\plugins\yt-dlp-plugin-xgcartoon\yt_dlp_plugins\extractor"

REM start "" /b aria2c --allow-overwrite --force-sequential https://github.com/igsha/yt-dlp-plugins/raw/refs/heads/master/janus/yt_dlp_plugins/extractor/anidb.py --dir="%YTDLPCONFIG%\plugins\janus\yt_dlp_plugins\extractor"

IF NOT EXIST "%APPDATA%\uv\tools\yt-dlp\Lib\site-packages\yt_dlp_plugins\extractor\streamingcommunity.py" IF NOT EXIST "%UV_TOOL_DIR%\yt-dlp\Lib\site-packages\yt_dlp_plugins\extractor\streamingcommunity.py" start "" /b aria2c --allow-overwrite --force-sequential https://github.com/Blu-Tiger/StreamingCommunity-yt-dlp-plugin/raw/refs/heads/main/yt_dlp_plugins/extractor/streamingcommunity.py  --dir="%YTDLPCONFIG%\plugins\StreamingCommunity-yt-dlp-plugin\yt_dlp_plugins\extractor"

REM start "" /b cmd /c call aria2c --allow-overwrite --force-sequential https://codeberg.org/candrapersada/yt-dlp-mirainime/raw/branch/main/yt_dlp_plugins/extractor/mirainime.py --dir="%YTDLPCONFIG%\plugins\yt-dlp-mirainime\yt_dlp_plugins\extractor"^|^| IF NOT EXIST "%YTDLPCONFIG%\plugins\yt-dlp-mirainime\yt_dlp_plugins\extractor" call aria2c --allow-overwrite --force-sequential https://github.com/yt-dlp-plugins/yt-dlp-mirainime/raw/refs/heads/main/yt_dlp_plugins/extractor/mirainime.py --dir="%YTDLPCONFIG%\plugins\yt-dlp-mirainime\yt_dlp_plugins\extractor"

IF NOT EXIST "%APPDATA%\uv\tools\yt-dlp\Lib\site-packages\yt_dlp_plugins\postprocessor\chrome_cookie_unlock.py" IF NOT EXIST "%UV_TOOL_DIR%\yt-dlp\Lib\site-packages\yt_dlp_plugins\postprocessor\chrome_cookie_unlock.py" start "" /b aria2c --allow-overwrite "https://github.com/seproDev/yt-dlp-ChromeCookieUnlock/releases/latest/download/yt-dlp-ChromeCookieUnlock.zip" --dir="%YTDLPCONFIG%\plugins"

REM rclone copyto --update %remote%:Rclone/Cmder/opt/yt-dlp/yt-dlp.conf "%YTDLPCONFIG%\yt-dlp.conf"&& rclone copyto --update "%YTDLPCONFIG%\yt-dlp.conf" %remote%:Rclone/Cmder/opt/yt-dlp/yt-dlp.conf
rclone copy --update %remote%:Rclone/Cmder/opt/yt-dlp "%YTDLPCONFIG%" --include "*.conf" --include "mirainime.py"&& rclone copy --update "%YTDLPCONFIG%" %remote%:Rclone/Cmder/opt/yt-dlp --include "mirainime.py"&& rclone touch "%YTDLPCONFIG%\plugins\yt-dlp-mirainime" --recursive
IF EXIST "%CMDER_ROOT%\opt\yt-dlp\cookies.txt" del "%CMDER_ROOT%\opt\yt-dlp\cookies.txt"
IF EXIST "%TEMP%" echo --paths temp:"${TEMP}/yt-dlp_temp"> "%YTDLPCONFIG%\config"
IF NOT EXIST "%YTDLPCONFIG%\yt-dlp.conf" IF EXIST "%CMDER_ROOT%\opt\yt-dlp\yt-dlp.conf" echo --config-location "%CMDER_ROOT%\opt\yt-dlp\yt-dlp.conf">> "%YTDLPCONFIG%\config"
IF EXIST "%YTDLPCONFIG%\yt-dlp.conf" echo --config-location "%YTDLPCONFIG%\yt-dlp.conf">> "%YTDLPCONFIG%\config"
where node >nul 2>&1&& echo --js-runtimes node>> "%YTDLPCONFIG%\config"
where bun >nul 2>&1&& echo --js-runtimes bun>> "%YTDLPCONFIG%\config"

REM where firefox >nul 2>&1|| IF NOT EXIST "%ProgramFiles%\Mozilla Firefox\firefox.exe" IF NOT EXIST "%LOCALAPPDATA%\BraveSoftware\Brave-Browser\User Data" IF EXIST "%CMDER_ROOT%" echo --cookies "%YTDLPCONFIG%\cookies.txt">> "%YTDLPCONFIG%\config"
REM IF NOT EXIST "%LOCALAPPDATA%\BraveSoftware\Brave-Browser\User Data" IF EXIST "%CMDER_ROOT%" echo --cookies "%YTDLPCONFIG%\cookies.txt">> "%YTDLPCONFIG%\config"
IF EXIST "%CMDER_ROOT%" echo --cookies "%YTDLPCONFIG%\cookies.txt">> "%YTDLPCONFIG%\config"

IF EXIST "%LOCALAPPDATA%\Chromium\User Data" echo #--cookies-from-browser chromium>> "%YTDLPCONFIG%\config"
IF EXIST "%LOCALAPPDATA%\Supermium\User Data" echo #--cookies-from-browser chromium:"%LOCALAPPDATA%\Supermium\User Data">> "%YTDLPCONFIG%\config"
REM IF EXIST "%LOCALAPPDATA%\BraveSoftware\Brave-Browser\User Data" echo --cookies-from-browser brave>> "%YTDLPCONFIG%\config"&& IF EXIST "%YTDLPCONFIG%\cookies.txt" del "%YTDLPCONFIG%\cookies.txt"
REM IF EXIST "%LOCALAPPDATA%\Google\Chrome\User Data" echo --cookies-from-browser chrome>> "%YTDLPCONFIG%\config"
REM IF EXIST "%ProgramFiles%\Google\Chrome" echo --cookies-from-browser chrome>> "%YTDLPCONFIG%\config"

IF EXIST "%ProgramFiles%\Mozilla Firefox\firefox.exe" echo --cookies-from-browser firefox>> "%YTDLPCONFIG%\config"&& IF EXIST "%YTDLPCONFIG%\cookies.txt" del "%YTDLPCONFIG%\cookies.txt"
where firefox >nul 2>&1&& echo --cookies-from-browser firefox>> "%YTDLPCONFIG%\config"&& IF EXIST "%YTDLPCONFIG%\cookies.txt" del "%YTDLPCONFIG%\cookies.txt"

REM where firefox >nul 2>&1&& (IF EXIST "%YTDLPCONFIG%\cookies.txt" echo del "%YTDLPCONFIG%\cookies.txt"">> "%CMDER_ROOT%\config\profile.d\mpv.bat")|| IF EXIST "%YTDLPCONFIG%\cookies.txt" IF EXIST "%ProgramFiles%\Mozilla Firefox\firefox.exe" (echo del "%YTDLPCONFIG%\cookies.txt">> "%CMDER_ROOT%\config\profile.d\mpv.bat") else IF EXIST "%LOCALAPPDATA%\BraveSoftware\Brave-Browser\User Data" (echo del "%YTDLPCONFIG%\cookies.txt">> "%CMDER_ROOT%\config\profile.d\mpv.bat")

IF EXIST "%CMDER_ROOT%\opt\Ventoy" echo doskey Ventoy2Disk="%CMDER_ROOT%\opt\Ventoy\altexe\Ventoy2Disk_X64.exe" $*>> "%CMDER_ROOT%\config\profile.d\mpv.bat"&& echo doskey VentoyPlugson="%CMDER_ROOT%\opt\Ventoy\altexe\VentoyPlugson_X64.exe" $*>> "%CMDER_ROOT%\config\profile.d\mpv.bat"
IF EXIST "%CMDER_ROOT%\opt\Ventoy" echo doskey VentoyVlnk="%CMDER_ROOT%\opt\Ventoy\VentoyVlnk.exe" $*>> "%CMDER_ROOT%\config\profile.d\mpv.bat"
IF EXIST "%CMDER_ROOT%\opt\Ventoy" echo %%lib_path%% enhance_path "%CMDER_ROOT%\opt\Ventoy">> "%CMDER_ROOT%\config\profile.d\mpv.bat"

where aria2-next >nul 2>&1&& echo where aria2-next ^>nul 2^>^&1^&^& doskey aria2c=aria2-next $*>> "%CMDER_ROOT%\config\profile.d\mpv.bat"

IF EXIST "%CMDER_ROOT%\bin\ublockdns.exe" echo doskey ublockdns=ublockdns run -profile wv13kash $*>> "%CMDER_ROOT%\config\profile.d\mpv.bat"
IF EXIST "%CMDER_ROOT%\bin\ublockdns.exe" IF EXIST "%CMDER_ROOT%\opt\gsudo" echo doskey ubadmin="%CMDER_ROOT%\opt\gsudo\x64\gsudo" ublockdns run -profile wv13kash $*>> "%CMDER_ROOT%\config\profile.d\mpv.bat"

SET YTBACKUP=%~dp0..\ytmpvbackuprclone
IF EXIST "%YTBACKUP%" ECHO %YTBACKUP%
timeout /t 10 /nobreak
IF EXIST "%YTBACKUP%" rclone sync --update --progress "%~dp0\" --exclude "RcloneBackup.7z" --exclude "RcloneBackup.zip" --exclude "rclone.conf" --exclude "*LOG*" %remote%:Rclone/ytmpvbackuprclone
IF EXIST "%YTBACKUP%" IF EXIST "%~dp0..\Youtube Game" rclone sync --update --progress "%~dp0..\Youtube Game" --include "*.{conf,m3u,m3u8}" %remote%:"Rclone/Youtube Game"
IF EXIST "%YTBACKUP%" IF NOT EXIST "%~dp0..\Youtube Game" rclone copy --update --progress %remote%:"Rclone/Youtube Game" --include "*.{conf,m3u,m3u8}" "%~dp0..\Youtube Game"

IF EXIST "%YTBACKUP%" IF EXIST "%~dp0..\Youtube Game" rclone sync --progress %remote%:"Rclone/Youtube Game" --include "*.{m3u,m3u8}" "%~dp0..\Youtube Game"

rem IF EXIST "%YTBACKUP%" IF EXIST "%~dp0..\Youtube Game" rclone delete "%~dp0..\Youtube Game" --include "ytdl-archive.txt"
IF EXIST "%YTBACKUP%" IF EXIST "%~dp0..\Youtube Game" rclone rmdirs "%~dp0..\Youtube Game"
REM IF EXIST "%CMDER_ROOT%\opt\yt-dlp\yt-dlp_temp" rclone purge "%CMDER_ROOT%\opt\yt-dlp\yt-dlp_temp"

rem IF EXIST "%TEMP%" rclone purge "%TEMP%" >nul 2>&1 & rclone rmdirs "%TEMP%" >nul 2>&1 & rclone delete  "%CMDER_ROOT%" --include "README.md" --include "Readme.md" --include "LICENSE" >nul 2>&1

IF EXIST "%TEMP%" rclone delete "%TEMP%" --min-age 9d >nul 2>&1 & rclone rmdirs "%TEMP%" >nul 2>&1 & rclone delete "%CMDER_ROOT%" --include "README.md" --include "Readme.md" --include "LICENSE" --include "/docs/*" >nul 2>&1

call PowerShell Clear-RecycleBin -force -ErrorAction:Ignore

IF EXIST "%LocalAppData%\rclone\vfs" rclone delete "%LocalAppData%\rclone" --min-age 1M
IF EXIST "%LocalAppData%\rclone\vfs" rclone rmdirs "%LocalAppData%\rclone"

IF EXIST "%ProgramFiles%\FreeTube\FreeTube.exe" rclone copy --update --progress %remote%:"Rclone/FreeTube data" --include "playlists.db" --include "profiles.db" --include "settings.db" "%APPDATA%\FreeTube"& rclone copy --update --progress "%APPDATA%\FreeTube" --include "playlists.db" --include "profiles.db" --include "settings.db" %remote%:"Rclone/FreeTube data"
IF EXIST "%LOCALAPPDATA%\Programs\FreeTube\FreeTube.exe" rclone copy --update --progress %remote%:"Rclone/FreeTube data" --include "playlists.db" --include "profiles.db" --include "settings.db" "%APPDATA%\FreeTube"& rclone copy --update --progress "%APPDATA%\FreeTube" --include "playlists.db" --include "profiles.db" --include "settings.db" %remote%:"Rclone/FreeTube data"

REM ECHO %remote% to %remote2%
rclone dedupe --dedupe-mode newest MEGADrive:

REM rclone --update --progress %copysync% %remote%:Rclone --exclude "RcloneBrowser/**" --exclude "RetroArch/**" %remote2%:Rclone
REM IF EXIST "%PROGRAMFILES(X86)%\WinFsp" rclone --update --progress sync mydrive:Anime --include "*.{m3u,m3u8}" MEGADrive:Anime
REM IF NOT EXIST "%PROGRAMFILES(X86)%\WinFsp" rclone --update --progress %copysync% mydrive:Anime --include "*.{m3u,m3u8}" MEGADrive:Anime
REM rclone --progress copy MEGADrive:Anime --include "*.{m3u,m3u8}" mydrive:Anime

rclone cleanup MEGADrive:
where yt-dlp >nul 2>&1&& yt-dlp --rm-cache-dir --ignore-config
where deno >nul 2>&1&& deno clean

rclone --progress bisync MEGADrive:Rclone --filter "- /RcloneBrowser/**" --filter "- /RetroArch/**" --filter "+ /{Cmder,Youtube Game,ytmpvbackuprclone}**" --filter "+ *.{m3u,m3u8}" --filter "- *" --max-size 1M mydrive:Rclone --force --conflict-resolve path1 --conflict-loser delete --backup-dir1 MEGADrive:"Rclone Backup" 2>nul || rclone --progress bisync -v MEGADrive:Rclone --filter "- /RcloneBrowser/**" --filter "- /RetroArch/**" --filter "+ /{Cmder,Youtube Game,ytmpvbackuprclone}**" --filter "+ *.{m3u,m3u8}" --filter "- *" --max-size 1M mydrive:Rclone --resync

REM rclone %copysync% -v --update --progress MEGADrive:Rclone mydrive:Rclone --exclude "RcloneBrowser/**" --exclude "RetroArch/**" --exclude "*.{mkv,mp3,mp4,rar,reg,srt,xbel,xbel.lock,vtt,zip}"&& rclone copy --size-only -v --progress mydrive:Rclone MEGADrive:Rclone --exclude "RcloneBrowser/**" --exclude "RetroArch/**" --exclude "*.{mkv,mp3,mp4,rar,reg,srt,xbel,xbel.lock,vtt,zip}"

REM rclone --progress sync --update MEGADrive:Rclone mydrive:Rclone --exclude "Anime/**" --exclude "RcloneBrowser/**" --exclude "RetroArch/**" --exclude "*.{mkv,mp3,mp4,rar,reg,srt,xbel,xbel.lock,vtt,zip}"

REM rclone --progress bisync -v MEGADrive:Rclone --include "*.{m3u,m3u8}" mydrive:Rclone|| rclone --progress bisync -v MEGADrive:Rclone --include "*.{m3u,m3u8}" mydrive:Rclone --resync

REM rclone rmdirs mydrive:Rclone&& rclone rmdirs MEGADrive:Rclone

rem echo @ECHO OFF> "%PATHBIN%\ts.bat"
rem echo setlocal>> "%PATHBIN%\ts.bat"
rem echo chcp 65001 ^> nul>> "%PATHBIN%\ts.bat"
rem echo for /r %%%%F in (*.ts *.mkv *.mp4 ^*.flv) do (>> "%PATHBIN%\ts.bat"
rem echo     ffmpeg -err_detect ignore_err -y -i "%%%%F" -metadata title="" -c:v libx264 -vf "scale='min(640,iw)':'min(360,ih)'" -c:a aac -crf 35 -b:a 48k -f mp4 "%%%%~dpnF.m4v">> "%PATHBIN%\ts.bat"
rem echo     if not errorlevel 1 if exist "%%%%~dpnF.m4v" del /q "%%%%F">> "%PATHBIN%\ts.bat"
rem echo )>> "%PATHBIN%\ts.bat"
rem echo for /r %%%%a in (*.ts *.mkv *.mp4) do if exist "%%%%a" GOTO next3>> "%PATHBIN%\ts.bat"
rem echo for /r %%%%a in (*.m4v) do move "%%%%~dpna.m4v" "%%%%~dpna.mp4">> "%PATHBIN%\ts.bat"
rem echo endlocal>> "%PATHBIN%\ts.bat"
rclone rmdirs "%LOCALAPPDATA%">nul 2>&1 & rclone rmdirs "%APPDATA%" >nul 2>&1 & rclone rmdirs "%CMDER_ROOT%" >nul 2>&1

IF DEFINED RcloneBackup IF EXIST "%YTBACKUP%" rclone archive create %remote%:Rclone --exclude "Anime/**" --exclude "**RcloneBrowser/**" --exclude "Cmder Backup/**" --exclude "RetroArch/**" --exclude "**chromium*/**" "%~dp0RcloneBackup.zip"

REM IF NOT DEFINED shutdownpc where scoop >nul 2>&1&& start "" /Min cmd /c scoop update *^&^& scoop cleanup *^&^& scoop cache rm *
IF NOT DEFINED shutdownpc where scoop >nul 2>&1&& start "" /b cmd /c scoop update *^&^& scoop cleanup *^&^& scoop cache rm *

IF NOT EXIST "%ProgramFiles%\UniGetUI\UniGetUI.exe" IF NOT EXIST "%LOCALAPPDATA%\Programs\UniGetUI\UniGetUI.exe" IF EXIST "%LOCALAPPDATA%\Programs\FreeTube\FreeTube.exe" cmd /c winget install -e --id FreeTube.FreeTube --silent --accept-package-agreements --accept-source-agreements
IF NOT EXIST "%ProgramFiles%\UniGetUI\UniGetUI.exe" IF NOT EXIST "%LOCALAPPDATA%\Programs\UniGetUI\UniGetUI.exe" IF EXIST "%ProgramFiles%\FreeTube\FreeTube.exe" cmd /c winget install -e --id FreeTube.FreeTube --silent --accept-package-agreements --accept-source-agreements

ECHO shutdownpc
IF DEFINED shutdownpc timeout /t 60 /nobreak
IF NOT DEFINED shutdownpc timeout /t 30 /nobreak
IF DEFINED shutdownpc shutdown -a&& timeout /t 2 /nobreak
%shutdownpc%
