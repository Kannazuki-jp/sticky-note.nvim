local util = require("sticky.util")
local store = require("sticky.store")

local M = {}

-- 実行中のメモ状態を保持
local state = {
  config = nil,
  ns = nil,
  notes_by_buf = {},
  notes_by_path = {},
  save_debounced = nil,
}

local function now()
  return os.time()
end

-- 表示用のプレビュー文字列を作成
local function preview_text(text, limit)
  if not text or text == "" then
    return ""
  end
  local first_line = text:match("[^\n]*") or text
  if #first_line > limit then
    return first_line:sub(1, limit) .. "..."
  end
  return first_line
end

-- 仮想テキスト用の表示文字列を組み立て
local function build_virt_text(text)
  local icon = state.config.icon
  local preview = preview_text(text, state.config.preview_chars)
  local display = icon
  if preview ~= "" then
    display = icon .. " " .. preview
  end
  return { { display, state.config.highlight } }
end

-- バッファ単位のメモテーブルを用意
local function buffer_notes(bufnr)
  if not state.notes_by_buf[bufnr] then
    state.notes_by_buf[bufnr] = {}
  end
  return state.notes_by_buf[bufnr]
end

function M.setup(config)
  state.config = config
  state.ns = vim.api.nvim_create_namespace("sticky_notes")
  state.notes_by_buf = {}
  state.notes_by_path = store.load(config.data_path)
  -- 保存はデバウンスしてIOを抑える
  state.save_debounced = util.debounce(config.save_debounce_ms, function()
    store.save(config.data_path, state.notes_by_path)
  end)
end

function M.load_buffer(bufnr)
  if not util.is_file_buffer(bufnr) then
    return
  end
  local path = util.buf_path(bufnr)
  if not path then
    return
  end

  vim.api.nvim_buf_clear_namespace(bufnr, state.ns, 0, -1)
  state.notes_by_buf[bufnr] = {}

  local notes = state.notes_by_path[path] or {}
  local line_count = vim.api.nvim_buf_line_count(bufnr)
  for _, note in ipairs(notes) do
    if type(note.row) ~= "number" or note.row < 0 or note.row >= line_count then
      goto continue
    end
    local id = vim.api.nvim_buf_set_extmark(bufnr, state.ns, note.row, note.col, {
      virt_text = build_virt_text(note.text),
      virt_text_pos = "eol",
      hl_mode = "combine",
    })
    buffer_notes(bufnr)[id] = {
      id = id,
      path = path,
      row = note.row,
      col = note.col,
      text = note.text,
      created_at = note.created_at or now(),
      updated_at = note.updated_at or now(),
    }
    ::continue::
  end
end

function M.sync_buffer(bufnr)
  if not util.is_file_buffer(bufnr) then
    return
  end
  local path = util.buf_path(bufnr)
  if not path then
    return
  end
  local buf_notes = state.notes_by_buf[bufnr]
  if not buf_notes then
    return
  end
  local list = {}
  for id, note in pairs(buf_notes) do
    local pos = vim.api.nvim_buf_get_extmark_by_id(bufnr, state.ns, id, {})
    if #pos == 2 then
      note.row = pos[1]
      note.col = pos[2]
      table.insert(list, {
        row = note.row,
        col = note.col,
        text = note.text,
        created_at = note.created_at,
        updated_at = note.updated_at,
      })
    end
  end
  -- パス単位の保存用構造へ反映
  state.notes_by_path[path] = list
end

function M.schedule_save(bufnr)
  M.sync_buffer(bufnr)
  state.save_debounced()
end

function M.create_note(bufnr, row, col, text)
  if not util.is_file_buffer(bufnr) then
    return nil
  end
  local path = util.buf_path(bufnr)
  if not path then
    return nil
  end
  local id = vim.api.nvim_buf_set_extmark(bufnr, state.ns, row, col, {
    virt_text = build_virt_text(text),
    virt_text_pos = "eol",
    hl_mode = "combine",
  })
  local note = {
    id = id,
    path = path,
    row = row,
    col = col,
    text = text,
    created_at = now(),
    updated_at = now(),
  }
  buffer_notes(bufnr)[id] = note
  return note
end

function M.update_note(bufnr, id, text)
  local buf_notes = buffer_notes(bufnr)
  local note = buf_notes[id]
  if not note then
    return nil
  end
  local pos = vim.api.nvim_buf_get_extmark_by_id(bufnr, state.ns, id, {})
  if #pos == 2 then
    note.row = pos[1]
    note.col = pos[2]
  end
  note.text = text
  note.updated_at = now()
  vim.api.nvim_buf_set_extmark(bufnr, state.ns, note.row, note.col, {
    id = id,
    virt_text = build_virt_text(text),
    virt_text_pos = "eol",
    hl_mode = "combine",
  })
  return note
end

function M.delete_note(bufnr, id)
  local buf_notes = buffer_notes(bufnr)
  if not buf_notes[id] then
    return
  end
  vim.api.nvim_buf_del_extmark(bufnr, state.ns, id)
  buf_notes[id] = nil
end

function M.find_note_at_line(bufnr, row)
  -- 行に紐づく最初のメモを取得
  local extmarks = vim.api.nvim_buf_get_extmarks(
    bufnr,
    state.ns,
    { row, 0 },
    { row + 1, 0 },
    { details = false }
  )
  if #extmarks == 0 then
    return nil
  end
  local id = extmarks[1][1]
  local note = buffer_notes(bufnr)[id]
  return note
end

function M.get_all_notes()
  local all = {}
  for path, notes in pairs(state.notes_by_path) do
    for _, note in ipairs(notes) do
      table.insert(all, {
        path = path,
        row = note.row,
        col = note.col,
        text = note.text,
        created_at = note.created_at,
        updated_at = note.updated_at,
      })
    end
  end
  return all
end

function M.open_note(note)
  if not note or not note.path then
    return
  end
  -- ファイルを開いて該当行へ移動
  vim.cmd("edit " .. vim.fn.fnameescape(note.path))
  local row = (note.row or 0) + 1
  local col = note.col or 0
  vim.api.nvim_win_set_cursor(0, { row, col })
end

function M.save_all()
  for bufnr, _ in pairs(state.notes_by_buf) do
    if vim.api.nvim_buf_is_valid(bufnr) then
      M.sync_buffer(bufnr)
    end
  end
  store.save(state.config.data_path, state.notes_by_path)
end

-- 孤立した付箋（ファイルが存在しない）を取得
function M.get_orphaned_notes()
  local orphaned = {}
  for path, notes in pairs(state.notes_by_path) do
    if not util.file_exists(path) then
      local filename = vim.fn.fnamemodify(path, ":t")
      for _, note in ipairs(notes) do
        table.insert(orphaned, {
          original_path = path,
          filename = filename,
          row = note.row,
          col = note.col,
          text = note.text,
          created_at = note.created_at,
          updated_at = note.updated_at,
        })
      end
    end
  end
  return orphaned
end

-- 孤立付箋のパスを新しいパスに変更
function M.relink_notes(old_path, new_path)
  local notes = state.notes_by_path[old_path]
  if not notes then
    return false
  end
  -- 正規化
  new_path = util.normalize_path(new_path) or new_path
  -- 既存のパスに付箋がある場合はマージ
  if state.notes_by_path[new_path] then
    for _, note in ipairs(notes) do
      table.insert(state.notes_by_path[new_path], note)
    end
  else
    state.notes_by_path[new_path] = notes
  end
  state.notes_by_path[old_path] = nil
  state.save_debounced()
  return true
end

-- 孤立付箋を全て削除
function M.purge_orphaned()
  local count = 0
  local to_remove = {}
  for path, _ in pairs(state.notes_by_path) do
    if not util.file_exists(path) then
      table.insert(to_remove, path)
    end
  end
  for _, path in ipairs(to_remove) do
    state.notes_by_path[path] = nil
    count = count + 1
  end
  if count > 0 then
    state.save_debounced()
  end
  return count
end

return M
