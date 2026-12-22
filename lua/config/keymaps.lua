-- Keymaps are automatically loaded on the VeryLazy event
-- Default keymaps that are always set: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/keymaps.lua
-- Add any additional keymaps here

-- j/k already move by screen line when no count is given (LazyVim default), so counts still match relative numbers.
-- To paste over a selection without overwriting the register, use the built-in visual `P`.

-- Scratch buffers come from snacks: <leader>. toggles one, <leader>S picks a saved one.

vim.keymap.set("n", "<leader>uM", function()
  require("config.sysinfo").toggle()
end, { desc = "Toggle System Monitor" })
