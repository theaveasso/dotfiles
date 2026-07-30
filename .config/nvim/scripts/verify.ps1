# Verification harness. Every check prints OK or FAIL with real output.
# Referenced by the design spec, section 13.

# Neovim must see the same PATH the user's terminal does.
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

Check 'external tools' {
    $missing = @()
    foreach ($c in @('rg', 'fd', 'lazygit', 'gcc', 'cmake', 'node', 'python', 'odin')) {
        $s = (Get-Command $c -ErrorAction SilentlyContinue).Source
        if ($s) { "OK   $c -> $s" } else { $missing += $c; "FAIL $c missing" }
    }
    if ($missing.Count -gt 0) { throw "missing: $($missing -join ', ')" }
}

Check 'libfzf.dll built' {
    $dll = Get-ChildItem "$env:LOCALAPPDATA\nvim-data\site\pack\core\opt\telescope-fzf-native.nvim" `
        -Recurse -Filter 'libfzf.dll' -ErrorAction SilentlyContinue
    if (-not $dll) { throw 'libfzf.dll not built' }
    foreach ($f in $dll) { "$($f.FullName) ($($f.Length) bytes)" }
}

Check 'native fzf sorter loaded' {
    nvim --headless -c "lua assert(require('telescope').extensions.fzf, 'fzf extension not loaded'); print('native sorter loaded')" +qa
}

Check 'language server executables' {
    nvim --headless -c "lua
local need = { 'lua-language-server', 'vtsls', 'vscode-eslint-language-server',
  'vscode-html-language-server', 'vscode-css-language-server',
  'vscode-json-language-server', 'emmet-language-server', 'ols', 'odinfmt',
  'prettierd', 'stylua', 'basedpyright-langserver', 'ruff' }
local missing = {}
for _, exe in ipairs(need) do
  if vim.fn.exepath(exe) == '' then missing[#missing+1] = exe end
end
if #missing > 0 then error('missing: ' .. table.concat(missing, ', ')) end
print(#need .. ' executables resolve')
" +qa
}

Check 'treesitter parsers' {
    nvim --headless -c "lua local p = require('nvim-treesitter.info').installed_parsers(); table.sort(p); print(#p .. ' parsers: ' .. table.concat(p, ', '))" +qa
}

Check 'keymap collision resolutions' {
    nvim --headless -c "lua
assert(vim.fn.maparg('s','n') ~= '', 'flash s missing')
assert(vim.fn.maparg('gsa','n') ~= '', 'surround gsa missing')
assert(vim.fn.maparg('sa','n') == '', 'COLLISION: surround still owns sa')
print('flash owns s, surround on gs, no collision')
" +qa
}

Check 'startup time' {
    $log = "$env:TEMP\nvim-startuptime.txt"
    if (Test-Path $log) { Remove-Item $log }
    nvim --headless --startuptime $log +qa | Out-Null
    Start-Sleep -Milliseconds 300
    (Get-Content $log | Select-Object -Last 1).Trim()
}

Write-Host ''
foreach ($r in $results) {
    Write-Host ("[{0}] {1}" -f $r.Result, $r.Check)
    if ($r.Detail) { $r.Detail -split "`n" | ForEach-Object { Write-Host "       $($_.TrimEnd())" } }
}

Write-Host ''
$failed = @($results | Where-Object { $_.Result -eq 'FAIL' }).Count
Write-Host ("{0} checks, {1} failed" -f $results.Count, $failed)
if ($failed -gt 0) { exit 1 }
