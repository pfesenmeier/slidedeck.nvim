local helpers = dofile('tests/helpers.lua')

local child = helpers.new_child_neovim()
local eq = helpers.expect.equality
local new_set = MiniTest.new_set

local temp_roots = {}

--- A Markdown file holding `lines`, in a fresh folder.
--- @param lines string[]
--- @param name string|nil File name. Default: 'talk.md'.
--- @return string path
local new_deck = function(lines, name)
  local dir = helpers.new_temp_dir()
  table.insert(temp_roots, dir)
  local path = vim.fs.joinpath(dir, name or 'talk.md')
  vim.fn.writefile(lines, path)
  return path
end

--- Three slides: an h1 title, an h2 section and another h2.
local default_deck = function()
  return new_deck({
    '# Intro',
    '',
    'Hello',
    '',
    '## Middle',
    '',
    '### Still middle',
    '',
    '## End',
  })
end

local setup = function(config)
  child.lua([[require('slidedeck').setup(...)]], { config or {} })
end

local open = function(file) return child.lua_get([[Slidedeck.open(...)]], { file }) end
local index = function() return child.lua_get([[Slidedeck.get_state().index]]) end
local is_open = function() return child.lua_get([[Slidedeck.is_open()]]) end
local title = function()
  local t =
    child.lua_get([[vim.api.nvim_win_get_config(Slidedeck.H.state.win).title]])
  -- a title is a list of { text, hl } chunks
  return t[1][1]
end

local T = new_set({
  hooks = {
    pre_case = function()
      child.setup()
      setup()
    end,
    post_case = function()
      for _, root in ipairs(temp_roots) do
        vim.fn.delete(root, 'rf')
      end
      temp_roots = {}
    end,
    post_once = child.stop,
  },
})

T['setup()'] = new_set()

T['setup()']['creates the global and the command'] = function()
  eq(child.lua_get('type(_G.Slidedeck)'), 'table')
  eq(child.fn.exists(':Slidedeck'), 2)
end

T['setup()']['merges the config over the defaults'] = function()
  setup({ window = { width = 40 } })
  eq(child.lua_get('Slidedeck.config.window.width'), 40)
  eq(child.lua_get('Slidedeck.config.window.height'), 0.8)
  eq(child.lua_get('Slidedeck.config.mappings.next'), { 'l', '<Right>' })
end

T['open()'] = new_set()

T['open()']['shows the first slide'] = function()
  local file = default_deck()
  eq(open(file), true)
  eq(is_open(), true)
  eq(child.get_lines(), { '# Intro', '', 'Hello' })
  eq(title(), ' talk.md  1/3 ')
  eq(child.bo.filetype, 'markdown')
  eq(child.bo.modifiable, false)
  eq(child.api.nvim_win_get_config(0).relative, 'editor')
end

T['open()']['warns and opens nothing without slides'] = function()
  child.lua([[
    _G.notes = {}
    vim.notify = function(msg) table.insert(_G.notes, msg) end
  ]])
  eq(open(new_deck({ '', '  ' })), false)
  eq(is_open(), false)
  eq(open('/no/such/file.md'), false)
  eq(#child.lua_get('_G.notes'), 2)
  helpers.expect.match(child.lua_get('_G.notes[1]'), 'no slides')
end

T['open()']['uses `file` from the config, then the current buffer'] = function()
  local file = default_deck()
  setup({ file = file })
  open()
  eq(child.lua_get('Slidedeck.get_state().file'), file)

  child.lua('Slidedeck.close()')
  setup()
  local other = default_deck()
  child.cmd('edit ' .. vim.fn.fnameescape(other))
  open()
  eq(child.lua_get('Slidedeck.get_state().file'), other)
end

T['open()']['starts another file at its first slide'] = function()
  local one, two = default_deck(), default_deck()
  open(one)
  child.type_keys('l')
  eq(index(), 2)
  child.lua('Slidedeck.close()')
  open(two)
  eq(index(), 1)
end

T['slides'] = new_set()

local split = function(lines)
  return child.lua_get('Slidedeck.H.split(...)', { lines })
end

T['slides']['split at level 1 and 2 headings'] = function()
  eq(split({ '# A', 'a', '## B', '### b', 'b', '# C' }), {
    { title = 'A', lines = { '# A', 'a' }, center = true },
    { title = 'B', lines = { '## B', '### b', 'b' }, center = false },
    { title = 'C', lines = { '# C' }, center = true },
  })
end

T['slides']['trim blank lines and skip blank ones'] = function()
  eq(split({ '', '', '# A', '', 'a', '', '', '## B', '' }), {
    { title = 'A', lines = { '# A', '', 'a' }, center = true },
    { title = 'B', lines = { '## B' }, center = false },
  })
end

T['slides']['keep text before the first heading'] = function()
  eq(split({ 'intro', '', '## B' }), {
    { title = '', lines = { 'intro' }, center = false },
    { title = 'B', lines = { '## B' }, center = false },
  })
end

T['slides']['ignore headings in code blocks'] = function()
  local lines = { '## A', '```sh', '# comment', '~~~', '## not', '```', 'after' }
  eq(split(lines), { { title = 'A', lines = lines, center = false } })
end

T['slides']['need a space after the hashes'] = function()
  eq(#split({ '# A', '#hashtag', '##also not', '## B ##' }), 2)
  eq(split({ '## B ##' })[1].title, 'B')
end

T['slides']['are in get_state()'] = function()
  open(default_deck())
  local state = child.lua_get('Slidedeck.get_state()')
  eq(#state.slides, 3)
  eq(state.slides[2].title, 'Middle')
  eq(state.index, 1)
end

T['navigation'] = new_set()

T['navigation']['moves with l and h'] = function()
  open(default_deck())
  child.type_keys('l')
  eq(child.get_lines(), { '## Middle', '', '### Still middle' })
  eq(title(), ' talk.md  2/3 ')
  child.type_keys('h')
  eq(child.get_lines(), { '# Intro', '', 'Hello' })
end

T['navigation']['moves with the arrow keys'] = function()
  open(default_deck())
  child.type_keys('<Right>', '<Right>')
  eq(index(), 3)
  child.type_keys('<Left>')
  eq(index(), 2)
end

T['navigation']['stops at the first and last slide'] = function()
  open(default_deck())
  child.type_keys('h')
  eq(index(), 1)
  child.type_keys('l', 'l', 'l', 'l')
  eq(index(), 3)
  eq(child.get_lines(), { '## End' })
end

T['navigation']['takes a count'] = function()
  open(default_deck())
  child.type_keys('2l')
  eq(index(), 3)
  child.type_keys('5h')
  eq(index(), 1)
end

T['navigation']['go() jumps to a slide'] = function()
  open(default_deck())
  child.lua('Slidedeck.go(3)')
  eq(index(), 3)
  child.lua('Slidedeck.go(99)')
  eq(index(), 3)
end

T['navigation']['does nothing while closed'] = function()
  open(default_deck())
  child.lua('Slidedeck.close()')
  child.lua('Slidedeck.next()')
  eq(index(), 1)
end

T['navigation']['reads the file again when moving'] = function()
  local file = default_deck()
  open(file)
  vim.fn.writefile({ '# Intro', '## Middle, edited', '## End', '## More' }, file)
  child.type_keys('l')
  eq(child.get_lines(), { '## Middle, edited' })
  eq(title(), ' talk.md  2/4 ')
end

T['navigation']['stays within slides when the file shrinks'] = function()
  local file = default_deck()
  open(file)
  child.type_keys('2l')
  vim.fn.writefile({ '# Only' }, file)
  child.type_keys('l')
  eq(index(), 1)
  eq(child.get_lines(), { '# Only' })
end

T['navigation']['uses the mappings in the config'] = function()
  setup({ mappings = { next = 'n', prev = 'p', close = {} } })
  open(default_deck())
  child.type_keys('n')
  eq(index(), 2)
  child.type_keys('p')
  eq(index(), 1)
  -- the defaults are not mapped
  child.type_keys('l')
  eq(index(), 1)
  eq(child.fn.maparg('q', 'n', false, true).buffer, nil)
end

T['closing'] = new_set()

T['closing']['q and <Esc> close the window'] = function()
  local file = default_deck()
  open(file)
  child.type_keys('q')
  eq(is_open(), false)
  open(file)
  child.type_keys('<Esc>')
  eq(is_open(), false)
end

T['closing']['toggle() reopens on the same slide'] = function()
  local file = default_deck()
  child.lua('Slidedeck.toggle(...)', { file })
  child.type_keys('l')
  child.lua('Slidedeck.toggle()')
  eq(is_open(), false)
  child.lua('Slidedeck.toggle(...)', { file })
  eq(is_open(), true)
  eq(index(), 2)
  eq(child.get_lines(), { '## Middle', '', '### Still middle' })
end

T['closing']['opens again after the window is closed with :close'] = function()
  local file = default_deck()
  open(file)
  child.cmd('close')
  eq(is_open(), false)
  eq(open(file), true)
  eq(child.get_lines(), { '# Intro', '', 'Hello' })
end

T['closing']['the command toggles'] = function()
  local file = default_deck()
  child.cmd('Slidedeck ' .. vim.fn.fnameescape(file))
  eq(is_open(), true)
  child.cmd('Slidedeck')
  eq(is_open(), false)
end

T['window'] = new_set()

T['window']['sizes itself from the config'] = function()
  setup({ window = { width = 30, height = 10 } })
  open(default_deck())
  local config = child.api.nvim_win_get_config(0)
  eq(config.width, 30)
  eq(config.height, 10)
end

T['window']['takes fractions of the editor'] = function()
  setup({ window = { width = 0.5, height = 0.5 } })
  open(default_deck())
  local config = child.api.nvim_win_get_config(0)
  eq(config.width, math.floor(child.o.columns * 0.5))
end

T['window']['has a border even without winborder'] = function()
  child.o.winborder = ''
  open(default_deck())
  eq(type(child.api.nvim_win_get_config(0).border), 'table')
end

T['centering'] = new_set()

--- Inline padding per buffer line (0 for none) and the filler lines above
--- the first line.
local layout = function()
  return child.lua([[
    local H = Slidedeck.H
    local pads, fill = {}, 0
    for i = 1, vim.api.nvim_buf_line_count(H.state.buf) do
      pads[i] = 0
    end
    local marks = vim.api.nvim_buf_get_extmarks(H.state.buf, H.ns, 0, -1, { details = true })
    for _, m in ipairs(marks) do
      local d = m[4]
      if d.virt_text then pads[m[2] + 1] = #d.virt_text[1][1] end
      if d.virt_lines then fill = #d.virt_lines end
    end
    return { pads = pads, fill = fill }
  ]])
end

local center_deck = function(lines)
  setup({ window = { width = 40, height = 20 } })
  return new_deck(lines)
end

T['centering']['an h1 slide is centered, line by line and as a whole'] = function()
  open(center_deck({ '# Hi', '', 'Hello there' }))
  local width = child.api.nvim_win_get_width(0)
  local height = child.api.nvim_win_get_height(0)
  eq(layout(), {
    pads = { math.floor((width - 4) / 2), 0, math.floor((width - 11) / 2) },
    fill = math.floor((height - 3) / 2),
  })
  eq(child.fn.winsaveview().topfill, math.floor((height - 3) / 2))
end

T['centering']['keeps a code block aligned'] = function()
  open(center_deck({ '# Code', '```lua', 'local x = 1', 'x = x + 100', '```' }))
  local width = child.api.nvim_win_get_width(0)
  local pad = math.floor((width - 11) / 2)
  eq(layout().pads, { math.floor((width - 6) / 2), pad, pad, pad, pad })
end

T['centering']['other slides are shown as written'] = function()
  open(center_deck({ 'intro', '## Hi', 'text' }))
  eq(layout(), { pads = { 0 }, fill = 0 })
  child.type_keys('l')
  eq(layout(), { pads = { 0, 0 }, fill = 0 })
end

T['centering']['moving between slides centers each anew'] = function()
  open(center_deck({ '# Hi', '## There', '# Again' }))
  eq(layout().pads[1] > 0, true)
  child.type_keys('l')
  eq(layout(), { pads = { 0 }, fill = 0 })
  child.type_keys('l')
  eq(layout().pads[1] > 0, true)
end

T['centering']['follows a resize'] = function()
  setup({ window = { width = 0.5, height = 0.5 } })
  open(new_deck({ '# Hi' }))
  local before = layout().pads[1]
  child.o.columns = child.o.columns + 40
  child.api.nvim_exec_autocmds('VimResized', {})
  eq(layout().pads[1], math.floor((child.api.nvim_win_get_width(0) - 4) / 2))
  eq(layout().pads[1] > before, true)
end

return T
