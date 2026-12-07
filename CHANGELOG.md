# Changelog

## Unreleased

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
  `window.backdrop` (default 40, `false` for none) and highlight groups
  `SlidedeckNormal`, `SlidedeckBorder`, `SlidedeckTitle` and
  `SlidedeckBackdrop`.
- Code blocks and inline code drawn by render-markdown.nvim get a subtle
  background in the slides (`SlidedeckCode`, `SlidedeckCodeInline`) instead
  of its `ColorColumn`, and no colored fill around a code block's language.
- New `window.padding` option (default `{ row = 1, col = 2 }`): space
  between the border and the slide. The border and title are drawn on a
  window of their own, with the slide's window inside.
