-- Autocmds are automatically loaded on the VeryLazy event
-- Default autocmds that are always set: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/autocmds.lua
-- Add any additional autocmds here

-- Windows Terminal does not announce a light/dark switch. Ask for the background
-- color again when the window gets the focus; Neovim sets 'background' from the reply.
vim.api.nvim_create_autocmd("FocusGained", {
  callback = function()
    vim.api.nvim_ui_send("\027]11;?\007")
  end,
})
