# Operation Model

## セットアップ（グローバルフック）

```bash
# 1. このリポジトリをクローン
git clone https://github.com/ontheroadjp/core-toolkit-for-github.git

# 2. クローン先へ移動
cd core-toolkit-for-github

# 3. グローバルフックパスを設定
./install.sh

# 4. 設定確認
git config --global core.hooksPath
```

`install.sh` は実行位置に依存せず、スクリプト自身と同じリポジトリの `hooks/` を絶対パスに解決して設定する。あわせて `~/.local/bin/cws` に `scripts/clean-workspace.sh` の絶対パスを指すシンボリックリンクを作成する（`~/.local/bin` がなければ作成、同一シンボリックリンクはスキップ、壊れたリンクを含む他の既存エントリは警告して上書きしない、`msg` には触れない）。

根拠: `README.md:20-50`, `install.sh:11-58`

## 要件

- Git 2.9+（`core.hooksPath` サポートのため）
- Python 3.10+（`check-sensitive.py` の実行に必要）

根拠: `README.md:43-44`

## 手動スキャン

```bash
# カレントディレクトリをスキャン（非再帰）
python3 scripts/check-sensitive/check-sensitive.py

# 特定ディレクトリを再帰スキャン
python3 scripts/check-sensitive/check-sensitive.py -r path/to/dir

# 明示的なファイルリストをスキャン
python3 scripts/check-sensitive/check-sensitive.py --files file1.py file2.yaml
```

根拠: `scripts/check-sensitive/README.md:28-43`, `check-sensitive.py:217-235`

終了コード: 問題なし=0、問題あり=1

## グローバルフック解除

```bash
git config --global --unset core.hooksPath
```

根拠: `README.md:35-37`

## ビルド・テスト

スクリプトはインタプリタ言語（Shell/Python）のため、ビルドステップは存在しない。

構文チェックと隔離テスト:

```bash
sh -n install.sh tests/install.sh
bash -n scripts/clean-workspace.sh tests/clean-workspace.sh
./tests/install.sh
./tests/clean-workspace.sh
```

各テストは一時ディレクトリ上の隔離 `HOME`・`GIT_CONFIG_GLOBAL`・一時 Git リポジトリを使用するため、実ユーザーのグローバル Git 設定や `~/.local/bin` を変更しない。

根拠: `tests/install.sh:19-165`, `tests/clean-workspace.sh:1-106`
