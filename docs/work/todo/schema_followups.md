---
topic: schema-validation
type: todo
status: draft
related:
  - work/plans/topology_schema_validation.md
---

# スキーマ検証の後回し項目

- [ ] T1: netomox の CI に契約テストを追加する。それまで、ずれは `topolint` 側のテストでしか検出できないため、属性を追加するときは netomox の開発ブランチを指定して手動で実行する。
- [ ] T2: netomox が空の既定値(`""`、`-1` など)を出力しないようにすることを検討し、YANG側の許容をなくす。
- [ ] T4: netomox の `firewall.pair` 用クラス(`MddoL3FirewallClusterPair` など)は使われておらず、キー名(`fabric-options`、`member-interface`、DSL の `atypical-interface`)が仕様書・実データ(`fabric_options`、`member_interfaces`、`atypical_interfaces`)と食い違う。netomox 側で削除するか直すかを決める。
- [ ] T3: `playground/docs` の属性表を、YANGから生成するか YANG への参照に置き換える。
