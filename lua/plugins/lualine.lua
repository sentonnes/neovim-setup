-- lualine overrides. Adds Copilot credit usage ($) from config/copilot_status_bar.lua
return {
  "nvim-lualine/lualine.nvim",
  opts = function(_, opts)
    local usage = require("config.copilot_status_bar")
    usage.setup()
    opts.sections = opts.sections or {}
    opts.sections.lualine_x = opts.sections.lualine_x or {}
    table.insert(opts.sections.lualine_x, 1, {
      usage.status,
      cond = function()
        return usage.status() ~= ""
      end,
    })
  end,
}
