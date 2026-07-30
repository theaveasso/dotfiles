# Neovim configuration

Modular configuration derived from kickstart.nvim, targeting Neovim 0.12+ on
Windows. Supports TypeScript/JavaScript, Python, Odin, and Lua.

## Setup on a new machine

```powershell
git clone <this-repo> $env:LOCALAPPDATA\nvim
powershell -ExecutionPolicy Bypass -File $env:LOCALAPPDATA\nvim\scripts\bootstrap.ps1
```

Open a new terminal, then run `nvim`. Plugins install on first launch from
`nvim-pack-lock.json`, so you get the exact revisions this config was built against.

Requires a C compiler for treesitter parsers. The bootstrap script expects msys64 at
`C:\msys64\mingw64\bin` and puts it on PATH.

## Terminal font

The bootstrap script installs JetBrainsMono Nerd Font, but Neovim cannot select it.
Set it in your terminal or icons render as boxes:

- **Windows Terminal:** Settings -> your profile -> Appearance -> Font face ->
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
| `nvim-pack-lock.json` | Exact plugin revisions, written by `vim.pack` |

Two ordering rules matter in `init.lua`:

- `plugins.completion` must load before `plugins.lsp` — it supplies LSP capabilities.
- In `lua/plugins/init.lua`, the `PackChanged` build hook must be registered **before**
  `vim.pack.add`. That call installs synchronously and fires the event while it runs, so
  a hook registered afterwards never sees a first install.

## Keymaps

Leader is `<Space>`. Local leader is `\`.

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

`grd` definition, `grr` references, `grn` rename, `gra` code action, `gri`
implementation, `grt` type definition, `gO` document symbols.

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

`af`/`if` function, `ac`/`ic` class, `aa`/`ia` argument — all treesitter-backed via
mini.ai. `]f`/`[f` next/previous function, `]]`/`[[` next/previous class.

**Surround uses the `gs` prefix**, not `s`, because flash owns `s`: `gsaiw"` surrounds a
word with quotes, `gsd"` deletes them, `gsr"'` replaces them.

## Language tooling

| Stack | LSP | Formatter |
|---|---|---|
| TypeScript / JavaScript | `vtsls` | `prettierd` |
| HTML / CSS / JSON | `html`, `cssls`, `jsonls`, `emmet` | `prettierd` |
| Python | `basedpyright` | `ruff` |
| Odin | `ols` | `odinfmt` |
| Lua | `lua_ls` | `stylua` |

`eslint` runs as an LSP for diagnostics only and does not fix on save, so it never
fights `prettierd` over the same buffer.

**`basedpyright` and `ruff` are not installed by Mason.** Mason pulls both from PyPI,
which has no wheels for Python 3.14 — pip falls back to a source build that fails.
`bootstrap.ps1` installs `basedpyright` from npm and `ruff` from winget instead, and
both are found on PATH. `lua/plugins/lsp.lua` excludes them from Mason's
`ensure_installed` while still enabling them.

### Windows gotcha: PATHEXT and npm shims

libuv's process spawn does **not** apply `PATHEXT`. A bare command name that
`vim.fn.exepath` resolves happily can still fail with `ENOENT` when Neovim actually
runs it, because npm installs an extensionless Unix script alongside the `.cmd` shim
Windows needs.

Mason-installed servers dodge this — mason rewrites `cmd` to a full path. Anything
installed outside Mason does not. `lua/plugins/lsp.lua` has a `resolve_exe` helper that
tries `.cmd`, then `.exe`, then the bare name, and `basedpyright` uses it. If you add
another non-Mason server and it silently never attaches, this is the first thing to
check — `:checkhealth` will not flag it and the LSP log stays empty.

## Odin

Run `:OlsInit` once in a project root to generate `ols.json`. Without it, `ols` cannot
resolve `core:` or `vendor:` imports and will look broken.

`:OlsInit` locates the Odin installation from `ODIN_ROOT`, falling back to the
directory containing `odin` on PATH.

## Maintenance

- Update plugins: `:lua vim.pack.update()`
- Manage LSP servers and tools: `:Mason`
- Diagnose problems: `:checkhealth`
- Disable format-on-save: `:FormatToggle` (add `!` for buffer-only)
- Full verification sweep: `powershell -File scripts/verify.ps1`

Plugin versions are pinned in `nvim-pack-lock.json`. If an update breaks something,
restore that file from git and re-run `:lua vim.pack.update()`.
