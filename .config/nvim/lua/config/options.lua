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
o.scrolloff = 30
o.confirm = true -- prompt instead of failing on :q with unsaved changes

o.termguicolors = true

-- Neovim 0.12: one setting gives every floating window a rounded border,
-- replacing per-plugin border configuration.
o.winborder = 'rounded'

vim.opt.listchars = { tab = '  ', trail = '·', nbsp = '␣' }

-- Joining the system clipboard can be slow on Windows; defer it so it never
-- blocks startup.
vim.schedule(function()
  vim.o.clipboard = 'unnamedplus'
end)
