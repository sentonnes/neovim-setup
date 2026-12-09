# Copilot instructions

`AGENTS.md` at the repo root holds the project rules and checks. Follow it. For Lua work, also follow `.github/skills/neovim-lua/SKILL.md`.

Never do the following, even when asked to "just make it work":

- Write tokens, organisation names or subscription IDs into any file.
- Remove `--read-only` from the Azure MCP server, or remove `-NoProfile` from `vim.o.shellcmdflag`.
- Hand-edit `lazy-lock.json` or `lazyvim.json`.
- Use deprecated APIs: `vim.loop`, `nvim_buf_get_option`/`nvim_buf_set_option`, `vim.lsp.get_active_clients`, `vim.tbl_islist`.
