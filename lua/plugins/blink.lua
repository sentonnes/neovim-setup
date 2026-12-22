-- blink.cmp overrides: off in prose filetypes, CodeCompanion source in chat, no Copilot suggestions
return {
  "saghen/blink.cmp",
  opts = {
    enabled = function()
      local disabled_filetypes = { "markdown", "text", "gitcommit" }
      return not vim.tbl_contains(disabled_filetypes, vim.bo.filetype)
    end,
    sources = {
      per_filetype = {
        codecompanion = { "codecompanion" },
      },
      default = { "lsp", "path", "snippets", "buffer" },
      providers = {
        copilot = {
          enabled = false,
        },
      },
    },
  },
}
