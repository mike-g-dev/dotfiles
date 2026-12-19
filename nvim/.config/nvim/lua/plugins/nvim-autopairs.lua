return {
  "windwp/nvim-autopairs",
  config = function()
    local npairs = require("nvim-autopairs")
    npairs.setup({})

    -- In Lisp, ' and ` are quote/quasiquote prefixes, never paired delimiters.
    -- Append to existing exclusions (e.g. rust/nix); skip filetype-specific rules.
    for _, char in ipairs({ "'", "`" }) do
      for _, rule in ipairs(npairs.get_rules(char)) do
        if not rule.filetypes then
          rule.not_filetypes = rule.not_filetypes or {}
          table.insert(rule.not_filetypes, "lisp")
        end
      end
    end
  end,
}
