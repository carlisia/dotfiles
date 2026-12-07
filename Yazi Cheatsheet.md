# Yazi cheat sheet

The keys that run with this repo's config: yazi 25.3 defaults plus `yazi/.config/yazi/keymap.toml`. When a custom key and a default key start with the same key, the custom one wins. Press `~` inside yazi for the full live list.

## Delete, copy, move, rename

| Do this | Keys |
| --- | --- |
| **Delete** (to the Trash) | `x` |
| **Delete** permanently | `X` |
| **Copy** | `y` on the file, go to the target folder, `p` |
| **Move** | `d` on the file, go to the target folder, `p` |
| Paste and overwrite what is there | `P` |
| Cancel a pending copy or move | `Y`, or `u` (also clears the selection) |
| **Rename** | `r` (cursor before the extension) |
| Rename, starting from an empty name | `R` or `C` |
| Rename, cursor at the start / end | `I` / `A` |
| New file | `a` or `+` or `_`, then type the name |
| New folder | `a`, then type the name ending in `/` |
| Symlink the cut/copied files here | `-` |
| Hardlink the cut/copied files here | `=` |
| Change permissions | `cm` |

Every operation acts on the selected files, or on the file under the cursor when nothing is selected.

## Select several files

| Do this | Keys |
| --- | --- |
| Select / unselect, move down | `Space` |
| Select a range | `v`, move, then act |
| Select all | `Ctrl-a` |
| Invert the selection | `Ctrl-r` |
| Clear the selection | `Esc` |

## Get around

| Do this | Keys |
| --- | --- |
| Down / up | `j` / `k` |
| Into a folder, or open a file | `l` or `Enter` (skips through folders that hold only one folder) |
| Into a folder without skipping | `Right` |
| Up to the parent folder | `h` or `Left` |
| Move down / up in the parent folder | `J` / `K` |
| Top / bottom | `gg` / `G` |
| Half page down / up | `Ctrl-d` / `Ctrl-u` |
| Back / forward through visited folders | `H` / `L` |
| Home | `gh` |
| `~/.config` | `gc` |
| `~/Downloads` | `gd` |
| The dotfiles repo / its yazi config | `gv` / `ec` |
| Type a path to jump to | `g Space` |
| Jump to any file or folder (fzf) | `z` or `Z` |

## Open and look

| Do this | Keys |
| --- | --- |
| Open in the editor | `o` |
| Open in the pager | `i` |
| Pick which app opens it | `O` or `Shift-Enter` |
| Show file details | `Tab` |
| Show / hide dotfiles | `.` |

## Find

| Do this | Keys |
| --- | --- |
| Filter the folder as you type | `f` |
| Jump to the next / previous match | `/` / `?`, then `n` / `N` |
| Search file names below here (fd) | `s` |
| Search file contents below here (ripgrep) | `S` |
| Cancel a search | `Ctrl-s` |

## Tabs, sorting, views

| Do this | Keys |
| --- | --- |
| New tab here | `t` |
| Go to tab 1 to 9 | `1` to `9` |
| Previous / next tab | `[` / `]` |
| Move the tab left / right | `{` / `}` |
| Close the tab (quits on the last one) | `Ctrl-c` |
| Sort: name, natural, modified, size, extension | `,a` `,n` `,m` `,s` `,e` (capital letter reverses) |
| Show size / modified time / permissions | `ms` / `mm` / `mp` |

## Copy a path to the clipboard

| Do this | Keys |
| --- | --- |
| Full path | `cc` |
| Folder path | `cd` |
| File name | `cf` |
| File name without extension | `cn` |

## Shell and tasks

| Do this | Keys |
| --- | --- |
| Run a shell command | `;` |
| Run a shell command and wait for it | `:` |
| Open fish in this folder | `'1` |
| See running copies and deletes | `w` (`x` cancels the highlighted one) |
| Quit and leave the shell in this folder | `q` |
| Quit without changing the shell's folder | `Q` |
| Help: every key | `~` |
