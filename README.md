# slidedeck.nvim

Present a Markdown file as slides in a floating window. See
[Features](#features) and the [help](doc/slidedeck.txt).

> [!IMPORTANT]
> Needs Neovim 0.12 or later. Needs no other plugin.

## Features

- Shows one Markdown file as slides in a floating window over the editor.
- Every level 1 or level 2 heading (`#` or `##`) starts a new slide. See
  [Slides](#slides).
- Slides are shown as written, from the top left, and cannot be edited by
  accident: Insert mode keys do nothing in the window.
- Move with `l` / `<Right>` / `<PageDown>` and `h` / `<Left>` / `<PageUp>`,
  with a count to skip, so presentation remotes work. Close with `q` /
  `<Esc>`.
- A `<!-- pause -->` line shows a slide in steps: what follows it appears on
  the next move. See [Pauses](#pauses).
- Toggle the window: it comes back on the slide you left. Going to another
  window, other than a floating one, closes it too.
- Full screen with `window.fullscreen`: the window fills the editor, and the
  statusline, tabline and command line are hidden while it is open.
- The file is read from disk each time a slide is shown, so edits saved while
  presenting appear the next time you move.
- Slides use the `markdown` filetype, so its highlighting and any Markdown
  renderer you have apply. See [Rendering](#rendering).

## Commands

| Command | Action |
| --- | --- |
| `:Slidedeck [file]` | Toggle the presentation of `file`, of the file presented last, or of `file` from the config |

## Slides

```markdown
# Slidedeck

Markdown files as slides

## Why

- One file per talk

### Details

Still the "Why" slide.
```

This is two slides: "Slidedeck" and "Why".

- Deeper headings (`###` and on) stay inside their slide, and headings in
  fenced code blocks are ignored.
- Front matter at the top, between two `---` lines, is not a slide. Its
  `title` is shown at the top of the window, in place of the file name:

  ```markdown
  ---
  title: Markdown files as slides
  ---
  ```
- Text before the first heading is a slide of its own, unless it is blank.
  Blank lines at the start and end of a slide are left out.

### Pauses

A line that is only `<!-- pause -->` (outside code blocks) splits a slide
into steps. Each move forward shows the text up to the next pause, and the
move after the last step goes to the next slide:

```markdown
## Why

- One file per talk
<!-- pause -->
- Plain Markdown
<!-- pause -->

Any questions?
```

This slide takes three moves; the pause lines are never shown. Slides
without pauses are shown whole, as before. Moving back hides the last step
shown, and from a slide's first step goes to the previous slide, shown
whole. A count moves that many steps.

## Rendering

Install a Markdown renderer to draw tables, code blocks and headings. For
example [render-markdown.nvim](https://github.com/MeanderingProgrammer/render-markdown.nvim),
which renders the slide buffer with no slidedeck setup:

```lua
vim.pack.add({
  'https://github.com/MeanderingProgrammer/render-markdown.nvim',
  'https://github.com/pfesenmeier/slidedeck.nvim',
})
require('render-markdown').setup({})
require('slidedeck').setup()
```

render-markdown has its own
[requirements](https://github.com/MeanderingProgrammer/render-markdown.nvim#requirements).
On Neovim 0.12:

- The `markdown` and `markdown_inline` tree-sitter parsers it needs come
  with Neovim, so nvim-treesitter is not needed.
- Its icons for headings, callouts and checkboxes need a
  [Nerd Font](https://www.nerdfonts.com/) in your terminal. Without one they
  show as boxes, unless you turn them off in its config.
- The rest is optional: mini.icons or nvim-web-devicons for an icon above
  code blocks, and the `html`, `latex` and `yaml` parsers for HTML comments,
  math and front matter.

render-markdown normally shows the raw Markdown of the line under the cursor
(`anti_conceal`). Slidedeck turns that off for the slides only, so they stay
fully rendered while your other Markdown buffers keep it.

In [nvright](https://github.com/pfesenmeier/nvleft), slides are drawn by the GUI
as rendered Markdown.

[markview.nvim](https://github.com/OXY2DEV/markview.nvim) skips `nofile`
buffers by default, so it leaves the slide buffer alone unless you remove
`nofile` from its ignored buffer types.

## Installation

```lua
-- vim.pack
vim.pack.add({ 'https://github.com/pfesenmeier/slidedeck.nvim' })

-- mini.deps
MiniDeps.add('pfesenmeier/slidedeck.nvim')

-- lazy.nvim
{ 'pfesenmeier/slidedeck.nvim' }
```

## Setup

`:Slidedeck` works without setup. Call `setup()` to change the config and
create the `Slidedeck` global:

```lua
require('slidedeck').setup()

vim.keymap.set('n', '<Leader>tp', function() Slidedeck.toggle() end,
  { desc = 'Toggle presentation' })
```

## Default config

```lua
{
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

  -- Size, border and backdrop of the floating window. Sizes up to 1 are a fraction of
  -- the editor; a nil border uses 'winborder', else 'rounded'.
  window = {
    width = 0.8,
    height = 0.8,
    border = nil,
    -- Blend of the backdrop darkening the editor: lower is darker; false
    -- for none
    backdrop = 30,
    -- Space between the border and the slide
    padding = { row = 1, col = 2 },
    -- Fill the editor, and hide the statusline, tabline and command line
    fullscreen = false,
  },
}
```

## Highlight groups

The window has the editor's background, and a backdrop darkens the editor
behind it. Each group is set only when it is not defined already, so you can
set your own:

| Group | Default |
| --- | --- |
| `SlidedeckNormal` | Linked to `Normal` |
| `SlidedeckBorder` | `FloatBorder` foreground on the `Normal` background |
| `SlidedeckTitle` | `FloatTitle` foreground on the `Normal` background |
| `SlidedeckCode`, `SlidedeckCodeInline` | Code backgrounds of render-markdown.nvim: `Normal` background, 6% toward its foreground |
| `SlidedeckBackdrop` | Black, blended by `window.backdrop` |

## Similar plugins

- [presenting.nvim](https://github.com/sotte/presenting.nvim)
- [present.nvim](https://github.com/tjdevries/present.nvim)

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md) and [CHANGELOG.md](CHANGELOG.md).
