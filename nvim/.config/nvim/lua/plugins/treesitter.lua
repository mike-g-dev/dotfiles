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

      local ts = require("nvim-treesitter")
      ts.install(parsers)

      local wanted = require("nvim-treesitter.config").norm_languages(parsers)
      local orphans = vim.tbl_filter(function(lang)
        return not vim.list_contains(wanted, lang)
      end, ts.get_installed())
      if #orphans > 0 then
        ts.uninstall(orphans, { summary = true })
      end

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
