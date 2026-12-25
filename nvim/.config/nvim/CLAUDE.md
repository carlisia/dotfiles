# Neovim config

NvChad runs as a plugin of this folder, which is linked whole from `~/.config/nvim`: an edit here is live at the next start.

- **Tests**: `tests/run.sh [FILE...]`. The pre-commit hook runs all of them on the staged config.
- **Changing leetcode.nvim**: override its modules from `lua/configs/leetcode_*.lua` with `require "configs.leetcode_extend"(name, { fn, ... })`, whose header says when each one runs. An update replaces the plugin's own folder.
- **Overriding a `:Leet` command**: `cmd.commands.<name>[1]` holds the function it captured at load, so set both that and the module's field.
- **Walks**: `~/.claude/harness/dotfiles/walks` drives this config in a real terminal, with a made-up leetcode.com. Its header lists the tasks.
