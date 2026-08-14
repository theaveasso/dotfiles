-- nvim-treesitter `main`. This is a rewrite, not a version bump: the
-- `nvim-treesitter.configs` API is gone. The plugin now only installs parsers
-- and queries; highlight, indent and folds are driven by Neovim's own
-- treesitter integration and have to be turned on per buffer.
--
-- master is not an option on Neovim 0.12. It still calls `iter_matches` with
-- `{ all = false }`, an option 0.12 removed, so a match entry is now a list of
-- nodes where master's predicate handlers expect a single TSNode. Odin is the
-- worst hit: its textobjects query is one of only two that use
-- `#not-kind-eq?`, and it leans on `#make-range!` for nearly every capture.
local ts = require 'nvim-treesitter'

ts.setup {
  -- Prepended to runtimepath. Parsers land in <install_dir>/parser instead of
  -- inside the plugin checkout, so they survive plugin updates.
  install_dir = vim.fn.stdpath 'data' .. '/site',
}

-- Everything that was installed under the master checkout. Those .so files
-- live in the old plugin directory and are not reused, so this first run
-- rebuilds all of them.
--
-- `install` defaults to MAX_JOBS = 100, which would compile the whole list at
-- once -- the parallel-compile load spike this config has always avoided.
-- Cap it instead of trickling languages in one at a time.
-- c, cpp and hlsl are not edited directly. They are here because `install`
-- writes queries as well as parsers, and slang/indents.scm is
-- `; inherits: hlsl` -> cpp -> c. Without them that chain resolves to nothing,
-- so Slang buffers get no brace indenting at all -- Enter lands at column 0.
ts.install({
  'bash',
  'c',
  'cpp',
  'css',
  'diff',
  'git_rebase',
  'gitcommit',
  'hlsl',
  'html',
  'javascript',
  'json',
  'lua',
  'markdown',
  'markdown_inline',
  'odin',
  'python',
  'query',
  'regex',
  'slang',
  'toml',
  'tsx',
  'typescript',
  'vim',
  'vimdoc',
  'yaml',
}, { max_jobs = 4 })

-- master shipped a standalone `jsonc` parser; main dropped it, so the jsonc
-- filetype has to be pointed at the json parser explicitly or it silently gets
-- no highlighting.
vim.treesitter.language.register('json', 'jsonc')

-- Neovim detects *.slang as the `shaderslang` filetype, but the parser is named
-- `slang`. Without this the FileType handler below finds no language and every
-- Slang shader loads with no highlighting, no indent and no textobjects.
vim.treesitter.language.register('slang', 'shaderslang')

local group = vim.api.nvim_create_augroup('user-treesitter', { clear = true })

-- Replaces `highlight = { enable = true }` and `indent = { enable = true }`.
-- Returns false when the parser is not installed yet.
---@param buf integer
---@param lang string
---@return boolean
local function enable(buf, lang)
  if not pcall(vim.treesitter.start, buf, lang) then
    return false
  end
  -- Treesitter indenting is still flagged experimental upstream, but it is
  -- what this config used on master.
  vim.bo[buf].indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()"
  return true
end

-- Replaces `auto_install = true`. `get_available` is the list of parsers the
-- plugin knows how to build; `install` is a no-op for ones already present.
local available ---@type table<string, boolean>?

vim.api.nvim_create_autocmd('FileType', {
  group = group,
  callback = function(ev)
    local lang = vim.treesitter.language.get_lang(ev.match)
    if not lang or enable(ev.buf, lang) then
      return
    end

    if not available then
      available = {}
      for _, l in ipairs(ts.get_available()) do
        available[l] = true
      end
    end
    if not available[lang] then
      return
    end

    ts.install(lang):await(function(err)
      if err then
        return
      end
      vim.schedule(function()
        -- The buffer may be gone, or showing something else, by the time a
        -- compile finishes.
        if vim.api.nvim_buf_is_valid(ev.buf) and vim.bo[ev.buf].filetype == ev.match then
          enable(ev.buf, lang)
        end
      end)
    end)
  end,
})

-- Textobjects. Selection stays with mini.ai (see lua/plugins/editor.lua),
-- which reads this plugin's queries through Neovim's own treesitter API --
-- on `main` there is no `nvim-treesitter.query` module for it to prefer, so
-- `gen_spec.treesitter` takes its built-in path automatically.
require('nvim-treesitter-textobjects').setup {
  move = { set_jumps = true },
}

-- `main` ships no keymaps of its own; the move module is called directly.
local move = require 'nvim-treesitter-textobjects.move'

---@param lhs string
---@param fn fun(query_strings: string|string[], query_group?: string)
---@param capture string
---@param desc string
local function map_move(lhs, fn, capture, desc)
  vim.keymap.set({ 'n', 'x', 'o' }, lhs, function()
    fn(capture, 'textobjects')
  end, { desc = desc })
end

map_move(']f', move.goto_next_start, '@function.outer', 'Next function start')
map_move(']]', move.goto_next_start, '@class.outer', 'Next class start')
map_move('[f', move.goto_previous_start, '@function.outer', 'Previous function start')
map_move('[[', move.goto_previous_start, '@class.outer', 'Previous class start')
