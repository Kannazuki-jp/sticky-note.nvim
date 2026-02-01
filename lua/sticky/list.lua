local M = {}

-- 一覧表示用のラベル文字列を生成
local function format_label(note)
  local text = note.text or ""
  local first = text:match("[^\n]*") or ""
  return string.format("%s:%d  %s", note.path, (note.row or 0) + 1, first)
end

-- Telescopeが無い場合のフォールバックUI
local function select_fallback(items)
  vim.ui.select(items, {
    prompt = "Sticky Notes",
    format_item = function(item)
      return item.label
    end,
  }, function(choice)
    if choice then
      require("sticky.core").open_note(choice.note)
    end
  end)
end

-- Telescopeが使える場合はピッカーを使う
local function select_telescope(items)
  local ok, pickers = pcall(require, "telescope.pickers")
  if not ok then
    return false
  end
  local finders = require("telescope.finders")
  local conf = require("telescope.config").values
  local actions = require("telescope.actions")
  local action_state = require("telescope.actions.state")

  pickers
    .new({}, {
      prompt_title = "Sticky Notes",
      finder = finders.new_table({
        results = items,
        entry_maker = function(item)
          return {
            value = item,
            display = item.label,
            ordinal = item.label,
          }
        end,
      }),
      sorter = conf.generic_sorter({}),
      attach_mappings = function(prompt_bufnr)
        actions.select_default:replace(function()
          actions.close(prompt_bufnr)
          local selection = action_state.get_selected_entry()
          if selection and selection.value then
            require("sticky.core").open_note(selection.value.note)
          end
        end)
        return true
      end,
    })
    :find()
  return true
end

function M.open_list()
  local notes = require("sticky.core").get_all_notes()
  if #notes == 0 then
    vim.notify("No sticky notes found", vim.log.levels.INFO)
    return
  end
  -- 表示用のラベルと実データを紐づけ
  local items = {}
  for _, note in ipairs(notes) do
    table.insert(items, { label = format_label(note), note = note })
  end

  local ok = select_telescope(items)
  if not ok then
    select_fallback(items)
  end
end

-- 孤立付箋用のラベル文字列を生成
local function format_orphan_label(orphan, candidates)
  local text = orphan.text or ""
  local first = text:match("[^\n]*") or ""
  local label = string.format("%s:%d  %s", orphan.original_path, (orphan.row or 0) + 1, first)
  if #candidates == 1 then
    label = label .. " → " .. candidates[1]
  elseif #candidates > 1 then
    label = label .. string.format(" → (%d candidates)", #candidates)
  else
    label = label .. " → (no candidates)"
  end
  return label
end

-- リンク先候補を選択するUI
local function select_relink_target(orphan, candidates, search_dirs)
  local util = require("sticky.util")
  local core = require("sticky.core")

  -- 候補がない場合は手動入力
  if #candidates == 0 then
    vim.ui.input({
      prompt = "Enter new path for: " .. orphan.filename,
      default = vim.fn.getcwd() .. "/" .. orphan.filename,
    }, function(input)
      if input and input ~= "" then
        local normalized = util.normalize_path(input)
        if normalized and util.file_exists(normalized) then
          core.relink_notes(orphan.original_path, normalized)
          vim.notify("Relinked to: " .. normalized, vim.log.levels.INFO)
        else
          vim.notify("File does not exist: " .. input, vim.log.levels.ERROR)
        end
      end
    end)
    return
  end

  -- 候補が1つの場合は確認
  if #candidates == 1 then
    vim.ui.select({ "Yes", "No" }, {
      prompt = "Relink to " .. candidates[1] .. "?",
    }, function(choice)
      if choice == "Yes" then
        core.relink_notes(orphan.original_path, candidates[1])
        vim.notify("Relinked to: " .. candidates[1], vim.log.levels.INFO)
      end
    end)
    return
  end

  -- 候補が複数の場合は選択
  local items = {}
  for _, path in ipairs(candidates) do
    table.insert(items, { label = path, path = path })
  end
  table.insert(items, { label = "(Enter path manually)", path = nil })

  vim.ui.select(items, {
    prompt = "Select relink target for: " .. orphan.filename,
    format_item = function(item)
      return item.label
    end,
  }, function(choice)
    if not choice then
      return
    end
    if choice.path then
      core.relink_notes(orphan.original_path, choice.path)
      vim.notify("Relinked to: " .. choice.path, vim.log.levels.INFO)
    else
      -- 手動入力
      vim.ui.input({
        prompt = "Enter new path:",
        default = vim.fn.getcwd() .. "/" .. orphan.filename,
      }, function(input)
        if input and input ~= "" then
          local normalized = util.normalize_path(input)
          if normalized and util.file_exists(normalized) then
            core.relink_notes(orphan.original_path, normalized)
            vim.notify("Relinked to: " .. normalized, vim.log.levels.INFO)
          else
            vim.notify("File does not exist: " .. input, vim.log.levels.ERROR)
          end
        end
      end)
    end
  end)
end

-- 孤立付箋の一覧を表示
function M.open_orphaned_list(search_dirs)
  local core = require("sticky.core")
  local util = require("sticky.util")

  local orphaned = core.get_orphaned_notes()
  if #orphaned == 0 then
    vim.notify("No orphaned sticky notes found", vim.log.levels.INFO)
    return
  end

  -- 孤立付箋をパスごとにグループ化
  local by_path = {}
  for _, orphan in ipairs(orphaned) do
    if not by_path[orphan.original_path] then
      by_path[orphan.original_path] = {
        original_path = orphan.original_path,
        filename = orphan.filename,
        notes = {},
      }
    end
    table.insert(by_path[orphan.original_path].notes, orphan)
  end

  -- 各パスに対して候補を検索
  local items = {}
  for path, group in pairs(by_path) do
    local candidates = util.find_files_by_name(group.filename, search_dirs)
    for _, note in ipairs(group.notes) do
      table.insert(items, {
        label = format_orphan_label(note, candidates),
        orphan = note,
        candidates = candidates,
      })
    end
  end

  vim.ui.select(items, {
    prompt = string.format("Orphaned Sticky Notes (%d found)", #items),
    format_item = function(item)
      return item.label
    end,
  }, function(choice)
    if choice then
      select_relink_target(choice.orphan, choice.candidates, search_dirs)
    end
  end)
end

return M
