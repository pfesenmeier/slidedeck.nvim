-- The `:Slidedeck` command, without setup. The module loads when it runs.
if vim.g.loaded_slidedeck then return end
vim.g.loaded_slidedeck = true

vim.api.nvim_create_user_command(
  'Slidedeck',
  function(o) require('slidedeck').toggle(o.args ~= '' and o.args or nil) end,
  {
    nargs = '?',
    complete = 'file',
    desc = 'Toggle a presentation of a Markdown file',
  }
)
