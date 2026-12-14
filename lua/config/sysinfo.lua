-- Lightweight system monitor float (CPU / memory), refreshes every second.
-- Commands: :SysInfo (toggle), :SysInfoOpen, :SysInfoClose
local uv = vim.uv
local M = { win = nil, buf = nil, timer = nil, prev = nil }

local REFRESH_MS = 1000
local WIDTH = 50

local function gb(b)
  return string.format("%.2f GB", b / 1024 ^ 3)
end

-- Sum CPU times across all cores
local function cpu_sample()
  local idle, total = 0, 0
  for _, c in ipairs(uv.cpu_info() or {}) do
    local t = c.times
    idle = idle + t.idle
    total = total + t.user + t.nice + t.sys + t.idle + t.irq
  end
  return { idle = idle, total = total }
end

local function cpu_usage()
  local cur = cpu_sample()
  local pct = 0
  if M.prev then
    local d_total = cur.total - M.prev.total
    local d_idle = cur.idle - M.prev.idle
    if d_total > 0 then
      pct = (1 - d_idle / d_total) * 100
    end
  end
  M.prev = cur
  return pct
end

local function bar(pct, width)
  local filled = math.max(0, math.min(width, math.floor(pct / 100 * width + 0.5)))
  return "[" .. string.rep("█", filled) .. string.rep("░", width - filled) .. "]"
end

local function lines()
  local total, free = uv.get_total_memory(), uv.get_free_memory()
  local used = total - free
  local mem_pct = used / total * 100
  local cpu_pct = cpu_usage()
  return {
    string.format(" CPU  %s %5.1f%%", bar(cpu_pct, 30), cpu_pct),
    string.format(" MEM  %s %5.1f%%", bar(mem_pct, 30), mem_pct),
    string.format(" Mem: %s / %s", gb(used), gb(total)),
    string.format(" Nvim RSS: %s", gb(uv.resident_set_memory())),
    string.format(" Uptime: %.1f h", uv.uptime() / 3600),
  }
end

function M.is_open()
  return M.win ~= nil and vim.api.nvim_win_is_valid(M.win)
end

function M.close()
  if M.timer then
    M.timer:stop()
    M.timer:close()
    M.timer = nil
  end
  if M.is_open() then
    vim.api.nvim_win_close(M.win, true)
  end
  M.win, M.buf, M.prev = nil, nil, nil
end

function M.open()
  if M.is_open() then
    return
  end
  M.buf = vim.api.nvim_create_buf(false, true)
  vim.bo[M.buf].bufhidden = "wipe"
  M.win = vim.api.nvim_open_win(M.buf, false, {
    relative = "editor",
    style = "minimal",
    border = "rounded",
    title = " System ",
    title_pos = "center",
    width = WIDTH,
    height = 5,
    -- bottom-left corner: above the statusline and cmdline (+2 for the border)
    row = math.max(0, vim.o.lines - vim.o.cmdheight - 5 - 3),
    col = 0,
    focusable = false,
    zindex = 50,
  })

  cpu_usage() -- prime the first sample
  M.timer = uv.new_timer()
  M.timer:start(
    0,
    REFRESH_MS,
    vim.schedule_wrap(function()
      if not (M.buf and vim.api.nvim_buf_is_valid(M.buf)) then
        return M.close()
      end
      vim.api.nvim_buf_set_lines(M.buf, 0, -1, false, lines())
    end)
  )
end

function M.toggle()
  if M.is_open() then
    M.close()
  else
    M.open()
  end
end

vim.api.nvim_create_user_command("SysInfo", M.toggle, { desc = "Toggle system info float" })
vim.api.nvim_create_user_command("SysInfoOpen", M.open, { desc = "Open system info float" })
vim.api.nvim_create_user_command("SysInfoClose", M.close, { desc = "Close system info float" })
vim.keymap.set("n", "<leader>uM", M.toggle, { desc = "Toggle System Monitor" })

-- Make sure the timer is cleaned up on exit
vim.api.nvim_create_autocmd("VimLeavePre", { callback = M.close })

return M
