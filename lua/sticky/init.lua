local core = require("sticky.core")
local ui = require("sticky.ui")
local list = require("sticky.list")
local util = require("sticky.util")

local M = {}

-- 既定の設定値
local defaults = {
  icon = "",
  preview_chars = 12,
  highlight = "Comment",
  data_path = vim.fn.stdpath("data") .. "/sticky/notes.json",
  use_nui = true,
  auto_save = true,
  save_debounce_ms = 300,
  hover_preview = true,
  hover_delay_ms = 0,
  hover_updatetime_ms = 100,
  float_position = "cursor",
  float_min_width = 28,
  float_max_width = 56,
  float_min_height = 3,
  float_max_height = 6,
  orphan_check_on_startup = true,
  orphan_search_dirs = nil,
}

local function merge_config(user)
  return vim.tbl_deep_extend("force", defaults, user or {})
end

-- 新規メモ作成用のエディタを開く
local function open_new_note(bufnr, row, col)
  ui.open_editor({
    title = "Sticky Note",
    text = "",
    use_nui = M.config.use_nui,
    config = M.config,
    on_save = function(text)
      local trimmed = text:gsub("^%s+", ""):gsub("%s+$", "")
      if trimmed == "" then
        return
      end
      core.create_note(bufnr, row, col, text)
      if M.config.auto_save then
        core.schedule_save(bufnr)
      end
    end,
  })
end

-- 既存メモを編集するエディタを開く
local function open_edit_note(bufnr, note)
  ui.open_editor({
    title = "Sticky Note",
    text = note.text or "",
    use_nui = M.config.use_nui,
    config = M.config,
    on_save = function(text)
      local trimmed = text:gsub("^%s+", ""):gsub("%s+$", "")
      if trimmed == "" then
        core.delete_note(bufnr, note.id)
      else
        core.update_note(bufnr, note.id, text)
      end
      if M.config.auto_save then
        core.schedule_save(bufnr)
      end
    end,
  })
end

-- カーソル行にメモを追加/編集するコマンド
local function command_new()
  local bufnr = vim.api.nvim_get_current_buf()
  if not util.is_file_buffer(bufnr) then
    vim.notify("Sticky notes are only available for file buffers", vim.log.levels.WARN)
    return
  end
  local row, col = unpack(vim.api.nvim_win_get_cursor(0))
  row = row - 1
  local note = core.find_note_at_line(bufnr, row)
  if note then
    open_edit_note(bufnr, note)
    return
  end
  open_new_note(bufnr, row, col)
end

-- カーソル行のメモを編集するコマンド
local function command_edit()
  local bufnr = vim.api.nvim_get_current_buf()
  local row = vim.api.nvim_win_get_cursor(0)[1] - 1
  local note = core.find_note_at_line(bufnr, row)
  if not note then
    vim.notify("No sticky note on this line", vim.log.levels.INFO)
    return
  end
  open_edit_note(bufnr, note)
end

-- カーソル行のメモを削除するコマンド
local function command_delete()
  local bufnr = vim.api.nvim_get_current_buf()
  local row = vim.api.nvim_win_get_cursor(0)[1] - 1
  local note = core.find_note_at_line(bufnr, row)
  if not note then
    vim.notify("No sticky note on this line", vim.log.levels.INFO)
    return
  end
  core.delete_note(bufnr, note.id)
  if M.config.auto_save then
    core.schedule_save(bufnr)
  end
end

-- メモ一覧を開く
local function command_list()
  list.open_list()
end

-- 孤立付箋一覧を開く
local function command_orphaned()
  list.open_orphaned_list(M.config.orphan_search_dirs)
end

-- 孤立付箋を全て削除
local function command_purge()
  local orphaned = core.get_orphaned_notes()
  if #orphaned == 0 then
    vim.notify("No orphaned sticky notes found", vim.log.levels.INFO)
    return
  end
  vim.ui.select({ "Yes", "No" }, {
    prompt = string.format("Delete all %d orphaned note(s)?", #orphaned),
  }, function(choice)
    if choice == "Yes" then
      local count = core.purge_orphaned()
      vim.notify(string.format("Deleted %d orphaned path(s)", count), vim.log.levels.INFO)
    end
  end)
end

-- プレビュー表示の状態を保持
local preview_state = {
  handle = nil,
  note_id = nil,
  bufnr = nil,
}

-- プレビューを閉じて状態をリセット
local function close_preview()
  if preview_state.handle and preview_state.handle.close then
    preview_state.handle.close()
  end
  preview_state.handle = nil
  preview_state.note_id = nil
  preview_state.bufnr = nil
end

-- ホバー位置のメモをプレビュー表示
local function show_preview()
  if not M.config.hover_preview then
    return
  end
  local bufnr = vim.api.nvim_get_current_buf()
  if not util.is_file_buffer(bufnr) then
    close_preview()
    return
  end
  local row = vim.api.nvim_win_get_cursor(0)[1] - 1
  local note = core.find_note_at_line(bufnr, row)
  if not note then
    close_preview()
    return
  end
  if preview_state.handle and preview_state.handle.win then
    if preview_state.note_id == note.id and preview_state.bufnr == bufnr then
      return
    end
  end
  close_preview()
  local handle = ui.open_preview({
    title = "Sticky Note",
    text = note.text or "",
    use_nui = M.config.use_nui,
    config = M.config,
  })
  preview_state.handle = handle
  preview_state.note_id = note.id
  preview_state.bufnr = bufnr
end

function M.setup(opts)
  M.config = merge_config(opts)
  core.setup(M.config)
  -- ホバー表示を遅延実行
  local hover_show = util.debounce(M.config.hover_delay_ms, show_preview)
  if M.config.hover_updatetime_ms and M.config.hover_updatetime_ms > 0 then
    if vim.o.updatetime > M.config.hover_updatetime_ms then
      vim.o.updatetime = M.config.hover_updatetime_ms
    end
  end

  vim.api.nvim_create_user_command("StickyNew", command_new, {})
  vim.api.nvim_create_user_command("StickyEdit", command_edit, {})
  vim.api.nvim_create_user_command("StickyDelete", command_delete, {})
  vim.api.nvim_create_user_command("StickyList", command_list, {})
  vim.api.nvim_create_user_command("StickyOrphaned", command_orphaned, {})
  vim.api.nvim_create_user_command("StickyPurge", command_purge, {})

  -- バッファ読み込み時にメモを復元
  local group = vim.api.nvim_create_augroup("StickyNotes", { clear = true })
  vim.api.nvim_create_autocmd({ "BufReadPost", "BufNewFile" }, {
    group = group,
    callback = function(args)
      core.load_buffer(args.buf)
    end,
  })

  if M.config.auto_save then
    -- 編集・保存時に自動保存を予約
    vim.api.nvim_create_autocmd({ "TextChanged", "TextChangedI", "BufWritePost" }, {
      group = group,
      callback = function(args)
        core.schedule_save(args.buf)
      end,
    })

    vim.api.nvim_create_autocmd("BufUnload", {
      group = group,
      callback = function(args)
        core.schedule_save(args.buf)
      end,
    })

    -- 終了時に全メモを保存
    vim.api.nvim_create_autocmd("VimLeavePre", {
      group = group,
      callback = function()
        core.save_all()
      end,
    })
  end

  if M.config.hover_preview then
    -- ホバー時にプレビューを表示/閉じる
    vim.api.nvim_create_autocmd({ "CursorHold", "CursorHoldI" }, {
      group = group,
      callback = function()
        hover_show()
      end,
    })

    vim.api.nvim_create_autocmd({ "CursorMoved", "CursorMovedI", "InsertEnter", "BufLeave" }, {
      group = group,
      callback = function()
        close_preview()
      end,
    })
  end

  -- フロート用のハイライト定義
  vim.api.nvim_set_hl(0, "StickyNoteNormal", { default = true, link = "NormalFloat" })
  vim.api.nvim_set_hl(0, "StickyNoteBorder", { default = true, link = "FloatBorder" })
  vim.api.nvim_set_hl(0, "StickyNoteTitle", { default = true, fg = "#c47a2c", bold = true })

  -- 起動時に孤立付箋をチェック
  if M.config.orphan_check_on_startup then
    vim.defer_fn(function()
      local orphaned = core.get_orphaned_notes()
      if #orphaned > 0 then
        vim.notify(
          string.format("[sticky.nvim] %d orphaned note(s) found. Run :StickyOrphaned to review.", #orphaned),
          vim.log.levels.WARN
        )
      end
    end, 100)
  end

  core.load_buffer(vim.api.nvim_get_current_buf())
end

return M
