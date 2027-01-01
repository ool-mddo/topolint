# docs 索引

文書の関連は、ファイル名ではなく **front matter の `topic`** と、この索引で管理する。
運用は [ool-mddo/playground](https://github.com/ool-mddo/playground) の `docs/` を基にする(作業メモの置き場所は `work/` を挟まない)。

`docs/` 直下と `docs/design_notes/` は現行仕様・設計の記述用。
作業メモは `docs/{plans,investigations,todo}/` に置く(ファイル名に `plan_` 等の接頭辞は付けない)。

## トピック別

| topic | spec (現行仕様) | plan | investigation | todo |
|---|---|---|---|---|
| `schema-validation` (YANGスキーマ検証) | [architecture](architecture.md) | [topology_schema_validation](plans/topology_schema_validation.md)、[netomox_exp_integration](plans/netomox_exp_integration.md) | | [schema_followups](todo/schema_followups.md) |
| `release` (gem の作成とリリース) | [release](release.md) | | | |

## 運用ルール

文書の先頭に YAML front matter を付ける。ファイル名は変えない(リンクを壊さないため)。

```yaml
---
topic: schema-validation   # 関連文書で共通のスラッグ(この索引の topic 列と一致させる)
type: plan                 # spec | plan | investigation | todo
status: draft              # draft | approved | in-progress | done | abandoned (spec は省略可)
related:                   # 関連文書のパス(docs/ からの相対)
  - todo/schema_followups.md
---
```

- `status: done` は「実装がリリース済み」を指す。残る確認事項は本文の状態記述に書く。
- `status` は本文中の状態記述と矛盾させない(どちらかを更新したら両方更新する)。
- 文書を新規作成・状態変更したら、この索引も更新する。
- 関連文書を探すときは `grep -rl "^topic: <slug>" docs/` を使う。
