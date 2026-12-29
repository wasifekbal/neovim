local function config()
    local signs = require("util.lsp").signs

    for _, sign in ipairs(signs) do
        vim.fn.sign_define(sign.name, { texthl = sign.name, text = sign.text, numhl = "" })
    end

    vim.diagnostic.config({
        -- disable/enable virtual text (inline diagnostic text)
        virtual_text = true,
        -- show signs
        signs = {
            active = signs,
        },
        update_in_insert = true,
        underline = true,
        severity_sort = true,
        float = {
            focusable = false,
            style = "minimal",
            border = "rounded",
            source = "always",
            header = "",
            prefix = "",
        },
    })

    require("plugins.nvim-lspconfig.server_setup")
end

return {
    "neovim/nvim-lspconfig",
    lazy = false,
    config = config,
    dependencies = {
        "windwp/nvim-autopairs",
        "hrsh7th/nvim-cmp",
        "hrsh7th/cmp-buffer",
        "hrsh7th/cmp-nvim-lsp",
    },
}
