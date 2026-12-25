-- Opening a problem, with Neovim free to use while it downloads:
--
-- * A problem opened before opens at once, from the copy kept in the plugin's cache folder. A
--   copy older than the problem list may get is replaced after the problem has opened.
-- * A download that lasts shows a notice, and one that fails says why.
-- * The problem chosen last is the one that opens.
-- * The plugins a file needs load while the menu is on screen, ahead of the first problem.

local M = {}

local notice_after_ms = 300
local plugins_after_ms = 300
local limit_s = "10"

--- The fields leetcode.nvim asks for, for any query that returns a question.
---@return string
function M.fields()
  return assert(require("leetcode.api.queries").question:match "question%b()%s*(%b{})")
end

-- Copies are kept apart by the fields asked for, so a plugin update that reads others finds none.
local function path(slug)
  local folder = require("leetcode.config").storage.cache:absolute() .. "/questions"
  return ("%s/%s.%s.json"):format(folder, slug, vim.fn.sha256(M.fields()):sub(1, 8))
end

--- Asks for something without blocking.
---@param query string
---@param variables table|nil
---@param cb fun(data: table|nil, err: table|nil)
function M.ask(query, variables, cb)
  require("leetcode.api.utils").query(query, variables, {
    raw = { "--max-time", limit_s },
    callback = function(res, err)
      if not err and type(res.data) ~= "table" then
        err = { msg = "LeetCode sent no answer" }
      end
      cb(not err and res.data or nil, err)
    end,
  })
end

--- Keeps a question as LeetCode sent it, for the next time it is opened.
---@param question table
function M.keep(question)
  -- A premium question comes without its text to those who are not members.
  if type(question.content) ~= "string" then
    return
  end
  local file = path(question.title_slug)
  vim.fn.mkdir(vim.fs.dirname(file), "p")
  local new = file .. "." .. vim.uv.os_getpid()
  if vim.fn.writefile({ vim.json.encode(question) }, new, "b") == 0 then
    vim.uv.fs_rename(new, file)
  end
end

---@return table|nil question, boolean|nil old
local function kept(slug)
  local file = path(slug)
  local stat = vim.uv.fs_stat(file)
  if not stat then
    return nil
  end
  local ok, question = pcall(function()
    return vim.json.decode(table.concat(vim.fn.readfile(file, "b"), "\n"))
  end)
  if ok and type(question) == "table" and question.title_slug == slug then
    return question, os.time() - stat.mtime.sec > require("leetcode.config").user.cache.update_interval
  end
end

local function download(slug, cb)
  M.ask(require("leetcode.api.queries").question, { titleSlug = slug }, function(data, err)
    local question = data and data.question
    if not err and type(question) ~= "table" then
      err = { msg = "LeetCode has no question " .. slug }
    end
    if err then
      return cb(nil, err)
    end
    M.keep(question)
    cb(question)
  end)
end

-- What the plugin makes of the answer.
local function decoded(question)
  local utils = require "leetcode.api.utils"
  question.meta_data = select(2, pcall(utils.decode, question.meta_data))
  question.stats = select(2, pcall(utils.decode, question.stats))
  if type(question.similar) == "string" then
    question.similar = utils.normalize_similar_cn(question.similar)
  end
  return question
end

-- Runs open outside insert mode and the command line, where typing would go on in the solution.
local function when_free(open)
  local mode = vim.api.nvim_get_mode().mode
  if mode:find "^c" then
    vim.api.nvim_create_autocmd("CmdlineLeave", {
      once = true,
      callback = vim.schedule_wrap(function()
        when_free(open)
      end),
    })
    return
  end
  if mode:find "^[iR]" then
    vim.cmd.stopinsert()
  end
  open()
end

local function open_without_blocking()
  local Question = require "leetcode-ui.question"
  local api = require "leetcode.api.question"
  local mount, by_title_slug = assert(Question.mount), assert(api.by_title_slug)

  -- The plugin's own mount asks for the question; it gets the one that has arrived.
  local arrived
  function api.by_title_slug(slug)
    local question = arrived
    arrived = nil
    return question or by_title_slug(slug)
  end

  local current
  function Question:mount()
    local slug = self.cache.title_slug
    if require("leetcode.utils").detect_duplicate_question(slug, self.lang) then
      current = nil
      return mount(self)
    end
    if current and current.slug == slug then
      return self
    end
    local opening = { slug = slug }
    current = opening

    local function open(question)
      when_free(function()
        if current ~= opening then
          return
        end
        current = nil
        arrived = decoded(question)
        mount(self)
        arrived = nil
      end)
    end

    local question, old = kept(slug)
    if question then
      vim.schedule(function()
        open(question)
        if old then
          download(slug, function() end)
        end
      end)
      return self
    end

    local name = ("%s. %s"):format(self.cache.frontend_id or "", self.cache.title or slug)
    local spinner
    vim.defer_fn(function()
      if current == opening then
        spinner = require("leetcode.logger.spinner"):start("Loading " .. name)
      end
    end, notice_after_ms)
    download(slug, function(answer, err)
      local latest = current == opening
      if err then
        spinner = spinner or (latest and require("leetcode.logger.spinner"):start "")
        if spinner then
          require("configs.leetcode_spinner").fail(spinner, ("%s not opened: %s"):format(name, err.msg))
        end
        current = not latest and current or nil
        return
      end
      if spinner then
        spinner:success("Loaded " .. name)
      end
      if latest then
        open(answer)
      end
    end)
    return self
  end
end

-- NvChad loads its file plugins (language servers, git signs, folds) on this event, which it
-- otherwise sends when the first file opens.
local function load_file_plugins()
  vim.defer_fn(function()
    vim.api.nvim_exec_autocmds("User", { pattern = "FilePost", modeline = false })
  end, plugins_after_ms)
end

function M.setup()
  require "configs.leetcode_extend"("opening", { open_without_blocking, load_file_plugins })
end

return M
