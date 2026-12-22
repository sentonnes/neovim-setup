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

-- Give unfocused windows a slightly different background, so the focused pane stands out.
-- Uses Neovim's built-in NormalNC group instead of swapping 'winhighlight' per window,
-- which would overwrite the highlights that plugins set on their own windows and floats.

--- Light backgrounds get darker, dark ones get lighter, so the shift is visible on both.
local function shifted(bg)
  local r = math.floor(bg / 65536) % 256
  local g = math.floor(bg / 256) % 256
  local b = bg % 256
  local luminance = (r * 299 + g * 587 + b * 114) / 1000
  local delta = luminance < 128 and 12 or -18
  local function clamp(v)
    return math.max(0, math.min(255, v))
  end
  return clamp(r + delta) * 65536 + clamp(g + delta) * 256 + clamp(b + delta)
end

local function set_inactive_window_highlight()
  -- nvim_set_hl replaces the whole group, so it keeps Normal's foreground.
  -- A transparent background (no bg) has nothing to shift.
  local normal = vim.api.nvim_get_hl(0, { name = "Normal", link = false })
  if normal.bg then
    vim.api.nvim_set_hl(0, "NormalNC", { fg = normal.fg, bg = shifted(normal.bg) })
  end
end

-- The snacks explorer draws its list and input as floats, which ignore NormalNC, and snacks rebuilds
-- their 'winhighlight' itself. So dim its highlight groups instead while focus is outside a picker.
-- Popup pickers use the same groups, but they always have focus while they're open.
local PICKER_GROUPS = { "SnacksPickerList", "SnacksPickerInput" }
local picker_saved = nil -- the groups' own definitions while dimmed, so they can be put back

local function dim_explorer(dim)
  if dim and not picker_saved then
    local float = vim.api.nvim_get_hl(0, { name = "NormalFloat", link = false })
    if not float.bg then
      return
    end
    picker_saved = {}
    for _, name in ipairs(PICKER_GROUPS) do
      local def = vim.api.nvim_get_hl(0, { name = name })
      -- Snacks only defines these when the first picker opens; leave them for snacks until then
      if next(def) then
        picker_saved[name] = def
        vim.api.nvim_set_hl(0, name, { fg = float.fg, bg = shifted(float.bg) })
      end
    end
  elseif not dim and picker_saved then
    for name, def in pairs(picker_saved) do
      -- Snacks defines these with default = true, which would stop them replacing the dimmed version
      def.default = nil
      vim.api.nvim_set_hl(0, name, def)
    end
    picker_saved = nil
  end
end

--- Dim the explorer unless focus is in a snacks picker. Scheduled, so snacks has finished
--- opening its windows and setting their filetypes first.
local function update_explorer_dim()
  vim.schedule(function()
    -- Other floats (notifications, popups) don't change which side has focus
    if vim.api.nvim_win_get_config(0).relative ~= "" and not vim.bo.filetype:find("^snacks_picker") then
      return
    end
    dim_explorer(not vim.bo.filetype:find("^snacks_"))
  end)
end

-- The colorscheme is already applied before this file loads on VeryLazy, so set it now as well
set_inactive_window_highlight()
local inactive_group = vim.api.nvim_create_augroup("inactive_window_highlight", { clear = true })
vim.api.nvim_create_autocmd("ColorScheme", {
  group = inactive_group,
  callback = function()
    picker_saved = nil -- the new colorscheme has replaced the dimmed groups
    set_inactive_window_highlight()
    update_explorer_dim()
  end,
})
vim.api.nvim_create_autocmd({ "WinEnter", "BufEnter", "FileType" }, {
  group = inactive_group,
  callback = update_explorer_dim,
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
          -- try_lint always lints the current buffer, so make each buffer current in turn
          vim.api.nvim_buf_call(buf, function()
            pcall(lint.try_lint)
          end)
        end
      end
    end
  end,
})
