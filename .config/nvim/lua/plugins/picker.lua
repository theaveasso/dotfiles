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

map('n', '<C-p>', builtin.find_files, { desc = 'Find files' })

map('n', '<leader>/', function()
  builtin.current_buffer_fuzzy_find(themes.get_dropdown { previewer = false })
end, { desc = 'Fuzzy search in current buffer' })

map('n', '<leader>sn', function()
  builtin.find_files { cwd = vim.fn.stdpath 'config' }
end, { desc = 'Search Neovim config' })
