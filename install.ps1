#Requires -Version 5.1
param([string]$Command = "install")

$REPO = "ryotwell/mayaxl"
$BINARY = "mayaxl-windows-x64.exe"
$INSTALL_DIR = "$env:LOCALAPPDATA\mayaxl"
$INSTALL_PATH = "$INSTALL_DIR\mayaxl.exe"
$VERSION_FILE = "$INSTALL_DIR\.version"
$DB_DIR = "$env:APPDATA\mayaxl"

function Write-Info    { Write-Host "[*] $args" -ForegroundColor Cyan }
function Write-Success { Write-Host "[v] $args" -ForegroundColor Green }
function Write-Warn    { Write-Host "[!] $args" -ForegroundColor Yellow }
function Write-Fail    { Write-Host "[x] $args" -ForegroundColor Red; exit 1 }

Write-Host ""
Write-Host "  +----------------------------------+" -ForegroundColor White
Write-Host "  |   mayaxl installer (Windows)     |" -ForegroundColor White
Write-Host "  +----------------------------------+" -ForegroundColor White
Write-Host ""

function Get-LatestVersion {
    $release = Invoke-RestMethod "https://api.github.com/repos/$REPO/releases/latest"
    return $release.tag_name
}

function Install-Binary {
    param([string]$Version)

    $url = "https://github.com/$REPO/releases/download/$Version/$BINARY"
    $drizzleUrl = "https://github.com/$REPO/releases/download/$Version/drizzle.tar.gz"
    $tmp = [System.IO.Path]::GetTempFileName() + ".exe"

    Write-Info "Downloading $BINARY ($Version)..."
    Invoke-WebRequest -Uri $url -OutFile $tmp -UseBasicParsing

    if (-not (Test-Path $INSTALL_DIR)) {
        New-Item -ItemType Directory -Path $INSTALL_DIR | Out-Null
    }

    Move-Item -Force $tmp $INSTALL_PATH

    Write-Info "Downloading drizzle migrations..."
    $tmpDrizzle = [System.IO.Path]::GetTempFileName() + ".tar.gz"
    try {
        Invoke-WebRequest -Uri $drizzleUrl -OutFile $tmpDrizzle -UseBasicParsing -ErrorAction Stop
        # tar on Windows is built-in since PowerShell 5 (or use 7z as fallback)
        if (-not (Test-Path $DB_DIR)) { New-Item -ItemType Directory -Path $DB_DIR | Out-Null }
        tar -xzf $tmpDrizzle -C $DB_DIR
        Write-Success "Migrations extracted to $DB_DIR\drizzle"
    } catch {
        Write-Warn "drizzle.tar.gz not found (install from source or copy manually)"
    }
    Remove-Item -Force $tmpDrizzle -ErrorAction SilentlyContinue

    Set-Content -Path $VERSION_FILE -Value $Version
    Write-Success "Installed to $INSTALL_PATH"
}

function Add-ToPath {
    $userPath = [Environment]::GetEnvironmentVariable("PATH", "User")
    if ($userPath -notlike "*$INSTALL_DIR*") {
        [Environment]::SetEnvironmentVariable("PATH", "$userPath;$INSTALL_DIR", "User")
        Write-Warn "PATH updated. Restart your terminal for changes to take effect."
    }
}

switch ($Command) {
    "update" {
        if (-not (Test-Path $INSTALL_PATH)) {
            Write-Fail "mayaxl is not installed. Run the installer without arguments first."
        }

        $current = ""
        if (Test-Path $VERSION_FILE) { $current = Get-Content $VERSION_FILE }

        Write-Info "Checking for updates..."
        $latest = Get-LatestVersion
        if (-not $latest) { Write-Fail "Failed to fetch latest version. Check your internet connection." }

        if ($current -eq $latest) {
            Write-Success "Already up to date ($latest)"
            exit 0
        }

        if ($current) { Write-Info "Updating $current -> $latest" } else { Write-Info "Updating to $latest" }

        Install-Binary $latest

        Write-Host ""
        Write-Host "[v] mayaxl updated to $latest!" -ForegroundColor Green
        Write-Host ""
    }

    "uninstall" {
        Write-Info "Uninstalling mayaxl..."

        if (Test-Path $INSTALL_PATH) { Remove-Item -Force $INSTALL_PATH }
        if (Test-Path $VERSION_FILE) { Remove-Item -Force $VERSION_FILE }
        $drizzleDir = "$DB_DIR\drizzle"
        if (Test-Path $drizzleDir) { Remove-Item -Recurse -Force $drizzleDir }
        Write-Success "Removed binary and migrations"
        Write-Warn "Database at $DB_DIR kept"

        $userPath = [Environment]::GetEnvironmentVariable("PATH", "User")
        if ($userPath -like "*$INSTALL_DIR*") {
            $newPath = ($userPath -split ";" | Where-Object { $_ -ne $INSTALL_DIR }) -join ";"
            [Environment]::SetEnvironmentVariable("PATH", $newPath, "User")
        }

        Write-Host ""
        Write-Host "[v] mayaxl uninstalled!" -ForegroundColor Green
        Write-Host ""
    }

    default {
        Write-Info "Fetching latest release from GitHub..."
        $latest = Get-LatestVersion
        if (-not $latest) { Write-Fail "Failed to fetch latest version. Check your internet connection." }
        Write-Success "Latest version: $latest"

        Install-Binary $latest
        Add-ToPath

        Write-Host ""
        Write-Host "[v] mayaxl $latest installed!" -ForegroundColor Green
        Write-Host ""
        Write-Host "  Binary:         $INSTALL_PATH" -ForegroundColor Cyan
        Write-Host "  Drizzle:        $DB_DIR\drizzle" -ForegroundColor Cyan
        Write-Host "  Database:       $DB_DIR\mayaxl.db" -ForegroundColor Cyan
        Write-Host ""
        Write-Host "  Run with:       mayaxl" -ForegroundColor Cyan
        Write-Host "  Update with:    irm https://raw.githubusercontent.com/$REPO/main/install.ps1 | iex" -ForegroundColor Cyan
        Write-Host "  Uninstall with: irm https://raw.githubusercontent.com/$REPO/main/install.ps1 | iex; mayaxl-uninstall" -ForegroundColor Cyan
        Write-Host ""
    }
}
