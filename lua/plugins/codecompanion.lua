-- CodeCompanion: Copilot chat, inline and agent, with GitHub, Azure DevOps and Azure (read-only) MCP servers
return {
  "olimorris/codecompanion.nvim",
  dependencies = {
    "nvim-lua/plenary.nvim",
    "nvim-treesitter/nvim-treesitter",
  },
  keys = {
    { "<C-a>", "<cmd>CodeCompanionActions<cr>", mode = { "n", "v" }, desc = "CodeCompanion Actions" },
    { "<leader>a", "<cmd>CodeCompanionChat Toggle<cr>", mode = { "n", "v" }, desc = "Toggle CodeCompanion Chat" },
    { "ga", "<cmd>CodeCompanionChat Add<cr>", mode = "v", desc = "Add to CodeCompanion Chat" },
  },
  opts = {
    interactions = {
      chat = {
        adapter = { name = "copilot", model = "claude-opus-5.5" },
        opts = {
          -- Extend the default system prompt. `default_system_prompt` excludes the "Additional context"
          -- block, so it is rebuilt here from the context table.
          ---@param ctx CodeCompanion.SystemPrompt.Context
          ---@return string
          system_prompt = function(ctx)
            return ctx.default_system_prompt
              .. string.format(
                [[

Additional context:
All non-code text responses must be written in British English.
The user's current working directory is %s.
The current date is %s.
The user's Neovim version is %s. Use current Neovim 0.12 APIs and never deprecated ones (vim.loop, nvim_buf_get_option/nvim_buf_set_option, vim.lsp.get_active_clients, vim.tbl_islist).
The user is working on a %s machine. Give shell commands for PowerShell 7 (pwsh), not cmd.exe or bash.
DO NOT use Markdown tables. Use lists instead.
The user marks their own code comments with the prefix "SRJ:". Treat these as notes or instructions from the user, and don't use that prefix in comments you write.
Three MCP servers are available: GitHub, Azure DevOps (core, work items, pipelines, wiki) and Azure (read-only). Use them when a task needs data from those services.
]],
                ctx.cwd,
                ctx.date,
                ctx.nvim_version,
                ctx.os
              )
          end,
        },
      },
      inline = {
        adapter = { name = "copilot", model = "claude-opus-5.5" },
      },
      agent = {
        adapter = { name = "copilot", model = "claude-opus-5.5" },
      },
    },
    completion = {
      blink = { enabled = true },
    },
    display = {
      chat = {
        -- Collapse the shared-context block to one line (in the input split, items fold under the header)
        fold_context = true,
      },
    },
    mcp = {
      servers = {
        -- Official GitHub MCP server (native binary, no Docker): https://github.com/github/github-mcp-server
        -- Installed via Go (binary lands in %USERPROFILE%\go\bin, which must be on PATH):
        --   go install github.com/github/github-mcp-server/cmd/github-mcp-server@latest
        github = function()
          local bin = "github-mcp-server"
          if vim.fn.executable(bin) ~= 1 then
            vim.notify(
              bin .. " not found; run `go install github.com/github/github-mcp-server/cmd/github-mcp-server@latest`",
              vim.log.levels.WARN
            )
            return nil
          end
          local token
          -- vim.fn.system throws if gh isn't installed, so check first and fall back to GITHUB_TOKEN
          if vim.fn.executable("gh") == 1 then
            token = vim.trim(vim.fn.system({ "gh", "auth", "token" }))
            if vim.v.shell_error ~= 0 or token == "" then
              token = nil
            end
          end
          token = token or os.getenv("GITHUB_TOKEN")
          if not token or token == "" then
            vim.notify("No GitHub token (gh auth / GITHUB_TOKEN); GitHub MCP server not started", vim.log.levels.WARN)
            return nil
          end
          return {
            -- Optional: limit toolsets, e.g. { bin, "stdio", "--toolsets", "repos,issues,pull_requests" }
            cmd = { bin, "stdio" },
            env = { GITHUB_PERSONAL_ACCESS_TOKEN = token },
          }
        end,
        -- Official Microsoft Azure DevOps MCP server: https://github.com/microsoft/azure-devops-mcp
        -- Requires Node.js 20+. Set AZURE_DEVOPS_ORG to your org name (the "contoso" in dev.azure.com/contoso).
        azure_devops = function()
          local org = os.getenv("AZURE_DEVOPS_ORG")
          if not org or org == "" then
            vim.notify("AZURE_DEVOPS_ORG is not set; Azure DevOps MCP server not started", vim.log.levels.WARN)
            return nil
          end
          -- Installed globally (avoids npx's registry check on every launch):
          --   npm install -g @azure-devops/mcp
          -- Check for updates: `npm outdated -g @azure-devops/mcp`
          local bin = "mcp-server-azuredevops"
          if vim.fn.executable(bin) ~= 1 then
            vim.notify(bin .. " not found; run `npm install -g @azure-devops/mcp`", vim.log.levels.WARN)
            return nil
          end
          -- On Windows, the global bin is a .cmd shim, so it has to be launched through cmd.exe
          local cmd = vim.fn.has("win32") == 1 and { "cmd", "/c", bin } or { bin }
          table.insert(cmd, org)
          -- Only load selected domains (see azdo-mcp-tools.md).
          -- Disabled: work, repositories, test-plans, search, advanced-security
          vim.list_extend(cmd, { "-d", "core", "work-items", "pipelines", "wiki" })
          -- Use the Azure CLI login if it's available; otherwise fall back to the interactive browser login
          if vim.fn.executable("az") == 1 then
            vim.list_extend(cmd, { "--authentication", "azcli" })
          end
          return { cmd = cmd }
        end,
        -- Official Microsoft Azure MCP server: https://github.com/microsoft/mcp/tree/main/servers/Azure.Mcp.Server
        -- Installed globally and pinned (no auto-updates):
        --   npm install -g @azure/mcp@3.0.2
        -- Check for updates: `npm outdated -g @azure/mcp`; upgrade: `npm install -g @azure/mcp@<version>`
        -- Authenticates via the Azure CLI login (`az login`) and uses its default subscription.
        -- Includes Resource Graph queries and Terraform tooling (azurerm/AzAPI docs, Azure Verified Modules,
        -- export to Terraform, policy validation of .tf files / plans).
        azure = function()
          if vim.fn.executable("azmcp") ~= 1 then
            vim.notify("azmcp not found; run `npm install -g @azure/mcp@3.0.2`", vim.log.levels.WARN)
            return nil
          end
          -- On Windows, azmcp is a .cmd shim, so it has to be launched through cmd.exe
          local cmd = vim.fn.has("win32") == 1 and { "cmd", "/c", "azmcp" } or { "azmcp" }
          vim.list_extend(cmd, { "server", "start" })
          -- Read-only: infra changes go through Terraform, not the agent.
          -- Remove this line if you want the agent to be able to modify resources.
          table.insert(cmd, "--read-only")
          -- Optional: limit to specific namespaces, e.g. AZURE_MCP_NAMESPACES="terraform,group,monitor"
          -- (run `npx -y @azure/mcp@latest tools list` to see the available names)
          local namespaces = os.getenv("AZURE_MCP_NAMESPACES")
          if namespaces and namespaces ~= "" then
            for ns in namespaces:gmatch("[^,%s]+") do
              vim.list_extend(cmd, { "--namespace", ns })
            end
          end
          return { cmd = cmd }
        end,
      },
      opts = {
        default_servers = { "github", "azure_devops", "azure" },
        -- Default is 30s; npx + Azure auth on Windows can take longer on a cold start
        timeout = 90e3,
      },
    },
  },
}
