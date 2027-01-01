return {
  {
    "LazyVim/LazyVim",
    opts = {
      colorscheme = "github", -- colors/github.lua: light or dark, following the terminal
    },
  },
  {
    "folke/snacks.nvim",
    opts = {
      -- lazygit inside Neovim: copied commits get the text color as background otherwise
      lazygit = { theme = { cherryPickedCommitBgColor = { fg = "Whitespace" } } },
    },
  },
}
