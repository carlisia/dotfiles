<!-- markdownlint-configure-file { "MD024": { "siblings_only": true } } -->

# Nvim and cmux navigation cheat sheet

Names in parentheses are the `cmux.json` shortcut keys. A cmux key marked _(custom)_ is set in this repo's `cmux.json`; the rest are cmux's defaults as listed in the commented template inside that file.

## Focus

### Nvim

| Do this                                                                  | Keys                                             |
| ------------------------------------------------------------------------ | ------------------------------------------------ |
| Focus the window left / below / above / right (also works in a terminal) | `Opt-Left` / `Opt-Down` / `Opt-Up` / `Opt-Right` |
| Focus the window left / right                                            | `Ctrl-h` / `Ctrl-l`                              |
| Next / previous window (repeat with `]` / `[`)                           | `]w` / `[w`                                      |

`Ctrl-j` / `Ctrl-k` scroll half a page instead of moving between windows.

### cmux

| Do this                                                              | Keys                                                                 |
| -------------------------------------------------------------------- | -------------------------------------------------------------------- |
| Focus the pane left / right / up / down (`focusLeft` ...) _(custom)_ | `Cmd-Ctrl-Left` / `Cmd-Ctrl-Right` / `Cmd-Ctrl-Up` / `Cmd-Ctrl-Down` |
| Focus pane N (`focusPaneByNumber`) _(custom)_                        | `Ctrl-1` ... `Ctrl-9`                                                |
| Back to the last focused place (`focusHistoryLast`) _(custom)_       | `Cmd-Ctrl-;`                                                         |
| Back / forward through focus history                                 | `Cmd-[` / `Cmd-]`                                                    |
| Focus the right sidebar                                              | `Cmd-Shift-e`                                                        |

## Split

### Nvim

| Do this                                                        | Keys                           |
| -------------------------------------------------------------- | ------------------------------ |
| Open in a horizontal split / vertical split / tab (mini.files) | `Ctrl-h` / `Ctrl-v` / `Ctrl-t` |

### cmux

| Do this               | Keys         |
| --------------------- | ------------ |
| Make all splits equal | `Cmd-Ctrl-=` |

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

- `Cmd-Opt-Left` / `Cmd-Opt-Right` (`goto_split`, taken by surface next / previous)
- `Opt-1` ... `Opt-9` (`goto_tab`, taken by surface N)
- `Cmd-Ctrl-Left` / `Cmd-Ctrl-Right` (tab next / previous, taken by pane focus)
- `Cmd-t`
- `Cmd-Shift-h`
- `Cmd-Shift-l`
- `Cmd-Shift-t`
- `Cmd-Shift-p`
- `Cmd-Shift-,`
