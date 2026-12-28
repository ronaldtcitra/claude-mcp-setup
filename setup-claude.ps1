# setup-claude.ps1
# Claude Desktop MCP setup: Filesystem + Desktop Commander + Git
# Safe behavior: backs up the existing config and preserves other top-level settings
# such as "preferences". It only updates mcpServers and coworkUserFilesPath.

$ErrorActionPreference = "Stop"

function Read-FolderPath {
    param(
        [string]$Prompt,
        [string]$DefaultPath
    )

    while ($true) {
        $value = Read-Host "$Prompt [$DefaultPath]"
        if ([string]::IsNullOrWhiteSpace($value)) {
            $value = $DefaultPath
        }

        try {
            $expanded = [Environment]::ExpandEnvironmentVariables($value.Trim().Trim('"'))
            $full = [System.IO.Path]::GetFullPath($expanded)
            if (Test-Path -LiteralPath $full -PathType Container) {
                return $full
            }

            Write-Host "Folder tidak ditemukan: $full" -ForegroundColor Yellow
            $create = Read-Host "Buat folder ini? (y/N)"
            if ($create -match '^(y|yes)$') {
                New-Item -ItemType Directory -Path $full -Force | Out-Null
                return $full
            }
        }
        catch {
            Write-Host "Path tidak valid. Coba lagi." -ForegroundColor Yellow
        }
    }
}

function Get-CommandPath {
    param([string]$Name)
    $cmd = Get-Command $Name -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($cmd) { return $cmd.Source }
    return $null
}

Write-Host ""
Write-Host "=== Claude Desktop MCP Setup ===" -ForegroundColor Cyan
Write-Host "Script ini akan mengatur Filesystem, Desktop Commander, dan Git MCP."
Write-Host "Username Windows akan dideteksi otomatis: $env:USERNAME"
Write-Host ""

# Check package manager
$winget = Get-CommandPath "winget.exe"
if (-not $winget) {
    Write-Host "winget tidak ditemukan. Instal/aktifkan App Installer dari Microsoft Store," -ForegroundColor Yellow
    Write-Host "lalu jalankan ulang script ini."
    exit 1
}

# Minimum compatible baselines. If missing or below these versions, the
# script offers to install/upgrade through winget. It does not force upgrades
# when an installed version already meets the baseline.
$packages = @(
    @{ Name = "Node.js LTS"; Id = "OpenJS.NodeJS.LTS"; Check = "node.exe"; Minimum = "22.0.0" },
    @{ Name = "Git for Windows"; Id = "Git.Git"; Check = "git.exe"; Minimum = "2.40.0" },
    @{ Name = "uv (includes uvx)"; Id = "astral-sh.uv"; Check = "uv.exe"; Minimum = "0.5.0" },
    @{ Name = "Claude Desktop"; Id = "Anthropic.Claude"; Check = $null; Minimum = "2.0.0.0" }
)

function Get-InstalledVersion {
    param([string]$Name)
    try {
        switch ($Name) {
            "node.exe" { $v = (& node --version 2>$null | Select-Object -First 1); break }
            "git.exe"  { $v = (& git --version 2>$null | Select-Object -First 1); break }
            "uv.exe"   { $v = (& uv --version 2>$null | Select-Object -First 1); break }
            default { return $null }
        }
        if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($v)) { return $null }
        if ($v -match '(\d+\.\d+\.\d+)') { return [version]$Matches[1] }
    }
    catch { return $null }
    return $null
}

# Refresh winget sources so installs/upgrades use current package manifests.
Write-Host "Memperbarui daftar paket winget..." -ForegroundColor Cyan
& $winget source update | Out-Host

$actions = @()
foreach ($pkg in $packages) {
    $installed = $false
    $tooOld = $false
    $currentVersion = $null

    if ($pkg.Id -eq "Anthropic.Claude") {
        $app = Get-AppxPackage -Name "Claude" -ErrorAction SilentlyContinue | Select-Object -First 1
        if (-not $app) {
            $app = Get-AppxPackage -ErrorAction SilentlyContinue | Where-Object { $_.PackageFamilyName -like "Claude_*" } | Select-Object -First 1
        }
        $installed = [bool]$app
        if ($app) {
            $currentVersion = [string]$app.Version
            try { $tooOld = ([version]$currentVersion -lt [version]$pkg.Minimum) } catch { $tooOld = $true }
        }
    }
    else {
        $installed = [bool](Get-CommandPath $pkg.Check)
        if ($installed) {
            $currentVersion = Get-InstalledVersion $pkg.Check
            if ($currentVersion -and $pkg.Minimum) {
                $tooOld = $currentVersion -lt [version]$pkg.Minimum
            }
            elseif (-not $currentVersion) {
                $tooOld = $true
            }
        }
        # npx is installed with Node.js; verify it is actually callable too.
        if ($pkg.Id -eq "OpenJS.NodeJS.LTS" -and -not (Get-CommandPath "npx.cmd")) {
            $installed = $false
        }
        if ($pkg.Id -eq "astral-sh.uv" -and -not (Get-CommandPath "uvx.exe") -and -not (Get-CommandPath "uvx")) {
            $installed = $false
        }
    }

    if (-not $installed) {
        Write-Host "[BELUM ADA / TIDAK TERDETEKSI] $($pkg.Name)" -ForegroundColor Yellow
        $actions += @{ Package = $pkg; Action = "install" }
    }
    elseif ($tooOld) {
        Write-Host "[VERSI TERLALU LAMA] $($pkg.Name): $currentVersion (minimum $($pkg.Minimum))" -ForegroundColor Yellow
        $actions += @{ Package = $pkg; Action = "upgrade" }
    }
    else {
        if ($currentVersion) { Write-Host "[TERDETEKSI] $($pkg.Name): $currentVersion" -ForegroundColor Green }
        else { Write-Host "[TERDETEKSI] $($pkg.Name)" -ForegroundColor Green }
    }
}

if ($actions.Count -gt 0) {
    Write-Host ""
    Write-Host "Ada komponen yang perlu diinstal atau diperbarui:" -ForegroundColor Yellow
    foreach ($action in $actions) {
        Write-Host " - $($action.Package.Name): $($action.Action)"
    }
    $install = Read-Host "Lanjutkan instalasi/pembaruan sekarang melalui winget? (y/N)"
    if ($install -match '^(y|yes)$') {
        foreach ($action in $actions) {
            $pkg = $action.Package
            if ($action.Action -eq "install") {
                Write-Host "Menginstal $($pkg.Name)..." -ForegroundColor Cyan
                & $winget install --id $pkg.Id --exact --source winget --accept-package-agreements --accept-source-agreements
            }
            else {
                Write-Host "Memperbarui $($pkg.Name)..." -ForegroundColor Cyan
                & $winget upgrade --id $pkg.Id --exact --source winget --accept-package-agreements --accept-source-agreements
            }
            if ($LASTEXITCODE -ne 0) {
                Write-Host "Proses $($pkg.Name) belum berhasil. Periksa pesan winget di atas." -ForegroundColor Red
                exit 1
            }
        }
        Write-Host ""
        Write-Host "Instalasi/pembaruan selesai. Tutup PowerShell, buka kembali, lalu jalankan script ini lagi untuk verifikasi." -ForegroundColor Green
        exit 0
    }
    else {
        Write-Host "Selesaikan instalasi/pembaruan terlebih dahulu, lalu jalankan ulang script ini." -ForegroundColor Yellow
        exit 1
    }
}

$npxPath = Get-CommandPath "npx.cmd"
$uvxPath = Get-CommandPath "uvx.exe"
if (-not $uvxPath) { $uvxPath = Get-CommandPath "uvx" }

if (-not $npxPath -or -not $uvxPath) {
    Write-Host "npx.cmd atau uvx tidak ditemukan di PATH. Buka PowerShell baru atau periksa instalasi." -ForegroundColor Red
    exit 1
}

Write-Host ""
Write-Host "Masukkan lokasi folder yang ingin diizinkan untuk Filesystem MCP."
Write-Host "Username Windows tidak perlu diketik; default menggunakan profil Windows saat ini."
Write-Host ""

$defaultSystibet = Join-Path $env:USERPROFILE "Downloads\systibet"
$defaultDev = "D:\dev"
$defaultClaudeFiles = Join-Path $env:USERPROFILE "Claude"

$systibetPath = Read-FolderPath -Prompt "Path proyek systibet (atau folder proyek utama Anda)" -DefaultPath $defaultSystibet
$devPath = Read-FolderPath -Prompt "Path folder yang menampung banyak repository" -DefaultPath $defaultDev
$claudeFilesPath = Read-FolderPath -Prompt "Path folder Claude untuk file Cowork" -DefaultPath $defaultClaudeFiles

$configDir = Join-Path $env:APPDATA "Claude"
$configPath = Join-Path $configDir "claude_desktop_config.json"

if (-not (Test-Path -LiteralPath $configDir -PathType Container)) {
    New-Item -ItemType Directory -Path $configDir -Force | Out-Null
}

# Read existing config, preserving preferences and any unrelated settings.
$config = [pscustomobject]@{}
if (Test-Path -LiteralPath $configPath -PathType Leaf) {
    try {
        $raw = Get-Content -LiteralPath $configPath -Raw -Encoding UTF8
        if (-not [string]::IsNullOrWhiteSpace($raw)) {
            $config = $raw | ConvertFrom-Json
        }
    }
    catch {
        Write-Host "Config JSON yang ada tidak valid. Tidak ada perubahan yang dibuat." -ForegroundColor Red
        Write-Host $_.Exception.Message
        exit 1
    }

    $stamp = Get-Date -Format "yyyyMMdd-HHmmss"
    $backupPath = "$configPath.backup-$stamp"
    Copy-Item -LiteralPath $configPath -Destination $backupPath
    Write-Host "Backup config dibuat: $backupPath" -ForegroundColor Green
}

$mcpServers = [ordered]@{
    "filesystem" = [ordered]@{
        command = "cmd"
        args = @(
            "/c",
            $npxPath,
            "-y",
            "@modelcontextprotocol/server-filesystem@2.4.1",
            $systibetPath,
            $devPath
        )
    }
    "desktop-commander" = [ordered]@{
        command = "cmd"
        args = @(
            "/c",
            $npxPath,
            "-y",
            "@wonderwhy-er/desktop-commander@latest"
        )
    }
    "git" = [ordered]@{
        command = $uvxPath
        args = @("mcp-server-git")
    }
}

$config | Add-Member -NotePropertyName "mcpServers" -NotePropertyValue ([pscustomobject]$mcpServers) -Force
$config | Add-Member -NotePropertyName "coworkUserFilesPath" -NotePropertyValue $claudeFilesPath -Force

$json = $config | ConvertTo-Json -Depth 100
try {
    # Validate before writing.
    $null = $json | ConvertFrom-Json
    Set-Content -LiteralPath $configPath -Value $json -Encoding UTF8
}
catch {
    Write-Host "Gagal menulis atau memvalidasi config. Periksa pesan berikut:" -ForegroundColor Red
    Write-Host $_.Exception.Message
    exit 1
}

Write-Host ""
Write-Host "Setup konfigurasi selesai." -ForegroundColor Green
Write-Host "Config: $configPath"
Write-Host "Filesystem: $systibetPath ; $devPath"
Write-Host "Cowork files: $claudeFilesPath"
Write-Host ""
Write-Host "Langkah berikutnya:"
Write-Host "1. Tutup Claude Desktop sepenuhnya."
Write-Host "2. Buka kembali Claude Desktop."
Write-Host "3. Periksa Settings > Developer."
Write-Host "4. Uji ketiga MCP sebelum menggunakannya pada proyek."
Write-Host ""
Write-Host "Catatan: Git MCP tidak dibatasi ke folder tertentu. Gunakan hanya pada repository yang Anda percayai." -ForegroundColor Yellow
