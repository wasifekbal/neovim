return {
  "echasnovski/mini.nvim",
  version = false,
  event = "BufReadPre",
  config = function()
    require("mini.notify").setup()
    --[[ require("mini.animate").setup({ ]]
    --[[   cursor = { ]]
    --[[     enable = true, ]]
    --[[   }, ]]
    --[[   scroll = { ]]
    --[[     enable = true, ]]
    --[[   }, ]]
    --[[   resize = { ]]
    --[[     enable = true, ]]
    --[[   }, ]]
    --[[   open = { ]]
    --[[     enable = true, ]]
    --[[   }, ]]
    --[[   close = { ]]
    --[[     enable = true, ]]
    --[[   }, ]]
    --[[ }) ]]
    -- require("mini.indentscope").setup({})
    require("mini.surround").setup()
  end,
}
