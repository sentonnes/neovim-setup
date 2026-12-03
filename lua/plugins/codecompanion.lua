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
    mcp = {
      servers = {
        github = function()
          local token = vim.trim(vim.fn.system({ "gh", "auth", "token" }))
          if vim.v.shell_error ~= 0 or token == "" then
            token = os.getenv("GITHUB_TOKEN")
          end
          return {
            cmd = {
              "docker", "run", "-i", "--rm", "-e", "GITHUB_PERSONAL_ACCESS_TOKEN",
              "ghcr.io/github/github-mcp-server",
            },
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
          -- On Windows, npx is a .cmd shim, so it has to be launched through cmd.exe
          local cmd = vim.fn.has("win32") == 1 and { "cmd", "/c", "npx" } or { "npx" }
          vim.list_extend(cmd, { "-y", "@azure-devops/mcp", org })
          -- Only load selected domains (see azdo-mcp-tools.md).
          -- Disabled: work, repositories, test-plans, search, advanced-security
          vim.list_extend(cmd, { "-d", "core", "work-items", "pipelines", "wiki" })
          -- Use the Azure CLI login if it's available; otherwise fall back to the interactive browser login
          if vim.fn.executable("az") == 1 then
            vim.list_extend(cmd, { "--authentication", "azcli" })
          end
          return { cmd = cmd }
        end,
      },
      opts = {
        default_servers = { "github", "azure_devops" },
        -- Default is 30s; npx + Azure auth on Windows can take longer on a cold start
        timeout = 90e3,
      },
    },
  },
}
