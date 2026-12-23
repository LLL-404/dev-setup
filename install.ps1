#requires -Version 5.1
<#
.SYNOPSIS
    dev-setup: install Windows development tools from editable profiles.

.DESCRIPTION
    Reads profiles/<name>.txt and installs packages with winget or Scoop.

    A profile file is plain text. One package per line:
        winget Git.Git
        scoop  ripgrep
        scoop  extras/vscode
        include embedded
    Blank lines and lines starting with '#' are ignored.

.PARAMETER Profile
    One or more profile names (file name without .txt), or 'all'.
    Comma-separated values are accepted too: -Profile common,cpp

.PARAMETER List
    List available profiles and their entries, then exit.

.PARAMETER DryRun
    Print the commands that would run, without installing anything.

.PARAMETER Only
    Process only 'winget' or only 'scoop' entries. Default: all.

.PARAMETER InstallScoop
    Install Scoop automatically if it is missing.

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .\install.ps1 -List

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .\install.ps1 -Profile common,cpp -DryRun

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .\install.ps1 -Profile common,cpp -InstallScoop
#>
[CmdletBinding()]
param(
    [string[]]$Profile = @('common'),
    [switch]$List,
    [switch]$DryRun,
    [ValidateSet('all', 'winget', 'scoop')]
    [string]$Only = 'all',
    [switch]$InstallScoop
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$ScriptDir  = Split-Path -Parent $MyInvocation.MyCommand.Path
$ProfileDir = Join-Path $ScriptDir 'profiles'

$script:Summary = New-Object System.Collections.ArrayList

function Write-Step { param([string]$Text) Write-Host "`n==> $Text" -ForegroundColor Cyan }
function Write-Ok   { param([string]$Text) Write-Host "  [OK]   $Text" -ForegroundColor Green }
function Write-Skip { param([string]$Text) Write-Host "  [SKIP] $Text" -ForegroundColor DarkGray }
function Write-Warn { param([string]$Text) Write-Host "  [WARN] $Text" -ForegroundColor Yellow }
function Write-Fail { param([string]$Text) Write-Host "  [FAIL] $Text" -ForegroundColor Red }

function Find-Exe {
    param([string]$Name)
    $cmd = Get-Command $Name -ErrorAction SilentlyContinue
    if ($null -ne $cmd) { return $cmd.Source }
    return $null
}

function Get-AvailableProfiles {
    if (-not (Test-Path -LiteralPath $ProfileDir)) {
        throw "Profiles directory not found: $ProfileDir"
    }
    $items = Get-ChildItem -LiteralPath $ProfileDir -Filter '*.txt' -File | Sort-Object Name
    return @($items | ForEach-Object { $_.BaseName })
}

function Read-ProfileFile {
    param(
        [string]$Name,
        [System.Collections.Generic.List[string]]$Stack
    )

    if ($Stack.Contains($Name)) {
        throw "Circular include detected: $($Stack -join ' -> ') -> $Name"
    }

    $file = Join-Path $ProfileDir ($Name + '.txt')
    if (-not (Test-Path -LiteralPath $file)) {
        $known = (Get-AvailableProfiles) -join ', '
        throw "Unknown profile '$Name'. Available: $known"
    }

    $Stack.Add($Name) | Out-Null
    $entries = New-Object System.Collections.Generic.List[object]

    foreach ($raw in (Get-Content -LiteralPath $file -Encoding UTF8)) {
        $line = $raw.Trim()
        if ($line -eq '' -or $line.StartsWith('#')) { continue }

        if ($line -match '^include\s+(\S+)') {
            $child = $Matches[1]
            foreach ($item in @(Read-ProfileFile -Name $child -Stack $Stack)) {
                $entries.Add($item) | Out-Null
            }
            continue
        }

        if ($line -match '^(winget|scoop)\s+(\S+)') {
            $entries.Add([pscustomobject]@{
                Profile = $Name
                Source  = $Matches[1]
                Id      = $Matches[2]
            }) | Out-Null
        } else {
            Write-Warn "Skipping unrecognized line in ${Name}.txt: $raw"
        }
    }

    $Stack.RemoveAt($Stack.Count - 1)
    return $entries
}

function Get-CombinedEntries {
    param([string[]]$Names)

    $available = @(Get-AvailableProfiles)
    $resolved  = New-Object System.Collections.Generic.List[string]

    foreach ($name in $Names) {
        foreach ($piece in ($name -split ',')) {
            $p = $piece.Trim()
            if ($p -ne '') { $resolved.Add($p) | Out-Null }
        }
    }

    $expanded = New-Object System.Collections.Generic.List[string]
    foreach ($name in $resolved) {
        if ($name.ToLowerInvariant() -eq 'all') {
            foreach ($a in $available) { $expanded.Add($a) | Out-Null }
        } else {
            $expanded.Add($name) | Out-Null
        }
    }

    $seen = @{}
    $all  = New-Object System.Collections.Generic.List[object]

    foreach ($name in $expanded) {
        $stack = New-Object System.Collections.Generic.List[string]
        $items = @(Read-ProfileFile -Name $name -Stack $stack)
        foreach ($item in $items) {
            $key = ($item.Source + ':' + $item.Id).ToLowerInvariant()
            if (-not $seen.ContainsKey($key)) {
                $seen[$key] = $true
                $all.Add($item) | Out-Null
            }
        }
    }
    return $all
}

function Ensure-Scoop {
    if (Find-Exe 'scoop') { return $true }
    if (-not $InstallScoop) {
        Write-Warn 'Scoop is not installed; scoop entries will be skipped. Re-run with -InstallScoop to auto-install it.'
        return $false
    }
    Write-Step 'Installing Scoop'
    if ($DryRun) {
        Write-Host '  would run: irm https://get.scoop.sh | iex' -ForegroundColor DarkYellow
        return $true
    }
    try {
        Set-ExecutionPolicy -ExecutionPolicy RemoteSigned -Scope CurrentUser -Force -ErrorAction SilentlyContinue
        # Windows PowerShell 5.1 may default to TLS 1.0; get.scoop.sh needs TLS 1.2.
        [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
        Invoke-RestMethod -Uri 'https://get.scoop.sh' | Invoke-Expression
    } catch {
        Write-Fail "Scoop installation failed: $($_.Exception.Message)"
        return $false
    }
    $shims = Join-Path $env:USERPROFILE 'scoop\shims'
    if (Test-Path -LiteralPath $shims) {
        if ($env:Path -notlike "*$shims*") { $env:Path = "$shims;$env:Path" }
    }
    if (Find-Exe 'scoop') { Write-Ok 'scoop installed'; return $true }
    Write-Fail 'scoop command not found after installation'
    return $false
}

function Install-WingetPackage {
    param([string]$Id)
    if ($DryRun) {
        Write-Host ("  winget install --id {0} --exact --source winget --accept-source-agreements --accept-package-agreements" -f $Id) -ForegroundColor DarkYellow
        return 'DryRun'
    }
    $wgArgs = @(
        'install', '--id', $Id, '--exact',
        '--source', 'winget',
        '--accept-source-agreements',
        '--accept-package-agreements',
        '--disable-interactivity'
    )
    & winget @wgArgs | Out-Host
    $code = $LASTEXITCODE
    if ($code -eq 0) {
        Write-Ok "winget: $Id"
        return 'Ok'
    }
    # APPINSTALLER_CLI_ERROR_NO_APPLICABLE_UPDATE = -1978335189 (0x8A15002B)
    if ($code -eq -1978335189) {
        Write-Skip "winget: $Id (already installed or no applicable update)"
        return 'Skip'
    }
    Write-Fail "winget: $Id (exit code $code)"
    return 'Failed'
}

function Install-ScoopPackage {
    param([string]$Id)
    $bucket = $null
    if ($Id -match '^([^/]+)/(.+)$') { $bucket = $Matches[1] }

    if ($DryRun) {
        Write-Host ("  scoop install {0}" -f $Id) -ForegroundColor DarkYellow
        return 'DryRun'
    }
    if ($null -ne $bucket) {
        # Adding an existing bucket is harmless; ignore failures here
        # (avoid 2>$null with ErrorActionPreference=Stop on Windows PowerShell 5.1).
        & scoop bucket add $bucket | Out-Null
    }
    & scoop install $Id | Out-Host
    $code = $LASTEXITCODE
    if ($code -eq 0) {
        Write-Ok "scoop: $Id"
        return 'Ok'
    }
    Write-Fail "scoop: $Id (exit code $code)"
    return 'Failed'
}

# ---------------- main ----------------

$available = @(Get-AvailableProfiles)
if ($available.Count -eq 0) {
    Write-Fail "No profile files found in $ProfileDir"
    exit 1
}

if ($List) {
    Write-Step 'Available profiles'
    foreach ($name in $available) {
        $stack = New-Object System.Collections.Generic.List[string]
        $items = @(Read-ProfileFile -Name $name -Stack $stack)
        $wc = @($items | Where-Object { $_.Source -eq 'winget' }).Count
        $sc = @($items | Where-Object { $_.Source -eq 'scoop' }).Count
        Write-Host ("  - {0}  (winget: {1}, scoop: {2})" -f $name, $wc, $sc) -ForegroundColor Yellow
        foreach ($it in $items) {
            Write-Host ("      {0,-6} {1}" -f $it.Source, $it.Id)
        }
    }
    Write-Host ''
    Write-Host 'Usage: .\install.ps1 -Profile common,cpp [-DryRun] [-Only winget|scoop] [-InstallScoop]'
    return
}

try {
    $entries = @(Get-CombinedEntries -Names $Profile)
} catch {
    Write-Fail $_.Exception.Message
    exit 1
}

if ($Only -ne 'all') {
    $entries = @($entries | Where-Object { $_.Source -eq $Only })
}
if ($entries.Count -eq 0) {
    Write-Warn 'No packages selected.'
    exit 0
}

Write-Step ("Selected {0} package(s) from profile(s): {1}" -f $entries.Count, ($Profile -join ', '))

if ($DryRun) {
    foreach ($e in $entries) {
        if ($e.Source -eq 'winget') {
            Write-Host ("  winget install --id {0} --exact --source winget --accept-source-agreements --accept-package-agreements" -f $e.Id) -ForegroundColor DarkYellow
        } else {
            Write-Host ("  scoop install {0}" -f $e.Id) -ForegroundColor DarkYellow
        }
    }
    Write-Host "`nDry run complete. Nothing was installed."
    return
}

$hasWinget = $false
if ($Only -ne 'scoop') {
    $hasWinget = $null -ne (Find-Exe 'winget')
    if (-not $hasWinget) {
        Write-Warn 'winget not found. Install/update "App Installer" from Microsoft Store; winget entries will be marked failed.'
    }
}

$scoopReady = $false
if ($Only -ne 'winget') {
    $scoopReady = Ensure-Scoop
}

foreach ($e in $entries) {
    if ($e.Source -eq 'winget') {
        if (-not $hasWinget) {
            $script:Summary.Add([pscustomobject]@{ Source = 'winget'; Id = $e.Id; Result = 'Failed' }) | Out-Null
            continue
        }
        Write-Host ("  -> winget {0}" -f $e.Id) -ForegroundColor White
        $r = Install-WingetPackage -Id $e.Id
        $script:Summary.Add([pscustomobject]@{ Source = 'winget'; Id = $e.Id; Result = $r }) | Out-Null
    } else {
        if (-not $scoopReady) {
            Write-Skip ("scoop {0} (scoop unavailable)" -f $e.Id)
            $script:Summary.Add([pscustomobject]@{ Source = 'scoop'; Id = $e.Id; Result = 'Skip' }) | Out-Null
            continue
        }
        Write-Host ("  -> scoop {0}" -f $e.Id) -ForegroundColor White
        $r = Install-ScoopPackage -Id $e.Id
        $script:Summary.Add([pscustomobject]@{ Source = 'scoop'; Id = $e.Id; Result = $r }) | Out-Null
    }
}

$okCount   = @($script:Summary | Where-Object { $_.Result -eq 'Ok' }).Count
$skipCount = @($script:Summary | Where-Object { $_.Result -eq 'Skip' }).Count
$failed    = @($script:Summary | Where-Object { $_.Result -eq 'Failed' })

Write-Step ("Done: {0} installed, {1} skipped, {2} failed" -f $okCount, $skipCount, $failed.Count)
if ($failed.Count -gt 0) {
    Write-Host '  Failed packages:' -ForegroundColor Red
    foreach ($f in $failed) {
        Write-Host ("    - {0} {1}" -f $f.Source, $f.Id) -ForegroundColor Red
    }
    Write-Host '  Fix the cause and re-run the same command; installed packages are detected and skipped.'
    exit 1
}
Write-Host '  Open a new terminal so PATH changes take effect.' -ForegroundColor DarkGray