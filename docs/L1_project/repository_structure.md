# Repository Structure

```
core-toolkit-for-github/
├── install.sh                      # グローバルフックを設定するインストーラー
├── hooks/                          # Git フック（core.hooksPath で参照）
│   ├── pre-commit                  # コミット前: check-sensitive.py を実行
│   ├── pre-push                    # push 前: WIP コミットをブロック
│   └── post-merge                  # マージ後: リマインダー表示
│
├── scripts/                        # フックおよびワークフロー用スクリプト群
│   ├── clean-workspace.sh          # ステージ済み変更の論理コミット分割・PR 配送
│   └── check-sensitive/
│       ├── check-sensitive.py      # 機密情報スキャナ（メイン実装）
│       ├── .check-sensitive-ignore # スキャン除外パターン定義
│       └── README.md               # check-sensitive の仕様・gitleaks 比較
│
├── tests/
│   ├── clean-workspace.sh          # clean-workspace.sh の隔離テスト
│   └── install.sh                  # インストーラーの隔離テスト
│
├── .claude/
│   └── settings.local.json         # Claude Code 許可設定（gitignore 対象）
│
├── .gitignore                      # .DS_Store, .claude/ を除外
└── README.md                       # グローバルフック設定手順
```

## 各ディレクトリの責務

### `install.sh`
スクリプト自身の位置から `hooks/` の絶対パスを解決し、グローバルの `core.hooksPath` に設定する。Git と `hooks/` の存在確認、設定後の値の検証に加え、`~/.local/bin/cws` から `scripts/clean-workspace.sh` へのシンボリックリンクを安全に作成する。

根拠: `install.sh:9-58`

### `hooks/`
git の `core.hooksPath` に設定するフック本体。フック自体はロジックを持たず、`scripts/` 以下のスクリプトを呼び出す薄いラッパーとなっている。

根拠: `hooks/pre-commit:5-6`（`SCRIPT_DIR` 経由で `scripts/` を参照）

### `scripts/check-sensitive/`
フックから独立したスタンドアロンスクリプト。`--files` オプションで pre-commit フックから呼ばれる他、手動での任意ディレクトリスキャンにも対応する。

根拠: `scripts/check-sensitive/check-sensitive.py:217-235`

### `tests/`
実ユーザーのグローバル Git 設定や外部環境を変更しない隔離テストを配置する。`tests/install.sh` は `GIT_CONFIG_GLOBAL` を一時ファイルへ向けてインストーラーを検証し、`tests/clean-workspace.sh` は一時リポジトリと外部コマンドスタブで `scripts/clean-workspace.sh` を検証する。

根拠: `tests/install.sh:19-35`, `tests/clean-workspace.sh:1-106`

### `.check-sensitive-ignore`
`fnmatch` 形式のグロブパターン。スキャナ自身（`check-sensitive.py`）と `*.example` がデフォルトで登録済み。

根拠: `scripts/check-sensitive/.check-sensitive-ignore:6,9`
