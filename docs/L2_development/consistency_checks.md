# Consistency Checks

## フック動作確認

### pre-commit フック
`check-sensitive.py` のパスが正しく解決されることを確認する:

```bash
# pre-commit が参照するパスを手動確認
SCRIPT_DIR="$(cd "$(dirname "hooks/pre-commit")/../scripts" && pwd)"
ls "$SCRIPT_DIR/check-sensitive/check-sensitive.py"
```

根拠: `hooks/pre-commit:5-6`

### pre-push フック
WIP コミットのブロック条件:
- 最新コミットのサブジェクトが `[WIP]` または `[wip]` で始まること
- かつ `GIT_AUTHOR_DATE` が最新コミットと異なること

根拠: `hooks/pre-push:6-13`

## スキャナ整合性確認

`.check-sensitive-ignore` に記載されたパターンが実際にスキップされるか:

```bash
python3 scripts/check-sensitive/check-sensitive.py --files scripts/check-sensitive/check-sensitive.py
# → [SKIP] と表示されること
```

根拠: `scripts/check-sensitive/.check-sensitive-ignore:6`

## PR ゲート

PR では `.github/workflows/ci-gate.yml` が実行される。登録ジョブは0件で、製品テストはローカルで実行する。
GitHub Actions で `ci-gate` の結果を確認し、ローカルではインストーラーを `./tests/install.sh`、`clean-workspace.sh` を `./tests/clean-workspace.sh` で検証する。
