-- Logs one JSON line per CodeCompanion Copilot request: cost, repo and the tools involved.
-- Records names and sizes only, never prompts, tool arguments or tool output.
-- Drop-in: save as lua/plugins/copilot_credit_log.lua, no other edit is needed.

local SCHEMA_VERSION = 1
local LOG_FILE = vim.fs.joinpath(vim.fn.stdpath("data"), "copilot-cost.jsonl")
local BUILTIN = "builtin" -- server name used for CodeCompanion's own (non-MCP) tools

local function server_of(name)
  local tools = require("codecompanion.mcp").get_registered_tools()
  return vim.tbl_get(tools, name, "opts", "_mcp_info", "server") or BUILTIN
end

local function decode(text)
  local ok, value = pcall(vim.json.decode, text, { luanil = { object = true } })
  return ok and type(value) == "table" and value or nil
end

--- "git@host:org/app.git", "https://user:tok@host/org/app" and Azure DevOps SSH URLs -> "host/org/app".
--- Credentials are dropped here, so a token in a remote URL never reaches the log.
local function repo_key(url)
  local scp = not url:find("://", 1, true)
  local key = url:gsub("^%a[%w+.-]*://", ""):gsub("^[^/@]*@", ""):gsub("/+$", ""):gsub("%.git$", "")
  if scp then
    key = key:gsub(":", "/", 1)
  end
  local org, project, repo = key:match("^ssh%.dev%.azure%.com/v3/([^/]+)/([^/]+)/([^/]+)$")
  if org then
    key = string.format("dev.azure.com/%s/%s/_git/%s", org, project, repo)
  end
  return key:lower()
end

--- Tool definitions sent with this request, totalled per MCP server.
local function offered(tools)
  local totals = {}
  for _, set in pairs(tools or {}) do
    for _, schema in pairs(set) do
      -- Chat Completions nests the name under "function"; the Responses API does not
      local def = schema["function"] or schema
      if type(def.name) == "string" then
        local server = server_of(def.name)
        totals[server] = totals[server] or { tools = 0, chars = 0 }
        totals[server].tools = totals[server].tools + 1
        totals[server].chars = totals[server].chars + #vim.json.encode(schema)
      end
    end
  end
  return totals
end

--- Tool results carried in this request, including ones re-sent from earlier turns,
--- plus the size of all message text.
local function measure(messages)
  local results, chars = {}, 0
  for _, message in ipairs(messages or {}) do
    local size = type(message.content) == "string" and #message.content or 0
    chars = chars + size
    local call_id = vim.tbl_get(message, "tools", "call_id")
    if call_id then
      local name = message.tools.name or "unknown"
      table.insert(results, { name = name, server = server_of(name), call_id = call_id, chars = size })
    end
  end
  return results, chars
end

local function add_requested(record, seen, key, name)
  if type(name) == "string" and name ~= "" and not seen[key] then
    seen[key] = true
    table.insert(record.requested, { name = name, server = server_of(name) })
  end
end

--- Add one decoded reply chunk (cost, usage, requested tools) to the record.
--- Handles both Chat Completions and the Responses API, which Copilot uses for some models.
local function take(chunk, record, seen)
  -- Responses API stream events wrap the reply in "response"; Chat Completions chunks do not
  local reply = type(chunk.response) == "table" and chunk.response or chunk
  record.model = reply.model or record.model
  record.response_id = reply.id or record.response_id
  record.usage = reply.usage or record.usage
  local copilot_usage = chunk.copilot_usage or reply.copilot_usage
  if type(copilot_usage) == "table" then
    record.nano_aiu = copilot_usage.total_nano_aiu
    record.token_details = copilot_usage.token_details
  end
  -- Chat Completions: tool calls sit in choices
  for _, choice in ipairs(reply.choices or {}) do
    local calls = vim.tbl_get(choice, "delta", "tool_calls") or vim.tbl_get(choice, "message", "tool_calls")
    for position, call in ipairs(calls or {}) do
      -- A streamed call is identified by its index; a whole message has ids instead
      local key = call.index ~= nil and ("i" .. call.index) or call.id or ("p" .. position)
      add_requested(record, seen, key, vim.tbl_get(call, "function", "name"))
    end
  end
  -- Responses API: tool calls are "function_call" output items, streamed one by one and repeated at the end
  local items = type(chunk.item) == "table" and { chunk.item } or reply.output
  for position, item in ipairs(type(items) == "table" and items or {}) do
    if type(item) == "table" and item.type == "function_call" then
      add_requested(record, seen, "c" .. tostring(item.call_id or item.id or position), item.name)
    end
  end
end

--- A reply is either one JSON document or a stream of "data: {...}" lines.
local function read_reply(body, record)
  local seen = {}
  local whole = decode(body)
  if whole then
    return take(whole, record, seen)
  end
  for line in vim.gsplit(body, "\n", { plain = true }) do
    local chunk = decode((line:gsub("^data:%s*", "")))
    if chunk then
      take(chunk, record, seen)
    end
  end
end

local function write(record)
  local file = io.open(LOG_FILE, "a")
  if file then
    file:write(vim.json.encode(record), "\n")
    file:close()
  end
end

local function finish(data, context)
  local record = {
    schema_version = SCHEMA_VERSION,
    ts = os.date("!%Y-%m-%dT%H:%M:%SZ"),
    pid = vim.uv.os_getpid(), -- tells parallel Neovim instances apart
    source = "codecompanion",
    cwd = context.cwd,
    http_status = data.status,
    messages_chars = context.messages_chars,
    requested = {},
  }
  -- Empty collections are left out, so the file never mixes {} and [] for "nothing"
  record.offered = next(context.offered or {}) and context.offered or nil
  record.results_sent = next(context.results or {}) and context.results or nil
  read_reply(data.body, record)
  record.requested = next(record.requested) and record.requested or nil
  record.cost_status = type(record.nano_aiu) == "number" and "exact" or "missing"
  -- Async, so a slow git never stalls the UI
  vim.system({ "git", "-C", context.cwd, "remote", "get-url", "origin" }, { text = true }, function(res)
    vim.schedule(function()
      local url = res.code == 0 and vim.trim(res.stdout) or ""
      record.repo = url ~= "" and repo_key(url) or ("local/" .. vim.fs.basename(context.cwd))
      write(record)
    end)
  end)
end

--- The stock Copilot adapter with logging around it. Logging errors never break a request.
local function copilot_logged()
  local base = require("codecompanion.adapters.http.copilot")
  return require("codecompanion.adapters").extend("copilot", {
    handlers = {
      setup = function(self)
        -- Taken now, so a later :cd can't move the cost to another repo
        self._log = { cwd = vim.fn.getcwd() }
        return base.handlers.setup(self)
      end,
      form_messages = function(self, messages)
        local ok, results, chars = pcall(measure, messages)
        if ok and self._log then
          self._log.results, self._log.messages_chars = results, chars
        end
        return base.handlers.form_messages(self, messages)
      end,
      form_tools = function(self, tools)
        local ok, value = pcall(offered, tools)
        if ok and self._log then
          self._log.offered = value
        end
        return base.handlers.form_tools(self, tools)
      end,
      on_exit = function(self, data)
        if self._log and data and data.body then
          pcall(finish, data, self._log)
        end
        return base.handlers.on_exit(self, data)
      end,
    },
  })
end

-- Merges with plugins/codecompanion.lua; only adapters.http.copilot is set here
return {
  "olimorris/codecompanion.nvim",
  opts = function(_, opts)
    opts.adapters = opts.adapters or {}
    opts.adapters.http = opts.adapters.http or {}
    opts.adapters.http.copilot = copilot_logged
  end,
}
