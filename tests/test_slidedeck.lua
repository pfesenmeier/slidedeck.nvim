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
local frame_config = function()
  return child.lua_get([[vim.api.nvim_win_get_config(Slidedeck.H.state.frame)]])
end
local title = function()
  local t =
    child.lua_get([[vim.api.nvim_win_get_config(Slidedeck.H.state.frame).title]])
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

T['setup()']['creates the global'] = function()
  eq(child.lua_get('type(_G.Slidedeck)'), 'table')
  eq(child.fn.exists(':Slidedeck'), 2)
end

T['setup()']['is not needed for the command'] = function()
  child.setup()
  eq(child.lua_get('type(_G.Slidedeck)'), 'nil')
  eq(child.lua_get([[package.loaded.slidedeck == nil]]), true)
  eq(child.fn.exists(':Slidedeck'), 2)
  child.cmd('Slidedeck ' .. vim.fn.fnameescape(default_deck()))
  eq(child.lua_get([[require('slidedeck').is_open()]]), true)
  eq(child.get_lines(), { '# Intro', '', 'Hello' })
end

T['setup()']['merges the config over the defaults'] = function()
  setup({ window = { width = 40 } })
  eq(child.lua_get('Slidedeck.config.window.width'), 40)
  eq(child.lua_get('Slidedeck.config.window.height'), 0.8)
  eq(
    child.lua_get('Slidedeck.config.mappings.next'),
    { 'l', '<Right>', '<PageDown>' }
  )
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

T['open()']['without a file, opens the last one, then `file` from the config'] = function()
  local file = default_deck()
  setup({ file = file })
  open()
  eq(child.lua_get('Slidedeck.get_state().file'), file)
  child.lua('Slidedeck.close()')

  local other = default_deck()
  open(other)
  child.lua('Slidedeck.close()')
  -- not the current buffer's file
  child.cmd('edit ' .. vim.fn.fnameescape(default_deck()))
  open()
  eq(child.lua_get('Slidedeck.get_state().file'), other)
end

T['open()']['without a file to present, warns how to start'] = function()
  child.lua([[
    _G.notes = {}
    vim.notify = function(msg) table.insert(_G.notes, msg) end
  ]])
  child.cmd('edit ' .. vim.fn.fnameescape(default_deck()))
  eq(open(), false)
  eq(is_open(), false)
  helpers.expect.match(child.lua_get('_G.notes[1]'), ':Slidedeck <file>')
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
    { title = 'A', lines = { '# A', 'a' }, steps = { 2 } },
    { title = 'B', lines = { '## B', '### b', 'b' }, steps = { 3 } },
    { title = 'C', lines = { '# C' }, steps = { 1 } },
  })
end

T['slides']['trim blank lines and skip blank ones'] = function()
  eq(split({ '', '', '# A', '', 'a', '', '', '## B', '' }), {
    { title = 'A', lines = { '# A', '', 'a' }, steps = { 3 } },
    { title = 'B', lines = { '## B' }, steps = { 1 } },
  })
end

T['slides']['keep text before the first heading'] = function()
  eq(split({ 'intro', '', '## B' }), {
    { title = '', lines = { 'intro' }, steps = { 1 } },
    { title = 'B', lines = { '## B' }, steps = { 1 } },
  })
end

T['slides']['ignore headings in code blocks'] = function()
  local lines = { '## A', '```sh', '# comment', '~~~', '## not', '```', 'after' }
  eq(split(lines), { { title = 'A', lines = lines, steps = { #lines } } })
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

T['pauses'] = new_set()

--- A slide in three steps, then a slide without pauses.
local paused_deck = function()
  return new_deck({
    '# Steps',
    '',
    '- one',
    '<!-- pause -->',
    '- two',
    '',
    '<!-- pause -->',
    '',
    'three',
    '',
    '## Next',
  })
end

T['pauses']['split a slide into steps'] = function()
  eq(split({ '# A', 'a', '<!-- pause -->', 'b', '', '  <!--pause-->  ', '', 'c' }), {
    {
      title = 'A',
      lines = { '# A', 'a', 'b', '', '', 'c' },
      steps = { 2, 3, 6 },
    },
  })
end

T['pauses']['with nothing new around them are dropped'] = function()
  local slides = split({
    '<!-- pause -->',
    '# A',
    '<!-- pause -->',
    '<!-- pause -->',
    'a',
    '',
    '<!-- pause -->',
    '',
    '## B',
  })
  eq(slides[1].lines, { '# A', 'a' })
  eq(slides[1].steps, { 1, 2 })
  eq(slides[2].steps, { 1 })
end

T['pauses']['are text in code blocks and among other text'] = function()
  local lines = { '# A', '```html', '<!-- pause -->', '```', 'a <!-- pause -->' }
  eq(split(lines), { { title = 'A', lines = lines, steps = { #lines } } })
end

T['pauses']['show a slide one step at a time'] = function()
  open(paused_deck())
  eq(child.get_lines(), { '# Steps', '', '- one' })
  child.type_keys('l')
  eq(child.get_lines(), { '# Steps', '', '- one', '- two' })
  eq(title(), ' talk.md  1/2 ')
  child.type_keys('<PageDown>')
  eq(child.get_lines(), { '# Steps', '', '- one', '- two', '', '', 'three' })
  child.type_keys('l')
  eq(child.get_lines(), { '## Next' })
  eq(index(), 2)
end

T['pauses']['going back hides a step, or shows the previous slide whole'] = function()
  open(paused_deck())
  child.lua('Slidedeck.go(2)')
  child.type_keys('h')
  eq(index(), 1)
  eq(child.lua_get('Slidedeck.get_state().step'), 3)
  child.type_keys('h')
  eq(child.get_lines(), { '# Steps', '', '- one', '- two' })
end

T['pauses']['a count moves that many steps'] = function()
  open(paused_deck())
  child.type_keys('3l')
  eq(index(), 2)
  child.type_keys('2h')
  eq(index(), 1)
  eq(child.lua_get('Slidedeck.get_state().step'), 2)
end

T['pauses']['go() shows the first step'] = function()
  open(paused_deck())
  child.type_keys('2l')
  child.lua('Slidedeck.go(1)')
  eq(child.get_lines(), { '# Steps', '', '- one' })
end

T['pauses']['toggle() reopens on the same step'] = function()
  open(paused_deck())
  child.type_keys('l')
  child.lua('Slidedeck.toggle()')
  child.lua('Slidedeck.toggle()')
  eq(child.get_lines(), { '# Steps', '', '- one', '- two' })
end

T['pauses']['follow edits to the file'] = function()
  local file = paused_deck()
  open(file)
  child.type_keys('2l')
  -- the step shown is gone: the move starts from the last one there is
  vim.fn.writefile({ '# Steps', '<!-- pause -->', 'a', '## Next' }, file)
  child.type_keys('l')
  eq(index(), 2)
end

T['front matter'] = new_set()

local front_matter = function(lines)
  return child.lua_get('{ Slidedeck.H.front_matter(...) }', { lines })
end

T['front matter']['is not a slide, and gives the title'] = function()
  local file = new_deck({
    '---',
    'title: My talk',
    '# not a slide',
    '---',
    '',
    '# Intro',
    '## End',
  })
  open(file)
  eq(child.lua_get('#Slidedeck.get_state().slides'), 2)
  eq(child.get_lines(), { '# Intro' })
  eq(title(), ' My talk  1/2 ')
  eq(child.lua_get('Slidedeck.get_state().title'), 'My talk')
end

T['front matter']['falls back to the file name'] = function()
  open(new_deck({ '---', 'author: me', '---', '# Intro' }))
  eq(title(), ' talk.md  1/1 ')
  eq(child.lua_get('Slidedeck.get_state().title'), vim.NIL)
end

T['front matter']['reads quoted titles'] = function()
  eq(front_matter({ '---', 'title: "Hi: \\"you\\""', '---' })[1], 'Hi: "you"')
  eq(front_matter({ '---', "title: 'It''s'", '---' })[1], "It's")
  eq(front_matter({ '---', 'title:   spaced  ', '...' })[1], 'spaced')
  eq(front_matter({ '---', 'title: >', '  folded', '---' })[1], vim.NIL)
end

T['front matter']['needs to open and close the file'] = function()
  -- not on the first line
  eq(
    front_matter({ '', '---', 'title: x', '---' }),
    { vim.NIL, { '', '---', 'title: x', '---' } }
  )
  -- never closed
  eq(front_matter({ '---', 'title: x' }), { vim.NIL, { '---', 'title: x' } })
end

T['front matter']['follows edits to the file'] = function()
  local file = new_deck({ '---', 'title: Old', '---', '# A', '# B' })
  open(file)
  vim.fn.writefile({ '---', 'title: New', '---', '# A', '# B' }, file)
  child.type_keys('l')
  eq(title(), ' New  2/2 ')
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

T['navigation']['moves with the keys of presentation remotes'] = function()
  open(default_deck())
  child.type_keys('<PageDown>', '<PageDown>')
  eq(index(), 3)
  child.type_keys('<PageUp>')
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

T['closing']['going to another window closes the window'] = function()
  open(default_deck())
  child.type_keys('l')
  child.cmd('wincmd p')
  eq(is_open(), false)
  eq(child.lua_get('Slidedeck.H.state.frame'), vim.NIL)
  -- and it comes back on the same slide
  open()
  eq(index(), 2)
end

T['closing']['a floating window over it keeps it open'] = function()
  open(default_deck())
  local buf = child.api.nvim_create_buf(false, true)
  child.api.nvim_open_win(
    buf,
    true,
    { relative = 'editor', row = 1, col = 1, width = 10, height = 2, zindex = 60 }
  )
  eq(is_open(), true)
  child.cmd('close')
  eq(is_open(), true)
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
  eq({ frame_config().width, frame_config().height }, { 30, 10 })
  -- the slide is inside, less the padding
  local config = child.api.nvim_win_get_config(0)
  eq({ config.width, config.height }, { 26, 8 })
end

T['window']['pads the slide inside the border'] = function()
  setup({ window = { width = 40, height = 20, padding = { row = 2, col = 5 } } })
  open(default_deck())
  local frame, win = frame_config(), child.api.nvim_win_get_config(0)
  eq({ win.width, win.height }, { 30, 16 })
  -- one more for the border
  eq(win.row - frame.row, 1 + 2)
  eq(win.col - frame.col, 1 + 5)
  eq(win.border, 'none')
  eq(frame.focusable, false)
  eq(frame.zindex < win.zindex, true)
end

T['window']['padding of 0 fills the frame'] = function()
  setup({ window = { width = 40, height = 20, padding = { row = 0, col = 0 } } })
  open(default_deck())
  eq(child.api.nvim_win_get_config(0).width, 40)
end

T['window']['the frame goes with the window'] = function()
  open(default_deck())
  local frame = child.lua_get('Slidedeck.H.state.frame')
  child.type_keys('q')
  eq(child.api.nvim_win_is_valid(frame), false)
  open(default_deck())
  frame = child.lua_get('Slidedeck.H.state.frame')
  child.cmd('close')
  child.poke_eventloop()
  eq(child.api.nvim_win_is_valid(frame), false)
end

T['window']['takes fractions of the editor'] = function()
  setup({ window = { width = 0.5, height = 0.5 } })
  open(default_deck())
  eq(frame_config().width, math.floor(child.o.columns * 0.5))
end

T['window']['has rounded corners without winborder'] = function()
  child.o.winborder = ''
  open(default_deck())
  eq(frame_config().border[1], '╭')
end

T['window']['follows winborder, then the config'] = function()
  child.o.winborder = 'double'
  open(default_deck())
  eq(frame_config().border[1], '╔')
  child.lua('Slidedeck.close()')
  setup({ window = { border = 'single' } })
  open(default_deck())
  eq(frame_config().border[1], '┌')
end

T['editing'] = new_set()

T['editing']['the keys that start Insert mode do nothing'] = function()
  open(default_deck())
  for _, key in ipairs({
    'i',
    'a',
    'A',
    'o',
    'O',
    's',
    'S',
    'C',
    'R',
    'gi',
    '<Insert>',
  }) do
    child.type_keys(key)
    eq(child.fn.mode(), 'n')
  end
  child.type_keys('v', 'c')
  eq(child.fn.mode(), 'v')
  child.type_keys('<C-c>')
  eq(child.get_lines(), { '# Intro', '', 'Hello' })
end

T['editing']['Visual mode keeps its text objects and o'] = function()
  open(default_deck())
  child.api.nvim_win_set_cursor(0, { 3, 2 })
  child.type_keys('v', 'i', 'w', 'y')
  eq(child.fn.getreg('"'), 'Hello')
  child.type_keys('v', 'a', 'w', 'y')
  eq(child.fn.getreg('"'), 'Hello')
  child.api.nvim_win_set_cursor(0, { 3, 1 })
  child.type_keys('v', 'l', 'o')
  eq(child.api.nvim_win_get_cursor(0), { 3, 1 })
  child.type_keys('<Esc>')
end

T['editing']['changes are refused'] = function()
  open(default_deck())
  -- moving redraws without W10 or other messages
  child.cmd('messages clear')
  child.type_keys('l', 'h')
  eq(child.cmd_capture('messages'), '')
  child.lua([[_G.ok = pcall(vim.cmd, 'normal! ddx')]])
  eq(child.lua_get('_G.ok'), false)
  eq(child.get_lines(), { '# Intro', '', 'Hello' })
  eq(child.bo.modifiable, false)
end

T['editing']['markup stays concealed on the cursor line'] = function()
  open(default_deck())
  eq(child.wo.conceallevel, 2)
  eq(child.wo.concealcursor, 'nvic')
end

T['editing']['tunes render-markdown.nvim for the slides only'] = function()
  child.lua([[
    _G.configs = {}
    package.loaded['render-markdown.state'] = {
      get_config = function(buf)
        _G.configs[buf] = _G.configs[buf]
          or { anti_conceal = { enabled = true }, code = { highlight_border = 'X' } }
        return _G.configs[buf]
      end,
    }
  ]])
  local file = default_deck()
  child.cmd('edit ' .. vim.fn.fnameescape(file))
  local other = child.api.nvim_get_current_buf()
  child.lua('_G.configs[...] = { anti_conceal = { enabled = true } }', { other })
  open(file)
  local buf = child.api.nvim_get_current_buf()
  eq(child.lua_get('_G.configs[...].anti_conceal.enabled', { buf }), false)
  eq(child.lua_get('_G.configs[...].code.highlight_border', { buf }), false)
  -- other buffers keep theirs
  eq(child.lua_get('_G.configs[...].anti_conceal.enabled', { other }), true)
  -- still rendered by it outside nvright
  eq(child.lua_get('_G.configs[...].enabled', { buf }), vim.NIL)
end

--- Blank virtual lines below each buffer line, by line number.
local gaps = function()
  return child.lua([[
    local H = Slidedeck.H
    local gaps = {}
    for _, m in ipairs(vim.api.nvim_buf_get_extmarks(H.state.buf, H.ns, 0, -1, { details = true })) do
      gaps[tostring(m[2] + 1)] = #m[4].virt_lines
    end
    return gaps
  ]])
end

T['window']['spaces out headings'] = function()
  open(new_deck({ '## A', 'a', '### B', '```sh', '# comment', '```', '####### no' }))
  eq(gaps(), { ['1'] = 1, ['3'] = 1 })
  eq(child.get_lines()[1], '## A')
end

T['window']['takes heading_gap from the config'] = function()
  setup({ heading_gap = 2 })
  open(new_deck({ '# A', 'a' }))
  eq(gaps(), { ['1'] = 2 })
  setup({ heading_gap = 0 })
  child.lua('Slidedeck.go(1)')
  eq(gaps(), vim.empty_dict())
end

T['window']['hides the end-of-buffer tildes'] = function()
  open(default_deck())
  eq(child.wo.fillchars:find('eob: ') ~= nil, true)
end

local backdrop = function() return child.lua_get('Slidedeck.H.state.backdrop') end
local win_valid = function(win) return child.api.nvim_win_is_valid(win) end

T['window']['darkens the editor with a backdrop'] = function()
  open(default_deck())
  local win = backdrop()
  eq(win_valid(win), true)
  eq(child.api.nvim_win_get_option(win, 'winblend'), 30)
  eq(child.api.nvim_win_get_config(win).focusable, false)
  eq(child.api.nvim_win_get_config(win).width, child.o.columns)
  eq(
    child.api.nvim_win_get_config(win).zindex
      < child.api.nvim_win_get_config(0).zindex,
    true
  )
  helpers.expect.match(
    child.api.nvim_win_get_option(win, 'winhighlight'),
    'SlidedeckBackdrop'
  )
  child.type_keys('q')
  eq(win_valid(win), false)
end

T['window']['closes the backdrop with :close too'] = function()
  open(default_deck())
  local win = backdrop()
  child.cmd('close')
  child.poke_eventloop()
  eq(win_valid(win), false)
  -- toggling quickly keeps the new backdrop
  child.lua(
    'Slidedeck.toggle(...); Slidedeck.toggle(); Slidedeck.toggle(...)',
    { default_deck() }
  )
  child.poke_eventloop()
  eq(win_valid(backdrop()), true)
end

T['window']['backdrop = false shows none'] = function()
  setup({ window = { backdrop = false } })
  open(default_deck())
  eq(backdrop(), vim.NIL)
  -- the editor's, the frame and the slide's
  eq(#child.api.nvim_list_wins(), 3)
end

T['window']['uses the editor background'] = function()
  open(default_deck())
  helpers.expect.match(child.wo.winhighlight, 'NormalFloat:SlidedeckNormal')
  local hl = function(name)
    return child.api.nvim_get_hl(0, { name = name, link = false })
  end
  eq(hl('SlidedeckNormal').bg, hl('Normal').bg)
  eq(hl('SlidedeckBorder').bg, hl('Normal').bg)
  eq(hl('SlidedeckBorder').fg, hl('FloatBorder').fg)
end

T['window']['tones down code backgrounds'] = function()
  child.api.nvim_set_hl(0, 'Normal', { fg = '#ffffff', bg = '#000000' })
  open(default_deck())
  helpers.expect.match(child.wo.winhighlight, 'RenderMarkdownCode:SlidedeckCode')
  helpers.expect.match(
    child.wo.winhighlight,
    'RenderMarkdownCodeInline:SlidedeckCodeInline'
  )
  -- 6% of 255 is 15
  eq(child.api.nvim_get_hl(0, { name = 'SlidedeckCode' }).bg, 0x0f0f0f)
  eq(child.api.nvim_get_hl(0, { name = 'SlidedeckCodeInline' }).bg, 0x0f0f0f)
end

T['window']['mixes colors'] = function()
  eq(child.lua_get('Slidedeck.H.mix(0x000000, 0xff8000, 0.5)'), 0x804000)
  eq(child.lua_get('Slidedeck.H.mix(nil, 0xffffff, 0.5)'), vim.NIL)
end

T['window']['keeps highlight groups set by the user'] = function()
  child.api.nvim_set_hl(0, 'SlidedeckNormal', { bg = '#123456' })
  open(default_deck())
  eq(child.api.nvim_get_hl(0, { name = 'SlidedeckNormal' }).bg, 0x123456)
end

T['window']['follows a resize'] = function()
  setup({ window = { width = 0.5, height = 0.5 } })
  open(default_deck())
  child.o.columns = child.o.columns + 40
  child.api.nvim_exec_autocmds('VimResized', {})
  eq(frame_config().width, math.floor(child.o.columns * 0.5))
  eq(child.api.nvim_win_get_width(0), math.floor(child.o.columns * 0.5) - 4)
end

T['window']['fullscreen fills the editor'] = function()
  child.o.laststatus, child.o.showtabline, child.o.cmdheight = 2, 2, 1
  setup({ window = { fullscreen = true, padding = { row = 0, col = 0 } } })
  open(default_deck())
  eq({ child.o.laststatus, child.o.showtabline, child.o.cmdheight }, { 0, 0, 0 })
  local frame = frame_config()
  eq({ frame.row, frame.col }, { 0, 0 })
  eq({ frame.width, frame.height }, { child.o.columns - 2, child.o.lines - 2 })
  child.o.columns = child.o.columns + 10
  child.api.nvim_exec_autocmds('VimResized', {})
  eq(frame_config().width, child.o.columns - 2)
  child.type_keys('q')
  eq({ child.o.laststatus, child.o.showtabline, child.o.cmdheight }, { 2, 2, 1 })
end

T['window']['fullscreen sets the options back however it closes'] = function()
  child.o.laststatus = 2
  setup({ window = { fullscreen = true } })
  open(default_deck())
  child.cmd('close')
  child.poke_eventloop()
  eq(child.o.laststatus, 2)
  -- not hidden at all without it
  setup()
  open(default_deck())
  eq(child.o.laststatus, 2)
end

T['nvright'] = new_set()

T['nvright']['attaches the slide window with the file'] = function()
  child.lua([[
    _G.attached = {}
    _G.nvright_markdown = {
      attach = function(win, opts) table.insert(_G.attached, { win, opts.path }) end,
    }
  ]])
  local file = default_deck()
  open(file)
  local win = child.lua_get([[Slidedeck.H.state.win]])
  eq(child.lua_get([[_G.attached]]), { { win, file } })
  child.type_keys('l')
  eq(child.lua_get([[#_G.attached]]), 1)
end

T['nvright']['an attach that raises changes nothing'] = function()
  child.lua([[_G.nvright_markdown = { attach = function() error('boom') end }]])
  eq(open(default_deck()), true)
  child.type_keys('l')
  eq(index(), 2)
end

T['nvright']['turns render-markdown.nvim off for the slides'] = function()
  child.lua([[
    _G.configs = {}
    package.loaded['render-markdown.state'] = {
      get_config = function(buf)
        _G.configs[buf] = _G.configs[buf] or { enabled = true }
        return _G.configs[buf]
      end,
    }
    _G.nvright_markdown = { attach = function() end }
  ]])
  open(default_deck())
  local buf = child.api.nvim_get_current_buf()
  eq(child.lua_get('_G.configs[...].enabled', { buf }), false)
end

return T
