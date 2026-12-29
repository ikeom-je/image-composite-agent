# intent: nova-only

プロファイル: standard(docs/process/workflows.md から選ぶ)
Issue: #119
規模: 標準(変えるファイルがコード3・文書5で、軽量修正の「3ファイル以下」を超える。H5 の確かめ方を変えるのでテスト設計の判断も入る)
フェーズ 2〜5(PRFAQ〜UX設計)は省略する: 利用者から見た機能を変えない、テストと内部の既定値の修正のため。

- 解きたい課題: `dev`・`main` に merge するたびに、デプロイ後の自動 API テスト(H2・H5)が Claude Sonnet 4.5・Claude Haiku 4.5 に
  リクエストを送り、コストがかかっている。Lambda 内のフォールバックも Claude Sonnet 4.5 で、`AGENT_MODEL_ID` が許可リスト外だと
  利用者の既定モデルが Claude Sonnet になる。人間の判断(2026-12-29): コストの観点から、ひとまず Claude Sonnet 4.5 へのリクエストは Nova にする。
- この bolt でやること: H2 を Nova 系で送る形に変える / H5 を Claude 系を呼ばない単体テストに移す / `_FALLBACK_MODEL_ID` を Nova 2 Lite にする /
  関係する文書(test.md・PR テンプレート・tech.md・strands-agent の requirements と design)を合わせる
- やらないこと: `ALLOWED_MODELS` の中身と並び順(利用者が UI で Claude 系を選べることは残す)/ UI / #122 の upload 系の失敗 / ワークフローの変更
- 完了の定義: `test/` のどのテストも `us.anthropic.claude-*` をリクエストに含まない。フォールバックと 403 の処理を単体テストで確かめている。
  正式グリーン判定が通る。変更後の H2 が、デプロイ済みの環境で Nova 系モデルに対して通る。
