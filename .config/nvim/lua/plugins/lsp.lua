require('mason').setup()

-- libuv's spawn does not apply PATHEXT, so a bare command name that resolves
-- fine for `vim.fn.exepath` still fails with ENOENT when Neovim tries to run
-- it. npm installs its Windows entry points as `.cmd` shims alongside an
-- extensionless Unix script, and lspconfig's defaults use the bare name.
-- Mason-installed servers avoid this because mason rewrites cmd to a full
-- path; anything installed outside Mason needs this resolved explicitly.
local function resolve_exe(name)
  for _, candidate in ipairs { name .. '.cmd', name .. '.exe', name } do
    local path = vim.fn.exepath(candidate)
    if path ~= '' then
      return path
    end
  end
  return name
end

-- Server name -> per-server settings. Names are lspconfig names; mason-lspconfig
-- translates them to Mason package names for installation.
local servers = {
  lua_ls = {
    settings = {
      Lua = {
        completion = { callSnippet = 'Replace' },
        diagnostics = { globals = { 'vim', 'MiniIcons' } },
      },
    },
  },

  vtsls = {
    settings = {
      typescript = {
        inlayHints = {
          parameterNames = { enabled = 'literals' },
          variableTypes = { enabled = true },
          functionLikeReturnTypes = { enabled = true },
        },
      },
    },
  },

  -- Diagnostics only. prettierd owns formatting for web filetypes; letting
  -- eslint fix on save too would mean two tools rewriting one buffer.
  eslint = {},

  html = {},
  cssls = {},
  jsonls = {},
  emmet_language_server = {},

  basedpyright = {
    -- Installed from npm rather than Mason, so resolve the .cmd shim.
    cmd = { resolve_exe 'basedpyright-langserver', '--stdio' },
    settings = {
      basedpyright = {
        analysis = { typeCheckingMode = 'standard' },
      },
    },
  },

  -- ruff covers both linting and formatting for Python.
  ruff = {},

  ols = {},

  -- Ships inside the Vulkan SDK, which bootstrap.ps1 already puts on PATH.
  -- Not the same project as lspconfig's `slang_server`, which is SystemVerilog.
  slangd = { cmd = { resolve_exe 'slangd' } },
}

-- Mason installs basedpyright and ruff from PyPI. Python 3.14 has no wheels
-- for either, so pip falls back to a source build that fails (basedpyright
-- pulls nodejs-wheel-binaries, which needs CMake). Both are installed outside
-- Mason instead -- basedpyright via npm, ruff via winget -- by
-- scripts/bootstrap.ps1, and picked up from PATH.
local installed_outside_mason = {
  basedpyright = true,
  ruff = true,
  slangd = true, -- Vulkan SDK; Mason has no package for it
}

local mason_servers = {}
for name in pairs(servers) do
  if not installed_outside_mason[name] then
    mason_servers[#mason_servers + 1] = name
  end
end

require('mason-lspconfig').setup {
  ensure_installed = mason_servers,
  -- Nothing turns on implicitly; the vim.lsp.enable call below is the
  -- single source of truth for what is active.
  automatic_enable = false,
}

require('mason-tool-installer').setup {
  ensure_installed = { 'prettierd', 'stylua' },
  -- Installed manually so it never runs concurrently with treesitter
  -- compilation. See the implementation plan, Task 8.
  run_on_start = false,
}

-- Advertise blink.cmp's capabilities to every server.
vim.lsp.config('*', {
  capabilities = require('blink.cmp').get_lsp_capabilities(),
})

for name, config in pairs(servers) do
  vim.lsp.config(name, config)
end
vim.lsp.enable(vim.tbl_keys(servers))

vim.diagnostic.config {
  severity_sort = true,
  float = { source = 'if_many' },
  underline = { severity = vim.diagnostic.severity.ERROR },
  signs = vim.g.have_nerd_font and {
    text = {
      [vim.diagnostic.severity.ERROR] = '󰅚 ',
      [vim.diagnostic.severity.WARN] = '󰀪 ',
      [vim.diagnostic.severity.INFO] = '󰋽 ',
      [vim.diagnostic.severity.HINT] = '󰌶 ',
    },
  } or true,
  virtual_text = { source = 'if_many', spacing = 2 },
  virtual_lines = false, -- toggled by <leader>tl
}

vim.api.nvim_create_autocmd('LspAttach', {
  group = vim.api.nvim_create_augroup('user-lsp-attach', { clear = true }),
  callback = function(event)
    local builtin = require 'telescope.builtin'
    local function map(keys, fn, desc)
      vim.keymap.set('n', keys, fn, { buffer = event.buf, desc = 'LSP: ' .. desc })
    end

    -- grn (rename) and gra (code action) are Neovim 0.11+ built-in defaults
    -- and are intentionally left alone. These route the rest through
    -- telescope for a searchable picker.
    map('grd', builtin.lsp_definitions, 'Goto definition')
    map('grr', builtin.lsp_references, 'Goto references')
    map('gri', builtin.lsp_implementations, 'Goto implementation')
    map('grt', builtin.lsp_type_definitions, 'Goto type definition')
    map('gO', builtin.lsp_document_symbols, 'Document symbols')

    local client = vim.lsp.get_client_by_id(event.data.client_id)
    if client and client:supports_method 'textDocument/inlayHint' then
      map('<leader>th', function()
        vim.lsp.inlay_hint.enable(
          not vim.lsp.inlay_hint.is_enabled { bufnr = event.buf },
          { bufnr = event.buf }
        )
      end, 'Toggle inlay hints')
    end
  end,
})
