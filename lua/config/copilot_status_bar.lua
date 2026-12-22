-- Copilot credit usage for the statusline.
-- Reads `premium_interactions.credits_used` from the (undocumented)
-- /copilot_internal/user endpoint via the GitHub CLI, asynchronously.
-- Per-request cost and repo attribution live in plugins/copilot_credit_log.lua.

local M = {}

local INTERVAL_MS = 20 * 1000 -- refresh every 20 seconds

local state = {
  used = nil, -- latest credits_used (account-wide)
  baseline = nil, -- credits_used when Neovim started (for the session delta)
  reset = nil, -- quota reset date
  model = nil, -- model from the latest CodeCompanion Copilot request
  error = nil,
  busy = false,
}

--- 100 credits = $1. Cents are shown, so a small session delta doesn't round down to $0.
local function fmt(credits)
  return string.format("$%.2f", credits / 100)
end

local function redraw()
  pcall(function()
    require("lualine").refresh()
  end)
end

function M.refresh()
  if state.busy or vim.fn.executable("gh") == 0 then
    return
  end
  state.busy = true
  vim.system({ "gh", "api", "/copilot_internal/user" }, { text = true }, function(res)
    vim.schedule(function()
      state.busy = false
      if res.code ~= 0 then
        state.error = vim.trim(res.stderr or "gh api failed")
        return
      end
      local ok, data = pcall(vim.json.decode, res.stdout)
      local premium = ok and type(data) == "table" and vim.tbl_get(data, "quota_snapshots", "premium_interactions")
      if not (premium and premium.credits_used) then
        state.error = "credits_used not found in response"
        return
      end
      state.error = nil
      state.used = premium.credits_used
      state.reset = data.quota_reset_date
      -- Re-baseline if the period rolled over (count went down)
      if not state.baseline or state.used < state.baseline then
        state.baseline = state.used
      end
      redraw()
    end)
  end)
end

--- Statusline text, e.g. " 🤖 auto $357.20 (+$1.05)"
function M.status()
  if state.error then
    return " 🤖 ⁉️"
  end
  if not state.used then
    return ""
  end
  local text = " 🤖 " .. (state.model and (state.model .. " ") or "") .. fmt(state.used)
  local delta = state.used - (state.baseline or state.used)
  if delta > 0 then
    text = text .. " (+" .. fmt(delta) .. ")"
  end
  return text
end

function M.details()
  if state.error then
    return "Copilot usage error: " .. state.error
  end
  if not state.used then
    return "Copilot usage: not fetched yet"
  end
  return string.format(
    "Copilot credits used this period: %d\nThis session: +%d\nResets: %s",
    state.used,
    state.used - (state.baseline or state.used),
    state.reset or "?"
  )
end

function M.setup()
  if M._started then
    return
  end
  M._started = true
  M.refresh()

  local timer = vim.uv.new_timer()
  timer:start(INTERVAL_MS, INTERVAL_MS, vim.schedule_wrap(M.refresh))

  vim.api.nvim_create_user_command("CopilotUsage", function()
    M.refresh()
    vim.notify(M.details(), vim.log.levels.INFO, { title = "Copilot" })
  end, { desc = "Show Copilot credit usage" })

  local group = vim.api.nvim_create_augroup("copilot_status_bar", { clear = true })

  vim.api.nvim_create_autocmd("User", {
    group = group,
    pattern = "CodeCompanionRequestStarted",
    callback = function(event)
      local adapter = vim.tbl_get(event, "data", "adapter")
      if adapter and adapter.name == "copilot" and type(adapter.model) == "string" and adapter.model ~= "" then
        state.model = adapter.model
        redraw()
      end
    end,
  })

  -- The usage endpoint lags a few seconds behind a finished request
  vim.api.nvim_create_autocmd("User", {
    group = group,
    pattern = "CodeCompanionRequestFinished",
    callback = function()
      vim.defer_fn(M.refresh, 5000)
    end,
  })
end

return M
