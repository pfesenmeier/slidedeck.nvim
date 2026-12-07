# Changelog

## Unreleased

- A `<!-- pause -->` line splits a slide into steps, shown one move at a
  time. `next()` and `prev()` (and their counts) move by steps, `go()`
  shows a slide's first step, and `get_state()` has the `step` shown and
  each slide's `steps`.
- `:Slidedeck` is defined by `plugin/slidedeck.lua`, so it works without
  `setup()`, which now only sets the config and the `Slidedeck` global. The
  resize and color scheme autocommands exist only while the window is open.
- Visual mode keeps `i` and `a` text objects (`viw`, `vap`) and `o` / `O` in
  the slides: only the Visual keys that change text do nothing.
- Going to another window, other than a floating one, closes the
  presentation instead of leaving it over the editor.
- `<PageDown>` and `<PageUp>` move to the next and previous slide by
  default, as presentation remotes send them.
- New `window.fullscreen` option (default `false`): the window fills the
  editor, and 'laststatus', 'showtabline' and 'cmdheight' are 0 while it is
  open.
- In nvright, the slide window is handed to the GUI, which draws it as
  rendered Markdown.
  render-markdown.nvim is turned off for the slides there, so the text
  does not move as it renders just before nvright's drawing replaces it.
- Without a file, `open()`, `toggle()` and `:Slidedeck` bring back the file
  presented last, else `file` from the config, and no longer use the current
  buffer's file. With neither, they warn how to start: `:Slidedeck <file>`.

- Moved from outland.nvim, where it was `outland.presentation`, and before
  that from huey, where it was `huey.presentation`. The module is now
  `require('slidedeck')`, its global `Slidedeck` and its command
  `:Slidedeck` (were `OutlandPresentation` and `:OutlandPresentation`). Its
  help is `:help slidedeck`, and the window's buffer is named
  `slidedeck://slides`.
- Presents one Markdown file instead of a folder: every `#` and `##`
  heading starts a slide. `open()`, `toggle()` and `:Slidedeck` take a
  file, and the `dir` option is now `file` (default: the current buffer's
  file).
- The `center` option and centering are gone: every slide is shown as
  written, from the top left, so Markdown renderers line up.
- Front matter is only read for its `title`, which titles the window in
  place of the file name. It is never a slide.
- The slide buffer cannot be edited: keys that start Insert or Replace mode
  do nothing, and markup stays concealed on the cursor line. With
  render-markdown.nvim, its `anti_conceal` is turned off for the slides.
- `get_state()` returns `{ file, title, slides, index }`; each slide is
  `{ title, lines }`.
- New `heading_gap` option (default 1): blank virtual lines below every
  heading. The window no longer shows `~` past the end of a slide.
- The window has rounded corners when neither `window.border` nor
  'winborder' sets a border (was `'single'`).
- The window has the editor's background (`SlidedeckNormal`, linked to
  `Normal`), and a backdrop darkens the editor behind it. New option
  `window.backdrop` (default 30, `false` for none) and highlight groups
  `SlidedeckNormal`, `SlidedeckBorder`, `SlidedeckTitle` and
  `SlidedeckBackdrop`.
- Code blocks and inline code drawn by render-markdown.nvim get a subtle
  background in the slides (`SlidedeckCode`, `SlidedeckCodeInline`) instead
  of its `ColorColumn`, and no colored fill around a code block's language.
- New `window.padding` option (default `{ row = 1, col = 2 }`): space
  between the border and the slide. The border and title are drawn on a
  window of their own, with the slide's window inside.
