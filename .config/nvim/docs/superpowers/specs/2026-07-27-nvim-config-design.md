# Neovim Configuration Design

**Date:** 2026-07-27
**Status:** Approved, pending implementation plan
**Config root:** `%LOCALAPPDATA%\nvim` (`C:\Users\User\AppData\Local\nvim`)

## 1. Goal

Build a productive Neovim configuration from nothing, using `kickstart.nvim` as the
starting point. The user is a fluent Vim user who wants power tooling rather than
training wheels, working in TypeScript/JavaScript, Python, and Odin.

## 2. Machine baseline

Verified on 2026-07-27:

| Item | Finding |
|---|---|
| Existing config | None. `%LOCALAPPDATA%\nvim` did not exist |
| Neovim | v0.12.4, LuaJIT 2.1 |
| `vim.pack` / `vim.lsp.config` / `vim.lsp.completion` | All present |
| git / node / python | 2.52.0 / v24.12.0 / 3.14.4 |
| C compiler | `C:\msys64\mingw64\bin\gcc.exe` |
| cmake | `C:\Program Files\CMake\bin\cmake.exe` |
| make | Absent. Only `C:\msys64\mingw64\bin\mingw32-make.exe` |
| ripgrep / fd / unzip | Absent |
| Nerd Font | None. Only stock Cascadia Code/Mono |
| Odin | `C:\Users\User\odin\odin.exe`. No `ols`, no `odinfmt` |
| Package manager | `winget` |

Two findings drove the design:

**Upstream kickstart is already 0.12-native.** Master uses `vim.pack`, `blink.cmp`,
and `vim.lsp.config()`/`vim.lsp.enable()`. No LSP modernization work is required.

**Upstream kickstart would silently disable native fzf on this machine.** It gates
the sorter on `vim.fn.executable 'make' == 1`, which is false here. Telescope falls
back to the pure-Lua sorter without an error. See section 8.

## 3. Approach

Keep every proven kickstart decision, but split the single-file config into focused
modules. Rationale: this config adds three language toolchains and a three-layer git
workflow on top of kickstart's baseline. In a single ~1000-line file those additions
become hard to navigate and hard to edit safely. Module boundaries mean "what am I
running" and "how is X configured" each have one obvious answer.

The cost is that upstream kickstart can no longer be `git pull`ed; improvements get
cherry-picked instead. Accepted, because this is a long-lived personal config rather
than a tracking fork.

Rejected alternatives: staying on upstream single-file (does not absorb the additions
cleanly), and a lean hand-rolled 0.12-native config (gives up Mason auto-install,
which is the most tedious part of Windows tooling).

## 4. Plugin manager

`vim.pack`, Neovim's built-in manager, matching upstream kickstart.

Accepted trade-offs: it is marked experimental in 0.12 and has no lazy-loading.

**Correction to an earlier assumption in this spec: `vim.pack` in 0.12.4 does write a
lockfile.** It generates `nvim-pack-lock.json` in the config root, recording the exact
`rev` and resolved `version` range for every plugin. This is committed to the repo, so
installs are reproducible and a bad update is rolled back by restoring the lockfile
rather than by hand-pinning versions. The "no lockfile" risk originally listed in
section 12 does not apply.

The entire plugin manifest still lives in one file, so migrating to `lazy.nvim` later
would remain a single-file change.

## 5. File layout

```
%LOCALAPPDATA%\nvim\
├── init.lua                 -- leader keys, then requires the modules below
├── lua/
│   ├── config/
│   │   ├── options.lua      -- vim.o settings
│   │   ├── keymaps.lua      -- editor keymaps not owned by a plugin
│   │   └── autocmds.lua     -- yank highlight, filetype tweaks
│   └── plugins/
│       ├── init.lua         -- the vim.pack.add() manifest + build hooks
│       ├── ui.lua           -- gruvbox, mini.statusline, which-key, todo-comments
│       ├── picker.lua       -- telescope, fzf-native, ui-select
│       ├── treesitter.lua   -- parsers, highlight/indent, textobjects
│       ├── lsp.lua          -- mason, vim.lsp.config per server, LspAttach keymaps
│       ├── completion.lua   -- blink.cmp + LuaSnip
│       ├── format.lua       -- conform, format-on-save
│       ├── git.lua          -- gitsigns, diffview, lazygit
│       └── editor.lua       -- flash, neo-tree, mini.surround, mini.ai
└── docs/superpowers/specs/  -- this document
```

**Invariant:** `lua/plugins/init.lua` is the only file that declares plugins. Every
other module configures plugins that are already installed.

Leader is `<Space>`. Local leader is `\`.

## 6. Plugin manifest

| Plugin | Purpose |
|---|---|
| `nvim-mini/mini.nvim` | `mini.ai`, `mini.surround`, `mini.statusline`, `mini.icons` |
| `nvim-lua/plenary.nvim` | Dependency of telescope, diffview, lazygit.nvim |
| `nvim-telescope/telescope.nvim` | Picker |
| `nvim-telescope/telescope-ui-select.nvim` | Routes `vim.ui.select` through telescope |
| `nvim-telescope/telescope-fzf-native.nvim` | Native fuzzy sorter (cmake build) |
| `nvim-treesitter/nvim-treesitter` | Parsing, highlight, indent. Pinned to `master` |
| `nvim-treesitter/nvim-treesitter-textobjects` | `af`/`if`, `ac`/`ic`, `]f`/`[f` |
| `neovim/nvim-lspconfig` | Server configuration data |
| `mason-org/mason.nvim` | Tool installer |
| `mason-org/mason-lspconfig.nvim` | Bridges mason names to lspconfig names |
| `WhoIsSethDaniel/mason-tool-installer.nvim` | Declarative tool install list |
| `saghen/blink.cmp` | Completion |
| `L3MON4D3/LuaSnip` | Snippet engine |
| `rafamadriz/friendly-snippets` | Snippet collection |
| `stevearc/conform.nvim` | Formatting, format-on-save |
| `lewis6991/gitsigns.nvim` | In-buffer git: signs, hunks, blame |
| `sindrets/diffview.nvim` | Diff review, file history, conflict resolution |
| `kdheepak/lazygit.nvim` | Floating lazygit |
| `folke/which-key.nvim` | Keymap discovery for plugin prefixes |
| `folke/todo-comments.nvim` | TODO/FIXME highlighting and search |
| `folke/flash.nvim` | Label-based motion |
| `nvim-neo-tree/neo-tree.nvim` | File tree sidebar |
| `MunifTanjim/nui.nvim` | neo-tree dependency |
| `ellisonleao/gruvbox.nvim` | Colorscheme |
| `j-hui/fidget.nvim` | LSP progress notifications |
| `NMAC427/guess-indent.nvim` | Detects indentation of opened files |

Icons come from `mini.icons` rather than a separate `nvim-web-devicons` plugin, since
`mini.nvim` is already present. neo-tree expects `nvim-web-devicons`, so
`mini.icons.mock_nvim_web_devicons()` is called during setup to satisfy it. If that
proves unreliable in practice, the fallback is adding `nvim-tree/nvim-web-devicons`
as a 27th plugin.

26 plugins. Because `vim.pack` does not lazy-load, startup cost will be
measured with `nvim --startuptime` after implementation. If startup is unacceptable,
neo-tree and diffview will be deferred behind their commands. This deferral is
contingent on measurement, not applied preemptively.

## 7. Language stack

### Servers and tools

| Stack | LSP | Formatter | Linter |
|---|---|---|---|
| TypeScript / JavaScript / React | `vtsls` | `prettierd` | `eslint` (LSP) |
| HTML / CSS / JSON | `html`, `cssls`, `jsonls`, `emmet_language_server` | `prettierd` | — |
| Python | `basedpyright` | `ruff` | `ruff` |
| Odin | `ols` | `odinfmt` | — |
| Lua | `lua_ls` | `stylua` | — |

`vtsls` chosen over kickstart's `ts_ls` for better inlay hints and monorepo handling.
`basedpyright` over `pyright` for stricter inference. `ruff` replaces black, isort,
and flake8 with a single binary.

Mason's `ols` package exposes **both** the `ols` and `odinfmt` binaries, so `odinfmt`
requires no separate install entry.

`mason-lspconfig` `ensure_installed`: `vtsls`, `eslint`, `html`, `cssls`, `jsonls`,
`emmet_language_server`, `ols`, `lua_ls`.
`mason-tool-installer` `ensure_installed`: `prettierd`, `stylua`.

`basedpyright` and `ruff` are deliberately **excluded** from Mason and installed by
`scripts/bootstrap.ps1` instead — see the Python 3.14 row in section 12. They are still
declared in the server table and enabled via `vim.lsp.enable`; only their installation
channel differs.

### Wiring

Each server is defined with `vim.lsp.config('name', {...})` and turned on with a
single explicit `vim.lsp.enable{...}` call. `mason-lspconfig` runs with
`automatic_enable = false` so no server activates implicitly.

### Formatter/linter conflict resolution

`eslint` runs as an LSP for **diagnostics only**. It does not auto-fix on save.
`prettierd` owns formatting for all web filetypes. This avoids two tools rewriting the
same buffer on save in a nondeterministic order.

`conform` uses `format_on_save` with `lsp_format = 'fallback'` and a 1000 ms timeout.
`:FormatToggle` disables it per-buffer or globally. `<leader>f` formats manually.

### Diagnostics

Default to `virtual_text`. `<leader>tl` toggles `virtual_lines` (0.12 feature) for
reading long multi-line diagnostics without horizontal truncation.

### Odin specifics

`ols` cannot resolve `import "core:fmt"` or `vendor:` imports without an `ols.json`
in the project root declaring collection paths. This is the most common Odin LSP
failure and presents as "the language server is broken."

Mitigation: an `:OlsInit` user command writes a correct `ols.json` into the current
project root, with `core` and `vendor` collections pointed at `C:\Users\User\odin\`
and `odinfmt` enabled. `ODIN_ROOT` is verified during implementation.

Treesitter provides an `odin` parser; it is included in the parser list.

## 8. Windows-specific concerns

### telescope-fzf-native

Built with cmake rather than make, which is the officially supported Windows path and
uses a toolchain already present:

```
cmake -S. -Bbuild -DCMAKE_BUILD_TYPE=Release
cmake --build build --config Release
cmake --install build --prefix build
```

Driven by a `PackChanged` autocmd so the DLL rebuilds whenever `vim.pack` updates the
plugin, preventing a stale binary after an update.

Because the fallback is silent, success is confirmed by checking that `libfzf.dll`
exists on disk **and** that `:checkhealth telescope` reports the native sorter as
loaded. It is not assumed.

### Compiler on PATH

`C:\msys64\mingw64\bin` is added to PATH so treesitter can invoke `gcc`. `gcc`
resolution is verified from inside Neovim before any parser install is attempted.

### make and unzip

Neither is required. cmake removes the fzf-native dependency on make, and every Mason
tool in section 7 ships as a prebuilt npm, PyPI, or GitHub-release download rather
than a source build. `make` is installed anyway at the user's request as a safety net
for future plugins. `unzip` is not installed.

### Nerd Font

JetBrainsMono Nerd Font is installed via winget. Neovim cannot select a font — that is
a terminal setting. The user must set the font in Windows Terminal (or their terminal
of choice) manually; icons render as boxes until they do. Exact steps are provided at
handoff.

## 9. Keymaps

### Search and navigation (`<leader>s` = search)

| Key | Action |
|---|---|
| `<leader><leader>` | Buffers |
| `<leader>sf` | Find files |
| `<leader>sg` | Live grep (ripgrep) |
| `<leader>sw` | Grep word under cursor |
| `<leader>/` | Fuzzy find in current buffer |
| `<leader>sd` | Diagnostics |
| `<leader>sr` | Resume last picker |
| `<leader>sh` | Help tags |
| `<leader>sk` | Keymaps |
| `<leader>sn` | Search Neovim config files |
| `<leader>e` | Toggle neo-tree |

### LSP (buffer-local, attached on `LspAttach`)

`grd` definition, `grr` references, `grn` rename, `gra` code action, `gri`
implementation, `grt` type definition. These are Neovim 0.11+ built-in defaults and
are kept rather than replaced with a parallel scheme.

Added: `<leader>th` toggle inlay hints, `<leader>tl` toggle virtual_lines diagnostics,
`<leader>q` diagnostic quickfix list, `<leader>f` format buffer.

### Git

| Key | Action |
|---|---|
| `]c` / `[c` | Next / previous hunk |
| `<leader>hs` / `<leader>hr` | Stage / reset hunk |
| `<leader>hS` / `<leader>hu` | Stage buffer / undo stage hunk |
| `<leader>hp` | Preview hunk |
| `<leader>hb` | Blame line |
| `<leader>tb` | Toggle inline blame |
| `<leader>gd` | Diffview: working tree diff |
| `<leader>gh` | Diffview: file history |
| `<leader>gg` | lazygit float |

### Motion and text objects

`s` flash jump, `S` flash treesitter select, `r` remote flash in operator-pending
mode. Note that flash overrides normal-mode `s` (substitute); `cl` remains available
as the equivalent.

`af`/`if` function, `ac`/`ic` class, `]f`/`[f` next/previous function start, plus
`mini.ai` for improved built-in `a`/`i` objects and `mini.surround` for `saiw"`-style
surround operations.

## 10. Editor options

Relative and absolute line numbers, `undofile` for persistent undo, `ignorecase` with
`smartcase`, `signcolumn=yes`, `scrolloff=10`, `splitright`, `splitbelow`,
`inccommand=split`, `updatetime=250`, `timeoutlen=300`, `confirm`.

`vim.o.winborder = 'rounded'` — a 0.12 global that applies a rounded border to every
floating window, replacing per-plugin border configuration.

## 11. Bootstrap sequence

1. `winget install` — ripgrep, fd, JetBrainsMono Nerd Font, lazygit, make
2. Add `C:\msys64\mingw64\bin` to PATH
3. Write config files
4. First `nvim` launch: `vim.pack` clones plugins, treesitter compiles parsers, Mason
   downloads servers

Step 4 is staged deliberately. Compiling roughly 20 treesitter parsers while Mason
concurrently installs ten toolchains generates heavy parallel CPU load, and this
machine has been destabilized by heavy parallel jobs before. Therefore: parsers
install in small batches with `sync_install = false`, and Mason installation runs
after treesitter settles rather than alongside it. This is slower to complete and
substantially less likely to wedge the machine.

Treesitter parsers: lua, vim, vimdoc, query, javascript, typescript, tsx, html, css,
json, jsonc, python, odin, markdown, markdown_inline, bash, gitcommit, git_rebase,
diff, regex, toml, yaml.

## 12. Failure modes

| Risk | Mitigation |
|---|---|
| fzf-native silently falls back to Lua sorter | cmake build; verify `libfzf.dll` on disk and `:checkhealth telescope` output |
| Treesitter parsers fail to compile | Verify `gcc` resolves from inside Neovim before installing parsers |
| `ols` cannot resolve `core:`/`vendor:` imports | `:OlsInit` writes `ols.json`; `ODIN_ROOT` verified |
| Python 3.14 too new for tooling | **This mitigation was wrong and the risk materialized.** Mason installs both `ruff` and `basedpyright` from **PyPI**, not from npm or GitHub releases. Python 3.14 has no wheels for either, so pip attempted source builds that failed (`basedpyright` pulls `nodejs-wheel-binaries`, whose build needs CMake). Both are now installed outside Mason by `scripts/bootstrap.ps1` — `ruff` via winget (`astral-sh.ruff`, prebuilt binary), `basedpyright` via npm — and resolved from PATH. `lua/plugins/lsp.lua` excludes them from `mason-lspconfig`'s `ensure_installed` while still enabling them |
| `vim.pack` experimental | **The "no lockfile" half of this risk was wrong.** `vim.pack` writes `nvim-pack-lock.json` with exact revs; it is committed, so updates are reproducible and revertible. Remaining risk is only the experimental API surface, mitigated by the config being a git repo from the first commit |
| Startup slow without lazy-loading | Measure with `nvim --startuptime`; defer neo-tree and diffview only if measurement warrants |
| Nerd Font glyphs render as boxes | Expected until the user sets the terminal font; documented at handoff |

## 13. Verification criteria

Implementation is complete only when the following produce confirming output:

1. `:checkhealth` reports no errors.
2. `libfzf.dll` exists and `:checkhealth telescope` reports the native sorter loaded.
3. All treesitter parsers in section 11 report installed.
4. Opening a `.ts` file: `vtsls` attaches, completion fires, `prettierd` runs on save.
5. Opening a `.py` file: `basedpyright` attaches, completion fires, `ruff` runs on save.
6. Opening a `.odin` file: `ols` attaches, `core:` imports resolve after `:OlsInit`,
   `odinfmt` runs on save.
7. `nvim --startuptime` recorded and reported.

Actual command output is reported to the user. Success is not claimed from inference.

## 14. Out of scope

Deliberately excluded per user decision:

- Debugging / DAP (nvim-dap, debugpy, js-debug)
- Test running (neotest) and task running (overseer, toggleterm)
- Tailwind CSS language server
- AI assistant plugins
- `unzip` installation

## 15. Rollback

The entire configuration is a git repository at `%LOCALAPPDATA%\nvim`. Full removal is
deleting that directory plus `%LOCALAPPDATA%\nvim-data`. Nothing else on the system is
modified except the five winget packages (ripgrep, fd, JetBrainsMono Nerd Font,
lazygit, make) and the PATH entry for `C:\msys64\mingw64\bin`.
