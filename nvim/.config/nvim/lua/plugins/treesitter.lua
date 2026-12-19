return {
  {
    "nvim-treesitter/nvim-treesitter",
    build = ":TSUpdate",
    lazy = false,
    config = function()
      local parsers = {
        "c",
        "cpp",
        "zig",
        "go",
        "lua",
        "python",
        "rust",
        "typescript",
        "javascript",
        "vim",
        "vimdoc",
        "nix",
        "ocaml",
        "bash",
        "swift",
        "terraform",
        "hcl",
        "yaml",
        "json",
        "dockerfile",
        "gitignore",
        "markdown",
        "html",
        "make",
        "proto",
        "toml",
        "sql",
        "cue",
        "commonlisp",
      }

      require("nvim-treesitter").install(parsers)

      -- Parser names are not always filetypes (commonlisp -> lisp, bash -> sh,
      -- vimdoc -> help), so match every filetype registered for each parser.
      local filetypes = {}
      for _, lang in ipairs(parsers) do
        vim.list_extend(filetypes, vim.treesitter.language.get_filetypes(lang))
      end

      vim.api.nvim_create_autocmd("FileType", {
        pattern = filetypes,
        callback = function()
          vim.treesitter.start()
        end,
      })
    end,
  },
}
