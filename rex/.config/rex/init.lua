-- Rex key bindings, layered so that Neovim, cmux and Rex do not compete for a key:
--   plain ctrl, alt+arrows, alt+h/j/k/l   reach the program in the pane
--   alt+1..9                              tabs
--   alt+shift, ctrl+shift + h/j/k/l       focus and split panes
--   cmd combinations                      windows, tabs and panes

-- Application
rex.bind("shift+cmd+r", "client.config.reload")
rex.bind("cmd+0", "client.font.reset")
rex.bind("cmd+n", "client.window.new")
rex.bind("cmd+c", "pane.copy")
rex.bind("cmd+v", "pane.paste")

-- Tabs
rex.bind("shift+cmd+h", "client.tab.previous")
rex.bind("shift+cmd+l", "client.tab.next")
rex.bind("alt+cmd+left", "client.tab.previous")
rex.bind("alt+cmd+right", "client.tab.next")
rex.bind("shift+cmd+,", "client.tab.move", { direction = "backward" })
rex.bind("shift+cmd+.", "client.tab.move", { direction = "forward" })
rex.bind("shift+cmd+left", "client.tab.move", { direction = "backward" })
rex.bind("shift+cmd+right", "client.tab.move", { direction = "forward" })
rex.bind("alt+1", "client.tab.goto", { index = 1 })
rex.bind("alt+2", "client.tab.goto", { index = 2 })
rex.bind("alt+3", "client.tab.goto", { index = 3 })
rex.bind("alt+4", "client.tab.goto", { index = 4 })
rex.bind("alt+5", "client.tab.goto", { index = 5 })
rex.bind("alt+6", "client.tab.goto", { index = 6 })
rex.bind("alt+7", "client.tab.goto", { index = 7 })
rex.bind("alt+8", "client.tab.goto", { index = 8 })
rex.bind("alt+9", "client.tab.goto", { index = 9 })

-- cmd+j, then a letter, goes to the tab that labels.lua gave that letter.
rex.action{
  name = "goto_tab_letter",
  title = "Go to Tab by Letter",
  args = { letter = "string" },
  run = function(ctx, args)
    local letter = args.letter:upper()
    local view, err = rex.session.view{}
    if not view then error(err, 0) end
    for _, window in ipairs(view.windows) do
      if window.label:match("^(%u+) %- ") == letter then
        -- By ID, because client.tab.goto counts positions and the Activity view has its own.
        rex.client.queue("session.select", {
          session_id = view.session_id,
          window_id = window.window_id,
        })
        return
      end
    end
    error("no tab " .. letter, 0)
  end,
}
for letter in ("abcdefghijklmnopqrstuvwxyz"):gmatch(".") do
  rex.bind("cmd+j>" .. letter, "goto_tab_letter", { letter = letter })
end

-- Panes
rex.bind("ctrl+shift+l", "pane.split", { direction = "right" })
rex.bind("ctrl+shift+h", "pane.split", { direction = "left" })
rex.bind("ctrl+shift+k", "pane.split", { direction = "up" })
rex.bind("ctrl+shift+j", "pane.split", { direction = "down" })
rex.bind("alt+shift+l", "pane.focus", { direction = "right" })
rex.bind("alt+shift+h", "pane.focus", { direction = "left" })
rex.bind("alt+shift+k", "pane.focus", { direction = "up" })
rex.bind("alt+shift+j", "pane.focus", { direction = "down" })
-- Rex ships cmd+arrows as line start/end and prompt jumps; a bind only stacks on top of
-- those, so clear them first.
rex.unbind("cmd+left")
rex.unbind("cmd+right")
rex.unbind("cmd+up")
rex.unbind("cmd+down")
rex.bind("cmd+left", "pane.focus", { direction = "left" })
rex.bind("cmd+right", "pane.focus", { direction = "right" })
rex.bind("cmd+up", "pane.focus", { direction = "up" })
rex.bind("cmd+down", "pane.focus", { direction = "down" })
rex.bind("cmd+enter", "pane.zoom")
rex.bind("shift+cmd+f", "pane.new_floating")

-- The project board floats over the current tab. The key hides it, and brings it back as it
-- was.
rex.action{
  name = "proj_board",
  title = "Show or Hide the Project Board",
  run = function(ctx)
    -- The server's own PATH has neither proj nor the rex command that proj runs.
    local home = os.getenv("HOME")
    local server = home .. "/Library/Application Support/com.superlogical.rex/RexServer"
    local path = server .. "/Versions/Current/Rex Server.app/Contents/MacOS:" .. os.getenv("PATH")
    local r, err = rex.exec(
      { home .. "/code/bin/proj", "board", "--float" },
      { env = { PATH = path, REX_BLOCK = ctx.block_id }, timeout = 10 }
    )
    if not r then error(err, 0) end
    if r.timed_out then error("proj board did not answer in 10 seconds", 0) end
    if r.stderr:match("%S") and r.code ~= 0 then error(r.stderr, 0) end
    if r.code ~= 0 then error("proj board ended with " .. (r.signal or "exit code " .. r.code), 0) end
  end,
}
rex.bind("cmd+b", "proj_board")

-- Neovim maps Option+arrows to window focus, so the terminal must receive the real keys.
rex.unbind("alt+left")
rex.unbind("alt+right")

-- Programs that come back after a Rex server restart, besides those Rex resumes by itself.
rex.set("resume.trust.proj", { command = { "proj", "board" }, detect = true })
