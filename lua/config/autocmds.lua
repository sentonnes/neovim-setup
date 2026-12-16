-- Autocmds are automatically loaded on the VeryLazy event
-- Default autocmds that are always set: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/autocmds.lua
--
-- Add any additional autocmds here
-- with `vim.api.nvim_create_autocmd`
--
-- Or remove existing autocmds by their group name (which is prefixed with `lazyvim_` for the defaults)
-- e.g. vim.api.nvim_del_augroup_by_name("lazyvim_wrap_spell")

-- On startup with no file arguments (`nvim` or `nvim .`): restore the
-- persistence.nvim session if there is one, otherwise open the repo's README.
local function startup_open()
  -- Handle `nvim` (no args) and `nvim <dir>` (single directory arg)
  local argc = vim.fn.argc()
  local dir_arg = argc == 1 and vim.fn.isdirectory(vim.fn.argv(0)) == 1
  if argc ~= 0 and not dir_arg then
    return
  end

  if dir_arg then
    local dir = vim.fn.fnamemodify(vim.fn.argv(0), ":p")
    local dir_buf = vim.api.nvim_get_current_buf()
    vim.cmd.cd(vim.fn.fnameescape(dir))
    vim.cmd("silent! argdelete *")
    -- Drop the directory buffer (netrw/explorer) so it doesn't linger
    vim.schedule(function()
      if
        vim.api.nvim_buf_is_valid(dir_buf)
        and vim.api.nvim_buf_get_name(dir_buf):gsub("[/\\]$", "") == dir:gsub("[/\\]$", "")
      then
        pcall(vim.api.nvim_buf_delete, dir_buf, { force = true })
      end
    end)
  end

  -- 1. Try to restore the session for this directory
  pcall(function()
    require("persistence").load()
  end)

  -- 2. If no real file got opened, open the README (case-insensitive)
  local cur = vim.api.nvim_buf_get_name(0)
  if cur ~= "" and vim.fn.isdirectory(cur) == 0 and vim.bo.buftype == "" then
    return
  end
  for _, name in ipairs(vim.fn.readdir(vim.fn.getcwd())) do
    if name:lower():match("^readme%.") or name:lower() == "readme" then
      vim.cmd.edit(vim.fn.fnameescape(name))
      return
    end
  end
end

-- LazyVim loads this file on VeryLazy when started without args, which is
-- *after* VimEnter, so run immediately if VimEnter has already happened.
-- After the session/README replaces the snacks dashboard, snacks' "snacks_dashboard"
-- augroup can outlive the dashboard (e.g. its buffer was wiped while autocmds were
-- suppressed, so its BufWipeout cleanup never ran). Its WinResized handler then calls
-- nvim_win_get_width on a dead window, giving "Invalid window id" when splits open
-- (e.g. CodeCompanion). If no window shows the dashboard, drop the augroup and any
-- hidden dashboard buffers.
local function cleanup_dashboard()
  for _, win in ipairs(vim.api.nvim_list_wins()) do
    if vim.bo[vim.api.nvim_win_get_buf(win)].filetype == "snacks_dashboard" then
      return -- dashboard is genuinely on screen (no session/README), leave it alone
    end
  end
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_valid(buf) and vim.bo[buf].filetype == "snacks_dashboard" then
      pcall(vim.api.nvim_buf_delete, buf, { force = true })
    end
  end
  pcall(vim.api.nvim_del_augroup_by_name, "snacks_dashboard")
end

local function startup()
  startup_open()
  vim.schedule(cleanup_dashboard)
end

if vim.v.vim_did_enter == 1 then
  startup()
else
  vim.api.nvim_create_autocmd("VimEnter", {
    group = vim.api.nvim_create_augroup("startup_open", { clear = true }),
    callback = startup,
    nested = true, -- allow this autocmd to trigger other autocmds (e.g. BufEnter, FileType)
  })
end

-- Highlight the currently active window/split with a slightly different
-- background so it's easy to tell at a glance which pane has focus.
-- Works by defining a custom "ActiveWindow" highlight group (derived from
-- Normal, but a touch lighter/darker) and swapping `winhighlight` on
-- WinEnter/WinLeave.
local function set_active_window_highlight()
  local normal = vim.api.nvim_get_hl(0, { name = "Normal" })
  if not normal.bg then
    return
  end

  -- Nudge the background brightness up or down depending on how dark/light
  -- the current colorscheme's background is, so it works with both.
  local bg = normal.bg
  local r = math.floor(bg / 65536) % 256
  local g = math.floor(bg / 256) % 256
  local b = bg % 256
  local luminance = (r * 299 + g * 587 + b * 114) / 1000
  local delta = luminance < 128 and 12 or -18

  local function clamp(v)
    return math.max(0, math.min(255, v))
  end

  r, g, b = clamp(r + delta), clamp(g + delta), clamp(b + delta)
  local new_bg = r * 65536 + g * 256 + b

  vim.api.nvim_set_hl(0, "ActiveWindow", { bg = new_bg })
end

local active_window_group = vim.api.nvim_create_augroup("active_window_highlight", { clear = true })

vim.api.nvim_create_autocmd({ "ColorScheme", "VimEnter" }, {
  group = active_window_group,
  callback = set_active_window_highlight,
})

vim.api.nvim_create_autocmd({ "WinEnter", "BufWinEnter" }, {
  group = active_window_group,
  callback = function()
    vim.wo.winhighlight = "Normal:ActiveWindow,NormalNC:Normal"
  end,
})

vim.api.nvim_create_autocmd("WinLeave", {
  group = active_window_group,
  callback = function()
    vim.wo.winhighlight = ""
  end,
})

-- CodeCompanion -> Windows Terminal notifications.
-- Uses OSC 9;4 (taskbar/tab progress indicator), which persists until cleared,
-- plus a BEL for the flash. States: 0=clear, 3=indeterminate, 4=warning(yellow).
local function term_send(s)
  if vim.api.nvim_ui_send then
    pcall(vim.api.nvim_ui_send, s) -- Neovim 0.12+: raw bytes to the TUI terminal
  else
    io.stdout:write(s)
    io.stdout:flush()
  end
end

local function progress(state, pct)
  term_send(string.format("\27]9;4;%d;%d\27\\", state, pct or 0))
end

local cc_group = vim.api.nvim_create_augroup("codecompanion_notify", { clear = true })
local cc_pending = false

vim.api.nvim_create_autocmd("User", {
  group = cc_group,
  pattern = "CodeCompanionRequestStarted",
  callback = function()
    cc_pending = false
    progress(3) -- spinning indicator while working
  end,
})

vim.api.nvim_create_autocmd("User", {
  group = cc_group,
  pattern = "CodeCompanionRequestFinished",
  callback = function()
    cc_pending = true
    progress(4, 100) -- full yellow ring on tab + taskbar, stays until cleared
    term_send("\a")
  end,
})

-- Clear the indicator once you're back in Neovim
vim.api.nvim_create_autocmd({ "FocusGained", "CursorMoved", "CursorMovedI", "InsertEnter", "WinEnter", "BufEnter" }, {
  group = cc_group,
  callback = function()
    if cc_pending then
      cc_pending = false
      progress(0)
      vim.cmd("redraw") -- force the queued escape sequence to be flushed to the terminal
    end
  end,
})

-- Terraform's `terraform validate` (run via nvim-lint's `terraform_validate`)
-- checks the *whole module*, but nvim-lint only applies the resulting
-- diagnostics to the buffer that triggered the lint (the file you just saved).
-- That leaves other already-open .tf/.hcl buffers showing stale (red) errors
-- even after the real problem has been fixed elsewhere in the module.
--
-- To fix this, whenever a terraform/hcl buffer is saved, re-run the linter on
-- every other loaded terraform/hcl buffer as well, so the whole directory's
-- diagnostics get refreshed together.
vim.api.nvim_create_autocmd("BufWritePost", {
  group = vim.api.nvim_create_augroup("terraform_relint_all", { clear = true }),
  pattern = { "*.tf", "*.tfvars", "*.hcl" },
  callback = function()
    local ok, lint = pcall(require, "lint")
    if not ok then
      return
    end
    for _, buf in ipairs(vim.api.nvim_list_bufs()) do
      if vim.api.nvim_buf_is_loaded(buf) then
        local ft = vim.bo[buf].filetype
        if ft == "terraform" or ft == "hcl" or ft == "terraform-vars" then
          -- try_lint accepts an optional bufnr in recent nvim-lint versions;
          -- fall back to switching buffers if the installed version doesn't.
          local lint_ok = pcall(lint.try_lint, nil, { buf = buf })
          if not lint_ok then
            vim.api.nvim_buf_call(buf, function()
              pcall(lint.try_lint)
            end)
          end
        end
      end
    end
  end,
})
