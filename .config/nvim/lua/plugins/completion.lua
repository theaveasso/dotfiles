require('luasnip').setup {}
require('luasnip.loaders.from_vscode').lazy_load()

require('blink.cmp').setup {
  keymap = {
    -- Custom keys are merged over the preset. The default preset leaves <CR>
    -- unbound and gives <C-k> to signature help, so out of the box neither
    -- Enter nor <C-j>/<C-k> did anything to the completion menu.
    preset = 'default', -- keeps <C-y> accept, <C-n>/<C-p> cycle, <C-e> cancel
    ['<CR>'] = { 'accept', 'fallback' },
    ['<C-j>'] = { 'select_next', 'fallback' },
    -- Overriding <C-k> drops the preset's signature-help binding. Not moved
    -- elsewhere on purpose: <C-s> is already Save, and signature.enabled below
    -- makes blink show the signature automatically.
    ['<C-k>'] = { 'select_prev', 'fallback' },
  },
  appearance = { nerd_font_variant = 'mono' },
  completion = {
    documentation = { auto_show = true, auto_show_delay_ms = 200 },
    -- blink preselects the first item by default, which would make <CR> always
    -- accept a completion and never insert a line break while the menu is open.
    -- With preselect off nothing is selected until you press <C-j>/<C-k>, so
    -- Enter stays a newline unless you actually chose something.
    list = { selection = { preselect = false } },
  },
  sources = {
    default = { 'lsp', 'path', 'snippets', 'buffer' },
  },
  snippets = { preset = 'luasnip' },
  signature = { enabled = true },
  -- Falls back to the Lua matcher with a warning if the prebuilt Rust binary
  -- is unavailable, rather than erroring out.
  fuzzy = { implementation = 'prefer_rust_with_warning' },
}
