-- alive-lsp runs inside the SBCL image owned by core.lisp-image (TCP only).
-- Started per buffer by core.lisp-image once the image is listening; it is
-- deliberately not in core.lsp-registry, whose FileType-time enable would
-- connect before the port is open.
return {
  cmd = function(dispatchers)
    return vim.lsp.rpc.connect("127.0.0.1", require("core.lisp-image").lsp_port())(dispatchers)
  end,
  filetypes = { "lisp" },
}
