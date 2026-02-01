# Sticky Notes for Neovim

[日本語](README_ja.md)

A Neovim plugin for attaching local sticky notes to specific lines without modifying your code.

## Features

- Attach notes to any line in your code
- Notes follow line changes (insertions/deletions) using extmarks
- Persistent storage in JSON format
- Hover preview on cursor hold
- Telescope integration for note listing
- Recovery system for notes orphaned by file moves/renames

## Installation (lazy.nvim)

```lua
{
  "your-username/sticky.nvim",
  config = function()
    require("sticky").setup({
      -- your configuration here
    })
  end,
}
```

## Commands

| Command | Description |
|---------|-------------|
| `:StickyNew` | Create a note on the current line |
| `:StickyEdit` | Edit the note on the current line |
| `:StickyDelete` | Delete the note on the current line |
| `:StickyList` | Show all notes |
| `:StickyOrphaned` | Show orphaned notes (for recovery after file move/rename) |
| `:StickyPurge` | Delete all orphaned notes |

## Configuration

```lua
require("sticky").setup({
  icon = "",                -- Icon displayed in virtual text
  preview_chars = 12,          -- Number of characters to preview inline
  highlight = "Comment",       -- Highlight group for virtual text
  data_path = vim.fn.stdpath("data") .. "/sticky/notes.json",
  use_nui = true,              -- Use nui.nvim for floating windows
  auto_save = true,            -- Auto-save on text changes
  save_debounce_ms = 300,      -- Debounce interval for saving
  hover_preview = true,        -- Show preview on cursor hold
  hover_delay_ms = 0,          -- Additional delay after CursorHold
  hover_updatetime_ms = 100,   -- Set updatetime for faster hover
  float_position = "cursor",   -- Float position: "cursor", "center", "right"
  float_min_width = 28,
  float_max_width = 56,
  float_min_height = 3,
  float_max_height = 6,
  orphan_check_on_startup = true,  -- Check for orphaned notes on startup
  orphan_search_dirs = nil,        -- Directories to search for fuzzy matching (nil = cwd)
})
```

## Dependencies

- Required: None (pure Lua implementation)
- Optional: `nui.nvim` (rich floating UI)
- Optional: `telescope.nvim` (list UI)

## Recovering Orphaned Notes

When you move or rename a file, associated notes become "orphaned" since the original path no longer exists.

On startup, you'll see a warning if orphaned notes are detected.

Run `:StickyOrphaned` to:
1. View a list of orphaned notes
2. Automatically search for files with matching names
3. Select a candidate or manually specify a path to relink

## Storage

Notes are stored locally as JSON. The default path is `~/.local/share/nvim/sticky/notes.json` (or equivalent on your system).

## License

MIT
