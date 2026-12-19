return {
  {
    "Olical/conjure",
    -- Common Lisp only: never loaded for lua/python/rust/etc.
    ft = { "lisp" },
    init = function()
      -- Globals must exist before Conjure's own FileType handler runs.
      vim.g["conjure#filetypes"] = { "lisp" }
      vim.g["conjure#mapping#doc_word"] = false -- LSP owns K
      vim.g["conjure#mapping#def_word"] = false -- LSP owns gd
      vim.g["conjure#client_on_load"] = false -- core.lisp-image connects once Swank is up
    end,
  },
}
