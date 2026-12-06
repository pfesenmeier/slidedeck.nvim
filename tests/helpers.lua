-- Shared test helpers, trimmed from 'mini.nvim/tests/helpers.lua'.
-- Loaded with `dofile('tests/helpers.lua')`, so tests must run from the repo root.
local Helpers = {}

Helpers.expect = vim.deepcopy(MiniTest.expect)

Helpers.expect.match = MiniTest.new_expectation(
  'string matching',
  function(str, pattern) return str:find(pattern) ~= nil end,
  function(str, pattern)
    local fmt = 'Pattern: %s\nObserved string: %s'
    return string.format(fmt, vim.inspect(pattern), str)
  end
)

Helpers.new_child_neovim = function()
  local child = MiniTest.new_child_neovim()

  child.setup = function()
    child.restart({ '-u', 'scripts/minimal_init.lua' })
    child.bo.readonly = false
  end

  child.set_lines = function(arr, start, finish)
    if type(arr) == 'string' then arr = vim.split(arr, '\n') end
    child.api.nvim_buf_set_lines(0, start or 0, finish or -1, false, arr)
  end

  child.get_lines = function(start, finish)
    return child.api.nvim_buf_get_lines(0, start or 0, finish or -1, false)
  end

  -- Poke child's event loop to make it up to date
  child.poke_eventloop = function() child.api.nvim_eval('1') end

  return child
end

--- Creates a temp dir and returns its symlink-free path.
--- On macOS `tempname()` sits under the `/var -> /private/var` symlink, while
--- buffer names report the resolved path.
--- @return string
Helpers.new_temp_dir = function()
  local root = vim.fn.tempname()
  vim.fn.mkdir(root, 'p')
  return vim.uv.fs_realpath(root)
end

return Helpers
