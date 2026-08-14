# Verification harness. Every check prints OK or FAIL with real output.
# Referenced by the design spec, section 13.

# Neovim must see the same PATH the user's terminal does. This script is
# usually run from an agent or a stale shell, neither of which has picked up
# PATH edits made by bootstrap.ps1.
$env:Path = "$([Environment]::GetEnvironmentVariable('Path','Machine'));$([Environment]::GetEnvironmentVariable('Path','User'))"

$results = @()

function Check($name, $scriptblock) {
    try {
        $out = & $scriptblock 2>&1 | Out-String
        $script:results += [pscustomobject]@{ Check = $name; Result = 'OK'; Detail = $out.Trim() }
    } catch {
        $script:results += [pscustomobject]@{ Check = $name; Result = 'FAIL'; Detail = $_.Exception.Message }
    }
}

# Runs a Lua body inside a fully started Neovim and throws if it fails.
#
# Three things here are load-bearing:
#
#   * The body goes through a temp file, not `-c "lua ..."`. An Ex command line
#     ends at a newline, so a multi-line -c argument is silently chopped into
#     fragments -- the checks below then "pass" while only their first line ran.
#   * A native command that exits non-zero does not raise a terminating error in
#     PowerShell, so `Check`'s catch never sees it. The exit code is the only
#     signal, and it has to be turned into a throw by hand.
#   * The body reports through a result file rather than stdout/stderr. Piping a
#     native command's stderr in 5.1 wraps every line in a NativeCommandError
#     record, which buries the actual message under a parser trace.
#
# The Lua file is written without a BOM: LuaJIT's loader does not skip one and
# reports it as a syntax error. Set-Content -Encoding utf8 emits one on 5.1.
function Invoke-NvimLua {
    param([Parameter(Mandatory)][string]$Body)

    $id      = [guid]::NewGuid().ToString('N')
    $file    = Join-Path $env:TEMP "nvim-verify-$id.lua"
    $outFile = Join-Path $env:TEMP "nvim-verify-$id.out"
    $noise   = Join-Path $env:TEMP "nvim-verify-$id.log"

    # `report` is how a body emits detail; pcall turns a failed assertion into a
    # clean exit code instead of a traceback plus whatever status nvim picks.
    $wrapped = @"
local VERIFY_OUT = [[$outFile]]
local buf = {}
local function report(s) buf[#buf + 1] = tostring(s) end
local ok, err = pcall(function()
$Body
end)
if not ok then report('FAILED: ' .. tostring(err)) end
local fh = io.open(VERIFY_OUT, 'w')
if fh then fh:write(table.concat(buf, '\n')) fh:close() end
os.exit(ok and 0 or 1, true)
"@

    [IO.File]::WriteAllText($file, $wrapped, (New-Object Text.UTF8Encoding($false)))

    # Vim parses the argument as an Ex command, so separators must be forward
    # slashes and spaces must be escaped.
    $vimPath = ($file -replace '\\', '/') -replace ' ', '\ '

    try {
        # -ArgumentList as an array joins on spaces WITHOUT quoting, which
        # splits "+luafile <path>" into two arguments and makes nvim fail with
        # E471 -- while still exiting 0, because the trailing +qa succeeds.
        # Pass one pre-quoted string instead.
        $argString = '--headless "+luafile {0}" +qa' -f $vimPath

        $proc = Start-Process -FilePath 'nvim' -Wait -NoNewWindow -PassThru `
            -ArgumentList $argString `
            -RedirectStandardOutput $noise -RedirectStandardError "$noise.err"

        # The body always writes this file, even when it fails. A missing file
        # means nvim never reached the body -- a broken harness, not a pass.
        if (-not (Test-Path -LiteralPath $outFile)) {
            $why = if (Test-Path -LiteralPath "$noise.err") {
                (Get-Content -LiteralPath "$noise.err" -Raw).Trim()
            } else { '(no stderr)' }
            throw "check body never ran (nvim exited $($proc.ExitCode)): $why"
        }

        $detail = (Get-Content -LiteralPath $outFile -Raw)

        if ($proc.ExitCode -ne 0) {
            if ([string]::IsNullOrWhiteSpace($detail)) {
                $detail = "nvim exited $($proc.ExitCode) with no report"
            }
            throw $detail.Trim()
        }
        return $detail.Trim()
    } finally {
        Remove-Item -LiteralPath $file, $outFile, $noise, "$noise.err" -ErrorAction SilentlyContinue
    }
}

Check 'external tools' {
    $missing = @()
    foreach ($c in @('rg', 'fd', 'lazygit', 'cmake', 'node', 'python', 'odin')) {
        $s = (Get-Command $c -ErrorAction SilentlyContinue).Source
        if ($s) { "OK   $c -> $s" } else { $missing += $c; "FAIL $c missing" }
    }

    # Treesitter compiles parsers with whichever of these it finds first, so
    # requiring gcc specifically fails on a machine that only has clang.
    $cc = @('cc', 'gcc', 'clang', 'cl', 'zig') |
        ForEach-Object { (Get-Command $_ -ErrorAction SilentlyContinue).Source } |
        Where-Object { $_ } | Select-Object -First 1
    if ($cc) { "OK   C compiler -> $cc" } else { $missing += 'a C compiler'; 'FAIL no C compiler' }

    if ($missing.Count -gt 0) { throw "missing: $($missing -join ', ')" }
}

Check 'libfzf.dll built' {
    $dll = Get-ChildItem "$env:LOCALAPPDATA\nvim-data\site\pack\core\opt\telescope-fzf-native.nvim" `
        -Recurse -Filter 'libfzf.dll' -ErrorAction SilentlyContinue
    if (-not $dll) { throw 'libfzf.dll not built' }
    foreach ($f in $dll) { "$($f.FullName) ($($f.Length) bytes)" }
}

Check 'native fzf sorter loaded' {
    Invoke-NvimLua @'
  assert(require('telescope').extensions.fzf, 'fzf extension not loaded')
  report 'native sorter loaded'
'@
}

Check 'language server executables' {
    Invoke-NvimLua @'
  local need = { 'lua-language-server', 'vtsls', 'vscode-eslint-language-server',
    'vscode-html-language-server', 'vscode-css-language-server',
    'vscode-json-language-server', 'emmet-language-server', 'ols', 'odinfmt',
    'prettierd', 'stylua', 'basedpyright-langserver', 'ruff' }
  local missing = {}
  for _, exe in ipairs(need) do
    if vim.fn.exepath(exe) == '' then missing[#missing + 1] = exe end
  end
  if #missing > 0 then error('missing: ' .. table.concat(missing, ', '), 0) end
  report(#need .. ' executables resolve')
'@
}

Check 'treesitter parsers' {
    # nvim-treesitter's main branch dropped nvim-treesitter.info; installed
    # parsers now come from nvim-treesitter.config.
    Invoke-NvimLua @'
  local p = require('nvim-treesitter.config').get_installed 'parsers'
  assert(#p > 0, 'no parsers installed')
  table.sort(p)
  report(#p .. ' parsers: ' .. table.concat(p, ', '))
'@
}

Check 'keymap collision resolutions' {
    Invoke-NvimLua @'
  assert(vim.fn.maparg('s', 'n') ~= '', 'flash s missing')
  assert(vim.fn.maparg('gsa', 'n') ~= '', 'surround gsa missing')
  assert(vim.fn.maparg('sa', 'n') == '', 'COLLISION: surround still owns sa')
  report 'flash owns s, surround on gs, no collision'
'@
}

Check 'startup time' {
    $log   = "$env:TEMP\nvim-startuptime.txt"
    $noise = "$env:TEMP\nvim-startuptime.log"
    if (Test-Path $log) { Remove-Item $log }

    Start-Process -FilePath 'nvim' -Wait -NoNewWindow `
        -ArgumentList ('--headless --startuptime "{0}" +qa' -f $log) `
        -RedirectStandardOutput $noise -RedirectStandardError "$noise.err"
    Remove-Item $noise, "$noise.err" -ErrorAction SilentlyContinue

    if (-not (Test-Path $log)) { throw 'nvim wrote no startuptime log' }

    # The summary line is the last non-blank one; the file ends with a newline,
    # so -Last 1 on its own hands back an empty string.
    $line = Get-Content $log | Where-Object { $_.Trim() } | Select-Object -Last 1
    if (-not $line) { throw 'startuptime log is empty' }
    $line.Trim()
}

Write-Host ''
foreach ($r in $results) {
    $color = if ($r.Result -eq 'OK') { 'Green' } else { 'Red' }
    Write-Host ("[{0}] {1}" -f $r.Result, $r.Check) -ForegroundColor $color
    if ($r.Detail) { $r.Detail -split "`n" | ForEach-Object { Write-Host "       $($_.TrimEnd())" } }
}

Write-Host ''
$failed = @($results | Where-Object { $_.Result -eq 'FAIL' }).Count
Write-Host ("{0} checks, {1} failed" -f $results.Count, $failed)
if ($failed -gt 0) { exit 1 }
