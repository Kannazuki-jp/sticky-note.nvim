local store = require("sticky.store")

-- テスト用のヘルパー関数
local function temp_file(name)
  return vim.g.test_tmp_dir .. "/" .. name
end

local function write_file(path, content)
  local fd = io.open(path, "w")
  if fd then
    fd:write(content)
    fd:close()
  end
end

local function read_file(path)
  local fd = io.open(path, "r")
  if not fd then
    return nil
  end
  local content = fd:read("*a")
  fd:close()
  return content
end

describe("store.load", function()
  it("正常なJSONを読み込める", function()
    local path = temp_file("valid.json")
    local data = {
      ["/path/to/file.lua"] = {
        { row = 0, col = 0, text = "test note" },
      },
    }
    write_file(path, vim.json.encode(data))

    local result = store.load(path)
    assert.is_table(result)
    assert.is_not_nil(result["/path/to/file.lua"])
    assert.equals("test note", result["/path/to/file.lua"][1].text)
  end)

  it("存在しないファイルで空テーブルを返す", function()
    local path = temp_file("nonexistent.json")
    local result = store.load(path)
    assert.is_table(result)
    assert.equals(0, vim.tbl_count(result))
  end)

  it("空ファイルで空テーブルを返す", function()
    local path = temp_file("empty.json")
    write_file(path, "")

    local result = store.load(path)
    assert.is_table(result)
    assert.equals(0, vim.tbl_count(result))
  end)

  it("破損JSONで空テーブルを返す", function()
    local path = temp_file("corrupted.json")
    write_file(path, "{invalid json content")

    local result = store.load(path)
    assert.is_table(result)
    assert.equals(0, vim.tbl_count(result))
  end)

  it("配列でなくオブジェクトでないデータで空テーブルを返す", function()
    local path = temp_file("string.json")
    write_file(path, '"just a string"')

    local result = store.load(path)
    assert.is_table(result)
  end)
end)

describe("store.save", function()
  it("テーブルをJSONとして保存できる", function()
    local path = temp_file("save_test.json")
    local data = {
      ["/path/to/file.lua"] = {
        { row = 5, col = 0, text = "saved note", created_at = 1000, updated_at = 1000 },
      },
    }

    local ok = store.save(path, data)
    assert.is_true(ok)

    local content = read_file(path)
    assert.is_not_nil(content)

    local decoded = vim.json.decode(content)
    assert.is_not_nil(decoded["/path/to/file.lua"])
    assert.equals("saved note", decoded["/path/to/file.lua"][1].text)
  end)

  it("存在しないディレクトリを自動作成する", function()
    local path = temp_file("nested/deep/dir/notes.json")
    local data = { test = "value" }

    local ok = store.save(path, data)
    assert.is_true(ok)

    local dir = vim.fn.fnamemodify(path, ":h")
    assert.equals(1, vim.fn.isdirectory(dir))
  end)

  it("空テーブルを保存できる", function()
    local path = temp_file("empty_save.json")
    local ok = store.save(path, {})
    assert.is_true(ok)

    local content = read_file(path)
    assert.is_not_nil(content)
    local decoded = vim.json.decode(content)
    assert.equals(0, vim.tbl_count(decoded))
  end)

  it("複数のファイルパスを持つデータを保存できる", function()
    local path = temp_file("multi_file.json")
    local data = {
      ["/path/to/file1.lua"] = {
        { row = 0, col = 0, text = "note1" },
      },
      ["/path/to/file2.lua"] = {
        { row = 10, col = 0, text = "note2" },
        { row = 20, col = 0, text = "note3" },
      },
    }

    local ok = store.save(path, data)
    assert.is_true(ok)

    local loaded = store.load(path)
    assert.equals(2, vim.tbl_count(loaded))
    assert.equals(1, #loaded["/path/to/file1.lua"])
    assert.equals(2, #loaded["/path/to/file2.lua"])
  end)
end)

describe("store round-trip", function()
  it("保存→読み込みでデータが保持される", function()
    local path = temp_file("roundtrip.json")
    local original = {
      ["/home/user/project/main.lua"] = {
        { row = 42, col = 0, text = "TODO: fix this", created_at = 1700000000, updated_at = 1700001000 },
        { row = 100, col = 5, text = "Important note\nwith multiple lines", created_at = 1700000000, updated_at = 1700000000 },
      },
    }

    store.save(path, original)
    local loaded = store.load(path)

    assert.equals(original["/home/user/project/main.lua"][1].row, loaded["/home/user/project/main.lua"][1].row)
    assert.equals(original["/home/user/project/main.lua"][1].text, loaded["/home/user/project/main.lua"][1].text)
    assert.equals(original["/home/user/project/main.lua"][2].text, loaded["/home/user/project/main.lua"][2].text)
  end)
end)
