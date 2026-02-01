# Sticky Notes for Neovim

[English](README.md)

コードを編集せずに、特定行へローカルな付箋メモを残すためのNeovimプラグインです。

## 特徴

- コードの任意の行にメモを付けられる
- extmarksを使用して行の挿入/削除に追従
- JSONでローカル永続化
- カーソルホバー時にプレビュー表示
- Telescope連携で一覧表示
- ファイル移動/リネーム時の孤立付箋リカバリ機能

## インストール（lazy.nvim）

```lua
{
  "your-username/sticky.nvim",
  config = function()
    require("sticky").setup({
      -- 設定をここに記述
    })
  end,
}
```

## コマンド

| コマンド | 説明 |
|---------|------|
| `:StickyNew` | 現在行に付箋を作成 |
| `:StickyEdit` | 現在行の付箋を編集 |
| `:StickyDelete` | 現在行の付箋を削除 |
| `:StickyList` | 付箋一覧を表示 |
| `:StickyOrphaned` | 孤立した付箋の一覧を表示（ファイル移動/リネーム後のリカバリ用） |
| `:StickyPurge` | 孤立した付箋を一括削除 |

## 設定

```lua
require("sticky").setup({
  icon = "",                -- 仮想テキストに表示するアイコン
  preview_chars = 12,          -- インラインでプレビューする文字数
  highlight = "Comment",       -- 仮想テキストのハイライトグループ
  data_path = vim.fn.stdpath("data") .. "/sticky/notes.json",
  use_nui = true,              -- フローティングウィンドウにnui.nvimを使用
  auto_save = true,            -- テキスト変更時に自動保存
  save_debounce_ms = 300,      -- 保存のデバウンス間隔
  hover_preview = true,        -- カーソルホールド時にプレビュー表示
  hover_delay_ms = 0,          -- CursorHold後の追加遅延
  hover_updatetime_ms = 100,   -- ホバー高速化のためのupdatetime設定
  float_position = "cursor",   -- フロート位置: "cursor", "center", "right"
  float_min_width = 28,
  float_max_width = 56,
  float_min_height = 3,
  float_max_height = 6,
  orphan_check_on_startup = true,  -- 起動時に孤立付箋をチェック
  orphan_search_dirs = nil,        -- fuzzyマッチの検索ディレクトリ（nil = cwd）
})
```

## 依存関係

- 必須: なし（純Lua実装）
- 任意: `nui.nvim`（リッチなフローティングUI）
- 任意: `telescope.nvim`（一覧UI）

## 孤立した付箋のリカバリ

ファイルを移動またはリネームすると、元のパスが存在しなくなるため、関連付けられた付箋が「孤立」状態になります。

起動時に孤立付箋が検出されると警告が表示されます。

`:StickyOrphaned` を実行すると：
1. 孤立した付箋の一覧を表示
2. 同名ファイルを自動検索して候補を提示
3. 候補を選択するか、手動でパスを指定してリンクを修復

## 保存先

付箋はJSONとしてローカルに保存されます。デフォルトのパスは `~/.local/share/nvim/sticky/notes.json`（またはシステムに応じた同等のパス）です。

## ライセンス

MIT
