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
    -- Ships with Mason's `ols` package. `-stdin` verified against
    -- `odinfmt` usage output.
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
