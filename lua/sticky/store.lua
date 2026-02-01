local util = require("sticky.util")

local M = {}

-- NeovimのJSON API差異を吸収
local function json_encode(data)
  if vim.json and vim.json.encode then
    return vim.json.encode(data)
  end
  return vim.fn.json_encode(data)
end

-- 空文字を許容しつつデコード
local function json_decode(data)
  if data == nil or data == "" then
    return nil
  end
  if vim.json and vim.json.decode then
    return vim.json.decode(data)
  end
  return vim.fn.json_decode(data)
end

-- ファイル読み込み（失敗時はnil）
local function read_file(path)
  local fd = io.open(path, "r")
  if not fd then
    return nil
  end
  local content = fd:read("*a")
  fd:close()
  return content
end

-- 保存先ディレクトリを作って書き込み
local function write_file(path, content)
  util.ensure_dir(path)
  local fd = io.open(path, "w")
  if not fd then
    return false
  end
  fd:write(content)
  fd:close()
  return true
end

function M.load(path)
  local content = read_file(path)
  if not content or content == "" then
    return {}
  end
  -- 破損データは空として扱う
  local ok, decoded = pcall(json_decode, content)
  if not ok or type(decoded) ~= "table" then
    return {}
  end
  return decoded
end

function M.save(path, data)
  local ok, encoded = pcall(json_encode, data)
  if not ok or not encoded then
    return false
  end
  -- JSON化に成功したら書き込み
  return write_file(path, encoded)
end

return M
