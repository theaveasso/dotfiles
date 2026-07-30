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
