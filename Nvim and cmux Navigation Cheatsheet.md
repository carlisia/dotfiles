<!-- markdownlint-configure-file { "MD024": { "siblings_only": true } } -->

# Nvim, cmux and Rex navigation cheat sheet

Names in parentheses are the `cmux.json` shortcut keys. A cmux key marked _(custom)_ is set in this repo's `cmux.json`; the rest are cmux's defaults as listed in the commented template inside that file. A Rex key marked _(custom)_ is set in this repo's `rex/.config/rex/init.lua`; the rest are Rex's defaults.

## Focus

### Nvim

| Do this                                                                  | Keys                                             |
| ------------------------------------------------------------------------ | ------------------------------------------------ |
| Focus the window left / below / above / right (also works in a terminal) | `Opt-Left` / `Opt-Down` / `Opt-Up` / `Opt-Right` |
| Focus the window left / right                                            | `Ctrl-h` / `Ctrl-l`                              |
| Next / previous window (repeat with `]` / `[`)                           | `]w` / `[w`                                      |

`Ctrl-j` / `Ctrl-k` scroll half a page instead of moving between windows.

### cmux

| Do this                                                              | Keys                                             |
| -------------------------------------------------------------------- | ------------------------------------------------ |
| Focus the pane left / right / up / down (`focusLeft` ...) _(custom)_ | `Cmd-Left` / `Cmd-Right` / `Cmd-Up` / `Cmd-Down` |
| Focus pane N (`focusPaneByNumber`) _(custom)_                        | `Ctrl-1` ... `Ctrl-9`                            |
| Back to the last focused place (`focusHistoryLast`) _(custom)_       | `Cmd-Ctrl-;`                                     |
| Back / forward through focus history                                 | `Cmd-[` / `Cmd-]`                                |
| Focus the right sidebar                                              | `Cmd-Shift-e`                                    |

### Rex

| Do this                                                | Keys                                                          |
| ------------------------------------------------------ | ------------------------------------------------------------- |
| Focus the pane left / right / up / down _(custom)_     | `Cmd-Left` / `Cmd-Right` / `Cmd-Up` / `Cmd-Down`              |
| Focus the pane left / below / above / right _(custom)_ | `Opt-Shift-h` / `Opt-Shift-j` / `Opt-Shift-k` / `Opt-Shift-l` |
| Focus the pane above / below                           | `Cmd-Opt-Up` / `Cmd-Opt-Down`                                 |
| Next / previous pane                                   | `Cmd-]` / `Cmd-[`                                             |
| Back / forward through visited places                  | `Cmd-Opt-[` / `Cmd-Opt-]`                                     |

Rex passes `Opt-Left` / `Opt-Right` to the program in the pane _(custom)_, so they reach Nvim's window focus.

## Split

### Nvim

| Do this                                                        | Keys                           |
| -------------------------------------------------------------- | ------------------------------ |
| Open in a horizontal split / vertical split / tab (mini.files) | `Ctrl-h` / `Ctrl-v` / `Ctrl-t` |

### cmux

| Do this               | Keys         |
| --------------------- | ------------ |
| Make all splits equal | `Cmd-Ctrl-=` |

### Rex

| Do this                                   | Keys                                                              |
| ----------------------------------------- | ----------------------------------------------------------------- |
| Split left / down / up / right _(custom)_ | `Ctrl-Shift-h` / `Ctrl-Shift-j` / `Ctrl-Shift-k` / `Ctrl-Shift-l` |
| Split right / down                        | `Cmd-d` / `Cmd-Shift-d`                                           |
| Split up / down                           | `Cmd-Shift-Up` / `Cmd-Shift-Down`                                 |

## Open

### Nvim

| Do this                   | Keys    |
| ------------------------- | ------- |
| Floating terminal, toggle | `Opt-f` |
| Bottom terminal, toggle   | `Opt-b` |
| Side terminal, toggle     | `Opt-s` |

### cmux

| Do this               | Keys        |
| --------------------- | ----------- |
| File explorer, toggle | `Cmd-Opt-b` |

### Rex

| Do this                          | Keys          |
| -------------------------------- | ------------- |
| Project board, toggle _(custom)_ | `Cmd-b`       |
| New floating pane _(custom)_     | `Cmd-Shift-f` |

## Yazi

| Do this                          | Keys         |
| -------------------------------- | ------------ |
| Yazi at the current file         | `<leader>yo` |
| Yazi at nvim's working directory | `<leader>yw` |
| Resume the last Yazi session     | `\,`        |

## Nvim

### Windows and splits

| Do this                                            | Keys                       |
| -------------------------------------------------- | -------------------------- |
| Any window command (mini.clue shows the menu)      | `\s` or `Ctrl-w`           |
| Narrower / wider by 5 columns (a count multiplies) | `Ctrl-Left` / `Ctrl-Right` |
| Zoom this window, toggle                           | `\Z`                       |
| Zen mode, toggle                                   | `\z`                       |

Inside mini.files:

| Do this                                       | Keys               |
| --------------------------------------------- | ------------------ |
| Go to a bookmark: config / working dir / home | `'c` / `'w` / `'~` |

## cmux

### Surfaces (tabs inside a pane)

| Do this                                                            | Keys                             |
| ------------------------------------------------------------------ | -------------------------------- |
| Next / previous surface (`nextSurface` / `prevSurface`) _(custom)_ | `Cmd-Opt-Right` / `Cmd-Opt-Left` |
| Surface N (`selectSurfaceByNumber`) _(custom)_                     | `Opt-1` ... `Opt-9`              |
| Rename surface                                                     | `Cmd-r`                          |

### Workspaces and windows

| Do this                                          | Keys                          |
| ------------------------------------------------ | ----------------------------- |
| Go to a workspace by name                        | `Cmd-p`                       |
| Workspace N                                      | `Cmd-1` ... `Cmd-9`           |
| Jump to the next unread                          | `Cmd-Shift-u`                 |
| Mark the oldest unread read and jump to the next | `Cmd-Ctrl-u`                  |
| Rename / close workspace                         | `Cmd-Shift-r` / `Cmd-Shift-w` |
| Collapse the focused workspace group, toggle     | `Cmd-Ctrl-.`                  |

### Sidebars, search, canvas

| Do this                                                    | Keys                                       |
| ---------------------------------------------------------- | ------------------------------------------ |
| Next / previous sidebar tab                                | `Cmd-Ctrl-]` / `Cmd-Ctrl-[`                |
| Find / next / previous                                     | `Cmd-f` / `Cmd-g` / `Cmd-Opt-g`            |
| Search all surfaces / search a directory                   | `Cmd-Opt-f` / `Cmd-Shift-f`                |
| Terminal copy mode, toggle                                 | `Cmd-Shift-m`                              |
| Canvas layout, toggle / overview / reveal the focused pane | `Cmd-Ctrl-c` / `Cmd-Ctrl-o` / `Cmd-Ctrl-r` |

### Ghostty keys that cmux swallows

cmux handles its own shortcuts before the terminal sees the key, so these Ghostty binds in `ghostty/.config/ghostty/config` never fire inside cmux:

- `Cmd-Left` / `Cmd-Right` / `Cmd-Up` / `Cmd-Down` (`goto_split`, taken by pane focus)
- `Opt-1` ... `Opt-9` (`goto_tab`, taken by surface N)
- `Cmd-t`
- `Cmd-Shift-h`
- `Cmd-Shift-l`
- `Cmd-Shift-t`
- `Cmd-Shift-p`
- `Cmd-Shift-,`

## Rex

### Panes

| Do this                                        | Keys                                                                                     |
| ---------------------------------------------- | ---------------------------------------------------------------------------------------- |
| Zoom the pane, toggle _(custom)_               | `Cmd-Enter`                                                                              |
| Zoom the pane, toggle                          | `Cmd-Shift-Enter`                                                                        |
| Move the pane left / right / up / down         | `Cmd-Opt-Shift-Left` / `Cmd-Opt-Shift-Right` / `Cmd-Opt-Shift-Up` / `Cmd-Opt-Shift-Down` |
| Float the pane over the layout                 | `Cmd-Opt-Enter`                                                                          |
| Minimize the floating window, or show it again | `Cmd-Opt-m`                                                                              |
| Close the pane / reopen the last closed pane   | `Cmd-w` / `Cmd-Shift-t`                                                                  |

### Tabs

| Do this                              | Keys                                 |
| ------------------------------------ | ------------------------------------ |
| Next / previous tab _(custom)_       | `Cmd-Opt-Right` / `Cmd-Opt-Left`     |
| Next / previous tab _(custom)_       | `Cmd-Shift-l` / `Cmd-Shift-h`        |
| Next / previous tab                  | `Cmd-Shift-]` / `Cmd-Shift-[`        |
| Tab N _(custom)_                     | `Opt-1` ... `Opt-9`                  |
| Tab by its letter _(custom)_         | `Cmd-j`, then the letter             |
| Tab 1 to 8 / last tab                | `Cmd-1` ... `Cmd-8` / `Cmd-9`        |
| Move the tab left / right _(custom)_ | `Cmd-Shift-Left` / `Cmd-Shift-Right` |
| Move the tab left / right _(custom)_ | `Cmd-Shift-,` / `Cmd-Shift-.`        |
| New / close tab                      | `Cmd-t` / `Cmd-Opt-w`                |
| Rename tab _(custom)_                | `Cmd-r`                              |
| Mark the tab unread or read          | `Cmd-Opt-u`                          |

### Sessions and windows

| Do this                          | Keys          |
| -------------------------------- | ------------- |
| Session picker                   | `Cmd-k`       |
| Tree of sessions, tabs and panes | `Cmd-p`       |
| New session on a chosen host     | `Cmd-Opt-n`   |
| New window _(custom)_            | `Cmd-n`       |
| Close window                     | `Cmd-Shift-w` |

### Sidebars, search, scrollback

| Do this                            | Keys                              |
| ---------------------------------- | --------------------------------- |
| Sidebar / activity sidebar, toggle | `Cmd-/` / `Cmd-.`                 |
| Tab filter                         | `Cmd-Opt-f`                       |
| Command palette                    | `Cmd-Shift-p`                     |
| Find / next / previous             | `Cmd-f` / `Cmd-g` / `Cmd-Shift-g` |
| Top / bottom of the scrollback     | `Cmd-Home` / `Cmd-End`            |
| Copy mode                          | `Cmd-Shift-c`                     |
| Reload the config _(custom)_       | `Cmd-Shift-r`                     |

### Same key, different action in cmux and Rex

| Keys                | cmux                                 | Rex                              |
| ------------------- | ------------------------------------ | -------------------------------- |
| `Cmd-[` / `Cmd-]`   | Back / forward through focus history | Previous / next pane             |
| `Cmd-1` ... `Cmd-9` | Workspace N                          | Tab 1 to 8, then the last tab    |
| `Cmd-p`             | Go to a workspace by name            | Tree of sessions, tabs and panes |
| `Cmd-Shift-r`       | Rename workspace                     | Reload the config                |
| `Cmd-Shift-w`       | Close workspace                      | Close window                     |
| `Cmd-Shift-u`       | Jump to the next unread              | Install a waiting update         |
| `Cmd-Opt-f`         | Search all surfaces                  | Tab filter                       |
| `Cmd-Shift-f`       | Search a directory                   | New floating pane                |
