return {
  {
    "milanglacier/minuet-ai.nvim",
    config = function()
      require("minuet").setup({
        provider = "codestral",
        provider_options = {
          codestral = {
            model = "codestral-latest",
            end_point = "https://codestral.mistral.ai/v1/fim/completions",
            api_key = "CODESTRAL_API_KEY",
            stream = true,
            optional = {
              max_tokens = 256,
              stop = { "\n\n" },
            },
          },
        },
        -- FIM providers send one request per completion; 1 keeps rate-limit usage low.
        n_completions = 1,
        request_timeout = 3,
        virtualtext = {
          auto_trigger_ft = { "*" },
          keymap = {
            accept_line = "<A-a>",
            accept_word = "<A-w>",
            next = "<A-]>",
            prev = "<A-[>",
            dismiss = "<A-e>",
          },
        },
      })
    end,
  },
}
