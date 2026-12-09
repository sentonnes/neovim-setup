---
name: neovim-lua
description: Conventions for writing or changing Neovim Lua in this LazyVim config, including plugin specs, autocmds, keymaps, async jobs and Neovim 0.12 APIs. Use it when you create or edit any .lua file in this repository.
---

# Writing Neovim Lua in this repo

## Target

- Neovim 0.12, LuaJIT (Lua 5.1 semantics). There is no `goto` across functions, no integer division operator `//` and no `utf8` library.
- Format with stylua (`stylua.toml`). Use double quotes, and call functions with parentheses, for example `require("x")`.

## Plugin specs (`lua/plugins/*.lua`)

- Put one plugin, or one closely related group, in each file, and start the file with a one-line comment that says what it changes.
- Lazy-load new plugins with `cmd`, `keys`, `ft` or `event`. The global default is `lazy = false`.
- Set `keys` in the spec with a `desc` for every keymap, so they appear in which-key.
- To extend LazyVim's defaults, use an `opts` function:

  ```lua
  return {
    "nvim-lualine/lualine.nvim",
    opts = function(_, opts)
      opts.sections = opts.sections or {}
      opts.sections.lualine_x = opts.sections.lualine_x or {}
      table.insert(opts.sections.lualine_x, 1, { "encoding" })
    end,
  }
  ```

- Add tools through `mason-org/mason.nvim` `ensure_installed` and formatters through `stevearc/conform.nvim` with `optional = true`. `plugins/yaml.lua` shows the pattern.

## Modules (`lua/config/*.lua`)

- Use the `local M = {}` … `return M` pattern. Keep state in a local `state` table, not in globals.
- Make `setup()` idempotent by guarding it with `if M._started then return end`.
- Put tunable constants in UPPER_CASE at the top of the file.

## APIs

- Use `vim.uv`, never `vim.loop`. Use `vim.system()` for external commands and `vim.fs` for paths. Use `vim.json` for JSON.
- Use `vim.bo[buf]`, `vim.wo[win]` and `vim.o` for options, never `nvim_buf_set_option`.
- Create autocmds with an augroup: `vim.api.nvim_create_augroup("name", { clear = true })`. Without it, reloading the file duplicates the autocmds.
- Report problems to the user with `vim.notify(msg, vim.log.levels.WARN)`, not `print`.
- Wrap calls to optional plugins in `pcall(require, "mod")`, and return early if the call fails.

## Async and the event loop

- `vim.system` callbacks run outside the main loop. Wrap any API call inside them with `vim.schedule`.
- For repeating work, use `vim.uv.new_timer()` with `vim.schedule_wrap`. For a single delay, use `vim.defer_fn`.
- Never block the UI with `vim.fn.system` or `vim.uv.sleep` on a hot path. `vim.fn.system` is acceptable only inside a one-off lazy function, such as an MCP server factory.

## Windows

- Before you call an external binary, check it with `vim.fn.executable(bin) == 1`. Launch `.cmd` shims through `cmd /c`.
- Build paths from `vim.fn.stdpath(...)` with `/` separators, and normalise them with `vim.fs.normalize`.

## Before you finish

Run the checks in `AGENTS.md`: `luac -p`, `stylua <file>` and the headless smoke test. Comment on *why* the code does something, not what it does. The existing files explain each workaround (see `options.lua` and `autocmds.lua`).
