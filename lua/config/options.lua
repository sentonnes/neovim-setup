-- Options are automatically loaded before lazy.nvim startup
-- Default options that are always set: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/options.lua
-- Add any additional options here

-- Allow overrides
vim.o.exrc = true
vim.o.secure = true -- still requires manual trust confirmation per file, safer default

-- Use the PowerShell 7 commandline
vim.o.shell = "pwsh"
-- -NoProfile: don't load $PROFILE for shell commands run by nvim/plugins. The profile
-- writes errors (e.g. Set-PSReadLineOption in non-interactive mode) into command
-- output, which corrupted the git branch name used in persistence.nvim session filenames.
vim.o.shellcmdflag = "-NoLogo -NoProfile -ExecutionPolicy RemoteSigned -Command"
-- Recommended by `:h shell-powershell`. Without these, commands get wrapped in
-- quotes and pwsh just echoes them back as a string instead of running them.
vim.o.shellredir = '2>&1 | %%{ "$_" } | Out-File %s; exit $LastExitCode'
vim.o.shellpipe = '2>&1 | %%{ "$_" } | Tee-Object %s; exit $LastExitCode'
vim.o.shellquote = ""
vim.o.shellxquote = ""

-- Turn off the mouse completely (`:h disable-mouse`)
vim.o.mouse = ""

-- Set the scroll to be centre of the screen when moving up and down
vim.o.scrolloff = 999
vim.o.sidescrolloff = 999

-- Wrapping: wrap long lines at word boundaries, keep indentation
vim.o.wrap = true
vim.o.linebreak = true
vim.o.breakindent = true
vim.o.showbreak = "↪ "
vim.o.textwidth = 0
vim.o.wrapmargin = 0
