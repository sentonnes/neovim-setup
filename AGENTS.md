# AGENTS.md

Personal LazyVim config for Neovim 0.12 on Windows. Lua only. There is no build step and no test suite.

## Check your change

Run these from the repo root before you finish:

- Syntax: `luac -p <file>` for each Lua file you changed.
- Format: `stylua <file>` for each Lua file you changed. Settings are in `stylua.toml` (2 spaces, 120 columns). `stylua --check .` must pass.
- Startup: `nvim --headless "+luafile scripts/smoke.lua"`. It must print `STARTUP OK` and exit with code 0.

Line endings are LF (`.gitattributes`). The exception is `*.ps1`, which is CRLF. Do not write CRLF into Lua or Markdown files.

`.githooks/pre-commit` runs all three checks across every Lua file whenever a commit includes Lua changes. It is enabled with `git config core.hooksPath .githooks`. Do not bypass it with `--no-verify`.

## How the config loads

- `init.lua` bootstraps `config.lazy` and then requires `config.autosave` and calls `require("config.sysinfo").setup()` itself.
- LazyVim loads `config/options.lua`, `config/keymaps.lua` and `config/autocmds.lua` automatically. Never `require` them yourself. Keymaps and autocmds load on `VeryLazy`, which comes after `VimEnter`, so check `vim.v.vim_did_enter` before you depend on startup events (see `startup()` in `autocmds.lua`).
- Every file in `lua/plugins/` returns a lazy.nvim spec. lazy.nvim merges it with LazyVim's spec for the same plugin.
- `defaults.lazy = false`, so custom plugins load at startup unless the spec sets `cmd`, `keys`, `ft` or `event`.

## Rules

- To change a plugin that LazyVim already configures, override it in `lua/plugins/<name>.lua`. Never edit files under `stdpath("data")/lazy`.
- When you need to add to tables (servers, sources, statusline sections), use `opts = function(_, opts) ... end` so LazyVim's defaults are kept. A plain `opts` table only works for simple keys.
- Do not hand-edit `lazy-lock.json` (it is updated by `:Lazy update`) or `lazyvim.json` (it is updated by `:LazyExtras`).
- Before you add a plugin, check whether a LazyVim extra already provides it.
- Windows: global npm binaries are `.cmd` shims. Launch them through `{ "cmd", "/c", bin }` when `vim.fn.has("win32") == 1`. `vim.o.shell` is `pwsh` with `-NoProfile`. Keep that flag, because profile output corrupts captured command output.
- Secrets: read tokens at runtime (`gh auth token`, then an environment variable). Never commit a token, org name or subscription ID.
- MCP servers in `plugins/codecompanion.lua`: keep the Azure server `--read-only`. Pin npm versions in the comments when you change one.
- When you add, rename or remove a file under `lua/`, update the Structure tree and Highlights in `README.md`.

For Lua and Neovim API conventions, see `.github/skills/neovim-lua/SKILL.md`.
