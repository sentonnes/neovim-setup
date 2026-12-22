-- Headless startup smoke test for this config.
-- Usage (from the repo root): nvim --headless "+luafile scripts/smoke.lua"
-- Fails if any error was reported once lazy-loaded (VeryLazy) modules have run.

-- lazy.nvim fires VeryLazy after UIEnter, which never happens without a UI. Fire it here,
-- so LazyVim loads config/keymaps.lua and config/autocmds.lua and errors in them are caught.
vim.api.nvim_exec_autocmds("User", { pattern = "VeryLazy", modeline = false })

vim.defer_fn(function()
  local messages = vim.api.nvim_exec2("messages", { output = true }).output
  if messages:find("E%d+:") or messages:find("Error") then
    io.stdout:write("STARTUP ERRORS:\n", messages, "\n")
    vim.cmd("cquit 1")
  else
    io.stdout:write("STARTUP OK\n")
    vim.cmd("qall!")
  end
end, 5000)
