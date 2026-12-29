# intent: dot-agent

Issue: #117
プロファイル: standard
規模: 標準
省略: フェーズ2〜5(PRFAQ〜UX設計)は開発体制の内部改善のため省略

- 解きたい課題: 開発ルールが Kiro 由来の steering/specs と CLAUDE.md にあり、Claude Code 以外のエージェントが同じルールで動けない
- この bolt でやること: dot-agent を導入し、プロジェクト固有のルールを AGENTS.md と docs/ に移す(issue #117 の「やること」1〜5)
- やらないこと: アプリのコード・CI/CD の挙動の変更、Google Cloud 対応、docs/superpowers/plans と history.md の書き換え
- 完了の定義: ハーネス依存の場所にプロジェクト固有ルールが無い / リンクがすべて解決 / Lambda unittest・frontend vitest・tsc build がグリーン
