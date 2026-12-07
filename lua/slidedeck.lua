--- *slidedeck* Present a Markdown file as slides
---
--- MIT License Copyright (c) 2026 Paul Fesenmeier
---
--- ==============================================================================
---
--- Features:
---
--- - Shows one Markdown file as slides in a floating window over the editor.
---
--- - Every level 1 or level 2 heading (`# Title`, `## Section`) starts a new
---   slide. See |Slidedeck-slides|.
---
--- - Slides are shown as written, from the top left, in a buffer that
---   cannot be edited.
---
--- - Move with `l` / `<Right>` / `<PageDown>` and `h` / `<Left>` /
---   `<PageUp>`, with a count to skip: presentation remotes send
---   `<PageDown>` and `<PageUp>`. Close with `q` / `<Esc>`. See
---   |Slidedeck.config|.
---
--- - A `<!-- pause -->` line shows a slide in steps: what follows it
---   appears on the next move. See |Slidedeck-slides|.
---
--- - Toggle the window: it comes back on the slide you left. Going to
---   another window, other than a floating one, closes it too.
---
--- - Full screen, with `window.fullscreen`: the window fills the editor, and
---   the statusline, tabline and command line are hidden while it is open.
---
--- - The file is read from disk each time a slide is shown, so edits saved
---   while presenting appear the next time you move.
---
--- - Slides use the `markdown` filetype, so its syntax or tree-sitter
---   highlighting, and any Markdown renderer you have, apply. Markup is
---   concealed ('conceallevel' 2), on the cursor line too; with
---   render-markdown.nvim, its `anti_conceal` and the fill around a code
---   block's language are turned off for the slides.
---
--- # Dependencies ~
---
--- Needs Neovim 0.12 or later, and no other plugin.
---
--- # Setup ~
---
--- The `:Slidedeck` command is there as soon as the plugin is on
--- 'runtimepath', without setup, and loads the module only when it runs.
---
--- To change the config, call `require('slidedeck').setup({})` (replace
--- `{}` with your `config` table). It also creates the global Lua table
--- `Slidedeck`, which you can use for scripting or manually (with
--- `:lua Slidedeck.*`).
---
--- See |Slidedeck.config| for `config` structure and default values.
---
--- The functions also work without setup, with the default config.
---
--- # Commands ~
---
--- - `:Slidedeck [file]` - toggle the presentation of `file`, or of
---   the file presented last, or of `file` from the config.
---
--- # Mappings ~
---
--- The module creates no global mappings. Suggested one: >lua
---
---   vim.keymap.set('n', '<Leader>tp', function() Slidedeck.toggle() end,
---     { desc = 'Toggle presentation' })
--- <
--- Inside the window, the keys in `mappings` of |Slidedeck.config|
--- are mapped for its buffer only.
---
--- # Highlight groups ~
---
--- Each group is set only when it is not defined, so a color scheme or your
--- config can change it.
---
--- - `SlidedeckNormal` - the slides. Default: linked to `Normal`, so the
---   window has the editor's background instead of the float's.
--- - `SlidedeckBorder` - the border: the foreground of `FloatBorder` on the
---   background of `Normal`.
--- - `SlidedeckTitle` - the title: the foreground of `FloatTitle` on the
---   background of `Normal`.
--- - `SlidedeckCode`, `SlidedeckCodeInline` - the background of code blocks
---   and inline code drawn by render-markdown.nvim, in place of its
---   `RenderMarkdownCode` and `RenderMarkdownCodeInline`. Default: the
---   background of `Normal`, 6% of the way to its foreground.
--- - `SlidedeckBackdrop` - the backdrop that darkens the editor behind the
---   window. Default: black. See `window.backdrop` in |Slidedeck.config|.
---@tag Slidedeck

--- # Slides ~
---
--- A line that is a level 1 or level 2 ATX heading starts a slide, which runs
--- to the next such line. Deeper headings (`###` and on) stay inside the
--- slide. Lines in fenced code blocks are never headings. >markdown
---
---   # Slidedeck
---
---   Markdown files as slides
---
---   ## Why
---
---   - One file per talk
---
---   ### Details
---
---   Still the "Why" slide.
--- <
--- This is two slides: "Slidedeck" and "Why".
---
--- Front matter at the top of the file, between two `---` lines, is not a
--- slide. Its `title` is the window's title; without one, the file's name
--- is. >markdown
---
---   ---
---   title: Markdown files as slides
---   ---
---
---   # Slidedeck
--- <
--- Only `title` is read, as one line: plain, or in single or double quotes.
---
--- Text before the first heading is a slide of its own, unless it is blank.
--- Blank lines at the start and end of a slide are left out.
---
--- # Pauses ~
---
--- A line that is only `<!-- pause -->` (outside code blocks) splits a slide
--- into steps. The slide first shows what comes before the first pause;
--- each move forward shows the text up to the next pause, and the move
--- after the last step goes to the next slide. >markdown
---
---   ## Why
---
---   - One file per talk
---   <!-- pause -->
---   - Plain Markdown
---   <!-- pause -->
---
---   Any questions?
--- <
--- This slide takes three moves. The pause lines are never shown. Moving
--- back hides the last step shown; from the first step it goes to the
--- previous slide, shown whole. |Slidedeck.go()| shows the first step.
--- A slide without pauses is one step.
---
--- The slide's buffer is not 'modifiable', and the keys that start Insert
--- or Replace mode do nothing in it, so a slide cannot be edited by
--- accident. Edit the file instead: it is read again on every move.
---@tag Slidedeck-slides

local Slidedeck = {}
local H = {}

--- Module config
---
--- # Options ~
---
--- `file` - Markdown file to present when |Slidedeck.open()| gets
--- none and no file has been presented yet. After that, the file presented
--- last is opened again.
---
--- `mappings` - keys in the presentation window, each a key or a list of
--- keys. `next` and `prev` take a count. Use an empty list to map nothing.
---
--- `heading_gap` - number of blank lines shown below every heading (`#` to
--- `######`, outside code blocks), on top of the blank lines in the file. They
--- are virtual lines, so the slide's text stays as written. `0` adds none.
---
--- `window` - size and border of the float. `width` and `height` are a
--- fraction of the editor when at most 1, and columns or lines otherwise.
--- `border` is passed to |nvim_open_win()|; `nil` uses 'winborder', or
--- `'rounded'` when that is empty, since the title needs a border.
--- `backdrop` darkens the editor behind the window: it is the 'winblend' of
--- a `SlidedeckBackdrop` window over it, from 0 (black) to 100 (no change).
--- `false` shows no backdrop. Blending needs 'termguicolors'.
--- `padding` is the space between the border and the slide: `row` lines at
--- the top and bottom, `col` columns at the left and right. The border and
--- title are on a window of their own, with the slide's window inside.
--- `fullscreen` makes the window fill the editor, in place of `width` and
--- `height`, and sets 'laststatus', 'showtabline' and 'cmdheight' to 0 while
--- it is open. They are set back when it closes.
---
--- Default values:
---@eval return MiniDoc.afterlines_to_code(MiniDoc.current.eval_section)
Slidedeck.config = {
  -- Markdown file to present when none has been yet
  file = nil,

  -- Keys in the presentation window
  mappings = {
    next = { 'l', '<Right>', '<PageDown>' },
    prev = { 'h', '<Left>', '<PageUp>' },
    close = { 'q', '<Esc>' },
  },

  -- Blank lines shown below every heading, on top of those in the file
  heading_gap = 1,

  -- Size, border and backdrop of the floating window
  window = {
    width = 0.8,
    height = 0.8,
    border = nil,
    -- Blend of the backdrop darkening the editor: lower is darker
    backdrop = 30,
    -- Space between the border and the slide
    padding = { row = 1, col = 2 },
    -- Fill the editor, and hide the statusline, tabline and command line
    fullscreen = false,
  },
}
--minidoc_afterlines_end

--- Module setup
---
---@param config table|nil Module config table. See |Slidedeck.config|.
---
---@usage >lua
---   require('slidedeck').setup() -- use default config
---   -- OR
---   require('slidedeck').setup({ file = '~/talks/intro.md' })
--- <
Slidedeck.setup = function(config)
  Slidedeck.config = vim.tbl_deep_extend('force', H.default_config, config or {})
  _G.Slidedeck = Slidedeck
end

--- Opens the presentation of `file` and shows its current slide. When `file`
--- is the file presented last, that is the slide shown last; otherwise the
--- first. Focuses the window when it is already open.
---
--- Warns and opens nothing when the file cannot be read or has no slides.
---
---@param file string|nil Markdown file. Default: `file` of
---   file presented last, else `file` of |Slidedeck.config|. Without either,
---   it warns how to start one.
---@return boolean opened Whether the window is open now.
Slidedeck.open = function(file)
  file = H.resolve_file(file)
  if not file then
    H.notify('nothing to present. Start with `:Slidedeck <file>`', 'WARN')
    return false
  end
  local slides, title = H.read_slides(file)
  if not slides or #slides == 0 then
    H.notify(('no slides in %s'):format(vim.fn.fnamemodify(file, ':~')), 'WARN')
    return false
  end

  local state = H.state
  if file ~= state.file then
    state.index, state.step = 1, 1
  end
  state.file, state.slides, state.title = file, slides, title
  H.clamp()

  H.ensure_buf()
  if Slidedeck.is_open() then
    vim.api.nvim_set_current_win(state.win)
  else
    H.set_hl()
    H.hide_ui()
    H.open_backdrop()
    H.open_frame()
    state.win = vim.api.nvim_open_win(state.buf, true, H.win_config())
    H.style_win(state.win)
    H.create_autocmds()
    -- The frame and backdrop go with the window, however it is closed
    vim.api.nvim_create_autocmd('WinClosed', {
      pattern = tostring(state.win),
      once = true,
      callback = function()
        -- Not those of a window opened again by then
        local frame, backdrop = state.frame, state.backdrop
        vim.schedule(function()
          if state.frame == frame and state.backdrop == backdrop then
            H.close_extras()
          end
        end)
      end,
    })
  end
  H.render()
  -- In nvright, the slides are drawn by the GUI as rendered Markdown
  local md = rawget(_G, 'nvright_markdown')
  if md then pcall(md.attach, state.win, { path = state.file }) end
  return true
end

--- Closes the window. The file and the slide are kept for the next
--- |Slidedeck.open()| of the same file.
Slidedeck.close = function()
  if Slidedeck.is_open() then vim.api.nvim_win_close(H.state.win, true) end
  H.state.win = nil
  H.close_extras()
end

--- Closes the window when it is open, and opens it otherwise.
---@param file string|nil Markdown file, as for |Slidedeck.open()|.
Slidedeck.toggle = function(file)
  if Slidedeck.is_open() then return Slidedeck.close() end
  Slidedeck.open(file)
end

--- Whether the presentation window is open.
---@return boolean
Slidedeck.is_open = function()
  return H.state.win ~= nil and vim.api.nvim_win_is_valid(H.state.win)
end

--- Moves `n` steps forward: shows the next part of the slide, or the
--- next slide after its last step, stopping at the end. See
--- |Slidedeck-slides| for steps; a slide without pauses is one step. Does
--- nothing when the window is closed.
---@param n integer|nil How many steps to move. Default: |v:count1|.
Slidedeck.next = function(n) H.move(n or vim.v.count1) end

--- Moves `n` steps back: hides the last step shown, or shows the previous
--- slide whole from a slide's first step, stopping at the first step of
--- the first slide. Does nothing when the window is closed.
---@param n integer|nil How many steps to move. Default: |v:count1|.
Slidedeck.prev = function(n) H.move(-(n or vim.v.count1)) end

--- Shows the first step of slide `index`, counted from 1, kept within the
--- slides. Does nothing when the window is closed.
---@param index integer
Slidedeck.go = function(index)
  if not Slidedeck.is_open() then return end
  H.state.index, H.state.step = index, 1
  H.show()
end

--- The presentation as it stands, for a statusline or scripts.
---@return table|nil state `{ file, title, slides, index, step }`: the
---   file, the `title` of its front matter (nil without one), its slides as
---   read last, the current slide's index and the step shown of it. Each
---   slide is `{ title, lines, steps }`: its heading text (`''` without
---   one), its lines without the pause lines, and for each step the number
---   of lines it shows. Nil before anything was opened.
Slidedeck.get_state = function()
  if not H.state.file then return nil end
  local state = H.state
  return {
    file = state.file,
    title = state.title,
    slides = vim.deepcopy(state.slides),
    index = state.index,
    step = state.step,
  }
end

-- Helper data ================================================================

H.default_config = vim.deepcopy(Slidedeck.config)

-- The file and slide survive closing the window; the buffer does not
H.state = {
  file = nil,
  slides = {},
  index = 1,
  -- Step of the slide shown: how many of its parts, split by pauses
  step = 1,
  -- Title from the front matter
  title = nil,
  buf = nil,
  -- The slide's window, the window around it with the border, and the
  -- backdrop over the editor
  win = nil,
  frame = nil,
  backdrop = nil,
  -- Values of the options that `window.fullscreen` changed, to set back
  saved_ui = nil,
}

H.ns = vim.api.nvim_create_namespace('Slidedeck')

-- Helper functionality =======================================================

H.get_config = function() return Slidedeck.config end

H.notify = function(msg, level)
  vim.notify('slidedeck: ' .. msg, vim.log.levels[level])
end

--- Absolute path of the file to present, or nil when there is none.
---@param file string|nil
---@return string|nil
H.resolve_file = function(file)
  file = file or H.state.file or H.get_config().file
  if not file then return nil end
  return vim.fs.normalize(vim.fn.fnamemodify(vim.fs.normalize(file), ':p'))
end

--- Reads `file` and splits it into slides.
---@param file string
---@return table[]|nil slides Nil when the file cannot be read.
H.read_slides = function(file)
  local ok, lines = pcall(vim.fn.readfile, file)
  if not ok then return nil end
  local title, body = H.front_matter(lines)
  return H.split(body), title
end

--- Splits off front matter: a first line `---`, up to the next `---` or
--- `...` line.
---@param lines string[]
---@return string|nil title Its `title`, nil without one.
---@return string[] body The lines after it, or all lines without it.
H.front_matter = function(lines)
  if not (lines[1] or ''):find('^%-%-%-%s*$') then return nil, lines end
  local close
  for i = 2, #lines do
    if lines[i]:find('^%-%-%-%s*$') or lines[i]:find('^%.%.%.%s*$') then
      close = i
      break
    end
  end
  if not close then return nil, lines end

  local title
  for i = 2, close - 1 do
    local value = lines[i]:match('^title:%s*(.-)%s*$')
    if value then title = value end
  end
  if title then
    local double = title:match('^"(.*)"$')
    local single = title:match("^'(.*)'$")
    if double then
      title = double:gsub('\\"', '"')
    elseif single then
      title = single:gsub("''", "'")
    end
    -- A block scalar such as `>` or `|` is not read
    if title == '' or title:find('^[>|]') then title = nil end
  end
  return title, vim.list_slice(lines, close + 1)
end

--- The heading level (1 or 2) of a line that starts a slide, else nil.
---@param line string
---@return integer|nil
H.slide_heading = function(line)
  local hashes = line:match('^ ? ? ?(##?)%s') or line:match('^ ? ? ?(##?)$')
  return hashes and #hashes or nil
end

--- The fence a code block is open with after `line`, or nil outside one.
---@param fence string|nil The open fence before `line`, e.g. '```'.
---@param line string
---@return string|nil
H.next_fence = function(fence, line)
  local marker = line:match('^ ? ? ?(```+)') or line:match('^ ? ? ?(~~~+)')
  if not marker then return fence end
  if not fence then return marker end
  if marker:sub(1, 1) == fence:sub(1, 1) and #marker >= #fence then return nil end
  return fence
end

--- Whether `line` is a pause: only `<!-- pause -->`.
---@param line string
---@return boolean
H.is_pause = function(line) return line:find('^%s*<!%-%-%s*pause%s*%-%->%s*$') ~= nil end

--- Splits a file's lines into slides at level 1 and 2 headings, and each
--- slide into steps at pauses.
---@param lines string[]
---@return table[] slides `{ title, lines, steps }` each: `lines` without
---   the pauses, and for each step the number of lines it shows.
H.split = function(lines)
  local slides, current = {}, { title = '', lines = {} }
  -- Number of lines before each pause of the current slide
  local pauses = {}
  local fence = nil

  local blank = function(line) return line:find('^%s*$') ~= nil end

  local finish = function()
    local body = current.lines
    local first, last = 1, #body
    while first <= last and blank(body[first]) do
      first = first + 1
    end
    while last >= first and blank(body[last]) do
      last = last - 1
    end
    if first > last then return end
    current.lines = vim.list_slice(body, first, last)

    -- A step shows up to its pause, less blank lines at its end. Pauses
    -- with nothing before them or nothing new after the last are dropped.
    current.steps = {}
    for _, pause in ipairs(pauses) do
      local shown = math.min(pause - first + 1, #current.lines)
      while shown > 0 and blank(current.lines[shown]) do
        shown = shown - 1
      end
      local previous = current.steps[#current.steps] or 0
      if shown > previous and shown < #current.lines then
        table.insert(current.steps, shown)
      end
    end
    table.insert(current.steps, #current.lines)
    slides[#slides + 1] = current
  end

  for _, line in ipairs(lines) do
    if not fence and H.slide_heading(line) then
      finish()
      local title = line:gsub('^%s*#+%s*', ''):gsub('%s+#+%s*$', '')
      current, pauses = { title = vim.trim(title), lines = {} }, {}
    end
    if not fence and H.is_pause(line) then
      table.insert(pauses, #current.lines)
    else
      table.insert(current.lines, line)
    end
    fence = H.next_fence(fence, line)
  end
  finish()

  return slides
end

--- Moves `delta` steps, kept within the slides. A step back from a slide's
--- first step shows the previous slide whole.
---@param delta integer
H.move = function(delta)
  if not Slidedeck.is_open() then return end
  local state = H.state
  -- Steps of the slides as the file is now
  H.reread()
  H.clamp()
  for _ = 1, math.abs(delta) do
    local steps = #state.slides[state.index].steps
    if delta > 0 and state.step < steps then
      state.step = state.step + 1
    elseif delta > 0 and state.index < #state.slides then
      state.index, state.step = state.index + 1, 1
    elseif delta < 0 and state.step > 1 then
      state.step = state.step - 1
    elseif delta < 0 and state.index > 1 then
      state.index = state.index - 1
      state.step = #state.slides[state.index].steps
    end
  end
  H.render()
end

--- Keeps the slide and its step within the slides.
H.clamp = function()
  local state = H.state
  state.index = math.min(math.max(state.index, 1), #state.slides)
  local steps = #state.slides[state.index].steps
  state.step = math.min(math.max(state.step, 1), steps)
end

--- Creates the presentation buffer and its mappings when there is none.
H.ensure_buf = function()
  local state = H.state
  if state.buf and vim.api.nvim_buf_is_valid(state.buf) then return end

  local buf = vim.api.nvim_create_buf(false, true)
  vim.api.nvim_buf_set_name(buf, 'slidedeck://slides')
  vim.bo[buf].bufhidden = 'wipe'
  vim.bo[buf].undolevels = -1
  vim.bo[buf].modifiable = false
  vim.bo[buf].filetype = 'markdown'
  state.buf = buf
  H.tune_renderers(buf)

  -- Keys that would start Insert or Replace mode do nothing, instead of
  -- giving E21 because the buffer is not 'modifiable'
  for mode, keys in pairs(H.edit_keys) do
    for _, lhs in ipairs(keys) do
      vim.keymap.set(
        mode,
        lhs,
        '<Nop>',
        { buffer = buf, desc = 'Slides cannot be edited' }
      )
    end
  end

  local mappings = H.get_config().mappings
  H.map(buf, mappings.next, function() Slidedeck.next() end, 'Next slide')
  H.map(buf, mappings.prev, function() Slidedeck.prev() end, 'Previous slide')
  H.map(buf, mappings.close, Slidedeck.close, 'Close presentation')
end

-- Keys that start Insert or Replace mode, by mode
H.edit_keys = {
  n = {
    'i',
    'I',
    'a',
    'A',
    'o',
    'O',
    's',
    'S',
    'c',
    'C',
    'R',
    'gR',
    'gi',
    'gI',
    '<Insert>',
  },
  -- Not `i` and `a`, which start text objects such as `iw`, nor `o` and
  -- `O`, which go to the other end of the selection
  x = { 'I', 'A', 's', 'S', 'c', 'C', 'R' },
}

--- Keeps Markdown renderers from showing the raw text of the cursor line in
--- `buf`. Runs after the filetype is set, when they have attached.
---
--- render-markdown.nvim, for `buf` only: turns off its `anti_conceal`, and
--- the fill around the language of a code block, which takes its color from
--- the global `RenderMarkdownCode` and not from `SlidedeckCode`.
---
--- In nvright, which draws the slides itself, render-markdown is turned off
--- for `buf`: its late render would move the text just before nvright's
--- drawing replaces it.
---@param buf integer
H.tune_renderers = function(buf)
  local rm_state = package.loaded['render-markdown.state']
  if type(rm_state) ~= 'table' or type(rm_state.get_config) ~= 'function' then
    return
  end
  local ok, config = pcall(rm_state.get_config, buf)
  if not ok or type(config) ~= 'table' then return end
  if rawget(_G, 'nvright_markdown') then config.enabled = false end
  if type(config.anti_conceal) == 'table' then
    config.anti_conceal.enabled = false
  end
  if type(config.code) == 'table' then config.code.highlight_border = false end
end

--- Maps every key in `keys` (a key or a list of them) in `buf`.
H.map = function(buf, keys, rhs, desc)
  if type(keys) == 'string' then keys = { keys } end
  for _, lhs in ipairs(keys or {}) do
    vim.keymap.set('n', lhs, rhs, { buffer = buf, nowait = true, desc = desc })
  end
end

--- A size from the config: a fraction of `total` when at most 1, else as is.
---@param value number
---@param total integer
---@return integer
H.size = function(value, total)
  if value <= 1 then value = math.floor(total * value) end
  return math.max(1, math.min(value, total - 2))
end

--- Config for the frame: the window with the border and title, centered in
--- the editor.
---@return table
H.frame_config = function()
  local window = H.get_config().window
  local lines = vim.o.lines - vim.o.cmdheight
  local border = H.border()
  local width, height, row, col
  if window.fullscreen then
    local edge = border == 'none' and 0 or 2
    width, height = math.max(1, vim.o.columns - edge), math.max(1, lines - edge)
    row, col = 0, 0
  else
    width, height = H.size(window.width, vim.o.columns), H.size(window.height, lines)
    row = math.floor((lines - height) / 2) - 1
    col = math.floor((vim.o.columns - width) / 2)
  end
  local config = {
    relative = 'editor',
    width = width,
    height = height,
    row = row,
    col = col,
    border = border,
    style = 'minimal',
    focusable = false,
    zindex = 49,
  }
  if config.border ~= 'none' then
    config.title, config.title_pos = H.title(), 'center'
  end
  return config
end

--- Config for the slide's window: inside the frame, less the padding.
---@return table
H.win_config = function()
  local frame = H.frame_config()
  local padding = H.get_config().window.padding or {}
  local pad_row, pad_col = padding.row or 0, padding.col or 0
  local edge = frame.border == 'none' and 0 or 1
  local width = math.max(1, frame.width - 2 * pad_col)
  local height = math.max(1, frame.height - 2 * pad_row)
  return {
    relative = 'editor',
    width = width,
    height = height,
    row = frame.row + edge + math.floor((frame.height - height) / 2),
    col = frame.col + edge + math.floor((frame.width - width) / 2),
    border = 'none',
    zindex = 50,
  }
end

---@param win integer|nil
---@return boolean
H.is_valid = function(win) return win ~= nil and vim.api.nvim_win_is_valid(win) end

--- Opens the frame, unless it is open.
H.open_frame = function()
  if H.is_valid(H.state.frame) then return end
  local buf = vim.api.nvim_create_buf(false, true)
  vim.bo[buf].bufhidden = 'wipe'
  local win = vim.api.nvim_open_win(buf, false, H.frame_config())
  vim.wo[win].winhighlight = H.winhighlight
  vim.wo[win].fillchars = 'eob: '
  H.state.frame = win
end

--- Closes the frame and the backdrop, removes the autocommands of the open
--- window, and sets back what `window.fullscreen` hid.
H.close_extras = function()
  for _, key in ipairs({ 'frame', 'backdrop' }) do
    if H.is_valid(H.state[key]) then vim.api.nvim_win_close(H.state[key], true) end
    H.state[key] = nil
  end
  pcall(vim.api.nvim_del_augroup_by_name, 'Slidedeck')
  H.restore_ui()
end

--- Creates the autocommands that last while the window is open.
H.create_autocmds = function()
  local group = vim.api.nvim_create_augroup('Slidedeck', {})
  vim.api.nvim_create_autocmd('VimResized', {
    group = group,
    desc = 'Resize the presentation window',
    callback = H.resize,
  })
  vim.api.nvim_create_autocmd('ColorScheme', {
    group = group,
    desc = 'Set the Slidedeck highlight groups again',
    callback = H.set_hl,
  })
  vim.api.nvim_create_autocmd('WinEnter', {
    group = group,
    desc = 'Close the presentation when leaving it for another window',
    callback = function()
      local win = vim.api.nvim_get_current_win()
      if win == H.state.win or vim.fn.getcmdwintype() ~= '' then return end
      -- Pickers and other floats may come and go over the slides
      if vim.api.nvim_win_get_config(win).relative ~= '' then return end
      Slidedeck.close()
    end,
  })
end

--- Fits the windows to the editor's size.
H.resize = function()
  if not Slidedeck.is_open() then return end
  vim.api.nvim_win_set_config(H.state.win, H.win_config())
  if H.is_valid(H.state.frame) then
    vim.api.nvim_win_set_config(H.state.frame, H.frame_config())
  end
  if H.is_valid(H.state.backdrop) then
    vim.api.nvim_win_set_config(H.state.backdrop, H.backdrop_config())
  end
end

-- Options that `window.fullscreen` sets while the window is open
H.fullscreen_options = { laststatus = 0, showtabline = 0, cmdheight = 0 }

--- Hides the statusline, tabline and command line when `window.fullscreen`
--- is set, saving their values.
H.hide_ui = function()
  if not H.get_config().window.fullscreen or H.state.saved_ui then return end
  local saved = {}
  for name, value in pairs(H.fullscreen_options) do
    saved[name] = vim.o[name]
    vim.o[name] = value
  end
  H.state.saved_ui = saved
end

--- Sets back the options that |H.hide_ui()| changed.
H.restore_ui = function()
  local saved = H.state.saved_ui
  if not saved then return end
  H.state.saved_ui = nil
  for name, value in pairs(saved) do
    vim.o[name] = value
  end
end

--- Config for the backdrop: the whole editor, below the slides.
---@return table
H.backdrop_config = function()
  return {
    relative = 'editor',
    row = 0,
    col = 0,
    width = vim.o.columns,
    height = vim.o.lines,
    style = 'minimal',
    border = 'none',
    focusable = false,
    zindex = 45,
  }
end

--- Opens the window that darkens the editor, unless `window.backdrop` is
--- false or it is open.
H.open_backdrop = function()
  local blend = H.get_config().window.backdrop
  if blend == false or blend == nil or H.is_valid(H.state.backdrop) then return end
  local buf = vim.api.nvim_create_buf(false, true)
  vim.bo[buf].bufhidden = 'wipe'
  local win = vim.api.nvim_open_win(buf, false, H.backdrop_config())
  vim.wo[win].winhighlight =
    'Normal:SlidedeckBackdrop,NormalFloat:SlidedeckBackdrop,EndOfBuffer:SlidedeckBackdrop'
  vim.wo[win].winblend = math.min(math.max(blend, 0), 100)
  H.state.backdrop = win
end

--- Defines the highlight groups that are not defined. See |Slidedeck|.
H.set_hl = function()
  local get = function(name)
    return vim.api.nvim_get_hl(0, { name = name, link = false })
  end
  local normal, border, title = get('Normal'), get('FloatBorder'), get('FloatTitle')
  local set = function(name, hl)
    hl.default = true
    vim.api.nvim_set_hl(0, name, hl)
  end
  set('SlidedeckNormal', { link = 'Normal' })
  set('SlidedeckBorder', {
    fg = border.fg,
    bg = normal.bg,
    ctermfg = border.ctermfg,
    ctermbg = normal.ctermbg,
  })
  set('SlidedeckTitle', {
    fg = title.fg,
    bg = normal.bg,
    ctermfg = title.ctermfg,
    ctermbg = normal.ctermbg,
    bold = title.bold,
  })
  set('SlidedeckBackdrop', { bg = '#000000', ctermbg = 0 })
  -- Code a little off the background, toward the text
  local code = { bg = H.mix(normal.bg, normal.fg, 0.06) }
  set('SlidedeckCode', vim.deepcopy(code))
  set('SlidedeckCodeInline', code)
end

--- `amount` (0 to 1) of the way from color `from` to color `to`.
---@param from integer|nil
---@param to integer|nil
---@param amount number
---@return integer|nil Nil when either color is nil.
H.mix = function(from, to, amount)
  if not from or not to then return nil end
  local channel = function(c, shift) return math.floor(c / 2 ^ shift) % 256 end
  local result = 0
  for _, shift in ipairs({ 16, 8, 0 }) do
    local a, b = channel(from, shift), channel(to, shift)
    result = result + math.floor(a + (b - a) * amount + 0.5) * 2 ^ shift
  end
  return result
end

--- Border of the window. A float's title needs one, so 'rounded' when
--- neither the config nor 'winborder' sets one.
---@return string|string[]
H.border = function()
  local border = H.get_config().window.border
  if border then return border end
  if vim.o.winborder ~= '' and vim.o.winborder ~= 'none' then
    return vim.o.winborder
  end
  return 'rounded'
end

--- Window title: the front matter's title, else the file name, and the
--- slide's position, e.g. ` talk.md  2/5 `.
---@return string
H.title = function()
  local state = H.state
  if not state.file or #state.slides == 0 then return ' Presentation ' end
  return (' %s  %d/%d '):format(
    state.title or vim.fs.basename(state.file),
    state.index,
    #state.slides
  )
end

-- Highlight groups of the slide's window and the frame
H.winhighlight = table.concat({
  'NormalFloat:SlidedeckNormal',
  'FloatBorder:SlidedeckBorder',
  'FloatTitle:SlidedeckTitle',
  -- render-markdown.nvim's code backgrounds
  'RenderMarkdownCode:SlidedeckCode',
  'RenderMarkdownCodeBorder:SlidedeckCode',
  'RenderMarkdownCodeInline:SlidedeckCodeInline',
}, ',')

H.style_win = function(win)
  vim.wo[win].winfixbuf = true
  vim.wo[win].winhighlight = H.winhighlight
  vim.wo[win][0].conceallevel = 2
  -- Keep markup concealed on the cursor line, in every mode
  vim.wo[win][0].concealcursor = 'nvic'
  vim.wo[win][0].wrap = true
  vim.wo[win][0].linebreak = true
  vim.wo[win][0].number = false
  vim.wo[win][0].relativenumber = false
  vim.wo[win][0].signcolumn = 'no'
  -- No `~` below the end of a slide
  vim.wo[win][0].fillchars = 'eob: '
end

--- Reads the file again. Keeps the slides read last when the file cannot
--- be read now.
H.reread = function()
  local state = H.state
  local slides, title = H.read_slides(state.file)
  if slides and #slides > 0 then
    state.slides, state.title = slides, title
  end
end

--- Reads the file again, then shows the current slide and step, kept within
--- the slides.
H.show = function()
  H.reread()
  H.clamp()
  H.render()
end

--- Puts the current slide, up to its current step, into the buffer and
--- titles the window.
H.render = function()
  local state = H.state
  local slide = state.slides[state.index]
  local shown = slide.steps[state.step] or #slide.lines

  vim.bo[state.buf].modifiable = true
  vim.api.nvim_buf_set_lines(
    state.buf,
    0,
    -1,
    false,
    vim.list_slice(slide.lines, 1, shown)
  )
  vim.bo[state.buf].modifiable = false
  vim.bo[state.buf].modified = false

  if H.is_valid(state.frame) and H.frame_config().title then
    vim.api.nvim_win_set_config(
      state.frame,
      { title = H.title(), title_pos = 'center' }
    )
  end
  vim.api.nvim_win_set_cursor(state.win, { 1, 0 })
  H.space_headings()
  vim.api.nvim_win_call(
    state.win,
    function() vim.fn.winrestview({ topline = 1, topfill = 0 }) end
  )
end

--- Shows `heading_gap` blank virtual lines below each heading of the slide.
H.space_headings = function()
  local buf = H.state.buf
  vim.api.nvim_buf_clear_namespace(buf, H.ns, 0, -1)
  local gap = H.get_config().heading_gap or 0
  if gap <= 0 then return end

  local virt_lines = {}
  for _ = 1, gap do
    virt_lines[#virt_lines + 1] = { { '' } }
  end
  local fence = nil
  for i, line in ipairs(vim.api.nvim_buf_get_lines(buf, 0, -1, false)) do
    local hashes = line:match('^ ? ? ?(#+)%s') or line:match('^ ? ? ?(#+)$')
    if not fence and hashes and #hashes <= 6 then
      vim.api.nvim_buf_set_extmark(buf, H.ns, i - 1, 0, { virt_lines = virt_lines })
    end
    fence = H.next_fence(fence, line)
  end
end

--- @private exported for 'tests/test_slidedeck.lua'
Slidedeck.H = H

return Slidedeck
