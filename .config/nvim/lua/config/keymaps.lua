local map = vim.keymap.set

map('n', '<Esc>', '<cmd>nohlsearch<CR>', { desc = 'Clear search highlight' })
map('i', 'jj', '<Esc>', { desc = 'Exit insert mode' })

-- Ctrl-S saves. From insert mode it leaves insert first: :write triggers
-- conform's format_on_save, and reformatting a half-typed line moves text out
-- from under the cursor. Overrides the built-in insert-mode signature_help,
-- which blink.cmp already shows automatically (signature.enabled).
map('n', '<C-s>', '<cmd>write<CR>', { desc = 'Save buffer' })
map('i', '<C-s>', '<Esc><cmd>write<CR>', { desc = 'Save buffer' })
map('v', '<C-s>', '<Esc><cmd>write<CR>', { desc = 'Save buffer' })
map('n', '<leader>q', vim.diagnostic.setloclist, { desc = 'Diagnostic loclist' })

-- Ctrl-Q twice force-quits every window and discards unsaved changes. Doubled
-- deliberately: one stray press should not throw work away. The cost is that a
-- lone <C-q> now waits out 'timeoutlen' (300ms) before falling through to its
-- built-in visual-block behaviour -- <C-v> does the same thing if you want it
-- without the delay.
map('n', '<C-q><C-q>', '<cmd>qa!<CR>', { desc = 'Force quit all' })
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
