-- Headless startup smoke test for this config.
-- Usage (from the repo root): nvim --headless "+luafile scripts/smoke.lua"
-- Waits for lazy-loaded (VeryLazy) modules, then fails if any error was reported.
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
