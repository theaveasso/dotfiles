-- The ONLY place plugins are declared. Every other module under lua/plugins/
-- configures plugins that this file has already installed.

local function gh(repo)
  return 'https://github.com/' .. repo
end

-- Build hooks MUST be registered before vim.pack.add: that call installs
-- synchronously and fires PackChanged while it runs, so an autocmd created
-- afterwards would never see the install.
local build_group = vim.api.nvim_create_augroup('user-pack-build', { clear = true })

-- telescope-fzf-native ships a Makefile, but this machine has only
-- mingw32-make, not `make`. cmake is the supported Windows path and is
-- already installed. Rebuild on every install/update so the DLL never goes
-- stale after vim.pack updates the plugin.
vim.api.nvim_create_autocmd('PackChanged', {
  group = build_group,
  callback = function(ev)
    local data = ev.data
    if not data or data.kind == 'delete' then
      return
    end
    if data.spec.name ~= 'telescope-fzf-native.nvim' then
      return
    end

    local path = data.path
    vim.notify('Building telescope-fzf-native with cmake...', vim.log.levels.INFO)

    local steps = {
      { 'cmake', '-S.', '-Bbuild', '-DCMAKE_BUILD_TYPE=Release' },
      { 'cmake', '--build', 'build', '--config', 'Release' },
      { 'cmake', '--install', 'build', '--prefix', 'build' },
    }

    for _, cmd in ipairs(steps) do
      local result = vim.system(cmd, { cwd = path, text = true }):wait()
      if result.code ~= 0 then
        vim.notify(
          'telescope-fzf-native build failed:\n'
            .. table.concat(cmd, ' ')
            .. '\n'
            .. (result.stderr or '')
            .. (result.stdout or ''),
          vim.log.levels.ERROR
        )
        return
      end
    end

    vim.notify('telescope-fzf-native built successfully', vim.log.levels.INFO)
  end,
})

vim.pack.add {
  -- Shared libraries
  { src = gh 'nvim-lua/plenary.nvim' },
  { src = gh 'MunifTanjim/nui.nvim' },
  { src = gh 'nvim-mini/mini.nvim' },

  -- UI
  { src = gh 'ellisonleao/gruvbox.nvim' },
  { src = gh 'folke/which-key.nvim' },
  { src = gh 'folke/todo-comments.nvim' },
  { src = gh 'j-hui/fidget.nvim' },
  { src = gh 'NMAC427/guess-indent.nvim' },

  -- Picker
  { src = gh 'nvim-telescope/telescope.nvim' },
  { src = gh 'nvim-telescope/telescope-ui-select.nvim' },
  { src = gh 'nvim-telescope/telescope-fzf-native.nvim' },

  -- Treesitter. `main` is required on Neovim 0.12: master is frozen at 0.11
  -- and its query predicates still assume the pre-0.11 `iter_matches` shape,
  -- so every treesitter textobject throws in Odin buffers. See
  -- lua/plugins/treesitter.lua for the API this branch expects.
  { src = gh 'nvim-treesitter/nvim-treesitter', version = 'main' },
  { src = gh 'nvim-treesitter/nvim-treesitter-textobjects', version = 'main' },

  -- LSP
  { src = gh 'neovim/nvim-lspconfig' },
  { src = gh 'mason-org/mason.nvim' },
  { src = gh 'mason-org/mason-lspconfig.nvim' },
  { src = gh 'WhoIsSethDaniel/mason-tool-installer.nvim' },

  -- Completion. Pinned to a 1.x release tag so vim.pack fetches a build with
  -- a prebuilt fuzzy binary; this machine has no Rust toolchain.
  { src = gh 'saghen/blink.cmp', version = vim.version.range '1.*' },
  { src = gh 'L3MON4D3/LuaSnip' },
  { src = gh 'rafamadriz/friendly-snippets' },

  -- Formatting
  { src = gh 'stevearc/conform.nvim' },

  -- Git
  { src = gh 'lewis6991/gitsigns.nvim' },
  { src = gh 'sindrets/diffview.nvim' },
  { src = gh 'kdheepak/lazygit.nvim' },

  -- Editing
  { src = gh 'folke/flash.nvim' },
  { src = gh 'nvim-neo-tree/neo-tree.nvim' },
}
