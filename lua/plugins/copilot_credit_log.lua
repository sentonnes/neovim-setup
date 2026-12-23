-- Logs one JSON line per CodeCompanion Copilot request: cost, repo and the tools involved.
-- Records names and sizes only, never prompts, tool arguments or tool output.
-- Drop-in: save as lua/plugins/copilot_credit_log.lua, no other edit is needed.
--
-- Schema 2 adds: interaction (chat / inline / other / background), chat_bufnr and user_messages
-- (together they group a question with its tool round-trips), duration_ms and model_requested.
-- The line format is described in docs/copilot-cost.schema.json. Update it when you change a field.

--
-- Schema 3 adds kind: "request" (the lines above) or "edit" (one line per file-changing tool call,
-- with the file's filetype and the lines the agent added and deleted; never the path or content).

local SCHEMA_VERSION = 3
local LOG_FILE = vim.fs.joinpath(vim.fn.stdpath("data"), "copilot-cost.jsonl")
local BUILTIN = "builtin" -- server name used for CodeCompanion's own (non-MCP) tools
local GROUP = "copilot_credit_log" -- augroup, (re)created in copilot_logged

-- Tools whose "filepath" argument names a file they change
local EDIT_TOOLS = { edit_file = true, create_file = true, overwrite_file = true, delete_file = true }

-- The request whose setup just ran. CodeCompanion fires RequestStarted for it in the same call,
-- before anything else can run, so the event can be matched to it safely.
local pending = nil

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
--- plus the size of all message text and the number of user messages.
--- Tool round-trips add tool messages but no user ones, so the user count stays the same within one question.
local function measure(messages)
  local results, chars, users = {}, 0, 0
  for _, message in ipairs(messages or {}) do
    local size = type(message.content) == "string" and #message.content or 0
    chars = chars + size
    if message.role == "user" then
      users = users + 1
    end
    local call_id = vim.tbl_get(message, "tools", "call_id")
    if call_id then
      local name = message.tools.name or "unknown"
      table.insert(results, { name = name, server = server_of(name), call_id = call_id, chars = size })
    end
  end
  return results, chars, users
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

--- Fill in record.repo from cwd's git remote, then write the line.
local function write_with_repo(record, cwd)
  local function save(url)
    record.repo = url ~= "" and repo_key(url) or ("local/" .. vim.fs.basename(cwd))
    write(record)
  end
  -- vim.system throws if git can't be found, which would lose the whole line
  if vim.fn.executable("git") ~= 1 then
    return save("")
  end
  -- Async, so a slow git never stalls the UI
  vim.system({ "git", "-C", cwd, "remote", "get-url", "origin" }, { text = true }, function(res)
    vim.schedule(function()
      save(res.code == 0 and vim.trim(res.stdout) or "")
    end)
  end)
end

local function finish(data, context)
  local record = {
    schema_version = SCHEMA_VERSION,
    kind = "request",
    ts = os.date("!%Y-%m-%dT%H:%M:%SZ"),
    pid = vim.uv.os_getpid(), -- tells parallel Neovim instances apart
    source = "codecompanion",
    cwd = context.cwd,
    http_status = data.status,
    -- Silent requests (chat titles, compaction, tool approval checks) fire no event: call them "background".
    -- An event without an interaction (e.g. :CodeCompanionCmd) is "other".
    interaction = context.interaction or (context.event_seen and "other" or "background"),
    chat_bufnr = context.interaction == "chat" and context.bufnr or nil,
    user_messages = context.user_messages,
    duration_ms = context.started and math.floor((vim.uv.hrtime() - context.started) / 1e6) or nil,
    model_requested = context.model_requested,
    messages_chars = context.messages_chars,
    requested = {},
  }
  -- Empty collections are left out, so the file never mixes {} and [] for "nothing"
  record.offered = next(context.offered or {}) and context.offered or nil
  record.results_sent = next(context.results or {}) and context.results or nil
  read_reply(data.body, record)
  record.requested = next(record.requested) and record.requested or nil
  record.cost_status = type(record.nano_aiu) == "number" and "exact" or "missing"
  write_with_repo(record, context.cwd)
end

--- The file's text as the agent sees it: the loaded buffer if there is one, else the file on disk.
--- nil when the file doesn't exist.
local function snapshot(path)
  local bufnr = vim.fn.bufnr(path)
  if bufnr ~= -1 and vim.api.nvim_buf_is_loaded(bufnr) then
    return table.concat(vim.api.nvim_buf_get_lines(bufnr, 0, -1, false), "\n") .. "\n"
  end
  local file = io.open(path, "rb")
  if not file then
    return nil
  end
  local text = file:read("*a"):gsub("\r\n", "\n")
  file:close()
  return text
end

--- Lines added and deleted between two snapshots.
local function count_lines(before, after)
  local diff = (vim.text and vim.text.diff) or vim.diff
  local added, deleted = 0, 0
  for _, hunk in ipairs(diff(before or "", after or "", { result_type = "indices" }) or {}) do
    deleted = deleted + hunk[2]
    added = added + hunk[4]
  end
  return added, deleted
end

local function edit_target(args)
  args = type(args) == "string" and decode(args) or args
  local path = type(args) == "table" and args.filepath
  if type(path) ~= "string" or path == "" then
    return nil
  end
  return vim.fs.normalize(vim.fn.fnamemodify(path, ":p"))
end

--- Snapshot a file when a file-changing tool starts, and log the line difference when it finishes.
--- A rejected or failed edit logs 0 added and 0 deleted.
local function watch_tool_edits()
  local before = {} -- chat bufnr -> { path, text, started, cwd }

  vim.api.nvim_create_autocmd("User", {
    group = GROUP,
    pattern = "CodeCompanionToolStarted",
    callback = function(args)
      local data = args.data or {}
      if not EDIT_TOOLS[data.tool] then
        return
      end
      pcall(function()
        local path = edit_target(data.args)
        if path then
          before[data.bufnr or 0] =
            { path = path, text = snapshot(path), started = vim.uv.hrtime(), cwd = vim.fn.getcwd() }
        end
      end)
    end,
  })

  vim.api.nvim_create_autocmd("User", {
    group = GROUP,
    pattern = "CodeCompanionToolFinished",
    callback = function(args)
      local data = args.data or {}
      local start = before[data.bufnr or 0]
      if not EDIT_TOOLS[data.name] or not start then
        return
      end
      before[data.bufnr or 0] = nil
      pcall(function()
        local after = snapshot(start.path)
        local added, deleted = count_lines(start.text, after)
        write_with_repo({
          schema_version = SCHEMA_VERSION,
          kind = "edit",
          ts = os.date("!%Y-%m-%dT%H:%M:%SZ"),
          pid = vim.uv.os_getpid(),
          source = "codecompanion",
          cwd = start.cwd,
          chat_bufnr = data.bufnr,
          tool = data.name,
          filetype = vim.filetype.match({ filename = start.path }) or "unknown",
          lines_added = added,
          lines_deleted = deleted,
          file_created = start.text == nil and after ~= nil or nil,
          file_deleted = start.text ~= nil and after == nil or nil,
          duration_ms = math.floor((vim.uv.hrtime() - start.started) / 1e6),
        }, start.cwd)
      end)
    end,
  })
end

--- Attach the chat/inline details from CodeCompanion's RequestStarted event to the request it belongs to.
local function watch_request_events()
  vim.api.nvim_create_autocmd("User", {
    group = GROUP,
    pattern = "CodeCompanionRequestStarted",
    callback = function(args)
      local data = args.data or {}
      if pending and vim.tbl_get(data, "adapter", "name") == pending.adapter_name then
        pending.event_seen = true
        pending.interaction = data.interaction
        pending.bufnr = data.bufnr
      end
      pending = nil
    end,
  })
end

--- The stock Copilot adapter with logging around it. Logging errors never break a request.
local function copilot_logged()
  local base = require("codecompanion.adapters.http.copilot")
  -- Cleared first, so resolving the adapter again never adds duplicate autocmds
  vim.api.nvim_create_augroup("copilot_credit_log", { clear = true })
  pcall(watch_request_events)
  pcall(watch_tool_edits)

  local function on_setup(self)
    -- Taken now, so a later :cd can't move the cost to another repo
    self._log = { cwd = vim.fn.getcwd(), started = vim.uv.hrtime(), adapter_name = self.name }
    pending = self._log
  end
  local function on_messages(self, messages)
    local ok, results, chars, users = pcall(measure, messages)
    if ok and self._log then
      self._log.results, self._log.messages_chars, self._log.user_messages = results, chars, users
    end
  end
  local function on_tools(self, tools)
    local ok, value = pcall(offered, tools)
    if ok and self._log then
      self._log.offered = value
    end
  end
  local function on_done(self, data)
    if self._log and data and data.body then
      -- Resolved here, after setup has finished configuring this request's adapter
      local ok, model = pcall(require("codecompanion.adapters.utils").resolve_model, self)
      self._log.model_requested = ok and type(model) == "string" and model ~= "" and model or nil
      pcall(finish, data, self._log)
    end
  end

  -- Hook whichever handler format the stock adapter uses. CodeCompanion treats an adapter as one or the
  -- other, so adding new-style names to an old-style adapter would hide all of its old-style handlers.
  local h = base.handlers
  if h.lifecycle or h.request or h.response then
    -- New format: grouped by stage, each handler takes one args table
    local lifecycle, request = h.lifecycle or {}, h.request or {}
    return require("codecompanion.adapters").extend("copilot", {
      handlers = {
        lifecycle = {
          setup = function(self)
            on_setup(self)
            return lifecycle.setup and lifecycle.setup(self)
          end,
          on_exit = function(self, args)
            on_done(self, args and args.data)
            return lifecycle.on_exit and lifecycle.on_exit(self, args)
          end,
        },
        request = {
          build_messages = function(self, args)
            on_messages(self, args and args.messages)
            return request.build_messages and request.build_messages(self, args)
          end,
          build_tools = function(self, args)
            on_tools(self, args and args.tools)
            return request.build_tools and request.build_tools(self, args)
          end,
        },
      },
    })
  end

  -- Old flat format (what the Copilot adapter uses today): positional arguments
  return require("codecompanion.adapters").extend("copilot", {
    handlers = {
      setup = function(self)
        on_setup(self)
        return h.setup(self)
      end,
      form_messages = function(self, messages)
        on_messages(self, messages)
        return h.form_messages(self, messages)
      end,
      form_tools = function(self, tools)
        on_tools(self, tools)
        return h.form_tools(self, tools)
      end,
      on_exit = function(self, data)
        on_done(self, data)
        return h.on_exit(self, data)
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
