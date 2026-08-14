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

-- gS toggles the block under the cursor between one line and many.
require('mini.splitjoin').setup {}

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
