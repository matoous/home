-- Global Rex configuration, managed by the dotfiles repository.

-- Reopen Mitos with its files and splits when the Rex server restarts.
rex.set("resume.trust.mitos", {
  command = { "ms", "--resume-session", rex.match.uuid },
})

for _, appearance in ipairs({ "Dark", "Light" }) do
  local variant = appearance:lower()
  rex.action{
    name = "import_warm_burnout_" .. variant,
    title = "Import Warm Burnout " .. appearance,
    category = "View",
    -- Ask the Rex app to import the light or dark theme from the dotfiles.
    run = function()
      local home = assert(os.getenv("HOME"), "HOME is unavailable")
      rex.client.queue("client.theme.import", {
        path = home .. "/.config/rex/themes/warm-burnout-" .. variant,
      })
    end,
  }
end

-- Split and maximize panes.
rex.bind("cmd+d", "pane.split", { direction = "right" })
rex.bind("cmd+shift+d", "pane.split", { direction = "down" })
rex.bind("cmd+shift+enter", "pane.zoom")

-- Move between panes.
rex.bind("cmd+alt+h", "pane.focus", { direction = "left" })
rex.bind("cmd+alt+j", "pane.focus", { direction = "down" })
rex.bind("cmd+alt+k", "pane.focus", { direction = "up" })
rex.bind("cmd+alt+l", "pane.focus", { direction = "right" })

local terminal = "com.superlogical.terminal"
local fish = "/opt/homebrew/bin/fish"

-- Return a Rex result or show the error to the person running the action.
local function checked(result, err)
  if result == nil then error(err or "Rex request failed", 0) end
  return result
end

-- Read the pane's current folder for actions that open a tab or run a command there.
local function directory(ctx)
  local result = checked(rex.block.call(terminal, "pwd", { block_id = ctx.block_id }))
  local path = result.pwd or ""
  if path:match("^file://") then
    path = path:match("^file://[^/]*(/.*)$") or ""
    -- Decode URL escapes like %20 so paths with spaces work.
    path = path:gsub("%%(%x%x)", function(hex)
      return string.char(tonumber(hex, 16))
    end)
  end
  if path:sub(1, 1) ~= "/" then
    error("The current pane has not reported an absolute working directory", 0)
  end
  return path
end

-- Describe a Fish pane in a given folder. Callers can give it a command and keep
-- the pane open after the command exits so its output stays visible.
local function pane(cwd, command, keep_open, label)
  return rex.layout.block{
    flavor = terminal .. ".shell",
    label = label,
    options = {
      cwd = cwd,
      shell = fish,
      command = command,
      exit = keep_open and { on_completion = false } or nil,
    },
  }
end

-- Build the Mitos, Fish, and Codex layout shared by Dev and new project sessions.
local function dev_window(cwd, shell_label)
  return {
    window_label = "Dev",
    layout = rex.layout.horizontal(0.6,
      pane(cwd, { fish, "-ic", "ms ." }),
      rex.layout.vertical(0.5,
        pane(cwd, nil, nil, shell_label),
        pane(cwd, { fish, "-ic", "codex" }, true))),
  }
end

-- Ask for text or a choice in the Rex command palette. Closing the prompt lets
-- the caller stop quietly, while other failures are shown as errors.
local function prompt(kind, options)
  if not rex.ui or not rex.ui[kind] then
    error("Update Rex Server to use command palette prompts", 0)
  end
  local value, reason, detail = rex.ui[kind](options)
  if value == nil and reason ~= "cancelled" then
    error(detail or reason or "No reply from Rex", 0)
  end
  return value
end

-- Get the pane's folder for actions that need to read files from this machine.
local function local_directory(ctx)
  if ctx.server then
    error("Project discovery runs on the host that owns this Rex config", 0)
  end
  return directory(ctx)
end

-- Bring a tab to the front for actions run from the palette or a keyboard shortcut.
-- Find its position by ID so Rex selects the right tab.
local function show_tab(ctx, window_id)
  if ctx.origin ~= "palette" and ctx.origin ~= "key" then return end
  for index, window in ipairs(checked(rex.session.view{}).windows) do
    if window.window_id == window_id then
      rex.client.queue("session.select", { session_id = ctx.session_id, window_id = window_id })
      rex.client.queue("client.tab.goto", { index = index })
      return
    end
  end
end

rex.action{
  name = "dev",
  title = "Open Development Layout",
  description = "Open Mitos, Fish, and Codex in the current directory.",
  -- Open the shared Dev layout as another tab in the current Rex session.
  run = function(ctx)
    return checked(rex.session.new_window(dev_window(directory(ctx))))
  end,
}

rex.action{
  name = "ask",
  title = "Ask Codex…",
  description = "Open Codex beside the current pane with a prompt.",
  args = { prompt = "string?", cwd = "string?" },
  -- Use the question sent by Mitos or the CLI, or ask for one in Rex before opening Codex.
  run = function(ctx, args)
    local question = args.prompt or prompt("input", { title = "Ask Codex", confirm = "Open Codex" })
    if question == nil then return end
    if not question:match("%S") then error("Supply a prompt", 0) end
    local cwd = args.cwd or directory(ctx)
    return checked(rex.session.new_split{
      anchor_id = ctx.block_id,
      direction = "horizontal",
      side = "after",
      ratio = 0.5,
      focus = true,
      layout = pane(cwd, { "codex", "--cd", cwd, "--", question }),
    })
  end,
}

-- Read saved Codex sessions or search their messages. Return picker entries
-- for sessions in the current folder.
local function codex_sessions(cwd, query)
  local method = query and "thread/search" or "thread/list"
  local params = { limit = 100, sortKey = "updated_at", currentAccountOnly = true }
  if query then params.searchTerm = query else params.cwd = cwd end

  local server, done, failure
  local pending, items, seen = "", {}, {}
  -- Write one request to Codex, with a newline so it can tell where the request ends.
  local function send(id, name, args)
    checked(server:write(rex.json.encode({ id = id, method = name, params = args }) .. "\n"))
  end
  -- Finish connecting to Codex, collect each page of results, and stop at the picker limit.
  local function receive(message)
    if message.error and (message.id == 1 or message.id == 2) then
      failure = "Codex could not load sessions (" .. tostring(message.error.code) .. ")"
      server:close_stdin()
    elseif message.id == 1 then
      send(nil, "initialized")
      send(2, method, params)
    elseif message.id == 2 then
      local result = message.result
      for _, row in ipairs(result.data) do
        local thread = query and row.thread or row
        -- The transcript search API does not take a directory filter.
        if (not query or thread.cwd == cwd) and not seen[thread.id] and #items < 1999 then
          seen[thread.id] = true
          local name = type(thread.name) == "string" and thread.name ~= "" and thread.name or nil
          local preview = (thread.preview or ""):gsub("%s+", " ")
          local subtitle = query and row.snippet or name and preview
          items[#items + 1] = {
            id = thread.id,
            title = name or (preview ~= "" and preview or "Untitled Codex session"),
            subtitle = subtitle and subtitle:gsub("%s+", " ") or nil,
            detail = thread.updatedAt and os.date("%Y-%m-%d", thread.updatedAt) or nil,
          }
        end
      end
      local cursor = result.nextCursor
      if type(cursor) == "string" and cursor ~= params.cursor and #items < 1999 then
        params.cursor = cursor
        send(2, method, params)
      else
        done = true
        server:close_stdin()
      end
    end
  end

  server = checked(rex.exec.start({ fish, "-c", "exec codex app-server --listen stdio://" }, {
    cwd = cwd,
    stdin = true,
    timeout = 12,
    stderr = false,
    -- Save partial lines and pass complete messages to the response handler.
    stdout = function(chunk)
      pending = pending .. chunk
      while true do
        local newline = pending:find("\n", 1, true)
        if not newline then break end
        local line = pending:sub(1, newline - 1)
        pending = pending:sub(newline + 1)
        local ok, message = pcall(rex.json.decode, line)
        if ok and type(message) == "table" then receive(message) end
      end
    end,
  }))
  send(1, "initialize", {
    clientInfo = { name = "rex_codex_picker", version = "1" },
    capabilities = { experimentalApi = true },
  })
  checked(server:wait(15))
  if failure then error(failure, 0) end
  if not done then error("Codex did not finish loading sessions", 0) end
  return items
end

rex.action{
  name = "open_codex_session",
  title = "Open Codex Session…",
  description = "Search saved Codex sessions from the current pane’s directory.",
  -- Let the user pick a saved session by title or message text, then resume it in a focused tab.
  run = function(ctx)
    local cwd = local_directory(ctx)
    local items = codex_sessions(cwd)
    items[#items + 1] = { id = "search_messages", title = "Search messages…", icon = "document" }
    local choice = prompt("pick", {
      title = "Open Codex Session",
      placeholder = "Filter sessions",
      items = items,
    })
    if choice == "search_messages" then
      local query = prompt("input", { title = "Search Codex Messages", confirm = "Search" })
      if not query or not query:match("%S") then return end
      local matches = codex_sessions(cwd, query)
      if #matches == 0 then error("No matching Codex sessions in this directory", 0) end
      choice = prompt("pick", { title = "Matching Codex Sessions", items = matches })
    end
    if not choice then return end

    local result = checked(rex.session.new_window{
      window_label = "Codex",
      layout = pane(cwd, { fish, "-ic", "exec codex resume -- $argv[1]", "--", choice }),
    })
    show_tab(ctx, result.window_id)
    return result
  end,
}

-- Give a directory a stable label that the project and worktree pickers can share.
local function worktree_label(path)
  local home = os.getenv("HOME")
  local display = path
  if home and path:sub(1, #home + 1) == home .. "/" then
    display = "~" .. path:sub(#home + 1)
  end
  local label = "Worktree " .. display
  if #label <= 128 and not label:find("%c") then return label end
  -- Keep the existing SHA-1 labels by hashing the same bytes as git hash-object.
  local hash = checked(rex.exec({ "shasum", "-a", "1", "-b" }, {
    stdin = "blob " .. #path .. "\0" .. path,
  }))
  if not hash.ok then error(hash.stderr, 0) end
  return "Worktree " .. hash.stdout:match("%x+")
end

-- Ask Git for the usable checkouts and branch names to show in the worktree picker.
local function worktrees(cwd)
  local result = rex.exec({ "git", "worktree", "list", "--porcelain", "-z" }, { cwd = cwd, stderr = false })
  if not result or not result.ok then return {} end
  local entries, entry = {}, nil
  for field in result.stdout:gmatch("([^%z]*)%z") do
    local path = field:match("^worktree (.+)$")
    if path then
      entry = { path = path, title = "Detached HEAD" }
    elseif field == "" then
      if entry and not entry.unavailable then
        entry.label = worktree_label(entry.path)
        entries[#entries + 1] = entry
      end
      entry = nil
    elseif entry then
      local branch = field:match("^branch refs/heads/(.+)$")
      if branch then entry.title = branch end
      if field == "bare" or field:match("^prunable") then entry.unavailable = true end
    end
  end
  return entries
end

-- Find sessions by the label saved on their Fish pane. That label survives
-- renaming the session, so both pickers can still find it.
local function worktree_sessions()
  local sessions = {}
  local matches = checked(rex.call("target.complete", { kinds = { "block" }, prefix = "Worktree " }))
  for _, match in ipairs(matches.completions) do
    sessions[match.target.label] = match.target.session_id
  end
  return sessions
end

-- Reuse a session for this exact path or create its Dev layout. Use the same
-- request key for repeated opens so they share one session.
local function directory_session(path, label_prefix)
  local label = worktree_label(path)
  local existing = worktree_sessions()[label]
  if existing then return existing end
  local key = label
  for _ = 1, 2 do
    local created = checked(rex.call("session.create", {
      label = label_prefix and label:gsub("^Worktree", label_prefix) or label,
      initial_windows = { dev_window(path, label) },
      idempotency_key = key,
    }))
    local lookup = checked(rex.call("target.resolve", {
      kinds = { "session" }, queries = { created.session_id },
    }))
    if lookup.results[1].status == "resolved" then return created.session_id end
    -- A session closed just after creation can still be in Rex's retry cache.
    key = "reopen:" .. created.session_id
  end
  error("The session closed while it was opening", 0)
end

-- Ask Git for the checkout's top folder. Use it for the current pane and to
-- check a worktree path passed on the command line.
local function checkout_root(path)
  local git = rex.exec({ "git", "rev-parse", "--show-toplevel" }, { cwd = path, stderr = false })
  if git and git.ok then return (git.stdout:gsub("\n$", "")) end
end

-- Look for the HEAD file that marks a Git directory during fast checkout discovery.
local function has_git_head(git_dir)
  local head = io.open(git_dir .. "/HEAD", "r")
  if not head then return false end
  head:close()
  return true
end

-- Walk up from a recent folder to find its checkout. Follow .git files used by
-- linked worktrees and remember folders already checked during this search.
local function checkout_candidate(path, cache)
  if cache[path] ~= nil then return cache[path] end
  if path:find("/.git/", 1, true) or path:sub(-5) == "/.git" then return false end

  local root = false
  local marker = path .. "/.git"
  if has_git_head(marker) then
    root = path
  else
    local file = io.open(marker, "r")
    if file then
      local git_dir = (file:read(4096) or ""):match("^gitdir: ([^\r\n]+)")
      file:close()
      if git_dir then
        if git_dir:sub(1, 1) ~= "/" then git_dir = path .. "/" .. git_dir end
        if has_git_head(git_dir) then root = path end
      end
    else
      local parent = path:match("^(.+)/[^/]+$")
      if parent then root = checkout_candidate(parent, cache) end
    end
  end
  cache[path] = root
  return root
end

-- Read recent directories in zoxide's own order for the project and worktree pickers.
local function zoxide_history(cwd)
  local result = rex.exec({ fish, "-c", "exec zoxide query --list" }, { cwd = cwd, stderr = false })
  return result and result.stdout or ""
end

-- Find the current repo and recent checkouts under ~/code so Open Worktree knows
-- which repositories to ask Git about.
local function recent_checkouts(cwd)
  local paths, seen = {}, {}
  -- Keep the first occurrence of each path to avoid listing its worktrees twice.
  local function add(path)
    if not path or seen[path] then return end
    seen[path] = true
    paths[#paths + 1] = path
  end
  -- Git can list a bare repository's linked checkouts even without a working tree here.
  add(checkout_root(cwd) or cwd)
  local home = os.getenv("HOME")
  local prefix = home and home .. "/code/"
  if not prefix then return paths end

  local candidates = {}
  for path in zoxide_history(cwd):gmatch("[^\n]+") do
    if path:sub(1, #prefix) == prefix then candidates[#candidates + 1] = path end
  end
  if #candidates == 0 then return paths end

  -- Resolve symlinks in a batch, then walk parent directories once per invocation.
  local resolved = rex.exec({ "xargs", "-0", "realpath", "-q" }, {
    stdin = table.concat(candidates, "\0") .. "\0", stderr = false,
  })
  if not resolved then return paths end
  local cache = {}
  for path in resolved.stdout:gmatch("[^\n]+") do
    add(checkout_candidate(path, cache))
  end
  return paths
end

-- Show the chosen session in the Rex app for palette or keyboard actions, and
-- return its ID for CLI callers.
local function select_session(ctx, session_id)
  if ctx.origin == "palette" or ctx.origin == "key" then
    rex.client.queue("session.select", { session_id = session_id })
  end
  return { session_id = session_id }
end

rex.action{
  name = "project",
  title = "Open Project…",
  description = "Open a directory from zoxide.",
  -- Show the exact folders zoxide remembers and open or reuse the selected one.
  run = function(ctx)
    if ctx.server then error("Open Project runs on the host that owns this Rex config", 0) end
    local items, seen = {}, {}
    local sessions = worktree_sessions()
    for path in zoxide_history(os.getenv("HOME")):gmatch("[^\n]+") do
      if not seen[path] then
        seen[path] = true
        items[#items + 1] = {
          id = path, title = path:match("[^/]+$") or path, subtitle = path, icon = "folder",
          detail = sessions[worktree_label(path)] and "Open session" or nil,
        }
        if #items == 2000 then break end
      end
    end
    local path = prompt("pick", { title = "Open Project", items = items })
    if path then return select_session(ctx, directory_session(path, "Project")) end
  end,
}

rex.action{
  name = "worktree",
  title = "Open Worktree…",
  description = "Open a worktree from the current or a recent repository.",
  args = { path = "string?" },
  -- Open a checkout chosen in the palette or passed directly on the command line.
  run = function(ctx, args)
    local cwd = local_directory(ctx)
    local path = args.path
    if path == nil then
      local sessions = worktree_sessions()
      local items, seen = {}, {}
      for _, root in ipairs(recent_checkouts(cwd)) do
        if not seen[root] then
          local entries = worktrees(root)
          local repo = entries[1] and entries[1].path:match("[^/]+$")
          for _, entry in ipairs(entries) do
            if not seen[entry.path] then
              seen[entry.path] = true
              items[#items + 1] = {
                id = entry.path, title = repo .. " · " .. entry.title, subtitle = entry.path, icon = "branch",
                detail = sessions[entry.label] and "Open session" or nil,
              }
            end
          end
        end
      end
      path = prompt("pick", { title = "Open Worktree", items = items })
      if path == nil then return end
    else
      local root = checkout_root(path)
      if root ~= path then error("No available worktree at " .. path, 0) end
    end
    return select_session(ctx, directory_session(path))
  end,
}

rex.action{
  name = "diff",
  title = "Open Git Diff",
  description = "Show tracked changes against HEAD, or only staged changes.",
  args = { staged = "boolean?" },
  -- Run Git diff in the focused pane's folder and keep the result in its own tab.
  run = function(ctx, args)
    return checked(rex.session.new_window{
      window_label = "Diff",
      layout = pane(directory(ctx), {
        "git", "-c", "core.fsmonitor=false", "--no-pager", "diff",
        "--color=always", args.staged and "--cached" or "HEAD",
      }, true),
    })
  end,
}

rex.action{
  name = "scratch_terminal",
  title = "Toggle Scratch Terminal",
  description = "Hide or reopen the session’s floating Fish shell.",
  -- Hide the focused scratch shell, bring it back, or create it on first use.
  run = function(ctx)
    local label = "Scratch Terminal"
    local view = checked(rex.session.view{})
    for _, window in ipairs(view.windows) do
      for _, layer in ipairs(window.layers) do
        if layer.kind == "floating" then
          for _, block in ipairs(layer.blocks) do
            if block.label == label then
              local hide = view.active_window_id == window.window_id and window.focused_block_id == block.block_id
              local result = checked(rex.session.set_layer_state{
                layer_id = layer.layer_id, state = hide and "minimized" or "normal", focus = not hide,
              })
              if not hide then show_tab(ctx, window.window_id) end
              return result
            end
          end
        end
      end
    end
    return checked(rex.session.new_layer{
      window_id = view.active_window_id,
      bounds = { 0.1, 0.125, 0.8, 0.75 },
      focus = true,
      layout = pane(directory(ctx), nil, nil, label),
      idempotency_key = "scratch:" .. ctx.session_id .. ":" .. view.revision,
    })
  end,
}

-- Copy the pane's text into a file for Mitos. Read in chunks so long logs come
-- through in full.
local function write_scrollback(ctx, file)
  local chunk = checked(rex.block.call(terminal, "format", {
    block_id = ctx.block_id, format = "text", trim = true, unwrap = true, max_bytes = 524288,
  }))
  checked(file:write(chunk.content))
  local id, offset = chunk.id, #chunk.content
  while id and not chunk.eof do
    chunk = checked(rex.block.call(terminal, "blob_read", {
      block_id = ctx.block_id, id = id, offset = offset, max_bytes = 524288,
    }))
    if chunk.data == "" and not chunk.eof then error("Rex returned an empty scrollback chunk", 0) end
    checked(file:write(chunk.data))
    offset = offset + #chunk.data
  end
end

rex.action{
  name = "output_in_mitos",
  title = "Open Output in Mitos",
  description = "Open a text snapshot of the current pane’s scrollback in Mitos.",
  -- Capture the output on disk briefly and pass it to Mitos as an unsaved buffer.
  run = function(ctx)
    local cwd = local_directory(ctx)
    local temp = checked(rex.exec({ "mktemp", "-t", "rex-output" }))
    if not temp.ok then error(temp.stderr, 0) end
    local path = temp.stdout:gsub("\n$", "")
    local file, err = io.open(path, "wb")
    if not file then
      os.remove(path)
      error(err, 0)
    end
    local written, write_error = pcall(write_scrollback, ctx, file)
    local closed, close_error = file:close()
    if not written or not closed then
      os.remove(path)
      error(write_error or close_error, 0)
    end

    -- Unlink the snapshot after opening stdin, so Mitos treats it as an unsaved buffer.
    local result, window_error = rex.session.new_window{
      window_label = "Output",
      layout = pane(cwd, { fish, "-ic", [[
        begin
          rm -f -- $argv[1]
          exec ms --no-restore
        end < $argv[1]
      ]], "--", path }),
    }
    if not result then
      os.remove(path)
      error(window_error, 0)
    end
    show_tab(ctx, result.window_id)
    return result
  end,
}

-- Read a task file if it exists. Task discovery skips files it cannot open.
local function read_file(path)
  local file = io.open(path, "r")
  if not file then return end
  local contents = file:read("*a")
  file:close()
  return contents
end

-- Add the scripts from package.json to the picker with their npm commands.
local function npm_tasks(cwd, add)
  local contents = read_file(cwd .. "/package.json")
  if not contents then return end
  local ok, manifest = pcall(rex.json.decode, contents)
  if not ok or type(manifest) ~= "table" or type(manifest.scripts) ~= "table" then return end
  for name, script in pairs(manifest.scripts) do
    if type(name) == "string" and name ~= "" and type(script) == "string" then
      add("npm run " .. name, "package.json", { "npm", "run", "--", name })
    end
  end
end

-- Read target names from the first Makefile Make would use in this folder.
-- This finds ordinary targets and .PHONY entries directly from the file.
local function make_tasks(cwd, add)
  for _, name in ipairs({ "GNUmakefile", "makefile", "Makefile" }) do
    local contents = read_file(cwd .. "/" .. name)
    if contents then
      local seen = {}
      contents = contents:gsub("\\\r?\n", " ")
      for line in contents:gmatch("[^\r\n]+") do
        local targets, rest = line:match("^ *([%w_./%-][%w_./ \t%-]*):(.*)$")
        if targets then targets = targets:gsub("%s+$", "") end
        if targets == ".PHONY" then
          targets = rest:match("^[^#;]*")
        elseif rest and rest:match("^:*=") then
          targets = nil
        end
        for target in (targets or ""):gmatch("%S+") do
          if target:match("^[%w_][%w_./%-]*$") and not seen[target] then
            seen[target] = true
            add("make " .. target, name, { "make", "--", target })
          end
        end
      end
      return
    end
  end
end

-- Ask Just for its recipe names and add the matching commands to the picker.
local function just_tasks(cwd, add)
  for _, name in ipairs({ "justfile", "Justfile", ".justfile" }) do
    local file = io.open(cwd .. "/" .. name, "r")
    if file then
      file:close()
      local result = rex.exec({
        fish, "-c", "exec $argv", "--", "just", "--justfile", name, "--no-dotenv", "--summary",
      }, { cwd = cwd })
      if result and result.ok then
        for recipe in result.stdout:gmatch("%S+") do
          add("just " .. recipe, name, { "just", "--justfile", name, "--", recipe })
        end
      end
      return
    end
  end
end

-- Offer executable files and shell scripts from the folder and its bin and
-- scripts subfolders. Use the right shell for scripts that lack execute permission.
local function file_tasks(cwd, add)
  local result = checked(rex.exec({
    "find", ".", "./bin", "./scripts", "-maxdepth", "1", "-type", "f",
    "(", "-perm", "-100", "-o", "-perm", "-010", "-o", "-perm", "-001",
    "-o", "-name", "*.sh", "-o", "-name", "*.bash", "-o", "-name", "*.zsh", "-o", "-name", "*.fish", ")",
    "-print0",
  }, { cwd = cwd, stderr = false }))
  local shells = { sh = "sh", bash = "bash", zsh = "zsh", fish = fish }
  for path in result.stdout:gmatch("[^%z]+") do
    if path:sub(3, 3) ~= "." then
      local shell = shells[path:match("%.([%w]+)$")]
      local command = shell and {
        "sh", "-c", 'if test -x "$1"; then exec "$1"; fi; exec "$2" "$1"', "run-file", path, shell,
      } or { path }
      add(path, "File", command)
    end
  end
end

-- Discover commands from the pane's folder up to its Git root. Run Tests uses
-- the same list filtered to names that contain test or tests.
local function project_tasks(cwd, tests_only)
  local physical = rex.exec({ "pwd", "-P" }, { cwd = cwd })
  if physical and physical.ok then cwd = physical.stdout:gsub("\n$", "") end
  local git = rex.exec({ "git", "rev-parse", "--show-toplevel" }, { cwd = cwd })
  local root = git and git.ok and git.stdout:gsub("\n$", "") or cwd
  local tasks, dir = {}, cwd
  while dir do
    -- Keep the folder each command came from so it can run there later.
    local function add(title, source, argv)
      if not tests_only or title:lower():find("%f[%w]tests?%f[%W]") then
        tasks[#tasks + 1] = { title = title, source = source, cwd = dir, argv = argv }
      end
    end
    npm_tasks(dir, add)
    make_tasks(dir, add)
    just_tasks(dir, add)
    file_tasks(dir, add)
    if dir == root then break end
    dir = dir:match("^(.*)/[^/]+$")
    if dir == "" then dir = "/" end
  end
  -- Show commands from the nearest folders first, then sort by name within a folder.
  table.sort(tasks, function(a, b)
    if a.cwd == b.cwd then return a.title < b.title end
    return #a.cwd > #b.cwd
  end)
  return tasks
end

-- Run a command in the bottom third of the focused pane and keep its output open.
local function run_pane(ctx, cwd, command)
  return checked(rex.session.new_split{
    anchor_id = ctx.block_id,
    direction = "vertical",
    side = "after",
    ratio = 2 / 3,
    focus = true,
    layout = pane(cwd, command, true),
  })
end

-- Run a supplied command directly, or let the user pick a project task or enter
-- a custom Fish command in the palette.
local function run_project_task(ctx, args, tests_only)
  local command = args.command
  local cwd
  if command == nil then
    cwd = local_directory(ctx)
    local tasks = project_tasks(cwd, tests_only)
    local items = {}
    for i = 1, math.min(#tasks, 1999) do
      local task = tasks[i]
      items[#items + 1] = {
        id = tostring(i), title = task.title, subtitle = task.cwd, detail = task.source, icon = "terminal",
      }
    end
    items[#items + 1] = { id = "custom", title = "Custom command…", icon = "terminal" }
    local choice = prompt("pick", { title = tests_only and "Run Tests" or "Run", items = items })
    if choice == nil then return end
    if choice ~= "custom" then
      local task = tasks[tonumber(choice)]
      return run_pane(ctx, task.cwd, { fish, "-ic", "exec $argv", "--", unpack(task.argv) })
    end
    command = prompt("input", { title = "Run a Fish command", confirm = "Run" })
    if command == nil then return end
  end
  if not command:match("%S") then error(tests_only and "Supply a test command" or "Supply a command", 0) end
  return run_pane(ctx, cwd or directory(ctx), { fish, "-ic", command })
end

rex.action{
  name = "run",
  title = "Run…",
  description = "Choose a project command and keep its output in a pane.",
  args = { command = "string?" },
  -- Offer all discovered tasks when Run is opened from the palette.
  run = function(ctx, args)
    return run_project_task(ctx, args, false)
  end,
}

rex.action{
  name = "test",
  title = "Run Tests…",
  description = "Choose a test command and keep its output in a pane.",
  args = { command = "string?" },
  -- Offer test tasks when Run Tests is opened from the palette.
  run = function(ctx, args)
    return run_project_task(ctx, args, true)
  end,
}
