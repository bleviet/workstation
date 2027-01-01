-- Status line for colors/github.lua, found by its name. The colors lualine would
-- derive by itself are too pale in light mode.
local function color(group, key)
  return ("#%06x"):format(vim.api.nvim_get_hl(0, { name = group, link = false })[key])
end

local bg, fg, side = color("Normal", "bg"), color("Normal", "fg"), color("StatusLine", "bg")
local function mode(group)
  local accent = color(group, "fg")
  return { a = { fg = bg, bg = accent, gui = "bold" }, b = { fg = accent, bg = side }, c = { fg = fg, bg = side } }
end

return {
  normal = mode("Directory"),
  insert = mode("Added"),
  visual = mode("Function"),
  replace = mode("Removed"),
  command = mode("Type"),
  terminal = mode("Added"),
  inactive = mode("Comment"),
}
