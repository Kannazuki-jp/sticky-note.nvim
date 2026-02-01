local core = require("sticky.core")

-- テスト用のヘルパー関数
local function temp_file(name)
  return vim.g.test_tmp_dir .. "/" .. name
end

local function create_test_buffer(name, lines)
  local buf = vim.api.nvim_create_buf(true, false)
  local path = temp_file(name or "test.lua")
  vim.api.nvim_buf_set_name(buf, path)
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines or { "line 1", "line 2", "line 3", "line 4", "line 5" })
  return buf, path
end

local function cleanup_buffer(buf)
  if vim.api.nvim_buf_is_valid(buf) then
    vim.api.nvim_buf_delete(buf, { force = true })
  end
end

-- テスト前にcoreをセットアップ
local test_config = {
  icon = "",
  preview_chars = 12,
  highlight = "Comment",
  data_path = "",
  use_nui = false,
  auto_save = false,
  save_debounce_ms = 100,
}

describe("core", function()
  before_each(function()
    test_config.data_path = temp_file("core_test_notes.json")
    core.setup(test_config)
  end)

  describe("create_note", function()
    it("メモを作成しextmarkを登録する", function()
      local buf, path = create_test_buffer("create_test.lua")
      core.load_buffer(buf)

      local note = core.create_note(buf, 0, 0, "test note")

      assert.is_not_nil(note)
      assert.equals("test note", note.text)
      assert.equals(0, note.row)
      assert.equals(0, note.col)
      assert.is_not_nil(note.id)
      assert.is_not_nil(note.created_at)
      assert.is_not_nil(note.updated_at)

      cleanup_buffer(buf)
    end)

    it("virt_textが表示される", function()
      local buf = create_test_buffer("virt_test.lua")
      core.load_buffer(buf)

      local note = core.create_note(buf, 0, 0, "hello world")
      local ns = vim.api.nvim_create_namespace("sticky_notes")
      local marks = vim.api.nvim_buf_get_extmarks(buf, ns, 0, -1, { details = true })

      assert.equals(1, #marks)
      assert.is_not_nil(marks[1][4].virt_text)

      cleanup_buffer(buf)
    end)

    it("ファイルバッファ以外ではnilを返す", function()
      local buf = vim.api.nvim_create_buf(false, true)
      vim.api.nvim_set_option_value("buftype", "nofile", { buf = buf })

      local note = core.create_note(buf, 0, 0, "test")
      assert.is_nil(note)

      cleanup_buffer(buf)
    end)
  end)

  describe("update_note", function()
    it("メモのtextを更新する", function()
      local buf = create_test_buffer("update_test.lua")
      core.load_buffer(buf)

      local note = core.create_note(buf, 0, 0, "original")
      local updated = core.update_note(buf, note.id, "updated text")

      assert.is_not_nil(updated)
      assert.equals("updated text", updated.text)

      cleanup_buffer(buf)
    end)

    it("updated_atが更新される", function()
      local buf = create_test_buffer("update_time_test.lua")
      core.load_buffer(buf)

      local note = core.create_note(buf, 0, 0, "original")
      local original_updated_at = note.updated_at

      -- 少し待ってから更新
      vim.wait(1100, function() return false end)

      local updated = core.update_note(buf, note.id, "new text")
      assert.is_true(updated.updated_at >= original_updated_at)

      cleanup_buffer(buf)
    end)

    it("存在しないidでnilを返す", function()
      local buf = create_test_buffer("update_invalid.lua")
      core.load_buffer(buf)

      local result = core.update_note(buf, 99999, "text")
      assert.is_nil(result)

      cleanup_buffer(buf)
    end)
  end)

  describe("delete_note", function()
    it("メモを削除しextmarkを削除する", function()
      local buf = create_test_buffer("delete_test.lua")
      core.load_buffer(buf)

      local note = core.create_note(buf, 0, 0, "to be deleted")
      core.delete_note(buf, note.id)

      local found = core.find_note_at_line(buf, 0)
      assert.is_nil(found)

      cleanup_buffer(buf)
    end)

    it("存在しないidでも例外を投げない", function()
      local buf = create_test_buffer("delete_invalid.lua")
      core.load_buffer(buf)

      assert.has_no.errors(function()
        core.delete_note(buf, 99999)
      end)

      cleanup_buffer(buf)
    end)
  end)

  describe("find_note_at_line", function()
    it("指定行のメモを取得する", function()
      local buf = create_test_buffer("find_test.lua")
      core.load_buffer(buf)

      core.create_note(buf, 2, 0, "note at line 3")

      local found = core.find_note_at_line(buf, 2)
      assert.is_not_nil(found)
      assert.equals("note at line 3", found.text)

      cleanup_buffer(buf)
    end)

    it("メモがない行ではnilを返す", function()
      local buf = create_test_buffer("find_empty.lua")
      core.load_buffer(buf)

      local found = core.find_note_at_line(buf, 0)
      assert.is_nil(found)

      cleanup_buffer(buf)
    end)

    it("複数メモがあっても正しい行のメモを取得する", function()
      local buf = create_test_buffer("find_multi.lua")
      core.load_buffer(buf)

      core.create_note(buf, 0, 0, "note at line 1")
      core.create_note(buf, 2, 0, "note at line 3")
      core.create_note(buf, 4, 0, "note at line 5")

      local found = core.find_note_at_line(buf, 2)
      assert.is_not_nil(found)
      assert.equals("note at line 3", found.text)

      cleanup_buffer(buf)
    end)
  end)

  describe("行の増減による追従", function()
    it("行挿入後もextmarkが追従する", function()
      local buf = create_test_buffer("insert_test.lua")
      core.load_buffer(buf)

      -- 3行目(row=2)にメモを作成
      local note = core.create_note(buf, 2, 0, "tracking note")

      -- 1行目の前に新しい行を挿入
      vim.api.nvim_buf_set_lines(buf, 0, 0, false, { "new line" })

      -- メモは4行目(row=3)に移動しているはず
      local found_old = core.find_note_at_line(buf, 2)
      local found_new = core.find_note_at_line(buf, 3)

      assert.is_nil(found_old)
      assert.is_not_nil(found_new)
      assert.equals("tracking note", found_new.text)

      cleanup_buffer(buf)
    end)

    it("行削除後もextmarkが追従する", function()
      local buf = create_test_buffer("delete_line_test.lua")
      core.load_buffer(buf)

      -- 3行目(row=2)にメモを作成
      local note = core.create_note(buf, 2, 0, "tracking note")

      -- 1行目を削除
      vim.api.nvim_buf_set_lines(buf, 0, 1, false, {})

      -- メモは2行目(row=1)に移動しているはず
      local found_old = core.find_note_at_line(buf, 2)
      local found_new = core.find_note_at_line(buf, 1)

      assert.is_nil(found_old)
      assert.is_not_nil(found_new)
      assert.equals("tracking note", found_new.text)

      cleanup_buffer(buf)
    end)
  end)

  describe("sync_buffer", function()
    it("extmark位置をnotes_by_pathに同期する", function()
      local buf = create_test_buffer("sync_test.lua")
      core.load_buffer(buf)

      -- メモを作成
      core.create_note(buf, 2, 0, "sync note")

      -- 行を挿入してextmarkを移動させる
      vim.api.nvim_buf_set_lines(buf, 0, 0, false, { "new line" })

      -- 同期実行
      core.sync_buffer(buf)

      -- get_all_notesで確認（row=3に移動しているはず）
      local all = core.get_all_notes()
      local found = false
      for _, note in ipairs(all) do
        if note.text == "sync note" then
          assert.equals(3, note.row)
          found = true
        end
      end
      assert.is_true(found)

      cleanup_buffer(buf)
    end)
  end)

  describe("get_all_notes", function()
    it("全てのメモを取得する", function()
      local buf1 = create_test_buffer("all1.lua")
      local buf2 = create_test_buffer("all2.lua")
      core.load_buffer(buf1)
      core.load_buffer(buf2)

      core.create_note(buf1, 0, 0, "note in file1")
      core.create_note(buf2, 0, 0, "note in file2")
      core.sync_buffer(buf1)
      core.sync_buffer(buf2)

      local all = core.get_all_notes()
      assert.is_true(#all >= 2)

      cleanup_buffer(buf1)
      cleanup_buffer(buf2)
    end)
  end)
end)
