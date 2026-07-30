# Idempotent bootstrap for the Neovim configuration.
# Safe to re-run; winget skips packages that are already installed.

$ErrorActionPreference = 'Stop'

function Add-ToUserPath {
    param([string]$Dir)

    if (-not (Test-Path $Dir)) { return $false }

    $userPath = [Environment]::GetEnvironmentVariable('Path', 'User')
    if ($userPath -notlike "*$Dir*") {
        Write-Host "path  adding $Dir to user PATH"
        [Environment]::SetEnvironmentVariable('Path', "$userPath;$Dir", 'User')
    } else {
        Write-Host "skip  $Dir (already on user PATH)"
    }

    # Make it visible in the current session too.
    if ($env:Path -notlike "*$Dir*") { $env:Path = "$env:Path;$Dir" }
    return $true
}

$packages = @(
    @{ Id = 'BurntSushi.ripgrep.MSVC';      Probe = 'rg' },
    @{ Id = 'sharkdp.fd';                   Probe = 'fd' },
    @{ Id = 'JesseDuffield.lazygit';        Probe = 'lazygit' },
    @{ Id = 'GnuWin32.Make';                Probe = 'make' },
    @{ Id = 'DEVCOM.JetBrainsMonoNerdFont'; Probe = $null },
    # Mason installs ruff from PyPI, which has no wheel for Python 3.14 and
    # falls back to a failing source build. Take the prebuilt binary instead.
    @{ Id = 'astral-sh.ruff';               Probe = 'ruff' }
)

foreach ($pkg in $packages) {
    if ($pkg.Probe) {
        $found = $false
        try { Get-Command $pkg.Probe -ErrorAction Stop | Out-Null; $found = $true } catch { }
        if ($found) { Write-Host "skip  $($pkg.Id) (already on PATH)"; continue }
    }
    Write-Host "install $($pkg.Id)"
    winget install --id $pkg.Id --exact --accept-source-agreements --accept-package-agreements --silent
}

# Treesitter needs a C compiler. msys64 ships one.
$mingw = 'C:\msys64\mingw64\bin'
if (-not (Test-Path $mingw)) {
    throw "Expected msys64 mingw64 at $mingw but it is missing. Treesitter parsers cannot compile without a C compiler."
}
Add-ToUserPath $mingw | Out-Null

# GnuWin32 does not put make on PATH itself.
$makeFound = $false
try { Get-Command make -ErrorAction Stop | Out-Null; $makeFound = $true } catch { }
if (-not $makeFound) {
    foreach ($candidate in @('C:\Program Files (x86)\GnuWin32\bin', 'C:\Program Files\GnuWin32\bin')) {
        if (Test-Path (Join-Path $candidate 'make.exe')) {
            Add-ToUserPath $candidate | Out-Null
            break
        }
    }
}

# Mason installs basedpyright from PyPI too, where it depends on
# nodejs-wheel-binaries. That has no Python 3.14 wheel and its source build
# needs CMake, which fails. The npm distribution is prebuilt.
$bpFound = $false
try { Get-Command basedpyright-langserver -ErrorAction Stop | Out-Null; $bpFound = $true } catch { }
if ($bpFound) {
    Write-Host 'skip  basedpyright (already on PATH)'
} else {
    Write-Host 'install basedpyright (npm)'
    npm install -g basedpyright
}

Write-Host ''
Write-Host 'Bootstrap complete. Open a NEW terminal so PATH changes take effect.'
