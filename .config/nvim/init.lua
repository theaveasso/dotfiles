-- Leader keys must be set before anything that defines a <leader> mapping.
vim.g.mapleader = ' '
vim.g.maplocalleader = '\\'

-- A Nerd Font is installed by scripts/bootstrap.ps1. The user still has to
-- select it in their terminal; until they do, icons render as boxes.
vim.g.have_nerd_font = true

require 'config.options'
require 'config.keymaps'
require 'config.autocmds'
require 'config.odin'

require 'plugins' -- installs everything; must come before any plugins.* module

require 'plugins.ui'
require 'plugins.treesitter'
require 'plugins.picker'
require 'plugins.completion' -- must precede lsp: it supplies LSP capabilities
require 'plugins.lsp'
require 'plugins.format'
require 'plugins.git'
require 'plugins.editor'
