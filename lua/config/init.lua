local lazypath = vim.fn.stdpath("data") .. "/lazy/lazy.nvim"
if not vim.loop.fs_stat(lazypath) then
    vim.fn.system({
        "git",
        "clone",
        "--filter=blob:none",
        "https://github.com/folke/lazy.nvim.git",
        "--branch=stable", -- latest stable release
        lazypath,
    })
end
vim.opt.rtp:prepend(lazypath)

require("config.globals")
require("config.options")
require("config.hot_reload").load_keymaps()

local opt = {
    defaults = {
        lazy = true, -- should plugins be lazy-loaded?
    },
    install = {
        colorscheme = { "catppuccin", "nightfox" },
    },
    rtp = {
        disabled_plugins = {
            -- "gzip",
            -- "matchit",
            -- "matchparen",
            "netrwPlugin",
            -- "tarPlugin",
            -- "tohtml",
            -- "tutor",
            -- "zipPlugin",
        },
    },
    change_detection = {
        notify = false,
    },
}

require("lazy").setup("plugins", opt)
require("config.autocmds")
require("config.hot_reload").setup()
