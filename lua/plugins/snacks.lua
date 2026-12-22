-- snacks.nvim overrides: higher bigfile limits and a distraction-free zen mode
return {
  {
    "folke/snacks.nvim",
    opts = {
      bigfile = {
        enabled = true,
        size = 10 * 1024 * 1024, -- 10 MB (default is 1.5 MB)
        line_length = 100000, -- average chars per line; minified JSON is one long line (default is 1000)
      },
      zen = {
        toggles = {
          dim = false, -- don't fade code outside the current scope
          diagnostics = false, -- hide diagnostics while in zen
          inlay_hints = false, -- hide inlay hints while in zen
        },
        win = {
          width = 80,
          -- solid, opaque backdrop so the file behind is completely hidden
          backdrop = { transparent = false, blend = 99 },
          wo = {
            wrap = true,
            linebreak = true, -- wrap at word boundaries
          },
        },
      },
    },
  },
}
