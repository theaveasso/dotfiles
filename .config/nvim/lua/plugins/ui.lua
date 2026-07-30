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
