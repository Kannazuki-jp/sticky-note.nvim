local util = require("sticky.util")

describe("normalize_path", function()
  it("nilを渡すとnilを返す", function()
    assert.is_nil(util.normalize_path(nil))
  end)

  it("空文字を渡すとnilを返す", function()
    assert.is_nil(util.normalize_path(""))
  end)

  it("相対パスを絶対パスに変換する", function()
    local cwd = vim.fn.getcwd()
    local result = util.normalize_path("lua/sticky/util.lua")
    assert.is_not_nil(result)
    assert.is_true(result:match("^/") ~= nil)
  end)

  it("既に絶対パスならそのまま返す", function()
    local abs_path = "/tmp/test_file.lua"
    local result = util.normalize_path(abs_path)
    assert.is_not_nil(result)
    assert.is_true(result:match("^/") ~= nil)
  end)
end)

describe("is_file_buffer", function()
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

describe("join_lines", function()
  it("配列を改行で結合する", function()
    local lines = { "line1", "line2", "line3" }
    assert.equals("line1\nline2\nline3", util.join_lines(lines))
  end)

  it("nilを渡すと空文字を返す", function()
    assert.equals("", util.join_lines(nil))
  end)

  it("空配列で空文字を返す", function()
    assert.equals("", util.join_lines({}))
  end)

  it("1要素の配列はそのまま返す", function()
    assert.equals("single", util.join_lines({ "single" }))
  end)
end)

describe("ensure_dir", function()
  it("ディレクトリを作成する", function()
    local test_path = vim.g.test_tmp_dir .. "/subdir/file.txt"
    util.ensure_dir(test_path)
    local dir = vim.fn.fnamemodify(test_path, ":h")
    assert.equals(1, vim.fn.isdirectory(dir))
  end)

  it("空文字でもエラーにならない", function()
    assert.has_no.errors(function()
      util.ensure_dir("")
    end)
  end)
end)

describe("debounce", function()
  it("関数をラップして返す", function()
    local fn = function() end
    local debounced = util.debounce(100, fn)
    assert.is_function(debounced)
  end)

  -- 注: debounceの実際の動作テストはタイマーを伴うため、
  -- 非同期テストが必要。ここでは基本的な型チェックのみ。
end)

describe("buf_path", function()
  it("ファイルバッファのパスを取得する", function()
    local buf = vim.api.nvim_create_buf(true, false)
    local test_path = "/tmp/test_buf_path.lua"
    vim.api.nvim_buf_set_name(buf, test_path)
    local result = util.buf_path(buf)
    assert.is_not_nil(result)
    assert.is_true(result:match("test_buf_path%.lua$") ~= nil)
    vim.api.nvim_buf_delete(buf, { force = true })
  end)

  it("特殊バッファではnilを返す", function()
    local buf = vim.api.nvim_create_buf(false, true)
    vim.api.nvim_set_option_value("buftype", "nofile", { buf = buf })
    assert.is_nil(util.buf_path(buf))
    vim.api.nvim_buf_delete(buf, { force = true })
  end)
end)
