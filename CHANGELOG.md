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
- Front matter and the `center` option are gone: slides that start with a
  `#` heading are centered, every other slide is not.
- `get_state()` returns `{ file, slides, index }`.
