# Specification Summary

## install.sh

リポジトリルートの `install.sh` は、実行時のカレントディレクトリではなくスクリプト自身の位置を基準に `hooks/` の絶対パスを解決し、`git config --global core.hooksPath` に設定する。

実行前に Git コマンドと `hooks/` ディレクトリの存在を確認する。設定後は `core.hooksPath` を再取得して期待値と一致することを検証し、設定されたパスを標準出力へ表示する。不足または不一致がある場合はエラーメッセージを標準エラーへ出力し、終了コード `1` で終了する。

フック設定の検証後に `$HOME/.local/bin` を作成（`mkdir -p`）し、`scripts/clean-workspace.sh` の絶対パスを指すシンボリックリンク `$HOME/.local/bin/cws` を作成する。同一ターゲットのシンボリックリンクが既に存在する場合は変更せずスキップし、その他の既存エントリ（通常ファイル・ディレクトリ・別ターゲットまたは壊れたシンボリックリンクを含む）がある場合は上書きせず標準エラーへ英語の警告を出してスキップする（`msg` には一切触れない）。

続けて `scripts/install-delta/install-delta.sh` を実行する。初回も再実行時も同じ `core.hooksPath` と `cws` シンボリックリンクを維持する。

根拠: `install.sh`

---

## install-delta.sh

`delta` が未導入で apt を使える Linux では `Install delta? [y/N]` と表示する。小文字の `y` を入力した場合だけ `git-delta` をインストールする。未回答、拒否、または apt によるインストールの対象外であれば、Git の delta 設定もスキップする。

`delta` が導入済みの場合とインストールに成功した場合は、グローバル Git 設定に `core.pager=delta`、`interactive.diffFilter=delta --color-only`、`delta.navigate=true`、`delta.side-by-side=true`、`delta.line-numbers=true` を保存する。各キーの既存値を置き換えるため、再実行で値は増えない。

根拠: `scripts/install-delta/install-delta.sh`

---

## check-sensitive.py

エントリポイント: `scripts/check-sensitive/check-sensitive.py`

### CLI インターフェース

```
python3 check-sensitive.py [-r] [directory]
python3 check-sensitive.py --files file1 [file2 ...]
```

| 引数 | 説明 |
|---|---|
| `-r`, `--recursive` | ディレクトリを再帰スキャン |
| `directory` | スキャン対象ディレクトリ（デフォルト: `.`） |
| `--files` | 明示的なファイルリスト（pre-commit フックはこちらを使用） |

根拠: `check-sensitive.py:218-222`

### 検出カテゴリ（`SENSITIVE_PATTERNS`）

| カテゴリ | 代表的な検出対象 |
|---|---|
| IP アドレス | IPv4（プライベート除外）, IPv6 |
| クレデンシャル | API キー, トークン, パスワード, AWS キー |
| 秘密鍵 | RSA/EC/OpenSSH PEM ヘッダ, 証明書 |
| 認証トークン | JWT, Bearer トークン, GitHub token |
| SaaS/クラウドキー | Google, Slack, Stripe, SendGrid, OpenAI, Anthropic, npm, PyPI, DigitalOcean, Twilio, Telegram, Discord |
| 接続文字列 | DB URL（postgres/mysql/mongodb/redis/amqp）, Basic auth URL, Azure |
| GCP | サービスアカウント秘密鍵 |
| センシティブパス | ホームディレクトリパス（`/home/<username>`, `/Users/<username>`, `/root/`）, Windows 絶対パス 等 |
| PII | メールアドレス, ドメイン名, JP 電話番号, マイナンバー, クレジットカード番号 |

根拠: `check-sensitive.py:21-60`

### センシティブファイル名検出（`SENSITIVE_FILENAMES`）

`.env`, `.claude`, `.aws`, `.ssh`, `.gnupg`, `id_rsa`, `id_ed25519`, `credentials.json`, `secrets.*`, `*.pem`, `*.key`, `*.p12`, `*.pfx`

根拠: `check-sensitive.py:63-79`

### スキップ条件

1. `.check-sensitive-ignore` パターンにマッチするファイル（`check-sensitive.py:125-128`）
2. `SKIP_EXTENSIONS` に含まれるバイナリ系拡張子（`check-sensitive.py:82-90`）
3. シェバング行（`#!` で始まる 1 行目, `check-sensitive.py:144-145`）
4. `.check-sensitive-whitelist` に記載された文字列を含むマッチ（マッチを含む行全体に対して部分一致で照合して抑制、エントリが長いほど絞り込み精度が上がる。例: `hoge.com` はそのドメインを含む全行を抑制、`hoge.com/foo/bar` はそのパスを含む行のみ抑制、`check-sensitive.py:135-136`）
5. SVG パスコマンド（`M`/`L`/`C` 等）直後の IPv4 マッチ（座標の誤検知を防止、`check-sensitive.py:140`）

### 出力形式

```
[OK]     src/main.py
[WARN]   config/settings.py
           line 4: [Secret/token] api_token = "..."
[WARN]   .env
           ! Sensitive filename detected

3 file(s) checked — 2 issue(s) found.
```

色出力は TTY 接続時のみ有効（`check-sensitive.py:179`）

### 終了コード

- `0`: 問題なし
- `1`: 問題あり（コミットをブロックする）
- `2`: 引数エラー

根拠: `check-sensitive.py:233-236`

---

## clean-workspace.sh

エントリポイント: `scripts/clean-workspace.sh`

`main` ブランチ上のステージ済み変更をエージェント（`claude` / `codex` / `agy`）で論理コミット単位に分割し、一時ブランチ `clean-workspace` への push・PR 作成・`ci-gate` 待機・マージ・ローカル `main` 更新までを実行する。

### CLI インターフェース

```
clean-workspace.sh [--agent claude|codex|agy] [--yes]
```

- `--agent`: 分割に使うエージェント CLI（既定: `claude`）
- `--yes`: ステージ済みファイル一覧の表示とコミット確認プロンプトのみをスキップする（他のオプションおよびステージ済み変更がない場合の挙動・出力は維持）
- 上記以外の引数を渡した場合はヘッダの使用法を表示して終了コード `0` で終了する

### コミット前確認フロー

ステージ済み変更がある場合、エージェント呼び出し前にリポジトリ全体のステージ済みファイル一覧（`Files to be committed:`）と英語の確認プロンプト `Commit these files? [y/n]: ` を表示する（`--yes` 指定時は省略）。

- 小文字の `y`: 従来どおりエージェント呼び出し・コミット・PR 配送へ進む
- 小文字の `n`: `Stopped. Nothing was committed.` を表示して終了コード `0` で停止する（エージェント呼び出し・コミットを行わずインデックスを保持）
- その他の入力（大文字 `Y`/`N`・空行を含む）: `Please enter y or n.` を表示して再入力を促す
- 標準入力の EOF: `clean-workspace: stopped, nothing was committed` を標準エラーへ出力し終了コード `1` で停止する（コミットを行わずインデックスを保持）

ステージ済み変更がない場合は確認プロンプトを表示せず、未送信コミットがあればそのまま配送を続行し、なければエラー終了する。

根拠: `scripts/clean-workspace.sh:1-138`

---

## hooks/pre-commit

`git diff --cached --name-only --diff-filter=ACM` でステージ済みファイル（追加・変更・コピー）を取得し、`check-sensitive.py --files` に渡す。削除ファイルは対象外。

根拠: `hooks/pre-commit:13-17`, `hooks/pre-commit:26`

---

## hooks/pre-push

最新コミットのサブジェクトが `[WIP]`/`[wip]` で始まる場合、`GIT_AUTHOR_DATE` との比較で WIP コミットへの push を検出してブロックする。

根拠: `hooks/pre-push:6-13`

---

## hooks/post-merge

マージ後にバージョン番号変更とコードクリーニングのリマインダーをシアン色で表示する。ブロック動作なし。

根拠: `hooks/post-merge:3-17`
