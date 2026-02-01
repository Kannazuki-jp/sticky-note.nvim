#!/usr/bin/env -S nvim -l
-- Neovimヘッドレスモードでテストを実行するスクリプト
-- 使用方法: nvim -l tests/run_tests.lua

-- スクリプトのパスから親ディレクトリを取得
local script_path = debug.getinfo(1, "S").source:sub(2)
local plugin_root = vim.fn.fnamemodify(script_path, ":h:h")
vim.opt.runtimepath:prepend(plugin_root)

-- テスト用の一時ディレクトリ
vim.g.test_tmp_dir = vim.fn.tempname()
vim.fn.mkdir(vim.g.test_tmp_dir, "p")

-- 簡易テストフレームワーク
local tests = {
  passed = 0,
  failed = 0,
  errors = {},
}

local current_describe = ""

local function describe(name, fn)
  current_describe = name
  print("\n" .. name)
  fn()
end

local function it(name, fn)
  local full_name = current_describe .. " > " .. name
  local ok, err = pcall(fn)
  if ok then
    tests.passed = tests.passed + 1
    print("  ✓ " .. name)
  else
    tests.failed = tests.failed + 1
    print("  ✗ " .. name)
    print("    " .. tostring(err))
    table.insert(tests.errors, { name = full_name, error = err })
  end
end

-- アサーション
local assert = {
  equals = function(expected, actual)
    if expected ~= actual then
      error(string.format("Expected %s but got %s", vim.inspect(expected), vim.inspect(actual)))
    end
  end,
  is_true = function(value)
    if value ~= true then
      error(string.format("Expected true but got %s", vim.inspect(value)))
    end
  end,
  is_false = function(value)
    if value ~= false then
      error(string.format("Expected false but got %s", vim.inspect(value)))
    end
  end,
  is_nil = function(value)
    if value ~= nil then
      error(string.format("Expected nil but got %s", vim.inspect(value)))
    end
  end,
  is_not_nil = function(value)
    if value == nil then
      error("Expected non-nil value but got nil")
    end
  end,
  is_table = function(value)
    if type(value) ~= "table" then
      error(string.format("Expected table but got %s", type(value)))
    end
  end,
  is_function = function(value)
    if type(value) ~= "function" then
      error(string.format("Expected function but got %s", type(value)))
    end
  end,
  has_no = {
    errors = function(fn)
      local ok, err = pcall(fn)
      if not ok then
        error(string.format("Expected no error but got: %s", tostring(err)))
      end
    end,
  },
}

-- ヘルパー関数
local function temp_file(name)
  return vim.g.test_tmp_dir .. "/" .. name
end

local function write_file(path, content)
  local dir = vim.fn.fnamemodify(path, ":h")
  vim.fn.mkdir(dir, "p")
  local fd = io.open(path, "w")
  if fd then
    fd:write(content)
    fd:close()
  end
end

local function read_file(path)
  local fd = io.open(path, "r")
  if not fd then return nil end
  local content = fd:read("*a")
  fd:close()
  return content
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

print("=====================================")
print("Sticky.nvim Test Suite")
print("=====================================")

-- util.lua テスト
local util = require("sticky.util")

describe("util.normalize_path", function()
  it("nilを渡すとnilを返す", function()
    assert.is_nil(util.normalize_path(nil))
  end)

  it("空文字を渡すとnilを返す", function()
    assert.is_nil(util.normalize_path(""))
  end)

  it("絶対パスはそのまま返す", function()
    local result = util.normalize_path("/tmp/test")
    assert.is_not_nil(result)
    assert.is_true(result:match("^/") ~= nil)
  end)
end)

describe("util.is_file_buffer", function()
  it("通常ファイルバッファでtrueを返す", function()
    local buf = vim.api.nvim_create_buf(true, false)
    vim.api.nvim_buf_set_name(buf, "/tmp/test_file.lua")
    assert.is_true(util.is_file_buffer(buf))
    vim.api.nvim_buf_delete(buf, { force = true })
  end)

  it("buftype=nofileでfalseを返す", function()
    local buf = vim.api.nvim_create_buf(false, true)
    vim.api.nvim_set_option_value("buftype", "nofile", { buf = buf })
    vim.api.nvim_buf_set_name(buf, "/tmp/scratch")
    assert.is_false(util.is_file_buffer(buf))
    vim.api.nvim_buf_delete(buf, { force = true })
  end)

  it("無名バッファでfalseを返す", function()
    local buf = vim.api.nvim_create_buf(true, false)
    assert.is_false(util.is_file_buffer(buf))
    vim.api.nvim_buf_delete(buf, { force = true })
  end)

  it("無効なbufnrでfalseを返す", function()
    assert.is_false(util.is_file_buffer(99999))
  end)
end)

describe("util.join_lines", function()
  it("配列を改行で結合する", function()
    assert.equals("a\nb\nc", util.join_lines({ "a", "b", "c" }))
  end)

  it("nilを渡すと空文字を返す", function()
    assert.equals("", util.join_lines(nil))
  end)

  it("空配列で空文字を返す", function()
    assert.equals("", util.join_lines({}))
  end)
end)

describe("util.debounce", function()
  it("関数をラップして返す", function()
    local fn = function() end
    local debounced = util.debounce(100, fn)
    assert.is_function(debounced)
  end)
end)

-- store.lua テスト
local store = require("sticky.store")

describe("store.load", function()
  it("正常なJSONを読み込める", function()
    local path = temp_file("valid.json")
    write_file(path, '{"key": "value"}')
    local result = store.load(path)
    assert.is_table(result)
    assert.equals("value", result.key)
  end)

  it("存在しないファイルで空テーブルを返す", function()
    local result = store.load(temp_file("nonexistent.json"))
    assert.is_table(result)
    assert.equals(0, vim.tbl_count(result))
  end)

  it("空ファイルで空テーブルを返す", function()
    local path = temp_file("empty.json")
    write_file(path, "")
    local result = store.load(path)
    assert.is_table(result)
  end)

  it("破損JSONで空テーブルを返す", function()
    local path = temp_file("corrupted.json")
    write_file(path, "{invalid")
    local result = store.load(path)
    assert.is_table(result)
  end)
end)

describe("store.save", function()
  it("テーブルをJSONとして保存できる", function()
    local path = temp_file("save.json")
    local ok = store.save(path, { test = "data" })
    assert.is_true(ok)
    local content = read_file(path)
    assert.is_not_nil(content)
  end)

  it("存在しないディレクトリを自動作成する", function()
    local path = temp_file("nested/dir/notes.json")
    local ok = store.save(path, {})
    assert.is_true(ok)
  end)
end)

-- core.lua テスト
local core = require("sticky.core")

local test_config = {
  icon = "",
  preview_chars = 12,
  highlight = "Comment",
  data_path = temp_file("core_notes.json"),
  use_nui = false,
  auto_save = false,
  save_debounce_ms = 100,
}

describe("core.create_note", function()
  core.setup(test_config)

  it("メモを作成しextmarkを登録する", function()
    local buf = create_test_buffer("create.lua")
    core.load_buffer(buf)
    local note = core.create_note(buf, 0, 0, "test note")
    assert.is_not_nil(note)
    assert.equals("test note", note.text)
    assert.equals(0, note.row)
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

describe("core.update_note", function()
  core.setup(test_config)

  it("メモのtextを更新する", function()
    local buf = create_test_buffer("update.lua")
    core.load_buffer(buf)
    local note = core.create_note(buf, 0, 0, "original")
    local updated = core.update_note(buf, note.id, "updated")
    assert.is_not_nil(updated)
    assert.equals("updated", updated.text)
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

describe("core.delete_note", function()
  core.setup(test_config)

  it("メモを削除する", function()
    local buf = create_test_buffer("delete.lua")
    core.load_buffer(buf)
    local note = core.create_note(buf, 0, 0, "to delete")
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

describe("core.find_note_at_line", function()
  core.setup(test_config)

  it("指定行のメモを取得する", function()
    local buf = create_test_buffer("find.lua")
    core.load_buffer(buf)
    core.create_note(buf, 2, 0, "line 3 note")
    local found = core.find_note_at_line(buf, 2)
    assert.is_not_nil(found)
    assert.equals("line 3 note", found.text)
    cleanup_buffer(buf)
  end)

  it("メモがない行ではnilを返す", function()
    local buf = create_test_buffer("find_empty.lua")
    core.load_buffer(buf)
    local found = core.find_note_at_line(buf, 0)
    assert.is_nil(found)
    cleanup_buffer(buf)
  end)
end)

describe("行の増減による追従", function()
  core.setup(test_config)

  it("行挿入後もextmarkが追従する", function()
    local buf = create_test_buffer("track_insert.lua")
    core.load_buffer(buf)
    core.create_note(buf, 2, 0, "tracking")
    vim.api.nvim_buf_set_lines(buf, 0, 0, false, { "new line" })
    -- extmarkはrow=3に移動しているはず
    -- row=1（元のrow=0）にはメモがないことを確認
    local at_row1 = core.find_note_at_line(buf, 1)
    local at_row3 = core.find_note_at_line(buf, 3)
    assert.is_nil(at_row1)
    assert.is_not_nil(at_row3)
    assert.equals("tracking", at_row3.text)
    cleanup_buffer(buf)
  end)

  it("行削除後もextmarkが追従する", function()
    local buf = create_test_buffer("track_delete.lua")
    core.load_buffer(buf)
    core.create_note(buf, 2, 0, "tracking")
    vim.api.nvim_buf_set_lines(buf, 0, 1, false, {})
    local old = core.find_note_at_line(buf, 2)
    local new = core.find_note_at_line(buf, 1)
    assert.is_nil(old)
    assert.is_not_nil(new)
    assert.equals("tracking", new.text)
    cleanup_buffer(buf)
  end)
end)

-- 孤立付箋関連テスト
describe("util.file_exists", function()
  it("存在するファイルでtrueを返す", function()
    local path = temp_file("exists.txt")
    write_file(path, "test")
    assert.is_true(util.file_exists(path))
  end)

  it("存在しないファイルでfalseを返す", function()
    assert.is_false(util.file_exists(temp_file("not_exists.txt")))
  end)

  it("nilでfalseを返す", function()
    assert.is_false(util.file_exists(nil))
  end)
end)

describe("util.find_files_by_name", function()
  it("ファイル名で検索できる", function()
    local dir = temp_file("search_test")
    vim.fn.mkdir(dir, "p")
    write_file(dir .. "/target.lua", "test")
    local results = util.find_files_by_name("target.lua", { dir })
    assert.is_true(#results >= 1)
  end)

  it("存在しないファイルは空配列を返す", function()
    local results = util.find_files_by_name("nonexistent_xyz.lua", { vim.g.test_tmp_dir })
    assert.equals(0, #results)
  end)
end)

describe("core.get_orphaned_notes", function()
  it("存在しないファイルの付箋を孤立として検出する", function()
    -- 存在しないパスの付箋データを直接設定してテスト
    local orphan_config = {
      icon = "",
      preview_chars = 12,
      highlight = "Comment",
      data_path = temp_file("orphan_test.json"),
      use_nui = false,
      auto_save = false,
      save_debounce_ms = 100,
    }
    -- 存在しないファイルへの付箋を含むJSONを作成
    write_file(orphan_config.data_path, vim.json.encode({
      ["/nonexistent/path/file.lua"] = {
        { row = 0, col = 0, text = "orphaned note", created_at = 1000, updated_at = 1000 }
      }
    }))
    core.setup(orphan_config)
    local orphaned = core.get_orphaned_notes()
    assert.is_true(#orphaned >= 1)
    assert.equals("orphaned note", orphaned[1].text)
  end)
end)

describe("core.relink_notes", function()
  it("パスを変更できる", function()
    local relink_config = {
      icon = "",
      preview_chars = 12,
      highlight = "Comment",
      data_path = temp_file("relink_test.json"),
      use_nui = false,
      auto_save = false,
      save_debounce_ms = 100,
    }
    write_file(relink_config.data_path, vim.json.encode({
      ["/old/path/file.lua"] = {
        { row = 5, col = 0, text = "relink test", created_at = 1000, updated_at = 1000 }
      }
    }))
    core.setup(relink_config)
    local new_path = temp_file("relinked.lua")
    write_file(new_path, "test")
    local ok = core.relink_notes("/old/path/file.lua", new_path)
    assert.is_true(ok)
    -- 孤立がなくなったことを確認
    local orphaned = core.get_orphaned_notes()
    local still_orphaned = false
    for _, o in ipairs(orphaned) do
      if o.text == "relink test" then
        still_orphaned = true
      end
    end
    assert.is_false(still_orphaned)
  end)
end)

describe("core.purge_orphaned", function()
  it("孤立付箋を削除できる", function()
    local purge_config = {
      icon = "",
      preview_chars = 12,
      highlight = "Comment",
      data_path = temp_file("purge_test.json"),
      use_nui = false,
      auto_save = false,
      save_debounce_ms = 100,
    }
    write_file(purge_config.data_path, vim.json.encode({
      ["/nonexistent/purge/file.lua"] = {
        { row = 0, col = 0, text = "to be purged", created_at = 1000, updated_at = 1000 }
      }
    }))
    core.setup(purge_config)
    local count = core.purge_orphaned()
    assert.is_true(count >= 1)
    local orphaned = core.get_orphaned_notes()
    local found = false
    for _, o in ipairs(orphaned) do
      if o.text == "to be purged" then
        found = true
      end
    end
    assert.is_false(found)
  end)
end)

-- 結果サマリー
print("\n=====================================")
print(string.format("Results: %d passed, %d failed", tests.passed, tests.failed))
print("=====================================")

-- クリーンアップ
vim.fn.delete(vim.g.test_tmp_dir, "rf")

-- 終了コード
if tests.failed > 0 then
  os.exit(1)
else
  os.exit(0)
end
