-- ols cannot resolve `core:` or `vendor:` imports without an ols.json in the
-- project root naming the collection paths. Writing it by hand is the most
-- common Odin LSP stumbling block, so generate it instead.

local function odin_root()
  local env = vim.env.ODIN_ROOT
  if env and env ~= '' then
    return env
  end

  local exe = vim.fn.exepath 'odin'
  if exe == '' then
    return nil
  end
  -- The Odin distribution keeps core/ and vendor/ beside the compiler.
  return vim.fn.fnamemodify(exe, ':h')
end

vim.api.nvim_create_user_command('OlsInit', function()
  local root = odin_root()
  if not root then
    vim.notify(
      'OlsInit: could not locate the Odin installation. `odin` is not on PATH and ODIN_ROOT is unset.',
      vim.log.levels.ERROR
    )
    return
  end

  root = root:gsub('\\', '/')

  for _, dir in ipairs { 'core', 'vendor' } do
    if not vim.uv.fs_stat(root .. '/' .. dir) then
      vim.notify(
        ('OlsInit: %s/%s does not exist. Is %s really the Odin root?'):format(root, dir, root),
        vim.log.levels.ERROR
      )
      return
    end
  end

  local target = vim.fn.getcwd():gsub('\\', '/') .. '/ols.json'
  if vim.uv.fs_stat(target) then
    vim.notify('OlsInit: ' .. target .. ' already exists; leaving it alone.', vim.log.levels.WARN)
    return
  end

  local config = {
    ['$schema'] = 'https://raw.githubusercontent.com/DanielGavin/ols/master/misc/ols.schema.json',
    collections = {
      { name = 'core', path = root .. '/core' },
      { name = 'vendor', path = root .. '/vendor' },
    },
    enable_document_symbols = true,
    enable_hover = true,
    enable_snippets = true,
    enable_format = true,
  }

  local ok, err = pcall(function()
    vim.fn.writefile({ vim.json.encode(config) }, target)
  end)
  if not ok then
    vim.notify('OlsInit: failed to write ols.json: ' .. tostring(err), vim.log.levels.ERROR)
    return
  end

  vim.notify(('OlsInit: wrote %s (odin root: %s)'):format(target, root), vim.log.levels.INFO)
end, { desc = 'Write an ols.json for the current Odin project' })

-- ---------------------------------------------------------------------------
-- Tasks
--
-- The native equivalent of VS Code's tasks.json is 'errorformat' plus the
-- quickfix list. Odin reports diagnostics as `path(line:col) Error: message` --
-- the same shape .vscode/tasks.json matches with its problemMatcher -- so
-- teaching errorformat that pattern turns a failed build into :cnext/:cprev
-- navigation instead of output to squint at.
--
-- Tasks run through vim.system rather than :make because :make blocks the UI
-- until the compiler exits, and this build compiles three shaders before it
-- even reaches the Odin compiler. 'makeprg' is still set below so a plain
-- :make works for anyone who wants the pure-builtin path.

-- Odin does not emit a uniform `Error:` prefix -- syntax failures come through
-- as `Syntax Error:`, which is why the problemMatcher in .vscode/tasks.json
-- (`\s+(Error|Warning):`) silently misses them. Each diagnostic is also
-- followed by source-context lines (the offending text and a `^` marker);
-- %-G drops those so they do not land in the quickfix list as junk entries.
local ODIN_EFM = table.concat({
  '%f(%l:%c) %tarning: %m',
  '%f(%l:%c) Syntax %trror: %m',
  '%f(%l:%c) %trror: %m',
  '%f(%l:%c) %m',
  '%-G%.%#',
}, ',')

-- build.bat sits in the project root; ols.json is the fallback marker.
local function project_root()
  local buf = vim.api.nvim_buf_get_name(0)
  local from = buf ~= '' and vim.fs.dirname(buf) or vim.fn.getcwd()
  local marker = vim.fs.find({ 'build.bat', 'ols.json' }, { path = from, upward = true })[1]
  return marker and vim.fs.dirname(marker) or nil
end

local function need_root()
  local root = project_root()
  if not root then
    vim.notify('No Odin project root (no build.bat or ols.json above this buffer).', vim.log.levels.ERROR)
  end
  return root
end

-- Read samples/ rather than hardcoding the list the way tasks.json does, so a
-- newly added sample shows up without editing this file.
local function samples(root)
  local found = {}
  local dir = root .. '/samples'
  if not vim.uv.fs_stat(dir) then
    return found
  end
  for name, kind in vim.fs.dir(dir) do
    if kind == 'directory' then
      found[#found + 1] = name
    end
  end
  table.sort(found)
  return found
end

local last_sample = nil
local last_task = nil
local last_output = nil ---@type string[]?

---@param name string
---@param cmd string[]
---@param opts? { cwd?: string, detach?: boolean, quickfix?: boolean }
local function run_task(name, cmd, opts)
  opts = opts or {}

  if opts.detach then
    vim.system(cmd, { cwd = opts.cwd, detach = true })
    vim.notify(('[%s] launched'):format(name))
    return
  end

  vim.notify(('[%s] running...'):format(name))
  vim.system(cmd, { cwd = opts.cwd, text = true }, function(res)
    vim.schedule(function()
      local raw = (res.stdout or '') .. (res.stderr or '')
      local lines = vim.split(raw, '\r?\n', { trimempty = true })
      last_output = lines

      if opts.quickfix ~= false then
        local parsed = vim.fn.getqflist { lines = lines, efm = ODIN_EFM }
        vim.fn.setqflist({}, ' ', { title = name, items = parsed.items })
      end

      if res.code == 0 then
        vim.notify(('[%s] ok'):format(name))
        vim.cmd 'cclose'
      else
        -- Failures that are not `file(line:col)` diagnostics -- a missing
        -- sample, a shader step falling over -- parse to nothing, so opening an
        -- empty quickfix would hide the reason. Point at :OdinOutput instead.
        local has_items = opts.quickfix ~= false and not vim.tbl_isempty(vim.fn.getqflist())
        vim.notify(
          ('[%s] failed (exit %d)%s'):format(name, res.code, has_items and '' or ' -- :OdinOutput'),
          vim.log.levels.ERROR
        )
        if has_items then
          vim.cmd 'copen'
        end
      end
    end)
  end)
end

-- .bat files are not directly spawnable by libuv (same PATHEXT problem the LSP
-- module works around); they have to go through cmd.exe.
local function build_cmd(root, sample)
  return { 'cmd.exe', '/c', root .. '\\build.bat', sample }
end

local function test_cmd(root, test_name)
  local cmd = {
    vim.fn.exepath 'odin' ~= '' and vim.fn.exepath 'odin' or 'odin',
    'test',
    'tests',
    '-collection:vlx=framework',
    '-collection:third_party=third_party',
    '-out:tests/tests.exe',
  }
  if test_name and test_name ~= '' then
    table.insert(cmd, '-define:ODIN_TEST_NAMES=tests.' .. test_name)
  end
  return cmd
end

---@param root string
---@param given string?
---@param cb fun(sample: string)
local function with_sample(root, given, cb)
  if given and given ~= '' then
    last_sample = given
    return cb(given)
  end

  local list = samples(root)
  if #list == 0 then
    vim.notify('No samples/ directory in ' .. root, vim.log.levels.ERROR)
    return
  end

  vim.ui.select(list, {
    prompt = 'Sample:',
    format_item = function(item)
      return item == last_sample and (item .. '  (last)') or item
    end,
  }, function(choice)
    if not choice then
      return
    end
    last_sample = choice
    cb(choice)
  end)
end

local function complete_samples()
  local root = project_root()
  return root and samples(root) or {}
end

local function do_build(sample, root)
  last_task = function()
    do_build(sample, root)
  end
  run_task('build ' .. sample, build_cmd(root, sample), { cwd = root })
end

vim.api.nvim_create_user_command('OdinBuild', function(a)
  local root = need_root()
  if not root then
    return
  end
  with_sample(root, a.args, function(sample)
    do_build(sample, root)
  end)
end, { nargs = '?', complete = complete_samples, desc = 'Build a sample (quickfix on error)' })

vim.api.nvim_create_user_command('OdinRun', function(a)
  local root = need_root()
  if not root then
    return
  end
  with_sample(root, a.args, function(sample)
    -- Mirrors tasks.json's `dependsOn: build`, and its note that the exe must
    -- run from its own folder so relative asset paths resolve.
    local dir = ('%s/samples/%s'):format(root, sample)
    last_task = function()
      vim.cmd('OdinRun ' .. sample)
    end
    vim.notify(('[build %s] running...'):format(sample))
    vim.system(build_cmd(root, sample), { cwd = root, text = true }, function(res)
      vim.schedule(function()
        local lines = vim.split((res.stdout or '') .. (res.stderr or ''), '\r?\n', { trimempty = true })
        local parsed = vim.fn.getqflist { lines = lines, efm = ODIN_EFM }
        vim.fn.setqflist({}, ' ', { title = 'build ' .. sample, items = parsed.items })
        if res.code ~= 0 then
          vim.notify(('[build %s] failed (exit %d)'):format(sample, res.code), vim.log.levels.ERROR)
          if not vim.tbl_isempty(vim.fn.getqflist()) then
            vim.cmd 'copen'
          end
          return
        end
        vim.cmd 'cclose'
        run_task('run ' .. sample, { ('%s/%s.exe'):format(dir, sample) }, { cwd = dir, detach = true })
      end)
    end)
  end)
end, { nargs = '?', complete = complete_samples, desc = 'Build then run a sample' })

vim.api.nvim_create_user_command('OdinTest', function(a)
  local root = need_root()
  if not root then
    return
  end
  local name = a.args ~= '' and a.args or nil
  last_task = function()
    run_task(name and ('test ' .. name) or 'test', test_cmd(root, name), { cwd = root })
  end
  last_task()
end, { nargs = '?', desc = 'Run tests (optionally a single test name)' })

vim.api.nvim_create_user_command('OdinOutput', function()
  if not last_output or vim.tbl_isempty(last_output) then
    vim.notify('No task output yet.', vim.log.levels.WARN)
    return
  end
  vim.cmd 'botright new'
  local buf = vim.api.nvim_get_current_buf()
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, last_output)
  vim.bo[buf].buftype = 'nofile'
  vim.bo[buf].bufhidden = 'wipe'
  vim.bo[buf].swapfile = false
  vim.bo[buf].modifiable = false
  vim.api.nvim_buf_set_name(buf, 'odin://last-task-output')
end, { desc = 'Show raw output of the last Odin task' })

vim.api.nvim_create_user_command('OdinTaskAgain', function()
  if not last_task then
    vim.notify('No task has been run yet.', vim.log.levels.WARN)
    return
  end
  last_task()
end, { desc = 'Re-run the last Odin task' })

-- Plain :make for the builtin path, and errorformat so :cnext works after it.
vim.api.nvim_create_autocmd('FileType', {
  group = vim.api.nvim_create_augroup('user-odin-make', { clear = true }),
  pattern = 'odin',
  callback = function(ev)
    local root = project_root()
    vim.bo[ev.buf].errorformat = ODIN_EFM
    if root then
      vim.bo[ev.buf].makeprg = (root .. '/build.bat'):gsub('/', '\\')
    end
  end,
})

local map = vim.keymap.set
map('n', '<leader>rb', '<cmd>OdinBuild<CR>', { desc = 'Odin: build sample' })
map('n', '<leader>rr', '<cmd>OdinRun<CR>', { desc = 'Odin: build + run sample' })
map('n', '<leader>rt', '<cmd>OdinTest<CR>', { desc = 'Odin: run tests' })
map('n', '<leader>rT', function()
  vim.ui.input({ prompt = 'Test name: ' }, function(name)
    if name and name ~= '' then
      vim.cmd('OdinTest ' .. name)
    end
  end)
end, { desc = 'Odin: run a single test' })
map('n', '<leader>ra', '<cmd>OdinTaskAgain<CR>', { desc = 'Odin: re-run last task' })
map('n', '<leader>ro', '<cmd>OdinOutput<CR>', { desc = 'Odin: last task output' })
