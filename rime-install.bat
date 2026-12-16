@echo off

setlocal enabledelayedexpansion

title Rime package installer (/plum/ 2.0)

set "root_dir=%~dp0"
set "PATH=%root_dir%;%PATH%"

set "config_file=%~dp0rime-install-config.bat"
if exist "%config_file%" call "%config_file%"

if not defined RIME_WORKSPACE set "RIME_WORKSPACE=%USERPROFILE%\.rime"
if not defined RIME_BIN_DIR set "RIME_BIN_DIR=%RIME_WORKSPACE%\bin"
if not defined RIME_CLI_REPO set "RIME_CLI_REPO=lotem/rime-cli"
if not defined RIME_CLI_VERSION set "RIME_CLI_VERSION=latest"
set "RIME_EXE=%RIME_BIN_DIR%\rime.exe"

if "%use_plum_v1%" == "1" goto legacy_v1
if "%plum_legacy%" == "1" goto legacy_v1

rem 0 arguments: install or update rime-cli and leave PATH ready in this terminal
if "%~1" == "" (
  call :install_rime_cli
  if errorlevel 1 exit /b !errorlevel!
  call :print_next_steps
  goto export_path_ok
)

rem CLI installation & self-update: `rime-install.bat cli`, `rime-install.bat plum`, `rime-install.bat --update`
if "%~2" == "" (
  if /i "%~1" == "cli" (
    call :install_rime_cli
    if errorlevel 1 exit /b !errorlevel!
    call :print_next_steps
    goto export_path_ok
  )
  if /i "%~1" == "plum" (
    call :install_rime_cli
    if errorlevel 1 exit /b !errorlevel!
    goto export_path_ok
  )
  if /i "%~1" == "--update" (
    call :install_rime_cli
    if errorlevel 1 exit /b !errorlevel!
    goto export_path_ok
  )
)

rem Forward native rime subcommands directly to rime.exe
for %%S in (add build deploy download env get install list new patch select test -h --help -V --version) do (
  if "%~1" == "%%S" (
    call :ensure_rime_cli
    if errorlevel 1 exit /b !errorlevel!
    "%RIME_EXE%" %*
    set "_rc=!errorlevel!"
    goto export_path_rc
  )
)

rem Detect legacy v1-only arguments (local/remote .zip, *-packages.bat/.conf, URLs, 7z, git, a:b:c)
set "_need_v1=0"
call :check_v1_args %*
if "!_need_v1!" == "1" goto legacy_v1

rem Backwards-compatible recipe arguments (e.g. `:preset`, `--select`, `luna-pinyin`)
call :ensure_rime_cli
if errorlevel 1 exit /b !errorlevel!

set "_no_dl="
if defined no_update set "_no_dl=--no-download"

if defined rime_dir (
  "%RIME_EXE%" install %_no_dl% --source-dir "%rime_dir%" %*
) else (
  if defined rime_frontend (
    for /f "tokens=1,2 delims=/" %%a in ("%rime_frontend%") do (
      if "%%b" == "" (set "_fe=%%a") else (set "_fe=%%b")
    )
  ) else (
    set "_fe=auto"
  )
  set "_fe_dir="
  for /f "usebackq delims=" %%d in (`"%RIME_EXE%" -q env --frontend "!_fe!" TARGET_DIR 2^>nul`) do (
    if not defined _fe_dir set "_fe_dir=%%d"
  )
  if defined _fe_dir (
    "%RIME_EXE%" install %_no_dl% --source-dir "!_fe_dir!" --frontend "!_fe!" %*
  ) else (
    "%RIME_EXE%" install %_no_dl% --frontend "!_fe!" %*
  )
)
set "_rc=!errorlevel!"
goto export_path_rc

:check_v1_args
if "%~1" == "" exit /b 0
set "_arg=%~1"
if /i "!_arg!" == "7z" (set "_need_v1=1" & exit /b 0)
if /i "!_arg!" == "git" (set "_need_v1=1" & exit /b 0)
if /i "!_arg:~-4!" == ".zip" (set "_need_v1=1" & exit /b 0)
if /i "!_arg:~-13!" == "-packages.bat" (set "_need_v1=1" & exit /b 0)
if /i "!_arg:~-5!" == ".conf" (set "_need_v1=1" & exit /b 0)
if /i "!_arg:~0,7!" == "http://" (set "_need_v1=1" & exit /b 0)
if /i "!_arg:~0,8!" == "https://" (set "_need_v1=1" & exit /b 0)
set "_no_colon=!_arg::=!"
if not "!_no_colon!" == "!_arg!" (
  for /f "tokens=1,2,3 delims=:" %%x in ("!_arg!") do (
    if not "%%z" == "" (set "_need_v1=1" & exit /b 0)
  )
)
shift
goto check_v1_args

:ensure_rime_cli
if exist "%RIME_EXE%" if not "%RIME_CLI_UPDATE%" == "1" exit /b 0
call :install_rime_cli
exit /b %errorlevel%

:install_rime_cli
where /q powershell
if errorlevel 1 (
  echo [plum] ERROR: PowerShell was not found. Falling back to legacy installer is available via `set use_plum_v1=1`.
  exit /b 1
)
if exist "%root_dir%rime-install.ps1" (
  set "RIME_INSTALL_NO_BANNER=1"
  powershell -NoProfile -ExecutionPolicy Bypass -File "%root_dir%rime-install.ps1"
  set "_ps_rc=!errorlevel!"
  set "RIME_INSTALL_NO_BANNER="
  exit /b !_ps_rc!
)
rem Standalone mode (downloaded by rime-install-bootstrap.bat): run inline PowerShell installer
powershell -NoProfile -ExecutionPolicy Bypass -Command ^
  "$ErrorActionPreference='Stop';" ^
  "try { $p=[Net.SecurityProtocolType]::Tls12; if ([Enum]::GetNames([Net.SecurityProtocolType]) -contains 'Tls13') { $p=$p -bor [Net.SecurityProtocolType]::Tls13 }; [Net.ServicePointManager]::SecurityProtocol=$p } catch {};" ^
  "$repo=$env:RIME_CLI_REPO; $ver=$env:RIME_CLI_VERSION; $binDir=$env:RIME_BIN_DIR; $exe=Join-Path $binDir 'rime.exe';" ^
  "$tmp=Join-Path ([IO.Path]::GetTempPath()) ('rime-cli-'+[Guid]::NewGuid().ToString('N')); $ext=Join-Path $tmp 'extract'; New-Item -ItemType Directory -Force -Path $ext | Out-Null;" ^
  "try {" ^
  "  if ($env:RIME_CLI_ARCHIVE) { $arc=$env:RIME_CLI_ARCHIVE } else {" ^
  "    $base = if ($ver -eq 'latest') { 'https://github.com/'+$repo+'/releases/latest/download/' } else { 'https://github.com/'+$repo+'/releases/download/'+$ver+'/' };" ^
  "    $arc=Join-Path $tmp 'rime-cli-Windows.zip'; Write-Host ('[plum] Downloading rime-cli-Windows.zip ('+$repo+' @ '+$ver+') ...');" ^
  "    try { Invoke-WebRequest -UseBasicParsing -Uri ($base+'rime-cli-Windows.zip') -OutFile $arc }" ^
  "    catch { Write-Warning '[plum] rime-cli-Windows.zip unavailable; falling back to rime-cli-Windows.7z ...'; $arc=Join-Path $tmp 'rime-cli-Windows.7z'; Invoke-WebRequest -UseBasicParsing -Uri ($base+'rime-cli-Windows.7z') -OutFile $arc }" ^
  "  };" ^
  "  if ($arc -like '*.zip') { Expand-Archive -Force -Path $arc -DestinationPath $ext }" ^
  "  else {" ^
  "    $z = (Get-Command 7z.exe -ErrorAction SilentlyContinue).Source;" ^
  "    if (-not $z -and (Test-Path (Join-Path $env:ProgramFiles '7-Zip\7z.exe'))) { $z = Join-Path $env:ProgramFiles '7-Zip\7z.exe' };" ^
  "    if ($z) { & $z x -y ('-o'+$ext) $arc | Out-Null } else { tar.exe -xf $arc -C $ext };" ^
  "    if ($LASTEXITCODE -ne 0) { throw 'Failed to extract '+$arc }" ^
  "  };" ^
  "  New-Item -ItemType Directory -Force -Path $binDir | Out-Null;" ^
  "  Copy-Item -Force -Recurse -Path (Join-Path $ext '*') -Destination $binDir;" ^
  "  $v = & $exe --version 2>&1; Write-Host ('[plum] Installed '+$v+' to '+$exe);" ^
  "  if ($env:RIME_NO_MODIFY_PATH -ne '1') {" ^
  "    $cur=[Environment]::GetEnvironmentVariable('Path','User'); $parts=@(); if ($cur) { $parts=$cur -split ';' | Where-Object { $_ -ne '' } };" ^
  "    if (-not ($parts | Where-Object { $_.TrimEnd('\') -ieq $binDir.TrimEnd('\') })) {" ^
  "      [Environment]::SetEnvironmentVariable('Path',(($parts+$binDir) -join ';'),'User');" ^
  "      Write-Host ('[plum] Added '+$binDir+' to User PATH.')" ^
  "    }" ^
  "  }" ^
  "} finally { if (Test-Path $tmp) { Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue } }"
exit /b %errorlevel%

:print_next_steps
echo.
echo rime-cli (/plum/ 2.0) is ready.
echo.
echo Quick start:
echo   rime env                                         # check workspace ^& detected Rime frontends
echo   rime list                                        # browse available recipes
echo   rime install --select --deploy --frontend auto   # interactive recipe menu
echo   rime install :preset --deploy --frontend auto    # install ^& deploy preset schemas
echo.
echo To update rime-cli later:
echo   rime-install.bat --update
echo.
exit /b 0

:export_path_ok
set "_rc=0"
:export_path_rc
set "_export_bin=%RIME_BIN_DIR%"
endlocal & set "_rime_bin_export=%_export_bin%" & set "_rime_exit_rc=%_rc%"
echo ";%PATH%;" | find /I ";%_rime_bin_export%;" >nul
if errorlevel 1 set "PATH=%_rime_bin_export%;%PATH%"
set "_rime_bin_export="
set "_rime_exit_rc=" & exit /b %_rime_exit_rc%

rem ==========================================================================
rem Legacy /plum/ v1 fallback (preserved for .zip drag-and-drop, *-packages.bat,
rem legacy URLs, 7z/git helpers, and explicit `set use_plum_v1=1`)
rem ==========================================================================
:legacy_v1
if not defined rime_dir set "rime_dir=%APPDATA%\Rime"
if not defined download_cache_dir set "download_cache_dir=%TEMP%"
if not exist "%download_cache_dir%" mkdir "%download_cache_dir%"

echo.
echo Rime package installer (legacy /plum/ v1 mode)
echo.
echo Working directory: %CD%
echo Package installer directory: %root_dir%
echo Download cache directory: %download_cache_dir%
echo Rime user directory: %rime_dir%
echo.

if defined ProgramFiles(x86) (set arch=64) else (set arch=32)

call :find_7z
call :find_git_bash
call :find_downloader

if not defined use_plum if "%has_git_bash%" == "1" set use_plum=1

:process_arguments
if "%1" == "" set batch_interactive=1

if "%1" == "--select" if "%use_plum%" == "1" (
  call :install_with_plum %*
  exit /b !errorlevel!
)

set /a installed_packages=0

:next
if "%batch_interactive%" == "1" (
  set package=
  echo. && (set /p package=Enter package name, URL, user/repo or downloaded ZIP to install: )
) else (
  set package=%1
  shift
)
if "%package%" == "" goto finish

call :install_package
if errorlevel 1 exit /b %errorlevel%
goto next

:install_package
if "%package%" == "7z" (
  call :install_7z
  exit /b %errorlevel%
) else if "%package%" == "git" (
  call :install_git
  exit /b %errorlevel%
) else if "%package%" == "plum" (
  call :install_with_plum plum
  exit /b %errorlevel%
) else if "%package:.zip=%.zip" == "%package%" (
  if "https://github.com/%package:https://github.com/=%" == "%package%" (
     set user_repo_path=%package:https://github.com/=%
     set archive_name=%package:*/archive/=%
     for /f "tokens=1 usebackq delims=." %%g in ('!archive_name!') do set branch=%%g
     call set package_repo=%%user_repo_path:/archive/!archive_name!=%%
     call :download_package
  ) else (
    set package_file=%package%
    call :install_zip_package
  )
  goto :after_install_package
)

:prefer_plum_installer
if "%use_plum%" == "1" (
  call :install_with_plum %package%
  goto after_install_package
)
:fallback_to_builtin_installer
set branch=
if "https://github.com/%package:https://github.com/=%" == "%package%" (
  set user_repo_path=%package:https://github.com/=%
  if not "%package:/tree/=%" == "%package%" (
    set branch=%package:*/tree/=%
  )
  if defined branch (
    call set package_repo=%%user_repo_path:/tree/!branch!=%%
  ) else (
    set package_repo=!user_repo_path!
  )
  call :download_package
) else if "%package:-packages.bat=%-packages.bat" == "%package%" (
  call "%package%"
  call :install_package_group
) else if ":%package::=%" == "%package%" (
  call "%package::=%-packages.bat"
  call :install_package_group
) else if not "%package:/=%" == "%package%" (
  for /f "tokens=1,2 usebackq delims=@" %%g in ('%package%') do (
    set package_repo=%%g
    set branch=%%h
  )
  call :download_package
) else (
  for /f "tokens=1,2 usebackq delims=@" %%g in ('%package%') do (
    set user_repo_path=%%g
    set branch=%%h
  )
  set package_repo=rime/rime-!user_repo_path:rime-=!
  call :download_package
)
:after_install_package
if not errorlevel 1 set /a installed_packages+=1
exit /b %errorlevel%

:download_package
if not defined downloader (
  set error_message=Downloader not found.
  goto error
)
call :install_7z /needed
if errorlevel 1 exit /b %errorlevel%
if not defined branch (
  for /f "tokens=2 usebackq delims=:, " %%g in (`
    %downloader% https://api.github.com/repos/%package_repo% ^| findstr default_branch
  `) do set branch=%%~g
)
set package_url=https://github.com/%package_repo%/archive/%branch%.zip
echo.
echo Downloading %package_url% ...
echo.
set package_file=%download_cache_dir%\%package_repo:*/=%-%branch%.zip
if "%no_update%" == "1" if exist "%package_file%" goto skip_download_package
%downloader% "%package_url%" %save_to% "%package_file%"
if errorlevel 1 (
  set error_message=Error downloading %package_url%
  goto error
)
:skip_download_package
call :install_zip_package
exit /b %errorlevel%

:install_zip_package
call :install_7z /needed
if errorlevel 1 exit /b %errorlevel%
echo.
echo Unpacking %package_file% ...
echo.
for %%f in (%package_file%) do set package_dir=%%~nf
set unpack_package_dir=%TEMP%\%package_dir%
rem clean up obsolete files in target directory
if exist "%unpack_package_dir%" rmdir /s /q "%unpack_package_dir%"
rem unzip package
7z x "%package_file%" -o"%TEMP%" -y
if errorlevel 1 (
  set error_message=Error unpacking package %package_file%
  goto error
)
if not exist "%rime_dir%" (
  mkdir "%rime_dir%"
  if errorlevel 1 (
    set error_message=Error creating rime user directory: %rime_dir%
    goto error
  )
)
rem install files from the unzipped package
pushd "%unpack_package_dir%"
for %%f in (
    *.yaml
    *.txt
    opencc\*.json
    opencc\*.ocd
    opencc\*.txt
) do (
  echo.
  echo Installing %%f ...
  echo.
  set target_file=%rime_dir%\%%f
  for %%t in (!target_file!) do set target_dir=%%~dpt
  if not exist "!target_dir!" mkdir "!target_dir!"
  copy /y "%%f" "!target_file!"
  if errorlevel 1 (
    popd
    set error_message=Error installing files from package %package%
    goto error
  )
)
popd
exit /b

:install_package_group
if not defined package_list (
  set error_message=package_list is undefined in %package%
  goto error
)
for %%p in (%package_list%) do (
  set package=%%p
  call :install_package
  if errorlevel 1 exit /b !errorlevel!
)
exit /b

:install_with_plum
call :install_git /needed
if errorlevel 1 exit /b %errorlevel%

set WSLENV=plum_dir:rime_dir:plum_legacy
set plum_legacy=1

if defined plum_dir if exist "%plum_dir%"/rime-install (
   bash "%plum_dir%"/rime-install %*
   exit /b !errorlevel!
)
if exist plum/rime-install (
  bash plum/rime-install %*
) else if exist rime-install (
  bash rime-install %*
) else (
  echo Downloading rime-install ...
  set script_url=https://raw.githubusercontent.com/rime/plum/master/rime-install
  curl -fsSL "!script_url!" -o "%download_cache_dir%"/rime-install
  if errorlevel 1 (
    set error_message=Error downloading rime-install
    goto error
  )
  bash "%download_cache_dir%"/rime-install %*
)
exit /b %errorlevel%

:install_7z
where /q 7z
if not errorlevel 1 (
   if "%1" == "/needed" exit /b
   echo.
   echo Found 7z
   echo.
   exit /b
)

rem check for updates at https://www.7-zip.org/download.html
if not defined _7z_version set _7z_version=18.01

if "%arch%" == "64" (set _7z_arch=-x%arch%) else (set _7z_arch=)
set _7z_installer=7z%_7z_version:.=%%_7z_arch%.exe

rem find local 7z installer
where /q %_7z_installer%
if not errorlevel 1 (
   echo.
   echo Found installer: %_7z_installer%
   echo.
   set _7z_installer_path=%_7z_installer%
   goto run_7z_installer
)

set _7z_installer_path=%download_cache_dir%\%_7z_installer%
if "%no_update%" == "1" if exist "%_7z_installer_path%" goto run_7z_installer

:download_7z_installer
set _7z_download_url=https://www.7-zip.org/a/%_7z_installer%
if not defined downloader (
   echo.
   echo TODO: please download and install 7z: %_7z_download_url%
   echo.
   set error_message=Downloader not found.
   goto error
)
echo.
echo Downloading installer: %_7z_installer%
echo.
%downloader% "%_7z_download_url%" %save_to% "%_7z_installer_path%"
if errorlevel 1 (
  set error_message=Error downloading %_7z_installer%
  goto error
)
echo.
echo Download complete: %_7z_installer%
echo.

:run_7z_installer
echo.
echo Installing 7z ...
echo.
"%_7z_installer_path%" /S

exit /b

:install_git
where /q git
if not errorlevel 1 (
   if "%1" == "/needed" exit /b
   echo.
   echo Found git
   echo.
   exit /b
)

rem check for updates at https://github.com/git-for-windows/git/releases/latest
if not defined git_version set git_version=2.17.0
if not defined git_release set git_release=.1

set git_installer=Git-%git_version%%git_release:.1=%-%arch%-bit.exe
rem find local Git installer
where /q %git_installer%
if not errorlevel 1 (
   echo.
   echo Found installer: %git_installer%
   echo.
   set git_installer_path=%git_installer%
   goto run_git_installer
)

set git_installer_path=%download_cache_dir%\%git_installer%
if "%no_update%" == "1" if exist "%git_installer_path%" goto run_git_installer

:download_git_installer
set git_download_url_prefix=https://github.com/git-for-windows/git/releases/download/
set git_download_url=%git_download_url_prefix%v%git_version%.windows%git_release%/%git_installer%

if not defined downloader (
   echo.
   echo TODO: please download and install git: %git_download_url%
   echo.
   set error_message=Downloader not found.
   goto error
)
echo.
echo Downloading installer: %git_installer%
echo.
%downloader% "%git_download_url%" %save_to% "%git_installer_path%"
if errorlevel 1 (
   set error_message=Error downloading %git_installer%
   goto error
)
echo.
echo Download complete: %git_installer%
echo.

:run_git_installer
echo.
echo Installing git ...
echo.
"%git_installer_path%" /SILENT

exit /b

:find_7z
set search_path=^
%ProgramFiles%\7-Zip;

if defined ProgramW6432 set search_path=%search_path%^
%ProgramW6432%\7-Zip;

if defined ProgramFiles(x86) set search_path=%search_path%^
%ProgramFiles(x86)%\7-Zip;

set PATH=%search_path%%PATH%

where /q 7z
if %errorlevel% equ 0 set has_7z=1
exit /b

:find_git_bash
set search_path=^
%ProgramFiles%\Git\cmd;^
%ProgramFiles%\Git\mingw%arch%\bin;^
%ProgramFiles%\Git\usr\bin;

rem find Custom Git in 32-bit cmd.exe
if defined GIT_INSTALL_ROOT set search_path=%search_path%^
%GIT_INSTALL_ROOT%\cmd;^
%GIT_INSTALL_ROOT%\mingw%arch%\bin;^
%GIT_INSTALL_ROOT%\usr\bin;

rem find 64-bit Git in 32-bit cmd.exe
if defined ProgramW6432 set search_path=%search_path%^
%ProgramW6432%\Git\cmd;^
%ProgramW6432%\Git\mingw%arch%\bin;^
%ProgramW6432%\Git\usr\bin;

rem find user installed 32-bit Git on 64-bit OS
if defined ProgramFiles(x86) set search_path=%search_path%^
%ProgramFiles(x86)%\Git\cmd;^
%ProgramFiles(x86)%\Git\mingw32\bin;^
%ProgramFiles(x86)%\Git\usr\bin;

set PATH=%search_path%%PATH%

where /q git
if %errorlevel% equ 0 set has_git=1

where /q bash
if %errorlevel% equ 0 set has_bash=1

if "%has_git%" == "1" if "%has_bash%" == "1" set has_git_bash=1
exit /b

:find_downloader
where /q curl
if %errorlevel% equ 0 (
   set downloader=curl -fsSL
   set save_to=-o
   goto downloader_found
)

where /q powershell
if %errorlevel% equ 0 (
   set downloader=powershell Invoke-WebRequest
   set save_to=-OutFile
   goto downloader_found
)
:downloader_found
exit /b

:error
echo.
echo Installation failed: %error_message%
echo.
exit /b 1

:finish
echo.
if %installed_packages% equ 0 (
  echo No package installed.
) else (
  echo Installed %installed_packages% packages.
)
echo.

:exit
