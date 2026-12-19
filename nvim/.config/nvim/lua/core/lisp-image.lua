-- One SBCL image per nvim session, started if and only if a `lisp` buffer is
-- opened (see ftplugin/lisp.lua). The image runs Swank (for Conjure) and
-- alive-lsp (for native LSP) side by side, so whatever Conjure evaluates is
-- visible to hover/definition. Both listen on OS-assigned ports (port 0), so
-- concurrent nvim instances never share an image. The image dies with nvim.
--
-- Readiness comes from the servers' own "listening" announcements on stdout,
-- never from probe connections: alive-lsp drops into the debugger when a client
-- disconnects without speaking LSP, and Swank would surface that in Conjure.
--
-- sbcl, swank and alive-lsp come from the project's Nix devshell; Mason has no
-- Common Lisp packages, so there is no fallback.
--
-- NOTE: never start the image with --disable-debugger: it pre-empts Swank's
-- debugger hook, so an evaluation error would kill the image.

local M = {}

local TIMEOUT_MS = 30000
local LOG_PATH = vim.fn.stdpath("log") .. "/lisp-image.log"
local SWANK_READY = ";; Swank started at port: (%d+)"
local LSP_READY = "%[STARTING%] Started on port (%d+)"
-- SBCL's toplevel debugger banner; the condition text is on the line after "in thread ...:".
local STARTUP_ERROR = "debugger invoked on [^\n]-\n[^\n]-:\n%s*([^\n]+)\n"

-- status: nil (not running) | "starting" | "ready" | "failed" (latched until restart)
local state = {}
local warned_missing_sbcl = false

local function notify(msg, level)
  vim.notify("Common Lisp: " .. msg, level or vim.log.levels.INFO)
end

local function project_root(buf)
  return vim.fs.root(buf, function(name)
    return name:match("%.asd$") ~= nil
  end) or vim.fs.root(buf, { "flake.nix", ".git" }) or vim.fn.getcwd()
end

local function lisp_buffers()
  return vim.tbl_filter(function(buf)
    return vim.api.nvim_buf_is_loaded(buf) and vim.bo[buf].filetype == "lisp"
  end, vim.api.nvim_list_bufs())
end

local function attach_lsp(buf)
  local config = vim.deepcopy(vim.lsp.config.alive_lsp)
  config.root_dir = project_root(buf)
  vim.lsp.start(config, { bufnr = buf })
end

local function stop()
  if state.proc then
    state.proc:kill("sigterm")
  end
  state = {}
end

local function on_ready(buf)
  state.status = "ready"
  local port = tostring(state.swank_port)
  vim.g["conjure#client#common_lisp#swank#connection#default_port"] = port -- `;cc` reconnects here
  -- Conjure resolves its client from the current buffer's filetype.
  local target = vim.api.nvim_buf_is_valid(buf) and buf or lisp_buffers()[1]
  if target and vim.fn.exists(":ConjureConnect") == 2 then
    vim.api.nvim_buf_call(target, function()
      vim.cmd.ConjureConnect(port)
    end)
  end
  for _, b in ipairs(lisp_buffers()) do
    attach_lsp(b)
  end
  notify(("image ready (swank :%d, lsp :%d)"):format(state.swank_port, state.lsp_port))
end

local function start(buf)
  local args = { "sbcl", "--noinform" }
  for _, form in ipairs({
    "(require :asdf)",
    "(push (uiop:getcwd) asdf:*central-registry*)",
    "(asdf:load-system :swank)",
    "(asdf:load-system :alive-lsp)",
    "(swank:create-server :port 0 :dont-close t)",
    "(alive/server:start :port 0)",
  }) do
    vim.list_extend(args, { "--eval", form })
  end

  local log = assert(io.open(LOG_PATH, "a"))
  log:write(("\n=== %s %s\n"):format(os.date("%F %T"), table.concat(args, " ")))
  log:flush()

  local proc
  local pending = "" -- stdout not yet scanned for the ready announcements
  local function on_output(_, data)
    if not data then
      return
    end
    log:write(data)
    log:flush()
    if state.proc ~= proc or state.status ~= "starting" then
      return
    end
    pending = pending .. data
    local startup_error = pending:match(STARTUP_ERROR)
    if startup_error then
      pending = ""
      vim.schedule(function()
        if state.proc ~= proc or state.status ~= "starting" then
          return
        end
        stop()
        state = { status = "failed" }
        local missing = startup_error:match("Component (%S+) not found")
        notify(
          ("image failed to start: %s%s; restart nvim after fixing. See %s"):format(
            startup_error,
            missing and (" (add " .. missing:lower():gsub("^:", "") .. " to the project's devshell)") or "",
            LOG_PATH
          ),
          vim.log.levels.ERROR
        )
      end)
      return
    end
    state.swank_port = state.swank_port or tonumber(pending:match(SWANK_READY))
    state.lsp_port = state.lsp_port or tonumber(pending:match(LSP_READY))
    if state.swank_port and state.lsp_port then
      pending = ""
      vim.schedule(function()
        if state.proc == proc and state.status == "starting" then
          on_ready(buf)
        end
      end)
    end
  end

  proc = vim.system(args, {
    cwd = project_root(buf),
    stdin = true, -- keeps the toplevel REPL blocked on a live pipe
    stdout = on_output,
    stderr = on_output,
  }, function(result)
    log:close()
    vim.schedule(function()
      if state.proc ~= proc then
        return -- stopped on purpose
      end
      state = {}
      notify(
        ("image exited (code %d), reopen a lisp buffer to restart; see %s"):format(result.code, LOG_PATH),
        vim.log.levels.WARN
      )
    end)
  end)

  state = { status = "starting", proc = proc }
  notify("starting image…")
  vim.defer_fn(function()
    if state.proc == proc and state.status == "starting" then
      stop()
      notify("image not listening after 30s, see " .. LOG_PATH, vim.log.levels.ERROR)
    end
  end, TIMEOUT_MS)
end

--- Port the image's alive-lsp listens on; used by lsp/alive_lsp.lua.
function M.lsp_port()
  return state.lsp_port
end

--- Idempotent: starts the image on first call, attaches LSP once it is ready.
function M.ensure(buf)
  buf = buf == 0 and vim.api.nvim_get_current_buf() or buf
  if state.status == "ready" then
    attach_lsp(buf)
    return
  end
  if state.status == "starting" or state.status == "failed" then
    return -- on_ready attaches every lisp buffer; a failure was already reported
  end
  if vim.fn.executable("sbcl") == 0 then
    -- Not latched: a later lisp buffer retries (e.g. after direnv loads the shell).
    if not warned_missing_sbcl then
      warned_missing_sbcl = true
      notify("sbcl not on $PATH, enter the project's nix devshell", vim.log.levels.WARN)
    end
    return
  end
  start(buf)
end

vim.api.nvim_create_autocmd("VimLeavePre", {
  group = vim.api.nvim_create_augroup("UserLispImage", { clear = true }),
  callback = stop,
})

return M
