-- Autosave when focus leaves Neovim or a buffer, skipping special buffers/filetypes.
-- Not on InsertLeave: every save runs LazyVim's format-on-save, which is too often for that.
local M = {}

local excluded_filetypes = {
  "gitcommit",
  "gitrebase",
  "help",
  "fzf",
  "vimfiler",
  "NvimTree",
  "toggleterm",
}

vim.api.nvim_create_autocmd({ "FocusLost", "BufLeave" }, {
  group = vim.api.nvim_create_augroup("autosave", { clear = true }),
  pattern = "*",
  callback = function()
    -- skip terminal, quickfix, help, prompt, nofile, etc. buffers entirely
    if vim.bo.buftype ~= "" then
      return
    end
    if not vim.bo.modifiable or not vim.bo.modified then
      return
    end
    if vim.fn.expand("%") == "" then
      return
    end -- unnamed buffer
    for _, ft in ipairs(excluded_filetypes) do
      if vim.bo.filetype == ft then
        return
      end
    end
    -- use update to write only if modified, silent to avoid messages
    vim.cmd("silent! update")
  end,
})

return M
