-- テスト用の最小設定
-- vustedから呼び出される

-- プラグインのパスを追加
local plugin_root = vim.fn.fnamemodify(vim.fn.expand("<sfile>:p"), ":h:h")
vim.opt.runtimepath:prepend(plugin_root)

-- テスト用の一時ディレクトリ
vim.g.test_tmp_dir = vim.fn.tempname()
vim.fn.mkdir(vim.g.test_tmp_dir, "p")

-- テスト終了時にクリーンアップ
vim.api.nvim_create_autocmd("VimLeavePre", {
  callback = function()
    vim.fn.delete(vim.g.test_tmp_dir, "rf")
  end,
})
