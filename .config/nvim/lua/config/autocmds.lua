vim.api.nvim_create_autocmd('TextYankPost', {
  desc = 'Briefly highlight yanked text',
  group = vim.api.nvim_create_augroup('user-highlight-yank', { clear = true }),
  callback = function()
    vim.hl.on_yank()
  end,
})

vim.api.nvim_create_autocmd('BufWritePre', {
  desc = 'Create missing parent directories on write',
  group = vim.api.nvim_create_augroup('user-auto-mkdir', { clear = true }),
  callback = function(ev)
    if ev.match:match '^%w%w+://' then
      return -- not a real path (oil://, fugitive://, ...)
    end
    vim.fn.mkdir(vim.fn.fnamemodify(ev.match, ':p:h'), 'p')
  end,
})
