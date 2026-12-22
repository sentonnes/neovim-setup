# 💤 My Neovim Config

A personal [LazyVim](https://github.com/LazyVim/LazyVim)-based Neovim configuration, tailored on top of the LazyVim starter template.

See the [LazyVim documentation](https://lazyvim.github.io/installation) for general setup and keymap references not covered here.

## ✨ Highlights

- **Colorscheme:** `tokyonight-day`
- **Custom dashboard header** with green ASCII art branding
- **AI assistance** via [codecompanion.nvim](https://github.com/olimorris/codecompanion.nvim) using GitHub Copilot (`claude-opus-5.5`) for chat, inline edits, and agentic actions
- **Copilot cost log:** every CodeCompanion Copilot request appends one JSON line (cost, model, tokens, repo, tool names/sizes; never prompts or tool output) to `stdpath("data")/copilot-cost.jsonl`
- **Copilot credits in the statusline:** account-wide credits used this period plus this session's increase, via `gh api /copilot_internal/user`; `:CopilotUsage` shows details
- **Git workflow** via [neogit](https://github.com/NeogitOrg/neogit) with `diffview.nvim` integration
- **Completion** via [blink.cmp](https://github.com/saghen/blink.cmp), disabled in `markdown`, `text`, and `gitcommit` buffers, with a dedicated source for CodeCompanion chat
- **YAML tooling:** `yamlls` + `yamlfmt` (via conform.nvim), with schema support for Azure Pipelines files
- **Autosave:** buffers are silently written on `FocusLost` and `BufLeave`, skipping special/unnamed buffers and excluded filetypes (`gitcommit`, `gitrebase`, `help`, `fzf`, `vimfiler`, `NvimTree`, `toggleterm`)
- **System monitor float:** `:SysInfo` or `<leader>uM` toggles a small CPU/memory panel in the bottom-left corner
- **Inactive windows dimmed:** unfocused windows, including the snacks explorer, get a slightly darker background
- **Scratch buffers** come from snacks: `<leader>.` toggles one, `<leader>S` picks a saved one

## ⌨️ Key Custom Keymaps

| Mode     | Keymap       | Action                              |
| -------- | ------------ | ----------------------------------- |
| `n`, `v` | `<C-a>`      | Open CodeCompanion Actions          |
| `n`, `v` | `<leader>a`  | Toggle CodeCompanion Chat           |
| `v`      | `ga`         | Add selection to CodeCompanion Chat |
| `n`      | `<leader>gn` | Open Neogit                         |

See [`lua/config/keymaps.lua`](lua/config/keymaps.lua) for the full list of custom keymaps.

## 📁 Structure

```
├── lua
│   ├── config
│   │   ├── autocmds.lua   -- custom autocommands (startup session/README, inactive-window dimming, Terraform re-lint)
│   │   ├── autosave.lua   -- silent autosave on focus/buffer change
│   │   ├── copilot_status_bar.lua -- Copilot credit usage for the statusline (:CopilotUsage)
│   │   ├── keymaps.lua    -- custom keymaps
│   │   ├── lazy.lua       -- lazy.nvim bootstrap/setup
│   │   ├── options.lua    -- custom options
│   │   └── sysinfo.lua    -- :SysInfo CPU/memory float
│   └── plugins
│       ├── blink.lua          -- blink.cmp completion config
│       ├── bufferline.lua     -- bufferline tweaks (full names, no close icons, no mouse)
│       ├── codecompanion.lua  -- AI chat/inline/agent config (Copilot) and MCP servers
│       ├── colorscheme.lua    -- tokyonight-day colorscheme
│       ├── copilot_credit_log.lua -- logs Copilot request cost/repo/tools locally
│       ├── csvview.lua        -- table view for CSV/TSV files
│       ├── dashboard.lua      -- custom dashboard ASCII header
│       ├── json.lua           -- prettier for JSON/JSONC/JSON5
│       ├── lualine.lua        -- adds Copilot credit usage to the statusline
│       ├── neogit.lua         -- Neogit + diffview
│       ├── octo.lua           -- GitHub issues/PRs/discussions (octo.nvim)
│       ├── powershell.lua     -- PowerShell Editor Services terminal/eval
│       ├── render-markdown.lua -- keeps Markdown rendered in Normal mode
│       ├── snacks.lua         -- bigfile limits and zen mode
│       └── yaml.lua           -- yamlls/yamlfmt/mason YAML setup
└── init.lua
```

## 🚀 Installation

1. Back up any existing Neovim config (`~/.config/nvim`, or `%LOCALAPPDATA%\nvim` on Windows).
2. Clone this repo into that location.
3. Launch `nvim` and let `lazy.nvim` install the plugins.
4. Ensure GitHub Copilot is authenticated for `codecompanion.nvim` to work (`:Copilot auth` if using a Copilot plugin, or follow the [codecompanion.nvim Copilot setup](https://codecompanion.olimorris.dev)).
