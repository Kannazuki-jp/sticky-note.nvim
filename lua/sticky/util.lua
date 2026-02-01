local M = {}

-- 可能なら実パスへ正規化
function M.normalize_path(path)
  if not path or path == "" then
    return nil
  end
  local real = vim.loop.fs_realpath(path)
  if real and real ~= "" then
    return real
  end
  if not path:match("^/") then
    return vim.fn.fnamemodify(path, ":p")
  end
  return path
end

-- 実ファイルのバッファかどうか判定
function M.is_file_buffer(bufnr)
  if not vim.api.nvim_buf_is_valid(bufnr) then
    return false
  end
  local buftype = vim.api.nvim_buf_get_option(bufnr, "buftype")
  if buftype ~= "" then
    return false
  end
  local name = vim.api.nvim_buf_get_name(bufnr)
  if name == "" then
    return false
  end
  return true
end

-- バッファの実パスを取得
function M.buf_path(bufnr)
  if not M.is_file_buffer(bufnr) then
    return nil
  end
  local name = vim.api.nvim_buf_get_name(bufnr)
  return M.normalize_path(name)
end

-- パスの親ディレクトリを作成
function M.ensure_dir(path)
  local dir = vim.fn.fnamemodify(path, ":h")
  if dir == "" then
    return
  end
  vim.fn.mkdir(dir, "p")
end

-- 指定時間内の連続呼び出しを間引く
function M.debounce(ms, fn)
  local timer = vim.loop.new_timer()
  return function(...)
    local args = { ... }
    timer:stop()
    timer:start(ms, 0, function()
      vim.schedule(function()
        fn(unpack(args))
      end)
    end)
  end
end

-- 行配列を1つの文字列にまとめる
function M.join_lines(lines)
  if not lines then
    return ""
  end
  return table.concat(lines, "\n")
end

-- ファイルが存在するか確認
function M.file_exists(path)
  if not path or path == "" then
    return false
  end
  local stat = vim.loop.fs_stat(path)
  return stat ~= nil
end

-- ファイル名で検索（fuzzyマッチ用）
function M.find_files_by_name(filename, dirs)
  if not filename or filename == "" then
    return {}
  end
  dirs = dirs or { vim.fn.getcwd() }
  if type(dirs) == "string" then
    dirs = { dirs }
  end

  local results = {}
  local seen = {}

  for _, dir in ipairs(dirs) do
    -- vim.fs.find でファイル名が一致するものを検索
    local found = vim.fs.find(function(name)
      return name == filename
    end, {
      path = dir,
      type = "file",
      limit = 100,
    })

    for _, path in ipairs(found) do
      local normalized = M.normalize_path(path)
      if normalized and not seen[normalized] then
        seen[normalized] = true
        table.insert(results, normalized)
      end
    end
  end

  return results
end

return M
