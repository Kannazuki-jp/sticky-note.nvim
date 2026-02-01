local util = require("sticky.util")

local M = {}

-- フロート用のハイライトまとめ
local WINHL = table.concat({
  "Normal:StickyNoteNormal",
  "FloatBorder:StickyNoteBorder",
  "FloatTitle:StickyNoteTitle",
}, ",")

local function clamp(value, min_value, max_value)
  if value < min_value then
    return min_value
  end
  if value > max_value then
    return max_value
  end
  return value
end

-- テキスト行数を数える
local function count_lines(text)
  if not text or text == "" then
    return 1
  end
  local lines = vim.split(text, "\n", { plain = true })
  return math.max(1, #lines)
end

-- 設定と画面サイズからフロートサイズを計算
local function calc_size(text, config)
  local cfg = config or {}
  local max_width = cfg.float_max_width or 56
  local min_width = cfg.float_min_width or 28
  local max_height = cfg.float_max_height or 6
  local min_height = cfg.float_min_height or 3
  local width = math.min(max_width, math.max(min_width, vim.o.columns - 4))
  local line_count = count_lines(text)
  local padding = 2
  local height = clamp(line_count + padding, min_height, max_height)
  return width, height
end

-- カーソル周辺の表示位置を計算
local function calc_cursor_position(width, height)
  local row = 1
  local col = 0
  local max_row = vim.o.lines - height - 2
  local max_col = vim.o.columns - width - 2
  if max_row < 0 then
    max_row = 0
  end
  if max_col < 0 then
    max_col = 0
  end
  if row > max_row then
    row = max_row
  end
  if col > max_col then
    col = max_col
  end
  return row, col
end

-- 画面中央/右寄せの表示位置を計算
local function calc_editor_position(width, height, position)
  local row = math.floor((vim.o.lines - height) / 2)
  local col
  if position == "right" then
    col = vim.o.columns - width - 2
  else
    col = math.floor((vim.o.columns - width) / 2)
  end
  row = clamp(row, 0, math.max(0, vim.o.lines - height - 2))
  col = clamp(col, 0, math.max(0, vim.o.columns - width - 2))
  return row, col
end

-- 設定に応じて表示位置を切り替え
local function calc_position(width, height, config)
  local position = (config and config.float_position) or "cursor"
  if position == "center" or position == "right" then
    local row, col = calc_editor_position(width, height, position)
    return "editor", row, col
  end
  local row, col = calc_cursor_position(width, height)
  return "cursor", row, col
end

-- 最低限のフロートUIでエディタを開く
local function open_fallback(opts)
  local width, height = calc_size(opts.text, opts.config)
  local buf = vim.api.nvim_create_buf(false, true)
  vim.api.nvim_buf_set_option(buf, "buftype", "nofile")
  vim.api.nvim_buf_set_option(buf, "bufhidden", "wipe")
  vim.api.nvim_buf_set_option(buf, "filetype", "sticky-note")
  vim.api.nvim_buf_set_option(buf, "swapfile", false)
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, vim.split(opts.text or "", "\n"))
  local relative, row, col = calc_position(width, height, opts.config)
  local win = vim.api.nvim_open_win(buf, true, {
    relative = relative,
    width = width,
    height = height,
    row = row,
    col = col,
    style = "minimal",
    border = "double",
  })
  vim.api.nvim_win_set_option(win, "winhl", WINHL)

  -- 閉じる処理と保存処理を共通化
  local function close(save)
    if save then
      local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
      opts.on_save(util.join_lines(lines))
    end
    if vim.api.nvim_win_is_valid(win) then
      vim.api.nvim_win_close(win, true)
    end
  end

  local keymaps = {
    { "n", "q", function() close(false) end },
    { "n", "<Esc>", function() close(false) end },
    { "n", "<C-s>", function() close(true) end },
    { "i", "<C-s>", function() close(true) end },
  }

  for _, map in ipairs(keymaps) do
    vim.keymap.set(map[1], map[2], map[3], { buffer = buf, silent = true })
  end

  vim.api.nvim_buf_set_option(buf, "modifiable", true)
  vim.cmd("startinsert")
end

function M.open_editor(opts)
  -- NUIがあれば優先して使う
  if opts.use_nui then
    local ok, Popup = pcall(require, "nui.popup")
    if ok then
      local width, height = calc_size(opts.text, opts.config)
      local relative, row, col = calc_position(width, height, opts.config)
      local popup = Popup({
        relative = relative,
        position = { row = row, col = col },
        size = { width = width, height = height },
        border = { style = "double" },
        buf_options = { buftype = "nofile", bufhidden = "wipe", filetype = "sticky-note", swapfile = false },
        win_options = { winhighlight = WINHL },
      })
      popup:mount()
      vim.api.nvim_buf_set_lines(popup.bufnr, 0, -1, false, vim.split(opts.text or "", "\n"))
      local function close(save)
        if save then
          local lines = vim.api.nvim_buf_get_lines(popup.bufnr, 0, -1, false)
          opts.on_save(util.join_lines(lines))
        end
        popup:unmount()
      end

      vim.keymap.set("n", "q", function() close(false) end, { buffer = popup.bufnr, silent = true })
      vim.keymap.set("n", "<Esc>", function() close(false) end, { buffer = popup.bufnr, silent = true })
      vim.keymap.set({ "n", "i" }, "<C-s>", function() close(true) end, { buffer = popup.bufnr, silent = true })
      vim.cmd("startinsert")
      return
    end
  end

  open_fallback(opts)
end

-- 最低限のフロートUIでプレビューを開く
local function open_preview_fallback(opts)
  local width, height = calc_size(opts.text, opts.config)
  local buf = vim.api.nvim_create_buf(false, true)
  vim.api.nvim_buf_set_option(buf, "buftype", "nofile")
  vim.api.nvim_buf_set_option(buf, "bufhidden", "wipe")
  vim.api.nvim_buf_set_option(buf, "filetype", "sticky-note")
  vim.api.nvim_buf_set_option(buf, "modifiable", false)
  vim.api.nvim_buf_set_option(buf, "swapfile", false)
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, vim.split(opts.text or "", "\n"))
  local relative, row, col = calc_position(width, height, opts.config)
  local win = vim.api.nvim_open_win(buf, false, {
    relative = relative,
    width = width,
    height = height,
    row = row,
    col = col,
    style = "minimal",
    border = "double",
    focusable = false,
  })
  vim.api.nvim_win_set_option(win, "winhl", WINHL)

  return {
    win = win,
    close = function()
      if vim.api.nvim_win_is_valid(win) then
        vim.api.nvim_win_close(win, true)
      end
    end,
  }
end

function M.open_preview(opts)
  -- NUIのプレビューが使えない場合はフォールバック
  if opts.use_nui then
    local ok, Popup = pcall(require, "nui.popup")
    if ok then
      local width, height = calc_size(opts.text, opts.config)
      local relative, row, col = calc_position(width, height, opts.config)
      local popup = Popup({
        relative = relative,
        position = { row = row, col = col },
        size = { width = width, height = height },
        border = { style = "double" },
        focusable = false,
        buf_options = { buftype = "nofile", bufhidden = "wipe", filetype = "sticky-note", swapfile = false },
        win_options = { winhighlight = WINHL },
      })
      popup:mount()
      vim.api.nvim_buf_set_lines(popup.bufnr, 0, -1, false, vim.split(opts.text or "", "\n"))
      vim.api.nvim_buf_set_option(popup.bufnr, "modifiable", false)
      return {
        win = popup.winid,
        close = function()
          popup:unmount()
        end,
      }
    end
  end

  return open_preview_fallback(opts)
end

return M
