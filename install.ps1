#Requires -Version 5.1
<#
.SYNOPSIS
    Links this repo's configs into their Windows locations.

.DESCRIPTION
    The Windows counterpart to `stow --no-folding -t ~/.config .config` on Linux.
    Creates one symlink per config, so edits on either side show up in git.

    Existing real files and directories are never deleted -- they are moved
    aside to <name>.bak-<timestamp> and reported.

.PARAMETER Force
    Replace links that already exist but point somewhere else, without asking.

.EXAMPLE
    .\install.ps1 -WhatIf
    Show what would happen without touching anything.

.EXAMPLE
    .\install.ps1
    Link everything.
#>
[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [switch]$Force
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# Repo-relative source -> absolute Windows target.
#
# This table is written out explicitly rather than derived, because there is
# no rule that generates both platforms: herdr is XDG-clean (APPDATA is the
# XDG_CONFIG_HOME equivalent, matching ~/.config/herdr on Linux), but nvim on
# Windows reads LOCALAPPDATA, which has no ~/.config counterpart.
#
# Zed is XDG-clean too, but %APPDATA%\Zed also holds its database, logs and
# installed extensions, so the directory itself cannot be a link -- the three
# config files are linked individually.
#
# fish/hypr/waybar are deliberately absent -- they are Linux-only.
$Links = @(
    [pscustomobject]@{
        Name   = 'nvim'
        Source = '.config\nvim'
        Target = Join-Path $env:LOCALAPPDATA 'nvim'
        Kind   = 'Directory'
    }
    [pscustomobject]@{
        Name   = 'herdr'
        Source = '.config\herdr\config.toml'
        Target = Join-Path $env:APPDATA 'herdr\config.toml'
        Kind   = 'File'
    }
    [pscustomobject]@{
        Name   = 'zed/settings'
        Source = '.config\zed\settings.json'
        Target = Join-Path $env:APPDATA 'Zed\settings.json'
        Kind   = 'File'
    }
    [pscustomobject]@{
        Name   = 'zed/keymap'
        Source = '.config\zed\keymap.json'
        Target = Join-Path $env:APPDATA 'Zed\keymap.json'
        Kind   = 'File'
    }
    [pscustomobject]@{
        Name   = 'zed/tasks'
        Source = '.config\zed\tasks.json'
        Target = Join-Path $env:APPDATA 'Zed\tasks.json'
        Kind   = 'File'
    }
)

function Test-DeveloperMode {
    $key = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\AppModelUnlock'
    try {
        $value = (Get-ItemProperty -Path $key -Name 'AllowDevelopmentWithoutDevLicense' -ErrorAction Stop).AllowDevelopmentWithoutDevLicense
        return ($value -eq 1)
    } catch {
        return $false
    }
}

function Test-Administrator {
    $identity  = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = New-Object Security.Principal.WindowsPrincipal($identity)
    return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Get-ExistingLinkTarget {
    param([Parameter(Mandatory)][string]$Path)

    $item = Get-Item -LiteralPath $Path -Force -ErrorAction SilentlyContinue
    if ($null -eq $item) { return $null }
    if (-not ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) { return $null }

    # PS 5.1 exposes .Target on reparse points as a collection.
    if ($item.PSObject.Properties.Name -contains 'Target') {
        $target = @($item.Target) | Select-Object -First 1
        if ($target) { return $target }
    }
    return '<unresolved>'
}

function New-SymbolicLink {
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][string]$Target,
        [Parameter(Mandatory)][ValidateSet('Directory', 'File')][string]$Kind
    )

    # Developer Mode is not enough for `New-Item -ItemType SymbolicLink` on
    # PS 5.1. The mode only waives the privilege check when the caller passes
    # SYMBOLIC_LINK_FLAG_ALLOW_UNPRIVILEGED_CREATE to CreateSymbolicLink, and
    # 5.1 does not -- support landed in PowerShell 7. So unelevated New-Item
    # fails with "Administrator privilege required" even with the mode on.
    #
    # cmd's mklink does pass the flag, so it is the primary path here. It also
    # works elevated, which makes this the one code path for both cases.
    $mklinkArgs = @('/c', 'mklink')
    if ($Kind -eq 'Directory') { $mklinkArgs += '/D' }
    $mklinkArgs += @("`"$Path`"", "`"$Target`"")

    $output = & cmd.exe @mklinkArgs 2>&1
    if ($LASTEXITCODE -eq 0) { return }

    throw ("mklink failed: {0}" -f (($output | Out-String).Trim()))
}

function Move-Aside {
    param([Parameter(Mandatory)][string]$Path)

    $stamp  = Get-Date -Format 'yyyyMMdd-HHmmss'
    $backup = "$Path.bak-$stamp"
    if ($PSCmdlet.ShouldProcess($Path, "move aside to $(Split-Path -Leaf $backup)")) {
        Move-Item -LiteralPath $Path -Destination $backup -Force
    }
    return $backup
}

# ── preflight ─────────────────────────────────────────────────────────

$devMode = Test-DeveloperMode
$isAdmin = Test-Administrator

Write-Host ''
Write-Host 'dotfiles -> Windows' -ForegroundColor Cyan
Write-Host "  repo            $PSScriptRoot"
if ($devMode) {
    Write-Host '  developer mode  on  (symlinks available unelevated)' -ForegroundColor Green
} elseif ($isAdmin) {
    Write-Host '  developer mode  off (running elevated, symlinks available)' -ForegroundColor Yellow
} else {
    Write-Host '  developer mode  off (not elevated)' -ForegroundColor Yellow
}
Write-Host ''

$canSymlink = $devMode -or $isAdmin

if (-not $canSymlink) {
    Write-Host 'Real symlinks need either Developer Mode or an elevated shell.' -ForegroundColor Yellow
    Write-Host 'Directories will fall back to junctions (no privileges needed), but the'
    Write-Host 'single-file links -- herdr''s config.toml and Zed''s three -- cannot be'
    Write-Host 'junctions.'
    Write-Host ''
    Write-Host 'To enable Developer Mode once, either:'
    Write-Host '  Settings > System > For developers > Developer Mode'
    Write-Host 'or from an elevated PowerShell:'
    Write-Host '  New-ItemProperty -Path "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\AppModelUnlock" `' -ForegroundColor DarkGray
    Write-Host '    -Name AllowDevelopmentWithoutDevLicense -Value 1 -PropertyType DWord -Force' -ForegroundColor DarkGray
    Write-Host ''
}

# ── link ──────────────────────────────────────────────────────────────

$failed = @()

foreach ($link in $Links) {
    $source = Join-Path $PSScriptRoot $link.Source

    if (-not (Test-Path -LiteralPath $source)) {
        Write-Host ("  {0,-12} SKIP   missing in repo: {1}" -f $link.Name, $link.Source) -ForegroundColor Red
        $failed += $link.Name
        continue
    }

    # Already linked to the right place?
    $existing = Get-ExistingLinkTarget -Path $link.Target
    if ($existing) {
        $sourceResolved = (Resolve-Path -LiteralPath $source).Path
        if ($existing.TrimEnd('\') -ieq $sourceResolved.TrimEnd('\')) {
            Write-Host ("  {0,-12} OK     already linked" -f $link.Name) -ForegroundColor Green
            continue
        }
        if (-not $Force) {
            Write-Host ("  {0,-12} SKIP   links elsewhere: {1}" -f $link.Name, $existing) -ForegroundColor Yellow
            Write-Host ("  {0,-12}        re-run with -Force to replace" -f '')
            continue
        }
        if ($PSCmdlet.ShouldProcess($link.Target, 'remove stale link')) {
            # Remove-Item on a directory reparse point can recurse into the
            # target on PS 5.1, so delete the link itself via .NET instead.
            if ($link.Kind -eq 'Directory') {
                [IO.Directory]::Delete($link.Target)
            } else {
                [IO.File]::Delete($link.Target)
            }
        }
    }
    elseif (Test-Path -LiteralPath $link.Target) {
        # A real file or directory is in the way.
        $backup = Move-Aside -Path $link.Target
        Write-Host ("  {0,-12} BACKUP {1}" -f $link.Name, (Split-Path -Leaf $backup)) -ForegroundColor Yellow
    }

    # Parent must exist (e.g. %APPDATA%\herdr before linking config.toml).
    $parent = Split-Path -Parent $link.Target
    if (-not (Test-Path -LiteralPath $parent)) {
        if ($PSCmdlet.ShouldProcess($parent, 'create parent directory')) {
            New-Item -ItemType Directory -Path $parent -Force | Out-Null
        }
    }

    if (-not $PSCmdlet.ShouldProcess($link.Target, "link -> $source")) {
        Write-Host ("  {0,-12} WHATIF would link -> {1}" -f $link.Name, $link.Source) -ForegroundColor Cyan
        continue
    }

    try {
        New-SymbolicLink -Path $link.Target -Target $source -Kind $link.Kind
        Write-Host ("  {0,-12} LINK   {1}" -f $link.Name, $link.Target) -ForegroundColor Green
    } catch {
        if ($link.Kind -eq 'Directory') {
            try {
                New-Item -ItemType Junction -Path $link.Target -Target $source -Force -ErrorAction Stop | Out-Null
                Write-Host ("  {0,-12} JUNCT  {1}" -f $link.Name, $link.Target) -ForegroundColor Green
            } catch {
                Write-Host ("  {0,-12} FAIL   {1}" -f $link.Name, $_.Exception.Message) -ForegroundColor Red
                $failed += $link.Name
            }
        } else {
            Write-Host ("  {0,-12} FAIL   {1}" -f $link.Name, $_.Exception.Message) -ForegroundColor Red
            Write-Host ("  {0,-12}        a file link needs Developer Mode or elevation" -f '')
            $failed += $link.Name
        }
    }
}

Write-Host ''
if ($failed.Count -gt 0) {
    Write-Host ("Incomplete: {0}" -f ($failed -join ', ')) -ForegroundColor Red
    exit 1
}
Write-Host 'Done.' -ForegroundColor Green
Write-Host 'herdr picks up config changes with:  herdr server reload-config'
Write-Host ''
