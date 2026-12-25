local M = {}

--- Runs git in a folder. Returns nil when it fails.
local function git(cwd, ...)
  local res = vim.system({ "git", ... }, { cwd = cwd }):wait()
  return res.code == 0 and res.stdout or nil
end

--- The branch online to show, as remote and name: the one this branch follows, or the remote's
--- main one for a branch that was never pushed.
local function branch_online(cwd)
  local ref = git(cwd, "rev-parse", "--symbolic-full-name", "@{upstream}")
  if not (ref and ref:find "^refs/remotes/") then
    ref = git(cwd, "symbolic-ref", "refs/remotes/origin/HEAD")
  end
  return (ref or ""):match "^refs/remotes/([^/]+)/([^\n]+)"
end

--- The number a line of the buffer has in the text online. A line that is not there gets the
--- number of the place it would go.
--- @param hunks integer[][] from vim.text.diff, online text first
function M.map_line(hunks, line)
  local shift = 0
  for _, hunk in ipairs(hunks) do
    local old, old_count, new, new_count = unpack(hunk)
    -- A side without lines names the line before the gap.
    local first = new_count == 0 and new + 1 or new
    if line < first then
      break
    elseif line < first + new_count then
      return math.max(1, old + math.min(line - first, math.max(old_count - 1, 0)))
    end
    shift = shift + old_count - new_count
  end
  return line + shift
end

local function encode(path)
  return (path:gsub("[^%w%-%._~/]", function(char)
    return ("%%%02X"):format(char:byte())
  end))
end

--- Opens the current line, or the selected ones, on the website of the branch's remote. A
--- commit's hash under the cursor opens the commit, and a buffer without a file the branch.
function M.open()
  local file = vim.uv.fs_realpath(vim.api.nvim_buf_get_name(0))
  local cwd = file and vim.fs.dirname(file)
  local visual = vim.fn.mode():find "[vV\22]" ~= nil
  local word = vim.fn.expand "<cword>"
  local on_commit = not visual
    and #word >= 7
    and not word:find "%X"
    and cwd
    and git(cwd, "cat-file", "-e", word .. "^{commit}")
  local remote, branch = nil, nil
  if cwd and not on_commit then
    remote, branch = branch_online(cwd)
  end
  if not remote then
    Snacks.gitbrowse()
    return
  end

  local name = vim.fs.basename(file)
  local path = (git(cwd, "ls-files", "--full-name", "-z", "--", file) or ""):match "^%Z+"
  local online = path and git(cwd, "show", ("refs/remotes/%s/%s:%s"):format(remote, branch, path))
  if not online then
    vim.notify(("%s is not on %s/%s yet"):format(name, remote, branch), vim.log.levels.WARN)
    return
  end

  local text = table.concat(vim.api.nvim_buf_get_lines(0, 0, -1, false), "\n") .. "\n"
  local hunks = vim.text.diff(online, text, { result_type = "indices" })
  local from, to = vim.fn.line ".", vim.fn.line(visual and "v" or ".")
  local repo = Snacks.gitbrowse.get_repo(vim.trim(git(cwd, "remote", "get-url", remote) or ""))
  local url = Snacks.gitbrowse.get_url(repo, {
    branch = encode(branch),
    file = encode(path),
    line_start = M.map_line(hunks, math.min(from, to)),
    line_end = M.map_line(hunks, math.max(from, to)),
  }, { what = "file" })
  -- GitHub shows a Markdown file rendered, where a line has no address, unless asked for its text.
  if repo:find("github.com", 1, true) and path:find "%.md$" then
    url = url:gsub("#", "?plain=1#", 1)
  end
  vim.notify(("Opening %s on %s/%s"):format(name, remote, branch))
  vim.ui.open(url)
end

return M
