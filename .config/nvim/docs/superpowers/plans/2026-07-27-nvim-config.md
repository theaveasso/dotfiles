# Neovim Configuration Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build a modular, kickstart.nvim-derived Neovim configuration at `%LOCALAPPDATA%\nvim` supporting TypeScript/JavaScript, Python, Odin, and Lua, with a three-layer git workflow and a natively-compiled Telescope fuzzy sorter on Windows.

**Architecture:** A thin `init.lua` sets leader keys and requires focused modules under `lua/config/` (editor behavior) and `lua/plugins/` (plugin configuration). A single manifest file, `lua/plugins/init.lua`, is the only place plugins are declared via Neovim 0.12's built-in `vim.pack`; every other module configures already-installed plugins. Heavy install work (treesitter parser compilation, Mason tool downloads) is deliberately staged across separate tasks to avoid a parallel-CPU load spike.

**Tech Stack:** Neovim 0.12.4, `vim.pack`, `blink.cmp`, `nvim-treesitter` (master branch), `telescope.nvim` + `telescope-fzf-native` (cmake build), `mason.nvim` v2, `conform.nvim`, `gitsigns`/`diffview`/`lazygit`, `mini.nvim`, PowerShell 5.1 + winget on Windows 11.

## Global Constraints

- **Config root:** `C:\Users\User\AppData\Local\nvim`. All paths in this plan are relative to it unless absolute.
- **Neovim version floor:** 0.12.0. The config uses `vim.pack`, `vim.lsp.config`, `vim.lsp.enable`, `vim.o.winborder`, `vim.hl.on_yank`, and `vim.uv` — none exist before 0.12/0.11.
- **Leader:** `<Space>`. **Local leader:** `\`. Both MUST be set in `init.lua` before any `require`.
- **Plugin declaration invariant:** `lua/plugins/init.lua` is the ONLY file that calls `vim.pack.add`. Other modules only configure.
- **Plugin count:** 26. Do not add plugins not listed in Task 3 without amending this plan.
- **Treesitter branch pin:** `nvim-treesitter` and `nvim-treesitter-textobjects` MUST be pinned to `version = 'master'`. Upstream's default branch is now `main`, which has an incompatible API (no `nvim-treesitter.configs`).
- **blink.cmp version pin:** MUST use `version = vim.version.range('1.*')` so `vim.pack` fetches a release tag with a prebuilt fuzzy binary. This machine has no Rust toolchain; an unpinned `main` checkout would require `cargo build`.
- **No silent fallbacks.** Where a component can degrade quietly (notably `telescope-fzf-native`), failure MUST produce a `vim.notify` at `ERROR` level. Never wrap such loads in a bare `pcall` that discards the error.
- **Staging requirement:** Treesitter parsers (Task 6) and Mason tools (Task 8) MUST be installed in separate tasks, in batches, never concurrently. This machine has been destabilized by heavy parallel jobs.
- **Windows shell:** All shell commands in this plan are PowerShell 5.1. `&&` and `||` are unavailable; use `;` or `if ($?) { }`.
- **Formatter ownership:** `eslint` is diagnostics-only and MUST NOT auto-fix on save. `prettierd` owns all web-filetype formatting. Two tools must never rewrite the same buffer on save.
- **Do not install `unzip`.** Explicitly out of scope per the spec.

## Keymap Collision Resolutions

Three collisions were found reviewing the spec. These resolutions are binding on all tasks:

| Collision | Resolution |
|---|---|
| `s` — flash.nvim vs mini.surround (`sa`/`sd`/`sr`) | flash keeps `s`. mini.surround moves to the `gs` prefix: `gsa`, `gsd`, `gsr`, `gsf`, `gsF`, `gsh`, `gsn`. The spec's `saiw"` example becomes `gsaiw"`. |
| `]c`/`[c` — gitsigns hunks vs treesitter class motion | gitsigns keeps `]c`/`[c` (spec section 9). Treesitter class motion uses `]]`/`[[`. |
| `af`/`if` — mini.ai vs nvim-treesitter-textobjects select | mini.ai owns ALL textobjects, configured with `ai.gen_spec.treesitter` for `f` (function), `c` (class), `a` (argument). nvim-treesitter-textobjects' `select` module is DISABLED; only its `move` module (`]f`/`[f`, `]]`/`[[`) stays enabled. Its queries are still required by mini.ai's treesitter specs. |

## File Structure

| File | Responsibility |
|---|---|
| `init.lua` | Leader keys, `have_nerd_font` flag, ordered `require` of every module. Nothing else. |
| `lua/config/options.lua` | `vim.o` settings only. |
| `lua/config/keymaps.lua` | Editor keymaps not owned by any plugin. |
| `lua/config/autocmds.lua` | Autocommands not owned by any plugin. |
| `lua/config/odin.lua` | The `:OlsInit` command and Odin root resolution. |
| `lua/plugins/init.lua` | The `vim.pack.add` manifest and the `PackChanged` build hook. Sole plugin declaration site. |
| `lua/plugins/ui.lua` | gruvbox, mini.icons, mini.statusline, which-key, todo-comments, fidget, guess-indent. |
| `lua/plugins/treesitter.lua` | Parser config, highlight, indent, textobject *motions*. |
| `lua/plugins/picker.lua` | Telescope, its extensions, and `<leader>s` keymaps. |
| `lua/plugins/completion.lua` | LuaSnip, friendly-snippets, blink.cmp. |
| `lua/plugins/lsp.lua` | Mason, per-server `vim.lsp.config`, `LspAttach` keymaps, diagnostics. |
| `lua/plugins/format.lua` | conform, format-on-save, `:FormatToggle`, `<leader>f`. |
| `lua/plugins/git.lua` | gitsigns, diffview, lazygit. |
| `lua/plugins/editor.lua` | mini.ai, mini.surround, flash, neo-tree. |
| `scripts/bootstrap.ps1` | Idempotent winget installs and PATH setup. |
| `.gitignore` | Excludes nothing runtime-generated (plugins live in `nvim-data`), but excludes editor cruft. |

**Module load order in `init.lua` is significant.** `plugins.completion` MUST be required before `plugins.lsp`, because `lsp.lua` calls `require('blink.cmp').get_lsp_capabilities()`. `plugins.init` (the manifest) MUST be required before every other `plugins.*` module.

---

## Task 1: Bootstrap external tooling

**Files:**
- Create: `scripts/bootstrap.ps1`
- Create: `.gitignore`

**Interfaces:**
- Consumes: nothing.
- Produces: `rg`, `fd`, `lazygit`, `make` on PATH; `gcc` from `C:\msys64\mingw64\bin` on the *user* PATH; JetBrainsMono Nerd Font installed. Every later task assumes these resolve.

- [ ] **Step 1: Write the verification check and run it to confirm it fails**

Run in PowerShell:

```powershell
foreach ($c in @("rg","fd","lazygit","make","gcc","cmake")) {
  try { $s = (Get-Command $c -ErrorAction Stop).Source; Write-Output "OK   $c -> $s" }
  catch { Write-Output "FAIL $c not found" }
}
```

Expected before implementation: `FAIL` for `rg`, `fd`, `lazygit`, `make`, `gcc`. `cmake` already passes.

- [ ] **Step 2: Create `.gitignore`**

```gitignore
# Editor and OS cruft
*.swp
*~
.DS_Store
Thumbs.db

# Local machine overrides, not shared
lua/config/local.lua

# Build artifacts, if any tooling ever drops them here
build/
```

- [ ] **Step 3: Write `scripts/bootstrap.ps1`**

```powershell
# Idempotent bootstrap for the Neovim configuration.
# Safe to re-run; winget skips packages that are already installed.

$ErrorActionPreference = 'Stop'

$packages = @(
    @{ Id = 'BurntSushi.ripgrep.MSVC'; Probe = 'rg' },
    @{ Id = 'sharkdp.fd';              Probe = 'fd' },
    @{ Id = 'JesseDuffield.lazygit';   Probe = 'lazygit' },
    @{ Id = 'GnuWin32.Make';           Probe = 'make' },
    @{ Id = 'DEVCOM.JetBrainsMonoNerdFont'; Probe = $null }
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

# Treesitter needs a C compiler. msys64 is present but not on PATH.
$mingw = 'C:\msys64\mingw64\bin'
if (-not (Test-Path $mingw)) {
    throw "Expected msys64 mingw64 at $mingw but it is missing. Treesitter parsers cannot compile without a C compiler."
}

$userPath = [Environment]::GetEnvironmentVariable('Path', 'User')
if ($userPath -notlike "*$mingw*") {
    Write-Host "adding $mingw to user PATH"
    [Environment]::SetEnvironmentVariable('Path', "$userPath;$mingw", 'User')
} else {
    Write-Host "skip  $mingw (already on user PATH)"
}

# Make the change visible in the current session too.
if ($env:Path -notlike "*$mingw*") { $env:Path = "$env:Path;$mingw" }

Write-Host ''
Write-Host 'Bootstrap complete. Open a NEW terminal so PATH changes take effect.'
```

- [ ] **Step 4: Run the bootstrap script**

```powershell
Set-Location $env:LOCALAPPDATA\nvim
powershell -ExecutionPolicy Bypass -File .\scripts\bootstrap.ps1
```

Expected: each package either installs or reports `skip`. No exceptions thrown.

- [ ] **Step 5: Open a NEW PowerShell session and re-run the Step 1 check**

```powershell
foreach ($c in @("rg","fd","lazygit","make","gcc","cmake")) {
  try { $s = (Get-Command $c -ErrorAction Stop).Source; Write-Output "OK   $c -> $s" }
  catch { Write-Output "FAIL $c not found" }
}
```

Expected: `OK` for all six. If `make` still fails, GnuWin32.Make installs to `C:\Program Files (x86)\GnuWin32\bin` — add that to user PATH the same way the script adds mingw, then re-check.

- [ ] **Step 6: Verify the Nerd Font is registered**

```powershell
$fonts = (Get-ItemProperty "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Fonts").PSObject.Properties.Name
$fonts += (Get-ItemProperty "HKCU:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Fonts" -ErrorAction SilentlyContinue).PSObject.Properties.Name
$fonts | Where-Object { $_ -match "JetBrainsMono" }
```

Expected: at least one `JetBrainsMono ... Nerd Font` entry. The user must still select this font in their terminal manually — Neovim cannot do it. Note this at handoff.

- [ ] **Step 7: Commit**

```powershell
Set-Location $env:LOCALAPPDATA\nvim
git add .gitignore scripts/bootstrap.ps1
git commit -m "chore: add bootstrap script for external tooling and PATH"
```

---

## Task 2: Core skeleton — init, options, keymaps, autocmds

**Files:**
- Create: `init.lua`
- Create: `lua/config/options.lua`
- Create: `lua/config/keymaps.lua`
- Create: `lua/config/autocmds.lua`

**Interfaces:**
- Consumes: Task 1's PATH setup (not yet exercised).
- Produces: `vim.g.mapleader = ' '`, `vim.g.maplocalleader = '\\'`, `vim.g.have_nerd_font = true`, and `vim.o.winborder = 'rounded'`. Every later module depends on leader being set before it loads. Also produces the `<leader>tl` diagnostics toggle and `<leader>q` loclist keymaps referenced by spec section 9.

At this stage `init.lua` requires ONLY the `config.*` modules. Plugin requires are added in Task 3.

- [ ] **Step 1: Write the failing check**

```powershell
nvim --headless -c "lua assert(vim.g.mapleader == ' ', 'mapleader'); assert(vim.g.maplocalleader == '\\', 'maplocalleader'); assert(vim.o.winborder == 'rounded', 'winborder'); assert(vim.o.undofile, 'undofile'); assert(vim.o.smartcase, 'smartcase'); assert(vim.o.scrolloff == 10, 'scrolloff'); assert(vim.o.inccommand == 'split', 'inccommand'); print('CORE OK')" +qa
```

- [ ] **Step 2: Run it to verify it fails**

Expected: nothing prints `CORE OK`; the assertion on `mapleader` fails because no `init.lua` exists yet.

- [ ] **Step 3: Create `init.lua`**

```lua
-- Leader keys must be set before anything that defines a <leader> mapping.
vim.g.mapleader = ' '
vim.g.maplocalleader = '\\'

-- A Nerd Font is installed by scripts/bootstrap.ps1. The user still has to
-- select it in their terminal; until they do, icons render as boxes.
vim.g.have_nerd_font = true

require 'config.options'
require 'config.keymaps'
require 'config.autocmds'
```

- [ ] **Step 4: Create `lua/config/options.lua`**

```lua
local o = vim.o

o.number = true
o.relativenumber = true

o.mouse = 'a'
o.showmode = false -- mini.statusline already shows the mode

o.breakindent = true
o.undofile = true -- persistent undo across sessions

o.ignorecase = true
o.smartcase = true

o.signcolumn = 'yes' -- always reserve the column so text does not jitter
o.updatetime = 250
o.timeoutlen = 300

o.splitright = true
o.splitbelow = true

o.list = true
o.inccommand = 'split' -- live preview of :%s
o.cursorline = true
o.scrolloff = 10
o.confirm = true -- prompt instead of failing on :q with unsaved changes

o.termguicolors = true

-- Neovim 0.12: one setting gives every floating window a rounded border,
-- replacing per-plugin border configuration.
o.winborder = 'rounded'

vim.opt.listchars = { tab = '» ', trail = '·', nbsp = '␣' }

-- Joining the system clipboard can be slow on Windows; defer it so it never
-- blocks startup.
vim.schedule(function()
  vim.o.clipboard = 'unnamedplus'
end)
```

- [ ] **Step 5: Create `lua/config/keymaps.lua`**

```lua
local map = vim.keymap.set

map('n', '<Esc>', '<cmd>nohlsearch<CR>', { desc = 'Clear search highlight' })
map('n', '<leader>q', vim.diagnostic.setloclist, { desc = 'Diagnostic loclist' })
map('t', '<Esc><Esc>', '<C-\\><C-n>', { desc = 'Exit terminal mode' })

-- Window focus
map('n', '<C-h>', '<C-w><C-h>', { desc = 'Focus left window' })
map('n', '<C-l>', '<C-w><C-l>', { desc = 'Focus right window' })
map('n', '<C-j>', '<C-w><C-j>', { desc = 'Focus lower window' })
map('n', '<C-k>', '<C-w><C-k>', { desc = 'Focus upper window' })

-- Keep the cursor centred through large jumps
map('n', '<C-d>', '<C-d>zz')
map('n', '<C-u>', '<C-u>zz')
map('n', 'n', 'nzzzv')
map('n', 'N', 'Nzzzv')

-- Move the visual selection
map('v', 'J', ":m '>+1<CR>gv=gv", { desc = 'Move selection down' })
map('v', 'K', ":m '<-2<CR>gv=gv", { desc = 'Move selection up' })

-- Long diagnostics are unreadable as truncated virtual text. Toggle to
-- virtual_lines (Neovim 0.12) to read the whole thing.
map('n', '<leader>tl', function()
  local enabled = vim.diagnostic.config().virtual_lines
  vim.diagnostic.config {
    virtual_lines = not enabled,
    virtual_text = enabled and { source = 'if_many', spacing = 2 } or false,
  }
end, { desc = 'Toggle diagnostic virtual lines' })
```

- [ ] **Step 6: Create `lua/config/autocmds.lua`**

```lua
vim.api.nvim_create_autocmd('TextYankPost', {
  desc = 'Briefly highlight yanked text',
  group = vim.api.nvim_create_augroup('user-highlight-yank', { clear = true }),
  callback = function()
    vim.hl.on_yank()
  end,
})

vim.api.nvim_create_autocmd('BufWritePre', {
  desc = 'Create missing parent directories on write',
  group = vim.api.nvim_create_augroup('user-auto-mkdir', { clear = true }),
  callback = function(ev)
    if ev.match:match '^%w%w+://' then
      return -- not a real path (oil://, fugitive://, ...)
    end
    vim.fn.mkdir(vim.fn.fnamemodify(ev.match, ':p:h'), 'p')
  end,
})
```

- [ ] **Step 7: Run the check to verify it passes**

```powershell
nvim --headless -c "lua assert(vim.g.mapleader == ' ', 'mapleader'); assert(vim.g.maplocalleader == '\\', 'maplocalleader'); assert(vim.o.winborder == 'rounded', 'winborder'); assert(vim.o.undofile, 'undofile'); assert(vim.o.smartcase, 'smartcase'); assert(vim.o.scrolloff == 10, 'scrolloff'); assert(vim.o.inccommand == 'split', 'inccommand'); print('CORE OK')" +qa
```

Expected: prints `CORE OK`, exit code 0, no errors.

- [ ] **Step 8: Commit**

```powershell
git add init.lua lua/config
git commit -m "feat: add core skeleton with options, keymaps and autocmds"
```

---

## Task 3: Plugin manifest

**Files:**
- Create: `lua/plugins/init.lua`
- Modify: `init.lua` (add `require 'plugins'`)

**Interfaces:**
- Consumes: leader keys from Task 2.
- Produces: all 26 plugins present on `runtimepath`. Every later task's `require('<plugin>')` depends on this. Also produces the `PackChanged` autocmd group `user-pack-build`, which Task 4 extends.

`vim.pack.add` is synchronous — it clones anything missing before returning, so modules required afterwards can safely `require` plugin code.

**Ordering constraint (verified the hard way):** because `vim.pack.add` installs synchronously, it fires `PackChanged` *during* the call. Any build hook MUST be registered **before** `vim.pack.add`, or it will never see a first install. Task 4 depends on this.

- [ ] **Step 1: Write the failing check**

```powershell
nvim --headless -c "lua local want={'plenary.nvim','nui.nvim','mini.nvim','gruvbox.nvim','which-key.nvim','todo-comments.nvim','fidget.nvim','guess-indent.nvim','telescope.nvim','telescope-ui-select.nvim','telescope-fzf-native.nvim','nvim-treesitter','nvim-treesitter-textobjects','nvim-lspconfig','mason.nvim','mason-lspconfig.nvim','mason-tool-installer.nvim','blink.cmp','LuaSnip','friendly-snippets','conform.nvim','gitsigns.nvim','diffview.nvim','lazygit.nvim','flash.nvim','neo-tree.nvim'}; local missing={}; for _,n in ipairs(want) do if #vim.api.nvim_get_runtime_file('lua/../'..n, false)==0 and not vim.tbl_contains(vim.tbl_map(function(p) return vim.fs.basename(p) end, vim.api.nvim_list_runtime_paths()), n) then table.insert(missing, n) end end; if #missing>0 then error('missing: '..table.concat(missing,', ')) end; print('MANIFEST OK ('..#want..' plugins)')" +qa
```

- [ ] **Step 2: Run it to verify it fails**

Expected: error listing all 26 plugins as missing.

- [ ] **Step 3: Create `lua/plugins/init.lua`**

```lua
-- The ONLY place plugins are declared. Every other module under lua/plugins/
-- configures plugins that this file has already installed.

local function gh(repo)
  return 'https://github.com/' .. repo
end

vim.pack.add {
  -- Shared libraries
  { src = gh 'nvim-lua/plenary.nvim' },
  { src = gh 'MunifTanjim/nui.nvim' },
  { src = gh 'nvim-mini/mini.nvim' },

  -- UI
  { src = gh 'ellisonleao/gruvbox.nvim' },
  { src = gh 'folke/which-key.nvim' },
  { src = gh 'folke/todo-comments.nvim' },
  { src = gh 'j-hui/fidget.nvim' },
  { src = gh 'NMAC427/guess-indent.nvim' },

  -- Picker
  { src = gh 'nvim-telescope/telescope.nvim' },
  { src = gh 'nvim-telescope/telescope-ui-select.nvim' },
  { src = gh 'nvim-telescope/telescope-fzf-native.nvim' },

  -- Treesitter. Pinned to master: upstream's default branch is now `main`,
  -- which drops the nvim-treesitter.configs API this config uses.
  { src = gh 'nvim-treesitter/nvim-treesitter', version = 'master' },
  { src = gh 'nvim-treesitter/nvim-treesitter-textobjects', version = 'master' },

  -- LSP
  { src = gh 'neovim/nvim-lspconfig' },
  { src = gh 'mason-org/mason.nvim' },
  { src = gh 'mason-org/mason-lspconfig.nvim' },
  { src = gh 'WhoIsSethDaniel/mason-tool-installer.nvim' },

  -- Completion. Pinned to a 1.x release tag so vim.pack fetches a build with
  -- a prebuilt fuzzy binary; this machine has no Rust toolchain.
  { src = gh 'saghen/blink.cmp', version = vim.version.range '1.*' },
  { src = gh 'L3MON4D3/LuaSnip' },
  { src = gh 'rafamadriz/friendly-snippets' },

  -- Formatting
  { src = gh 'stevearc/conform.nvim' },

  -- Git
  { src = gh 'lewis6991/gitsigns.nvim' },
  { src = gh 'sindrets/diffview.nvim' },
  { src = gh 'kdheepak/lazygit.nvim' },

  -- Editing
  { src = gh 'folke/flash.nvim' },
  { src = gh 'nvim-neo-tree/neo-tree.nvim' },
}

-- Build hooks run here. Task 4 adds the telescope-fzf-native cmake build.
vim.api.nvim_create_augroup('user-pack-build', { clear = true })
```

- [ ] **Step 4: Add the manifest require to `init.lua`**

Replace the require block at the bottom of `init.lua` with:

```lua
require 'config.options'
require 'config.keymaps'
require 'config.autocmds'

require 'plugins' -- installs everything; must come before any plugins.* module
```

- [ ] **Step 5: Run Neovim once to trigger installation**

```powershell
nvim --headless "+qa"
```

Expected: `vim.pack` clones 26 repositories. This takes several minutes on first run and prints progress. It is network-bound, not CPU-bound, so it is safe to let run.

- [ ] **Step 6: Run the check to verify it passes**

Re-run the Step 1 command. Expected: `MANIFEST OK (26 plugins)`.

- [ ] **Step 7: Confirm the count independently**

```powershell
$data = "$env:LOCALAPPDATA\nvim-data\site\pack\core\opt"
Get-ChildItem $data -Directory | Measure-Object | Select-Object -ExpandProperty Count
Get-ChildItem $data -Directory | ForEach-Object { $_.Name }
```

Expected: 26 directories. If `vim.pack` uses a different on-disk location in this Neovim build, find it with `nvim --headless -c "lua print(vim.fn.stdpath('data'))" +qa` and adjust.

- [ ] **Step 8: Commit**

```powershell
git add init.lua lua/plugins/init.lua
git commit -m "feat: add vim.pack plugin manifest with 26 plugins"
```

---

## Task 4: Native fzf sorter, built with cmake

**Files:**
- Modify: `lua/plugins/init.lua` (append the `PackChanged` build hook)

**Interfaces:**
- Consumes: the `user-pack-build` augroup and the installed `telescope-fzf-native.nvim` from Task 3.
- Produces: `build/libfzf.dll` inside the plugin directory, which Task 7's `telescope.load_extension 'fzf'` requires.

This task exists separately because upstream kickstart gates this build on `vim.fn.executable 'make'`, which is false on this machine (only `mingw32-make.exe` exists). Telescope then falls back to a slower pure-Lua sorter **without reporting an error**. cmake is the officially supported Windows build path and is already installed.

- [ ] **Step 1: Write the failing check**

```powershell
$dll = Get-ChildItem "$env:LOCALAPPDATA\nvim-data\site\pack\core\opt\telescope-fzf-native.nvim" -Recurse -Filter "libfzf.dll" -ErrorAction SilentlyContinue
if ($dll) { Write-Output "OK libfzf.dll -> $($dll.FullName)" } else { Write-Output "FAIL libfzf.dll not built" }
```

- [ ] **Step 2: Run it to verify it fails**

Expected: `FAIL libfzf.dll not built`.

- [ ] **Step 3: Add the build hook to `lua/plugins/init.lua`, ABOVE `vim.pack.add`**

Place this after the `gh()` helper and **before** the `vim.pack.add {` call. Registering it afterwards does not work: `vim.pack.add` installs synchronously and fires `PackChanged` while it runs, so a later-registered autocmd never sees the install.

```lua
local build_group = vim.api.nvim_create_augroup('user-pack-build', { clear = true })

-- telescope-fzf-native ships a Makefile, but this machine has only
-- mingw32-make, not `make`. cmake is the supported Windows path and is
-- already installed. Rebuild on every install/update so the DLL never goes
-- stale after vim.pack updates the plugin.
vim.api.nvim_create_autocmd('PackChanged', {
  group = build_group,
  callback = function(ev)
    local data = ev.data
    if not data or data.kind == 'delete' then
      return
    end
    if data.spec.name ~= 'telescope-fzf-native.nvim' then
      return
    end

    local path = data.path
    vim.notify('Building telescope-fzf-native with cmake...', vim.log.levels.INFO)

    local steps = {
      { 'cmake', '-S.', '-Bbuild', '-DCMAKE_BUILD_TYPE=Release' },
      { 'cmake', '--build', 'build', '--config', 'Release' },
      { 'cmake', '--install', 'build', '--prefix', 'build' },
    }

    for _, cmd in ipairs(steps) do
      local result = vim.system(cmd, { cwd = path, text = true }):wait()
      if result.code ~= 0 then
        vim.notify(
          'telescope-fzf-native build failed:\n'
            .. table.concat(cmd, ' ')
            .. '\n'
            .. (result.stderr or '')
            .. (result.stdout or ''),
          vim.log.levels.ERROR
        )
        return
      end
    end

    vim.notify('telescope-fzf-native built successfully', vim.log.levels.INFO)
  end,
})
```

- [ ] **Step 4: Trigger the build**

`PackChanged` only fires on install or update. `vim.pack.del` refuses to remove a plugin that is active in the current config, so force a reinstall by deleting the directory from disk:

```powershell
$p = "$env:LOCALAPPDATA\nvim-data\site\pack\core\opt\telescope-fzf-native.nvim"
if (Test-Path $p) { Remove-Item -Recurse -Force $p }
nvim --headless "+qa"
```

Expected: the second command prints the cmake build output and `telescope-fzf-native built successfully`.

If `PackChanged` does not fire, build manually as a fallback and investigate the hook separately:

```powershell
$p = "$env:LOCALAPPDATA\nvim-data\site\pack\core\opt\telescope-fzf-native.nvim"
Set-Location $p
cmake -S. -Bbuild -DCMAKE_BUILD_TYPE=Release
cmake --build build --config Release
cmake --install build --prefix build
Set-Location $env:LOCALAPPDATA\nvim
```

- [ ] **Step 5: Run the check to verify it passes**

Re-run the Step 1 command. Expected: `OK libfzf.dll -> ...`.

- [ ] **Step 6: Commit**

```powershell
git add lua/plugins/init.lua
git commit -m "feat: build telescope-fzf-native with cmake on PackChanged"
```

---

## Task 5: UI layer

**Files:**
- Create: `lua/plugins/ui.lua`
- Modify: `init.lua` (add `require 'plugins.ui'`)

**Interfaces:**
- Consumes: plugins from Task 3.
- Produces: the global `MiniIcons` (mocked as `nvim-web-devicons` for neo-tree in Task 12), an active `gruvbox` colorscheme, and which-key group labels for the `<leader>s`, `<leader>h`, `<leader>g`, and `<leader>t` prefixes used by Tasks 7, 8, 10, and 11.

- [ ] **Step 1: Write the failing check**

```powershell
nvim --headless -c "lua assert(vim.g.colors_name == 'gruvbox', 'colorscheme is '..tostring(vim.g.colors_name)); assert(_G.MiniIcons ~= nil, 'MiniIcons global missing'); assert(package.loaded['which-key'], 'which-key not loaded'); assert(package.loaded['fidget'], 'fidget not loaded'); assert(pcall(require,'nvim-web-devicons'), 'devicons mock missing'); print('UI OK')" +qa
```

- [ ] **Step 2: Run it to verify it fails**

Expected: assertion failure on `colors_name`.

- [ ] **Step 3: Create `lua/plugins/ui.lua`**

```lua
require('gruvbox').setup {
  contrast = 'hard',
  transparent_mode = false,
  bold = true,
  italic = { strings = false, comments = true, folds = true },
}
vim.o.background = 'dark'
vim.cmd.colorscheme 'gruvbox'

-- mini.nvim is already installed, so mini.icons supplies icons rather than
-- adding a separate nvim-web-devicons plugin. neo-tree asks for
-- nvim-web-devicons by name, so mock it.
require('mini.icons').setup()
MiniIcons.mock_nvim_web_devicons()

require('mini.statusline').setup { use_icons = vim.g.have_nerd_font }

require('which-key').setup {
  delay = 300,
  icons = { mappings = vim.g.have_nerd_font },
  spec = {
    { '<leader>s', group = 'Search' },
    { '<leader>h', group = 'Git hunk', mode = { 'n', 'v' } },
    { '<leader>g', group = 'Git' },
    { '<leader>t', group = 'Toggle' },
  },
}

require('todo-comments').setup { signs = false }
require('fidget').setup {}
require('guess-indent').setup {}
```

- [ ] **Step 4: Add the require to `init.lua`**

Append after `require 'plugins'`:

```lua
require 'plugins.ui'
```

- [ ] **Step 5: Run the check to verify it passes**

Re-run the Step 1 command. Expected: `UI OK`.

- [ ] **Step 6: Commit**

```powershell
git add init.lua lua/plugins/ui.lua
git commit -m "feat: add UI layer with gruvbox, statusline and which-key"
```

---

## Task 6: Treesitter with staged parser installation

**Files:**
- Create: `lua/plugins/treesitter.lua`
- Modify: `init.lua` (add `require 'plugins.treesitter'`)

**Interfaces:**
- Consumes: `gcc` on PATH from Task 1; the pinned `master` checkouts from Task 3.
- Produces: installed parsers and the `nvim-treesitter-textobjects` **move** module keymaps `]f`/`[f` and `]]`/`[[`. Task 12's `mini.ai` treesitter specs depend on the textobject *queries* this plugin ships.

Per the Global Constraints, this task installs parsers in batches. `ensure_installed` is left empty and `auto_install` is on, so a parser is only ever compiled one at a time in normal use.

Per the Keymap Collision Resolutions, the `select` module is **disabled** here — mini.ai owns textobject selection in Task 12.

- [ ] **Step 1: Write the failing check**

```powershell
nvim --headless -c "lua local want={'lua','vim','vimdoc','query','javascript','typescript','tsx','html','css','json','jsonc','python','odin','markdown','markdown_inline','bash','gitcommit','git_rebase','diff','regex','toml','yaml'}; local have={}; for _,p in ipairs(require('nvim-treesitter.info').installed_parsers()) do have[p]=true end; local missing={}; for _,p in ipairs(want) do if not have[p] then table.insert(missing,p) end end; if #missing>0 then error('missing parsers: '..table.concat(missing,', ')) end; print('TREESITTER OK ('..#want..' parsers)')" +qa
```

- [ ] **Step 2: Run it to verify it fails**

Expected: an error, either because `nvim-treesitter.info` is not configured yet or because every parser is missing.

- [ ] **Step 3: Verify `gcc` resolves from inside Neovim**

This must pass before any parser install is attempted, otherwise compilation fails one parser at a time with confusing errors.

```powershell
nvim --headless -c "lua local cc = vim.fn.exepath('gcc'); if cc == '' then error('gcc not visible to Neovim; open a new terminal after running bootstrap.ps1') end; print('CC OK -> '..cc)" +qa
```

Expected: `CC OK -> C:\msys64\mingw64\bin\gcc.exe`.

- [ ] **Step 4: Create `lua/plugins/treesitter.lua`**

```lua
require('nvim-treesitter.configs').setup {
  -- Deliberately empty. Parsers are installed in small batches (see the
  -- implementation plan) to avoid a parallel-compile load spike on this
  -- machine, and auto_install picks up anything missed, one at a time.
  ensure_installed = {},
  auto_install = true,
  sync_install = false,

  highlight = { enable = true },
  indent = { enable = true },

  textobjects = {
    -- Selection is owned by mini.ai (see lua/plugins/editor.lua), which uses
    -- the queries this plugin ships. Enabling select here would fight it for
    -- af/if/ac/ic.
    select = { enable = false },

    move = {
      enable = true,
      set_jumps = true,
      goto_next_start = {
        [']f'] = '@function.outer',
        [']]'] = '@class.outer',
      },
      goto_previous_start = {
        ['[f'] = '@function.outer',
        ['[['] = '@class.outer',
      },
    },
  },
}
```

Note: `]c`/`[c` are intentionally absent — gitsigns claims them in Task 11.

- [ ] **Step 5: Add the require to `init.lua`**

Append after `require 'plugins.ui'`:

```lua
require 'plugins.treesitter'
```

- [ ] **Step 6: Install parsers in five small batches**

Run these one at a time, waiting for each to finish before starting the next. Do not combine them.

```powershell
nvim --headless -c "TSInstallSync lua vim vimdoc query" +qa
```

```powershell
nvim --headless -c "TSInstallSync javascript typescript tsx" +qa
```

```powershell
nvim --headless -c "TSInstallSync html css json jsonc" +qa
```

```powershell
nvim --headless -c "TSInstallSync python odin bash regex" +qa
```

```powershell
nvim --headless -c "TSInstallSync markdown markdown_inline gitcommit git_rebase diff toml yaml" +qa
```

`TSInstallSync` compiles serially within a batch, which is what keeps CPU load low. Each batch takes roughly a minute.

- [ ] **Step 7: Run the check to verify it passes**

Re-run the Step 1 command. Expected: `TREESITTER OK (22 parsers)`.

- [ ] **Step 8: Commit**

```powershell
git add init.lua lua/plugins/treesitter.lua
git commit -m "feat: add treesitter with staged parser install and motion textobjects"
```

---

## Task 7: Telescope picker

**Files:**
- Create: `lua/plugins/picker.lua`
- Modify: `init.lua` (add `require 'plugins.picker'`)

**Interfaces:**
- Consumes: `libfzf.dll` from Task 4; `rg` and `fd` from Task 1; which-key's `<leader>s` group from Task 5.
- Produces: `require('telescope.builtin')` usage patterns that Task 8's `LspAttach` keymaps reuse (`lsp_references`, `lsp_definitions`, `lsp_implementations`, `lsp_type_definitions`, `lsp_document_symbols`).

The fzf extension load is deliberately **not** wrapped in a silent `pcall` — per the Global Constraints, a failed native sorter must be loud.

- [ ] **Step 1: Write the failing check**

```powershell
nvim --headless -c "lua local t=require('telescope'); assert(t.extensions.fzf ~= nil, 'fzf extension NOT loaded - native sorter is missing'); assert(t.extensions['ui-select'] ~= nil, 'ui-select extension not loaded'); assert(vim.fn.executable('rg')==1, 'ripgrep missing'); assert(vim.fn.maparg('<leader>sg','n') ~= '' or vim.fn.maparg(' sg','n') ~= '', 'live grep keymap missing'); print('PICKER OK')" +qa
```

- [ ] **Step 2: Run it to verify it fails**

Expected: failure requiring `telescope` or on the `fzf` extension assertion.

- [ ] **Step 3: Create `lua/plugins/picker.lua`**

```lua
local telescope = require 'telescope'
local actions = require 'telescope.actions'
local themes = require 'telescope.themes'

telescope.setup {
  defaults = {
    path_display = { 'truncate' },
    mappings = {
      i = {
        ['<C-j>'] = actions.move_selection_next,
        ['<C-k>'] = actions.move_selection_previous,
        ['<C-q>'] = actions.send_to_qflist + actions.open_qflist,
      },
    },
  },
  extensions = {
    ['ui-select'] = { themes.get_dropdown() },
    fzf = {},
  },
}

-- The native sorter degrades silently if the DLL is missing, which is exactly
-- the failure this config exists to prevent. Report it loudly instead.
local fzf_ok, fzf_err = pcall(telescope.load_extension, 'fzf')
if not fzf_ok then
  vim.notify(
    'telescope-fzf-native failed to load; falling back to the slow Lua sorter.\n'
      .. tostring(fzf_err)
      .. '\nRebuild it with cmake: see lua/plugins/init.lua',
    vim.log.levels.ERROR
  )
end

telescope.load_extension 'ui-select'

local builtin = require 'telescope.builtin'
local map = vim.keymap.set

map('n', '<leader><leader>', builtin.buffers, { desc = 'Find existing buffers' })
map('n', '<leader>sf', builtin.find_files, { desc = 'Search files' })
map('n', '<leader>sg', builtin.live_grep, { desc = 'Search by grep' })
map('n', '<leader>sw', builtin.grep_string, { desc = 'Search current word' })
map('n', '<leader>sd', builtin.diagnostics, { desc = 'Search diagnostics' })
map('n', '<leader>sr', builtin.resume, { desc = 'Search resume' })
map('n', '<leader>sh', builtin.help_tags, { desc = 'Search help' })
map('n', '<leader>sk', builtin.keymaps, { desc = 'Search keymaps' })
map('n', '<leader>s.', builtin.oldfiles, { desc = 'Search recent files' })

map('n', '<leader>/', function()
  builtin.current_buffer_fuzzy_find(themes.get_dropdown { previewer = false })
end, { desc = 'Fuzzy search in current buffer' })

map('n', '<leader>sn', function()
  builtin.find_files { cwd = vim.fn.stdpath 'config' }
end, { desc = 'Search Neovim config' })
```

- [ ] **Step 4: Add the require to `init.lua`**

Append after `require 'plugins.treesitter'`:

```lua
require 'plugins.picker'
```

- [ ] **Step 5: Run the check to verify it passes**

Re-run the Step 1 command. Expected: `PICKER OK`.

- [ ] **Step 6: Confirm the native sorter is genuinely in use**

```powershell
nvim --headless -c "checkhealth telescope" -c "w! $env:TEMP\ts-health.txt" +qa
Get-Content "$env:TEMP\ts-health.txt" | Select-String -Pattern "fzf","rg","fd" -Context 1,1
```

Expected: the fzf section reports the native library as found. If it reports `not found`, return to Task 4 — do not proceed.

- [ ] **Step 7: Commit**

```powershell
git add init.lua lua/plugins/picker.lua
git commit -m "feat: add telescope with native fzf sorter and search keymaps"
```

---

## Task 8: LSP and Mason

**Files:**
- Create: `lua/plugins/completion.lua`
- Create: `lua/plugins/lsp.lua`
- Modify: `init.lua` (add both requires, completion first)

**Interfaces:**
- Consumes: `telescope.builtin` from Task 7; node and python from the machine baseline.
- Produces: `require('blink.cmp').get_lsp_capabilities()` (consumed within this task), the Mason-managed binaries `prettierd`, `stylua`, and `odinfmt` on Neovim's PATH (consumed by Task 10), and `LspAttach` keymaps.

Completion is created in this task rather than its own because `lsp.lua` calls into `blink.cmp` for capabilities at load time; splitting them would leave a non-working intermediate commit.

`mason-tool-installer` runs with `run_on_start = false` and is triggered manually in Step 7, satisfying the staging requirement.

- [ ] **Step 1: Write the failing check**

```powershell
nvim --headless -c "lua assert(package.loaded['blink.cmp'], 'blink.cmp not loaded'); local reg=require('mason-registry'); local want={'vtsls','eslint-lsp','html-lsp','css-lsp','json-lsp','emmet-language-server','basedpyright','ruff','ols','lua-language-server','prettierd','stylua'}; local missing={}; for _,p in ipairs(want) do local ok,pkg=pcall(reg.get_package,p); if not ok or not pkg:is_installed() then table.insert(missing,p) end end; if #missing>0 then error('mason missing: '..table.concat(missing,', ')) end; print('LSP OK')" +qa
```

- [ ] **Step 2: Run it to verify it fails**

Expected: failure on `blink.cmp not loaded`.

- [ ] **Step 3: Create `lua/plugins/completion.lua`**

```lua
require('luasnip').setup {}
require('luasnip.loaders.from_vscode').lazy_load()

require('blink.cmp').setup {
  keymap = { preset = 'default' }, -- <C-y> accepts, <C-n>/<C-p> cycle
  appearance = { nerd_font_variant = 'mono' },
  completion = {
    documentation = { auto_show = true, auto_show_delay_ms = 200 },
  },
  sources = {
    default = { 'lsp', 'path', 'snippets', 'buffer' },
  },
  snippets = { preset = 'luasnip' },
  signature = { enabled = true },
  -- Falls back to the Lua matcher with a warning if the prebuilt Rust binary
  -- is unavailable, rather than erroring out.
  fuzzy = { implementation = 'prefer_rust_with_warning' },
}
```

- [ ] **Step 4: Create `lua/plugins/lsp.lua`**

```lua
require('mason').setup()

-- Server name -> per-server settings. Names are lspconfig names; mason-lspconfig
-- translates them to Mason package names for installation.
local servers = {
  lua_ls = {
    settings = {
      Lua = {
        completion = { callSnippet = 'Replace' },
        diagnostics = { globals = { 'vim', 'MiniIcons' } },
      },
    },
  },

  vtsls = {
    settings = {
      typescript = {
        inlayHints = {
          parameterNames = { enabled = 'literals' },
          variableTypes = { enabled = true },
          functionLikeReturnTypes = { enabled = true },
        },
      },
    },
  },

  -- Diagnostics only. prettierd owns formatting for web filetypes; letting
  -- eslint fix on save too would mean two tools rewriting one buffer.
  eslint = {},

  html = {},
  cssls = {},
  jsonls = {},
  emmet_language_server = {},

  basedpyright = {
    settings = {
      basedpyright = {
        analysis = { typeCheckingMode = 'standard' },
      },
    },
  },

  -- ruff covers both linting and formatting for Python.
  ruff = {},

  ols = {},
}

require('mason-lspconfig').setup {
  ensure_installed = vim.tbl_keys(servers),
  -- Nothing turns on implicitly; the vim.lsp.enable call below is the
  -- single source of truth for what is active.
  automatic_enable = false,
}

require('mason-tool-installer').setup {
  ensure_installed = { 'prettierd', 'stylua' },
  -- Installed manually so it never runs concurrently with treesitter
  -- compilation. See the implementation plan, Task 8 Step 7.
  run_on_start = false,
}

-- Advertise blink.cmp's capabilities to every server.
vim.lsp.config('*', {
  capabilities = require('blink.cmp').get_lsp_capabilities(),
})

for name, config in pairs(servers) do
  vim.lsp.config(name, config)
end
vim.lsp.enable(vim.tbl_keys(servers))

vim.diagnostic.config {
  severity_sort = true,
  float = { source = 'if_many' },
  underline = { severity = vim.diagnostic.severity.ERROR },
  signs = vim.g.have_nerd_font and {
    text = {
      [vim.diagnostic.severity.ERROR] = '󰅚 ',
      [vim.diagnostic.severity.WARN] = '󰀪 ',
      [vim.diagnostic.severity.INFO] = '󰋽 ',
      [vim.diagnostic.severity.HINT] = '󰌶 ',
    },
  } or true,
  virtual_text = { source = 'if_many', spacing = 2 },
  virtual_lines = false, -- toggled by <leader>tl
}

vim.api.nvim_create_autocmd('LspAttach', {
  group = vim.api.nvim_create_augroup('user-lsp-attach', { clear = true }),
  callback = function(event)
    local builtin = require 'telescope.builtin'
    local function map(keys, fn, desc)
      vim.keymap.set('n', keys, fn, { buffer = event.buf, desc = 'LSP: ' .. desc })
    end

    -- grn (rename) and gra (code action) are Neovim 0.11+ built-in defaults
    -- and are intentionally left alone. These route the rest through
    -- telescope for a searchable picker.
    map('grd', builtin.lsp_definitions, 'Goto definition')
    map('grr', builtin.lsp_references, 'Goto references')
    map('gri', builtin.lsp_implementations, 'Goto implementation')
    map('grt', builtin.lsp_type_definitions, 'Goto type definition')
    map('gO', builtin.lsp_document_symbols, 'Document symbols')

    local client = vim.lsp.get_client_by_id(event.data.client_id)
    if client and client:supports_method 'textDocument/inlayHint' then
      map('<leader>th', function()
        vim.lsp.inlay_hint.enable(
          not vim.lsp.inlay_hint.is_enabled { bufnr = event.buf },
          { bufnr = event.buf }
        )
      end, 'Toggle inlay hints')
    end
  end,
})
```

- [ ] **Step 5: Add both requires to `init.lua`**

Append after `require 'plugins.picker'`, in this order:

```lua
require 'plugins.completion' -- must precede lsp: it supplies LSP capabilities
require 'plugins.lsp'
```

- [ ] **Step 6: Verify the config loads before installing anything**

```powershell
nvim --headless -c "lua assert(package.loaded['blink.cmp'], 'blink.cmp not loaded'); print('CONFIG LOADS OK')" +qa
```

Expected: `CONFIG LOADS OK` with no stack traces.

- [ ] **Step 7: Install Mason tools in two batches**

Run these one at a time. Do not run them concurrently with anything else.

```powershell
nvim --headless -c "MasonInstall lua-language-server stylua json-lsp html-lsp css-lsp" -c "sleep 90" +qa
```

```powershell
nvim --headless -c "MasonInstall vtsls eslint-lsp emmet-language-server prettierd" -c "sleep 120" +qa
```

```powershell
nvim --headless -c "MasonInstall basedpyright ruff ols" -c "sleep 120" +qa
```

The `sleep` gives Mason's async installers time to finish before Neovim exits. If a package is still installing when the process ends, re-run that batch — Mason is idempotent.

- [ ] **Step 8: Run the check to verify it passes**

Re-run the Step 1 command. Expected: `LSP OK`.

- [ ] **Step 9: Confirm `odinfmt` came with the `ols` package**

```powershell
Get-ChildItem "$env:LOCALAPPDATA\nvim-data\mason\bin" | ForEach-Object { $_.Name }
```

Expected: the listing includes both `ols` and `odinfmt` entries. Mason's `ols` package exposes both binaries, so `odinfmt` needs no separate install. If `odinfmt` is absent, add it to `mason-tool-installer`'s `ensure_installed` and re-run Step 7.

- [ ] **Step 10: Commit**

```powershell
git add init.lua lua/plugins/completion.lua lua/plugins/lsp.lua
git commit -m "feat: add LSP via mason with blink.cmp completion"
```

---

## Task 9: Odin project support

**Files:**
- Create: `lua/config/odin.lua`
- Modify: `init.lua` (add `require 'config.odin'`)

**Interfaces:**
- Consumes: `odin.exe` on PATH; the `ols` server enabled in Task 8.
- Produces: the `:OlsInit` user command. Task 14's Odin smoke test depends on it.

`ols` cannot resolve `import "core:fmt"` without an `ols.json` in the project root declaring collection paths. This presents as "the language server is broken" and is the single most common Odin LSP failure.

- [ ] **Step 1: Write the failing check**

```powershell
nvim --headless -c "lua local cmds=vim.api.nvim_get_commands({}); assert(cmds.OlsInit ~= nil, ':OlsInit command not defined'); print('ODIN OK')" +qa
```

- [ ] **Step 2: Run it to verify it fails**

Expected: `:OlsInit command not defined`.

- [ ] **Step 3: Create `lua/config/odin.lua`**

```lua
-- ols cannot resolve `core:` or `vendor:` imports without an ols.json in the
-- project root naming the collection paths. Writing it by hand is the most
-- common Odin LSP stumbling block, so generate it instead.

local function odin_root()
  local env = vim.env.ODIN_ROOT
  if env and env ~= '' then
    return env
  end

  local exe = vim.fn.exepath 'odin'
  if exe == '' then
    return nil
  end
  -- The Odin distribution keeps core/ and vendor/ beside the compiler.
  return vim.fn.fnamemodify(exe, ':h')
end

vim.api.nvim_create_user_command('OlsInit', function()
  local root = odin_root()
  if not root then
    vim.notify(
      'OlsInit: could not locate the Odin installation. `odin` is not on PATH and ODIN_ROOT is unset.',
      vim.log.levels.ERROR
    )
    return
  end

  root = root:gsub('\\', '/')

  for _, dir in ipairs { 'core', 'vendor' } do
    if not vim.uv.fs_stat(root .. '/' .. dir) then
      vim.notify(
        ('OlsInit: %s/%s does not exist. Is %s really the Odin root?'):format(root, dir, root),
        vim.log.levels.ERROR
      )
      return
    end
  end

  local target = vim.fn.getcwd():gsub('\\', '/') .. '/ols.json'
  if vim.uv.fs_stat(target) then
    vim.notify('OlsInit: ' .. target .. ' already exists; leaving it alone.', vim.log.levels.WARN)
    return
  end

  local config = {
    ['$schema'] = 'https://raw.githubusercontent.com/DanielGavin/ols/master/misc/ols.schema.json',
    collections = {
      { name = 'core', path = root .. '/core' },
      { name = 'vendor', path = root .. '/vendor' },
    },
    enable_document_symbols = true,
    enable_hover = true,
    enable_snippets = true,
    enable_format = true,
  }

  local ok, err = pcall(function()
    vim.fn.writefile({ vim.json.encode(config) }, target)
  end)
  if not ok then
    vim.notify('OlsInit: failed to write ols.json: ' .. tostring(err), vim.log.levels.ERROR)
    return
  end

  vim.notify(('OlsInit: wrote %s (odin root: %s)'):format(target, root), vim.log.levels.INFO)
end, { desc = 'Write an ols.json for the current Odin project' })
```

- [ ] **Step 4: Add the require to `init.lua`**

Append after `require 'config.autocmds'` (it belongs with the other `config.*` modules):

```lua
require 'config.odin'
```

- [ ] **Step 5: Run the check to verify it passes**

Re-run the Step 1 command. Expected: `ODIN OK`.

- [ ] **Step 6: Verify it writes a usable file**

```powershell
$tmp = "$env:TEMP\odin-olsinit-test"
New-Item -ItemType Directory -Force -Path $tmp | Out-Null
Set-Location $tmp
nvim --headless -c "OlsInit" +qa
Get-Content "$tmp\ols.json"
Set-Location $env:LOCALAPPDATA\nvim
Remove-Item -Recurse -Force $tmp
```

Expected: JSON containing `core` and `vendor` collections pointing at `C:/Users/User/odin/core` and `C:/Users/User/odin/vendor`.

- [ ] **Step 7: Commit**

```powershell
git add init.lua lua/config/odin.lua
git commit -m "feat: add :OlsInit to generate ols.json for Odin projects"
```

---

## Task 10: Formatting

**Files:**
- Create: `lua/plugins/format.lua`
- Modify: `init.lua` (add `require 'plugins.format'`)

**Interfaces:**
- Consumes: `prettierd`, `stylua`, `ruff`, and `odinfmt` installed by Task 8.
- Produces: the `:FormatToggle` command and the `<leader>f` keymap.

- [ ] **Step 1: Confirm `odinfmt`'s stdin flag before writing the config**

```powershell
& "$env:LOCALAPPDATA\nvim-data\mason\bin\odinfmt.cmd" --help
```

Expected: usage text listing a stdin flag. This plan assumes `-stdin`. If the binary reports a different flag, use the reported one in Step 4's `formatters.odinfmt.args` and note the change in the commit message.

- [ ] **Step 2: Write the failing check**

```powershell
nvim --headless -c "lua local cmds=vim.api.nvim_get_commands({}); assert(cmds.FormatToggle ~= nil, ':FormatToggle missing'); local c=require('conform'); local ft=c.list_all_formatters(); assert(package.loaded['conform'], 'conform not loaded'); local by=require('conform').formatters_by_ft; assert(by.python and by.odin and by.typescript and by.lua, 'formatters_by_ft incomplete'); print('FORMAT OK')" +qa
```

- [ ] **Step 3: Run it to verify it fails**

Expected: `:FormatToggle missing`.

- [ ] **Step 4: Create `lua/plugins/format.lua`**

```lua
local web = { 'prettierd', 'prettier', stop_after_first = true }

require('conform').setup {
  notify_on_error = true,

  format_on_save = function(bufnr)
    if vim.g.disable_autoformat or vim.b[bufnr].disable_autoformat then
      return nil
    end
    return { timeout_ms = 1000, lsp_format = 'fallback' }
  end,

  formatters = {
    -- Ships with Mason's `ols` package.
    odinfmt = {
      command = 'odinfmt',
      args = { '-stdin' },
      stdin = true,
    },
  },

  formatters_by_ft = {
    lua = { 'stylua' },
    python = { 'ruff_format' },
    odin = { 'odinfmt' },

    javascript = web,
    javascriptreact = web,
    typescript = web,
    typescriptreact = web,
    html = web,
    css = web,
    scss = web,
    json = web,
    jsonc = web,
    yaml = web,
    markdown = web,
  },
}

vim.api.nvim_create_user_command('FormatToggle', function(args)
  if args.bang then
    vim.b.disable_autoformat = not vim.b.disable_autoformat
    vim.notify(
      'Format on save ' .. (vim.b.disable_autoformat and 'disabled' or 'enabled') .. ' for this buffer'
    )
  else
    vim.g.disable_autoformat = not vim.g.disable_autoformat
    vim.notify('Format on save ' .. (vim.g.disable_autoformat and 'disabled' or 'enabled') .. ' globally')
  end
end, {
  desc = 'Toggle format-on-save (! for current buffer only)',
  bang = true,
})

vim.keymap.set({ 'n', 'v' }, '<leader>f', function()
  require('conform').format { async = true, lsp_format = 'fallback' }
end, { desc = 'Format buffer' })
```

- [ ] **Step 5: Add the require to `init.lua`**

Append after `require 'plugins.lsp'`:

```lua
require 'plugins.format'
```

- [ ] **Step 6: Run the check to verify it passes**

Re-run the Step 2 command. Expected: `FORMAT OK`.

- [ ] **Step 7: Verify formatting actually rewrites a buffer**

```powershell
$f = "$env:TEMP\fmt-test.lua"
Set-Content -Path $f -Encoding utf8 -Value "local   x={a=1,b=2}"
nvim --headless $f -c "lua require('conform').format({ timeout_ms = 5000 })" -c "w" +qa
Get-Content $f
Remove-Item $f
```

Expected: output is reformatted by stylua, e.g. `local x = { a = 1, b = 2 }`.

- [ ] **Step 8: Commit**

```powershell
git add init.lua lua/plugins/format.lua
git commit -m "feat: add conform with format-on-save and FormatToggle"
```

---

## Task 11: Git workflow

**Files:**
- Create: `lua/plugins/git.lua`
- Modify: `init.lua` (add `require 'plugins.git'`)

**Interfaces:**
- Consumes: `lazygit` on PATH from Task 1; plenary from Task 3; which-key's `<leader>h` and `<leader>g` groups from Task 5.
- Produces: `]c`/`[c` hunk navigation, which Task 6 deliberately left unclaimed.

Newer gitsigns releases removed `undo_stage_hunk` in favour of `stage_hunk` toggling staged state. The `<leader>hu` mapping below handles both API shapes rather than assuming one.

- [ ] **Step 1: Write the failing check**

```powershell
nvim --headless -c "lua assert(package.loaded['gitsigns'], 'gitsigns not loaded'); assert(package.loaded['diffview'], 'diffview not loaded'); assert(vim.fn.executable('lazygit')==1, 'lazygit binary missing'); local cmds=vim.api.nvim_get_commands({}); assert(cmds.DiffviewOpen ~= nil, ':DiffviewOpen missing'); assert(cmds.LazyGit ~= nil, ':LazyGit missing'); print('GIT OK')" +qa
```

- [ ] **Step 2: Run it to verify it fails**

Expected: `gitsigns not loaded`.

- [ ] **Step 3: Create `lua/plugins/git.lua`**

```lua
require('gitsigns').setup {
  signs = {
    add = { text = '+' },
    change = { text = '~' },
    delete = { text = '_' },
    topdelete = { text = '‾' },
    changedelete = { text = '~' },
  },

  on_attach = function(bufnr)
    local gs = require 'gitsigns'
    local function map(mode, lhs, rhs, desc)
      vim.keymap.set(mode, lhs, rhs, { buffer = bufnr, desc = 'Git: ' .. desc })
    end

    map('n', ']c', function()
      if vim.wo.diff then
        vim.cmd.normal { ']c', bang = true }
      else
        gs.nav_hunk 'next'
      end
    end, 'Next hunk')

    map('n', '[c', function()
      if vim.wo.diff then
        vim.cmd.normal { '[c', bang = true }
      else
        gs.nav_hunk 'prev'
      end
    end, 'Previous hunk')

    map('n', '<leader>hs', gs.stage_hunk, 'Stage hunk')
    map('n', '<leader>hr', gs.reset_hunk, 'Reset hunk')

    map('v', '<leader>hs', function()
      gs.stage_hunk { vim.fn.line '.', vim.fn.line 'v' }
    end, 'Stage selection')

    map('v', '<leader>hr', function()
      gs.reset_hunk { vim.fn.line '.', vim.fn.line 'v' }
    end, 'Reset selection')

    map('n', '<leader>hS', gs.stage_buffer, 'Stage buffer')

    -- gitsigns removed undo_stage_hunk in later releases; there, stage_hunk
    -- toggles the staged state instead. Support both.
    map('n', '<leader>hu', function()
      if gs.undo_stage_hunk then
        gs.undo_stage_hunk()
      else
        gs.stage_hunk()
      end
    end, 'Undo stage hunk')

    map('n', '<leader>hp', gs.preview_hunk, 'Preview hunk')

    map('n', '<leader>hb', function()
      gs.blame_line { full = true }
    end, 'Blame line')

    map('n', '<leader>tb', gs.toggle_current_line_blame, 'Toggle inline blame')
  end,
}

require('diffview').setup { enhanced_diff_hl = true }

local map = vim.keymap.set
map('n', '<leader>gd', '<cmd>DiffviewOpen<CR>', { desc = 'Diff working tree' })
map('n', '<leader>gh', '<cmd>DiffviewFileHistory %<CR>', { desc = 'File history' })
map('n', '<leader>gH', '<cmd>DiffviewFileHistory<CR>', { desc = 'Repo history' })
map('n', '<leader>gq', '<cmd>DiffviewClose<CR>', { desc = 'Close diff view' })

vim.g.lazygit_floating_window_scaling_factor = 0.95
vim.g.lazygit_use_neovim_remote = 0 -- neovim-remote is not installed on Windows
map('n', '<leader>gg', '<cmd>LazyGit<CR>', { desc = 'Lazygit' })
```

- [ ] **Step 4: Add the require to `init.lua`**

Append after `require 'plugins.format'`:

```lua
require 'plugins.git'
```

- [ ] **Step 5: Run the check to verify it passes**

Re-run the Step 1 command. Expected: `GIT OK`.

- [ ] **Step 6: Verify hunk keymaps attach in a real repository**

The config repo itself is a git repo, so use it.

```powershell
Set-Location $env:LOCALAPPDATA\nvim
Add-Content -Path .\lua\config\options.lua -Value "-- scratch line for gitsigns attach test"
nvim --headless .\lua\config\options.lua -c "sleep 2" -c "lua local m = vim.fn.maparg(']c','n',false,true); assert(m and m.buffer == 1, 'gitsigns did not attach buffer-local ]c'); print('GITSIGNS ATTACH OK')" +qa
git checkout -- .\lua\config\options.lua
```

Expected: `GITSIGNS ATTACH OK`.

- [ ] **Step 7: Commit**

```powershell
git add init.lua lua/plugins/git.lua
git commit -m "feat: add git layer with gitsigns, diffview and lazygit"
```

---

## Task 12: Editing layer

**Files:**
- Create: `lua/plugins/editor.lua`
- Modify: `init.lua` (add `require 'plugins.editor'`)

**Interfaces:**
- Consumes: treesitter textobject queries from Task 6; `MiniIcons` mock from Task 5; nui from Task 3.
- Produces: the final keymap surface. No later task depends on it.

Per the Keymap Collision Resolutions: flash owns `s`, mini.surround moves to `gs`, and mini.ai owns all textobject selection using treesitter specs.

- [ ] **Step 1: Write the failing check**

```powershell
nvim --headless -c "lua assert(package.loaded['flash'], 'flash not loaded'); assert(package.loaded['mini.ai'], 'mini.ai not loaded'); assert(package.loaded['mini.surround'], 'mini.surround not loaded'); local cmds=vim.api.nvim_get_commands({}); assert(cmds.Neotree ~= nil, ':Neotree missing'); assert(vim.fn.maparg('s','n') ~= '', 'flash s not mapped'); assert(vim.fn.maparg('gsa','n') ~= '', 'mini.surround gsa not mapped'); assert(vim.fn.maparg('sa','n') == '', 'mini.surround still owns sa - collision with flash'); print('EDITOR OK')" +qa
```

- [ ] **Step 2: Run it to verify it fails**

Expected: `flash not loaded`.

- [ ] **Step 3: Create `lua/plugins/editor.lua`**

```lua
local ai = require 'mini.ai'

-- mini.ai owns every textobject. nvim-treesitter-textobjects' select module is
-- disabled (see lua/plugins/treesitter.lua) so the two do not fight over
-- af/if/ac/ic; mini.ai reuses that plugin's queries via gen_spec.treesitter.
ai.setup {
  n_lines = 500,
  custom_textobjects = {
    f = ai.gen_spec.treesitter { a = '@function.outer', i = '@function.inner' },
    c = ai.gen_spec.treesitter { a = '@class.outer', i = '@class.inner' },
    a = ai.gen_spec.treesitter { a = '@parameter.outer', i = '@parameter.inner' },
  },
}

-- flash claims `s`, which mini.surround uses by default. Surround moves to the
-- conventional `gs` prefix: gsaiw" adds quotes around a word.
require('mini.surround').setup {
  mappings = {
    add = 'gsa',
    delete = 'gsd',
    find = 'gsf',
    find_left = 'gsF',
    highlight = 'gsh',
    replace = 'gsr',
    update_n_lines = 'gsn',
    suffix_last = 'l',
    suffix_next = 'n',
  },
}

local flash = require 'flash'
flash.setup {}

vim.keymap.set({ 'n', 'x', 'o' }, 's', function()
  flash.jump()
end, { desc = 'Flash jump' })

vim.keymap.set({ 'n', 'x', 'o' }, 'S', function()
  flash.treesitter()
end, { desc = 'Flash treesitter select' })

vim.keymap.set('o', 'r', function()
  flash.remote()
end, { desc = 'Flash remote' })

vim.keymap.set({ 'o', 'x' }, 'R', function()
  flash.treesitter_search()
end, { desc = 'Flash treesitter search' })

require('neo-tree').setup {
  close_if_last_window = true,
  filesystem = {
    follow_current_file = { enabled = true },
    use_libuv_file_watcher = true,
    filtered_items = {
      visible = true,
      hide_dotfiles = false,
      hide_gitignored = true,
    },
  },
}

vim.keymap.set('n', '<leader>e', '<cmd>Neotree toggle reveal<CR>', { desc = 'File explorer' })
```

- [ ] **Step 4: Add the require to `init.lua`**

Append after `require 'plugins.git'`:

```lua
require 'plugins.editor'
```

- [ ] **Step 5: Run the check to verify it passes**

Re-run the Step 1 command. Expected: `EDITOR OK`.

- [ ] **Step 6: Verify the final `init.lua` load order**

Read `init.lua` and confirm it reads exactly:

```lua
vim.g.mapleader = ' '
vim.g.maplocalleader = '\\'
vim.g.have_nerd_font = true

require 'config.options'
require 'config.keymaps'
require 'config.autocmds'
require 'config.odin'

require 'plugins'

require 'plugins.ui'
require 'plugins.treesitter'
require 'plugins.picker'
require 'plugins.completion'
require 'plugins.lsp'
require 'plugins.format'
require 'plugins.git'
require 'plugins.editor'
```

- [ ] **Step 7: Commit**

```powershell
git add init.lua lua/plugins/editor.lua
git commit -m "feat: add editing layer with flash, mini.ai, mini.surround and neo-tree"
```

---

## Task 13: Documentation

**Files:**
- Create: `README.md`

**Interfaces:**
- Consumes: the finished config.
- Produces: the reference the user reads at handoff.

- [ ] **Step 1: Create `README.md`**

```markdown
# Neovim configuration

Modular configuration derived from kickstart.nvim, targeting Neovim 0.12+ on
Windows. Supports TypeScript/JavaScript, Python, Odin, and Lua.

## Setup on a new machine

```powershell
git clone <this-repo> $env:LOCALAPPDATA\nvim
powershell -ExecutionPolicy Bypass -File $env:LOCALAPPDATA\nvim\scripts\bootstrap.ps1
```

Open a new terminal, then run `nvim`. Plugins install on first launch.

## Terminal font

The bootstrap script installs JetBrainsMono Nerd Font, but Neovim cannot select
it. Set it in your terminal or icons render as boxes:

- **Windows Terminal:** Settings → your profile → Appearance → Font face →
  `JetBrainsMono Nerd Font`.

## Layout

| Path | Responsibility |
|---|---|
| `init.lua` | Leader keys and module load order |
| `lua/config/options.lua` | Editor options |
| `lua/config/keymaps.lua` | Non-plugin keymaps |
| `lua/config/autocmds.lua` | Autocommands |
| `lua/config/odin.lua` | `:OlsInit` |
| `lua/plugins/init.lua` | The only place plugins are declared |
| `lua/plugins/*.lua` | Configuration for installed plugins |

## Keymaps

Leader is `<Space>`.

### Search

| Key | Action |
|---|---|
| `<leader><leader>` | Buffers |
| `<leader>sf` / `<leader>sg` | Files / live grep |
| `<leader>sw` | Grep word under cursor |
| `<leader>/` | Fuzzy find in buffer |
| `<leader>sd` / `<leader>sr` | Diagnostics / resume |
| `<leader>sh` / `<leader>sk` | Help / keymaps |
| `<leader>s.` | Recent files |
| `<leader>sn` | Search this config |
| `<leader>e` | File explorer |

### LSP

`grd` definition, `grr` references, `grn` rename, `gra` code action,
`gri` implementation, `grt` type definition, `gO` document symbols.

`<leader>th` toggle inlay hints, `<leader>tl` toggle full-width diagnostics,
`<leader>q` diagnostic loclist, `<leader>f` format buffer.

### Git

| Key | Action |
|---|---|
| `]c` / `[c` | Next / previous hunk |
| `<leader>hs` / `<leader>hr` | Stage / reset hunk |
| `<leader>hS` / `<leader>hu` | Stage buffer / undo stage |
| `<leader>hp` / `<leader>hb` | Preview hunk / blame line |
| `<leader>tb` | Toggle inline blame |
| `<leader>gd` / `<leader>gh` | Diff view / file history |
| `<leader>gg` | Lazygit |

### Motion and text objects

`s` flash jump, `S` flash treesitter, `r` flash remote (operator-pending).

`af`/`if` function, `ac`/`ic` class, `aa`/`ia` argument.
`]f`/`[f` next/previous function, `]]`/`[[` next/previous class.

Surround uses the `gs` prefix because flash owns `s`: `gsaiw"` surrounds a word
with quotes, `gsd"` deletes them, `gsr"'` replaces them.

## Odin

Run `:OlsInit` once in a project root to generate `ols.json`. Without it,
`ols` cannot resolve `core:` or `vendor:` imports.

## Maintenance

- Update plugins: `:lua vim.pack.update()`
- Manage LSP servers and tools: `:Mason`
- Diagnose problems: `:checkhealth`
- Disable format-on-save: `:FormatToggle` (add `!` for buffer-only)

There is no lockfile — `vim.pack` does not provide one. If a plugin update
breaks something, `git log` this repo, pin the offending plugin with a
`version` field in `lua/plugins/init.lua`, and re-run `:lua vim.pack.update()`.
```

- [ ] **Step 2: Commit**

```powershell
git add README.md
git commit -m "docs: add README with setup, keymaps and maintenance"
```

---

## Task 14: Full verification

**Files:**
- Create: `scripts/verify.ps1`

**Interfaces:**
- Consumes: everything.
- Produces: the evidence reported to the user. Spec section 13 requires actual command output, not inference.

- [ ] **Step 1: Create `scripts/verify.ps1`**

```powershell
# Verification harness. Every check prints OK or FAIL with real output.
# Referenced by the design spec, section 13.

$results = @()

function Check($name, $scriptblock) {
    try {
        $out = & $scriptblock 2>&1 | Out-String
        if ($LASTEXITCODE -eq 0 -or $null -eq $LASTEXITCODE) {
            $script:results += [pscustomobject]@{ Check = $name; Result = 'OK'; Detail = $out.Trim() }
        } else {
            $script:results += [pscustomobject]@{ Check = $name; Result = 'FAIL'; Detail = $out.Trim() }
        }
    } catch {
        $script:results += [pscustomobject]@{ Check = $name; Result = 'FAIL'; Detail = $_.Exception.Message }
    }
}

Check 'external tools' {
    foreach ($c in @('rg','fd','lazygit','make','gcc','cmake','node','python','odin')) {
        $s = (Get-Command $c -ErrorAction SilentlyContinue).Source
        if ($s) { "OK   $c -> $s" } else { "FAIL $c missing" }
    }
}

Check 'libfzf.dll' {
    $dll = Get-ChildItem "$env:LOCALAPPDATA\nvim-data\site\pack\core\opt\telescope-fzf-native.nvim" -Recurse -Filter 'libfzf.dll' -ErrorAction SilentlyContinue
    if ($dll) { "OK   $($dll.FullName)" } else { throw 'libfzf.dll not built' }
}

Check 'fzf extension loaded' {
    nvim --headless -c "lua assert(require('telescope').extensions.fzf, 'fzf extension not loaded'); print('native sorter loaded')" +qa
}

Check 'treesitter parsers' {
    nvim --headless -c "lua local p = require('nvim-treesitter.info').installed_parsers(); table.sort(p); print(#p .. ' parsers: ' .. table.concat(p, ', '))" +qa
}

Check 'mason packages' {
    nvim --headless -c "lua local r=require('mason-registry'); local n={}; for _,p in ipairs(r.get_installed_packages()) do n[#n+1]=p.name end; table.sort(n); print(#n .. ' packages: ' .. table.concat(n, ', '))" +qa
}

Check 'startup time' {
    $log = "$env:TEMP\nvim-startuptime.txt"
    if (Test-Path $log) { Remove-Item $log }
    nvim --headless --startuptime $log +qa | Out-Null
    Get-Content $log | Select-Object -Last 1
}

Write-Host ''
$results | ForEach-Object {
    Write-Host ("[{0}] {1}" -f $_.Result, $_.Check)
    if ($_.Detail) { $_.Detail -split "`n" | ForEach-Object { Write-Host "       $_" } }
}
Write-Host ''
$failed = ($results | Where-Object { $_.Result -eq 'FAIL' }).Count
Write-Host ("{0} checks, {1} failed" -f $results.Count, $failed)
```

- [ ] **Step 2: Run the verification harness**

```powershell
Set-Location $env:LOCALAPPDATA\nvim
powershell -ExecutionPolicy Bypass -File .\scripts\verify.ps1
```

Expected: zero failures. Record the startup time figure — the spec commits to reporting it.

- [ ] **Step 3: Run `:checkhealth` and inspect it**

```powershell
nvim --headless -c "checkhealth" -c "w! $env:TEMP\health.txt" +qa
Select-String -Path "$env:TEMP\health.txt" -Pattern "ERROR" -Context 0,3
```

Expected: no `ERROR` lines. Warnings about optional providers (perl, ruby, node providers) are acceptable and should be reported as such rather than fixed.

- [ ] **Step 4: TypeScript smoke test**

```powershell
$d = "$env:TEMP\smoke-ts"; New-Item -ItemType Directory -Force $d | Out-Null
Set-Content "$d\main.ts" -Encoding utf8 -Value "const   x:number=1;export function f(){return x}"
nvim --headless "$d\main.ts" -c "sleep 8" -c "lua local c=vim.lsp.get_clients({bufnr=0}); local n={}; for _,v in ipairs(c) do n[#n+1]=v.name end; assert(#c>0, 'no LSP attached to main.ts'); print('clients: '..table.concat(n,', '))" -c "w" +qa
Get-Content "$d\main.ts"
Remove-Item -Recurse -Force $d
```

Expected: clients include `vtsls`, and the written file is reformatted by prettierd.

- [ ] **Step 5: Python smoke test**

```powershell
$d = "$env:TEMP\smoke-py"; New-Item -ItemType Directory -Force $d | Out-Null
Set-Content "$d\main.py" -Encoding utf8 -Value "import os`ndef  f( a,b ):`n    return a+b"
nvim --headless "$d\main.py" -c "sleep 8" -c "lua local c=vim.lsp.get_clients({bufnr=0}); local n={}; for _,v in ipairs(c) do n[#n+1]=v.name end; assert(#c>0, 'no LSP attached to main.py'); print('clients: '..table.concat(n,', '))" -c "w" +qa
Get-Content "$d\main.py"
Remove-Item -Recurse -Force $d
```

Expected: clients include `basedpyright` and `ruff`, and the file is reformatted.

- [ ] **Step 6: Odin smoke test**

```powershell
$d = "$env:TEMP\smoke-odin"; New-Item -ItemType Directory -Force $d | Out-Null
Set-Content "$d\main.odin" -Encoding utf8 -Value "package main`nimport `"core:fmt`"`nmain :: proc() {`n fmt.println(`"hi`")`n}"
Set-Location $d
nvim --headless -c "OlsInit" +qa
Get-Content "$d\ols.json"
nvim --headless "$d\main.odin" -c "sleep 10" -c "lua local c=vim.lsp.get_clients({bufnr=0}); local n={}; for _,v in ipairs(c) do n[#n+1]=v.name end; assert(#c>0, 'ols did not attach'); print('clients: '..table.concat(n,', ')); local d=vim.diagnostic.get(0); print('diagnostics: '..#d); for _,x in ipairs(d) do print('  '..x.message) end" +qa
Set-Location $env:LOCALAPPDATA\nvim
Remove-Item -Recurse -Force $d
```

Expected: `ols` attaches and reports **no** unresolved-import diagnostic for `core:fmt`. An unresolved import means `ols.json` is wrong — revisit Task 9.

- [ ] **Step 7: Decide on lazy-loading based on the measured startup time**

Spec section 6 makes deferring neo-tree and diffview contingent on measurement, not preemptive. Using the figure from Step 2:

- Under 250 ms: do nothing. Record the number and move on.
- Over 250 ms: identify the slowest entries in `$env:TEMP\nvim-startuptime.txt`, then defer neo-tree and diffview by moving their `vim.pack.add` entries into a `vim.api.nvim_create_user_command` wrapper or a `CmdUndefined` autocmd. Re-measure and record both figures.

Report the decision and the numbers either way.

- [ ] **Step 8: Commit**

```powershell
git add scripts/verify.ps1
git commit -m "test: add verification harness for tooling, LSP and startup"
```

---

## Self-Review

**Spec coverage:**

| Spec section | Covered by |
|---|---|
| 2 Machine baseline | Task 1 (installs the gaps) |
| 3 Approach / modularization | File Structure table; Tasks 2–12 |
| 4 vim.pack, no lockfile | Task 3; README maintenance section (Task 13) |
| 5 File layout | File Structure table; Task 12 Step 6 verifies final load order |
| 6 Plugin manifest (26) | Task 3 Steps 3, 7 |
| 6 mini.icons mock | Task 5 |
| 6 Startup measurement, contingent deferral | Task 14 Steps 2, 7 |
| 7 Servers and tools | Task 8 |
| 7 eslint diagnostics-only | Task 8 (`eslint = {}`, comment); Task 10 (prettierd owns web) |
| 7 conform format_on_save, FormatToggle | Task 10 |
| 7 Diagnostics virtual_text + toggle | Task 2 (`<leader>tl`); Task 8 (`vim.diagnostic.config`) |
| 7 Odin ols.json / :OlsInit | Task 9 |
| 8 fzf-native cmake + PackChanged | Task 4 |
| 8 gcc on PATH, verified in nvim | Task 1 Step 3; Task 6 Step 3 |
| 8 make installed, unzip not | Task 1 (`GnuWin32.Make` present, no unzip entry) |
| 8 Nerd Font, terminal caveat | Task 1 Step 6; Task 13 README |
| 9 Keymaps | Tasks 2, 7, 8, 11, 12; README |
| 10 Editor options incl. winborder | Task 2 |
| 11 Bootstrap order, staging | Task 1, Task 6 Step 6, Task 8 Step 7 |
| 12 Failure modes | Task 4 (silent fzf), Task 6 Step 3 (gcc), Task 9 (ols), Task 7 Step 3 (loud notify) |
| 13 Verification criteria (all 7) | Task 14 Steps 2–7 |
| 15 Rollback | Task 13 README |

No gaps.

**Placeholder scan:** No `TBD`, `TODO`, "implement later", or "similar to Task N" instances. Every code step contains complete, runnable content. Two steps contain conditional branches (Task 10 Step 1 on `odinfmt`'s flag; Task 14 Step 7 on startup time) — both state the exact decision rule and the action for each branch, rather than deferring the decision.

**Type consistency:**

- Augroup `user-pack-build` is created in Task 3 Step 3 and reused in Task 4 Step 3 — Task 4 replaces the creation line rather than duplicating it.
- `vim.g.have_nerd_font` is set in Task 2 and consumed in Task 5 (`mini.statusline`, which-key icons) and Task 8 (diagnostic signs).
- `MiniIcons` global set in Task 5, referenced in Task 8's `lua_ls` diagnostics globals and consumed by neo-tree in Task 12.
- `vim.g.disable_autoformat` / `vim.b.disable_autoformat` written by `:FormatToggle` and read by `format_on_save`, both in Task 10.
- `require('blink.cmp').get_lsp_capabilities()` defined by Task 8's completion module and consumed in the same task's lsp module; init.lua order enforces this (Task 8 Step 5, Task 12 Step 6).
- `telescope.builtin` functions used in Task 7 and reused by name in Task 8's `LspAttach` block: `lsp_definitions`, `lsp_references`, `lsp_implementations`, `lsp_type_definitions`, `lsp_document_symbols`.
- Keymap ownership is disjoint across tasks: `]c`/`[c` only in Task 11; `]f`/`[f`/`]]`/`[[` only in Task 6; `s`/`S`/`r`/`R` only in Task 12; `gs*` only in Task 12; `<leader>t*` split between Task 2 (`tl`), Task 8 (`th`), Task 11 (`tb`) with no overlap.
