# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## プロジェクト概要

**sticky.nvim** - Neovim用の付箋メモプラグイン。コードを編集せずに特定行へローカルなメモを残せる。Extmarksで行の増減に追従し、JSONで永続化する。

## 開発コマンド

テスト実行:
```bash
nvim -l tests/run_tests.lua
```

手動テスト:
- Neovimで`:StickyNew`/`:StickyEdit`/`:StickyDelete`/`:StickyList`を実行
- 行挿入・削除後のextmark追従、再起動後の復元を確認

## アーキテクチャ

```
lua/sticky/
├── init.lua   # エントリポイント、setup()、コマンド登録、autocmd設定
├── core.lua   # extmark管理、CRUD操作、notes_by_buf/notes_by_pathの状態管理
├── ui.lua     # フローティングウィンドウ（編集/プレビュー）、nui.nvim優先でfallback対応
├── store.lua  # JSON永続化（plenary.nvimは使わず純Lua IO）
├── list.lua   # 一覧表示（Telescope優先、なければvim.ui.select）
└── util.lua   # パス正規化、debounce、ヘルパー関数
```

### データフロー

1. `setup()` → `core.setup()` でJSON読み込み → `notes_by_path`にロード
2. `BufReadPost` → `core.load_buffer()` でバッファにextmark設定 → `notes_by_buf`で管理
3. メモ作成/編集 → `core.create_note()`/`update_note()` → extmark更新
4. `TextChanged`等 → `core.schedule_save()` → debounceで`store.save()`
5. `CursorHold` → `ui.open_preview()`でホバープレビュー表示

### 重要な設計判断

- **1行1メモ**: 同一行に複数メモは不可
- **extmark_idはバッファ固有**: JSONにはrow/col/textのみ保存、extmark_idは復元時に再作成
- **nui.nvim優先のfallback**: `use_nui`設定でnui.nvimを使うが、未導入なら標準`nvim_open_win`
- **Telescope優先のfallback**: 一覧表示はTelescopeがあれば使い、なければ`vim.ui.select`
- **孤立付箋のリカバリ**: ファイル移動/リネーム時は`get_orphaned_notes()`で検出、`relink_notes()`で修復

## 依存関係

- 必須: なし（純Lua実装）
- 任意: `nui.nvim`（リッチなフロートUI）、`telescope.nvim`（一覧UI）

## 保存先

デフォルト: `vim.fn.stdpath("data") .. "/sticky/notes.json"`
