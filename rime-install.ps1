# /plum/ 2.0 (rime-cli) installer for Windows PowerShell
# Usage:
#   irm https://raw.githubusercontent.com/rime/plum/master/rime-install.ps1 | iex
#   .\rime-install.ps1 [rime-subcommand | recipe-args...]

$ErrorActionPreference = 'Stop'

# Ensure TLS 1.2+ on Windows PowerShell 5.1
try {
    $protocols = [Net.SecurityProtocolType]::Tls12
    if ([Enum]::GetNames([Net.SecurityProtocolType]) -contains 'Tls13') {
        $protocols = $protocols -bor [Net.SecurityProtocolType]::Tls13
    }
    [Net.ServicePointManager]::SecurityProtocol = $protocols
} catch {
}

$Repo = if ($env:RIME_CLI_REPO) { $env:RIME_CLI_REPO } else { 'lotem/rime-cli' }
$Version = if ($env:RIME_CLI_VERSION) { $env:RIME_CLI_VERSION } else { 'latest' }
$MinVersion = [version]$(if ($env:RIME_CLI_MIN_VERSION) { $env:RIME_CLI_MIN_VERSION } else { '0.3.0' })
$Workspace = if ($env:RIME_WORKSPACE) { $env:RIME_WORKSPACE } else { Join-Path $env:USERPROFILE '.rime' }
$BinDir = if ($env:RIME_BIN_DIR) { $env:RIME_BIN_DIR } else { Join-Path $Workspace 'bin' }
$RimeExe = Join-Path $BinDir 'rime.exe'

function Write-PlumInfo([string]$Message) {
    Write-Host "[plum] $Message"
}

function Write-PlumWarn([string]$Message) {
    Write-Warning "[plum] $Message"
}

function Get-ReleaseAssetUrl([string]$Asset) {
    if ($Version -eq 'latest') {
        return "https://github.com/$Repo/releases/latest/download/$Asset"
    }
    return "https://github.com/$Repo/releases/download/$Version/$Asset"
}

function Find-7Zip {
    $cmd = Get-Command '7z.exe' -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    $candidates = @(
        (Join-Path $env:ProgramFiles '7-Zip\7z.exe'),
        (Join-Path ${env:ProgramFiles(x86)} '7-Zip\7z.exe')
    )
    foreach ($path in $candidates) {
        if ($path -and (Test-Path $path)) { return $path }
    }
    return $null
}

function Expand-RimeArchive([string]$ArchivePath, [string]$DestinationDir) {
    if ($ArchivePath -like '*.zip') {
        Expand-Archive -Force -Path $ArchivePath -DestinationPath $DestinationDir
        return
    }
    if ($ArchivePath -like '*.7z') {
        $sevenZip = Find-7Zip
        if ($sevenZip) {
            & $sevenZip x -y "-o$DestinationDir" $ArchivePath | Out-Null
            if ($LASTEXITCODE -eq 0) { return }
        }
        $tar = Get-Command 'tar.exe' -ErrorAction SilentlyContinue
        if ($tar) {
            & $tar.Source -xf $ArchivePath -C $DestinationDir 2>$null
            if ($LASTEXITCODE -eq 0) { return }
        }
        throw "Unable to extract '$ArchivePath'. Install 7-Zip or use a release providing rime-cli-Windows.zip."
    }
    throw "Unsupported archive format: $ArchivePath"
}

function Install-RimeCli {
    $tmpDir = Join-Path ([IO.Path]::GetTempPath()) ("rime-cli-install-" + [Guid]::NewGuid().ToString('N'))
    $extractDir = Join-Path $tmpDir 'extract'
    New-Item -ItemType Directory -Force -Path $extractDir | Out-Null

    try {
        $archivePath = $null
        if ($env:RIME_CLI_ARCHIVE) {
            $archivePath = $env:RIME_CLI_ARCHIVE
            Write-PlumInfo "Installing rime-cli from local archive: $archivePath"
        } else {
            $primary = if ($env:RIME_CLI_ASSET) { $env:RIME_CLI_ASSET } else { 'rime-cli-Windows.zip' }
            $fallback = if ($env:RIME_CLI_ASSET) { $null } else { 'rime-cli-Windows.7z' }
            $primaryUrl = Get-ReleaseAssetUrl $primary
            $archivePath = Join-Path $tmpDir $primary
            Write-PlumInfo "Downloading $primary ($Repo @ $Version) ..."
            try {
                Invoke-WebRequest -UseBasicParsing -Uri $primaryUrl -OutFile $archivePath
            } catch {
                if (-not $fallback) {
                    throw "Failed to download $primaryUrl : $($_.Exception.Message)"
                }
                Write-PlumWarn "Asset $primary unavailable; falling back to $fallback ..."
                $fallbackUrl = Get-ReleaseAssetUrl $fallback
                $archivePath = Join-Path $tmpDir $fallback
                Invoke-WebRequest -UseBasicParsing -Uri $fallbackUrl -OutFile $archivePath
            }
        }

        Expand-RimeArchive -ArchivePath $archivePath -DestinationDir $extractDir

        $extractedExe = Join-Path $extractDir 'rime.exe'
        if (-not (Test-Path $extractedExe)) {
            throw "Archive did not contain expected executable 'rime.exe'."
        }

        New-Item -ItemType Directory -Force -Path $BinDir | Out-Null
        Copy-Item -Force -Recurse -Path (Join-Path $extractDir '*') -Destination $BinDir

        $versionOut = & $RimeExe --version 2>&1
        if ($LASTEXITCODE -eq 0) {
            Write-PlumInfo "Installed $versionOut to $RimeExe"
        } else {
            Write-PlumWarn "Installed $RimeExe, but running '--version' failed: $versionOut"
        }
    } finally {
        if (Test-Path $tmpDir) {
            Remove-Item -Recurse -Force $tmpDir -ErrorAction SilentlyContinue
        }
    }
}

function Add-BinDirToPath {
    $normBin = $BinDir.TrimEnd('\')
    $sessionParts = @(($env:Path -split ';') | Where-Object { $_ -ne '' })
    if (-not ($sessionParts | Where-Object { $_.TrimEnd('\') -ieq $normBin })) {
        $env:Path = "$BinDir;$env:Path"
    }

    if ($env:RIME_NO_MODIFY_PATH -eq '1') {
        return
    }

    $userPath = [Environment]::GetEnvironmentVariable('Path', 'User')
    $parts = @()
    if ($userPath) {
        $parts = @(($userPath -split ';') | Where-Object { $_ -ne '' })
    }
    if (-not ($parts | Where-Object { $_.TrimEnd('\') -ieq $normBin })) {
        $newPath = (($parts + $BinDir) -join ';')
        [Environment]::SetEnvironmentVariable('Path', $newPath, 'User')
        Write-PlumInfo "Added $BinDir to User PATH (open a new terminal if 'rime' is not yet recognized)."
    }
}

function Show-NextSteps {
    Write-Host ''
    Write-Host 'rime-cli (/plum/ 2.0) is ready!'
    Write-Host ''
    Write-Host 'Quick start:'
    Write-Host '  rime env                                         # check workspace & detected Rime frontends'
    Write-Host '  rime list                                        # browse available recipes'
    Write-Host '  rime install --select --frontend auto --deploy   # interactive recipe menu (in-place + reload frontend)'
    Write-Host '  rime install :preset --frontend auto --deploy    # install preset schemas & reload frontend'
    Write-Host ''
    Write-Host 'To update rime-cli later:'
    Write-Host '  irm https://raw.githubusercontent.com/rime/plum/master/rime-install.ps1 | iex'
}

function Test-RimeSubcommand([string]$Token) {
    $subcommands = @(
        'add', 'build', 'deploy', 'download', 'env', 'get',
        'install', 'list', 'new', 'patch', 'select', 'test',
        '-h', '--help', '-V', '--version'
    )
    return $subcommands -contains $Token
}

function Get-InstalledRimeVersion {
    try {
        $verLine = (& $RimeExe --version 2>$null | Select-Object -First 1)
        if ($verLine -match '(\d+\.\d+\.\d+)') {
            return [version]$Matches[1]
        }
    } catch {
    }
    return $null
}

function Ensure-RimeMinVersion {
    $curVer = Get-InstalledRimeVersion
    if (-not $curVer -or ($curVer -ge $MinVersion)) {
        return
    }

    if (-not $env:no_update) {
        Write-PlumInfo "Detected rime-cli $curVer ($RimeExe); upgrading to >= $MinVersion ..."
        Install-RimeCli
        $curVer = Get-InstalledRimeVersion
        if (-not $curVer -or ($curVer -ge $MinVersion)) {
            return
        }
    }

    Write-Error ("Detected rime-cli $curVer ($RimeExe), but this script requires >= $MinVersion. " +
        "Please upgrade first: '.\rime-install.ps1 --update' or " +
        "'irm https://raw.githubusercontent.com/rime/plum/master/rime-install.ps1 | iex'")
    exit 1
}

function Ensure-RimeInstalled {
    if (-not (Test-Path $RimeExe) -or ($env:RIME_CLI_UPDATE -eq '1')) {
        Install-RimeCli
    }
    Ensure-RimeMinVersion
    $normBin = $BinDir.TrimEnd('\')
    $sessionParts = @(($env:Path -split ';') | Where-Object { $_ -ne '' })
    if (-not ($sessionParts | Where-Object { $_.TrimEnd('\') -ieq $normBin })) {
        $env:Path = "$BinDir;$env:Path"
    }
}

if ($args.Count -eq 0) {
    Install-RimeCli
    Add-BinDirToPath
    if ($env:RIME_INSTALL_NO_BANNER -ne '1') {
        Show-NextSteps
    }
    return
}

if (Test-RimeSubcommand $args[0]) {
    Ensure-RimeInstalled
    & $RimeExe @args
    exit $LASTEXITCODE
}

$wantCli = $false
$wantBanner = $false
$remainingArgs = @()
foreach ($a in $args) {
    if ($a -eq 'cli') {
        $wantCli = $true
        $wantBanner = $true
    } elseif (($a -eq 'plum') -or ($a -eq '--update')) {
        $wantCli = $true
    } else {
        $remainingArgs += $a
    }
}

if ($wantCli) {
    Install-RimeCli
    Add-BinDirToPath
    if ($remainingArgs.Count -eq 0) {
        if ($wantBanner -and ($env:RIME_INSTALL_NO_BANNER -ne '1')) {
            Show-NextSteps
        }
        return
    }
    $args = $remainingArgs
}

Ensure-RimeInstalled
$rimeArgs = @('install')
if ($env:no_update) {
    $rimeArgs += '--no-download'
}
if ($env:rime_dir) {
    $rimeArgs += @('--source-dir', $env:rime_dir, '--staging-dir', $env:rime_dir, '--target-dir', $env:rime_dir)
} elseif ($env:rime_frontend) {
    $fe = ($env:rime_frontend -split '/')[-1]
    $rimeArgs += @('--frontend', $fe)
} else {
    $rimeArgs += @('--frontend', 'auto')
}
$rimeArgs += $args
& $RimeExe @rimeArgs
exit $LASTEXITCODE
