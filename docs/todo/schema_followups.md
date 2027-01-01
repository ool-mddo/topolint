---
topic: schema-validation
type: todo
status: draft
related:
  - plans/topology_schema_validation.md
  - plans/netomox_exp_integration.md
---

# スキーマ検証の後回し項目

- [x] T1: netomox の CI に契約テストを追加する。 → netomox の `.github/workflows/contract.yaml` で、`contract/` を netomox の commit に対して実行する (netomox の `docs/plans/contract_test_ci.md`)。
- [ ] T2: netomox が空の既定値(`""`、`-1` など)を出力しないようにすることを検討し、YANG側の許容をなくす。
- [ ] T3: `playground/docs` の属性表を、YANGから生成するか YANG への参照に置き換える。
- [x] T4: netomox の `firewall.pair` 用クラス(`MddoL3FirewallClusterPair` など)は使われておらず、キー名(`fabric-options`、`member-interface`、DSL の `atypical-interface`)が仕様書・実データ(`fabric_options`、`member_interfaces`、`atypical_interfaces`)と食い違う。netomox 側で削除するか直すかを決める。 → netomox 0.16.0 で削除。
- [x] T5: OSPF area の `identifier` の型。現状の YANG はドット区切りの文字列(と `""`)だけを認め、整数はエラー。netomox-exp は常にドット区切りで出力するが、netomox のコメントには Cisco では整数 `0` になるとある。整数も認めるか決める。 → 決定: YANG は変えない (2027-01-01。実データで未発生。発生したら netomox-exp でドット区切りに揃える)。

## 検証で見つかった不具合

netomox-exp と `*-policy-parser` は、今は修正しない(2026-12-31)。保存時の自動チェック(計画 D14、P4)を入れると、該当するデータは検査で指摘される。

2027-01-01: T6〜T11、T13 は修正した (playground の `docs/work/plans/topology_schema_data_fixes.md`)。各サービスの修正は開発ブランチにあり、未リリース。以下の本文は修正前の状態。

「再現」はツールを実行して確認したもの、「実データ」は `mddo-*` で出ているもの、「コード」はコードを読んだ判断。

- [x] T6: policy の投入経路が netomox を通らず、値が parser の出力のまま保存される(再現)。`bgp-policy-parser` → `model-conductor`(`BgpPolicyPatcher`)→ netomox-exp。`cisco_ios_xr` は `metric` / `local-preference` / `length.min/max` が文字列で、`prefixes` に `match-type` / `length` が付く。`juniper` は `metric` / `local-preference` / `asn` が文字列。parser のテスト用設定でも起きる。splice 後は netomox の形式になる(`mddo-bgp` の結合確認で再現)。対応案: `model-conductor` で netomox を通す、parser の出力を直す、YANG で受け付ける。firewall policy の投入経路(`FirewallPolicyPatcher`)は同じ観点では未確認 → parser の出力を直した (bgp-policy-parser `v0.9.0-dev`)。prefix-set の `match-type` / `length` は YANG と netomox 0.16.0 に追加した。firewall policy の投入経路も確認し、検査エラー 0 件。
- [x] T7: `statements/name` が整数になる。netomox-exp の `external_as_topology/bgp_proc_data_builder.rb`(実データ `mddo-bgp`)と、`bgp-policy-parser` の `xr_translator.py` の `or` 条件(再現) → netomox-exp `v1.23.0-dev`、bgp-policy-parser `v0.9.0-dev` で修正。
- [x] T8: BGP の項目が `null` になる。netomox-exp が値のない `description` / `confederation` / `cluster-id` / `confederation-id` / `peer-group` / `local-ip` を `nil` のまま出力する(実データ `mddo-mregnw`、`csv_mapper` で再現)。`mddo-bgp` も、生成直後は `cluster-id` 15件と `peer-group` 7件が `null`。`local-ip` は後の補完で埋まる場合がある → netomox-exp `v1.23.0-dev` で修正。
- [x] T9: `bgp-policy-parser` の IOS-XR 変換の不具合(再現) → bgp-policy-parser `v0.9.0-dev` で修正 (set が1つだけのときの例外を含む)。prefix の重複は YANG が許容する。
  - ネストした `if` の前後で `statements` の名前が重複する
  - 同じ `and` 条件を複数の policy で使うと `community-set` が重複する
  - `as-path length` 条件の `as-path` がリストでなくオブジェクトになる。同じ条件を複数箇所で使うと `as-path-set` も重複する
  - as-path-set の `length le` に `name` がない
  - `prefix-set` の `le` / `ge` 違いの prefix は、netomox を通すと重複する(netomox 0.15.1 は `match-type` / `length` を捨てる。0.16.0 は保持し、YANG 0.2.0 はこのリストの重複を検査しない)
  - `prefix-set` か `as-path-set` が1つだけの設定では、parser が例外で停止する(スキーマ検証とは別の不具合)
- [x] T10: `bgp-policy-parser` は、statement のない policy に `"statements": "none"` を設定する(コード、未実行) → bgp-policy-parser `v0.9.0-dev` で `[]` にした。
- [x] T11: netomox-exp の値の扱い → netomox-exp `v1.23.0-dev` で修正。
  - `csv_mapper` は `CSV.table` で読むため、数字だけの `description` / `peer-group` が整数になる(再現)
  - `node_prefixes_at_l3_node` は、同じ node の複数の interface が同じサブネットにあると `prefix` が重複する(コード)
  - `ospf_redistribute_protocols` は、同じ protocol の重複や `null` を返すことがある(コード)
  - FHRP の `Source_Address` が空だと `source-address: null` になる(コード)
- [x] T12: netomox は、policy の `default` や `route-filter` の `length` がないデータを読むと例外になる(再現) → netomox 0.16.0 で修正。
- [x] T13: node 直下の `flag`(実データ `mddo-fw`)。修正方針は計画の6章 → `l3-node-attributes.flag` に移した (firewall-policy-parser `v0.3.0-dev`、model-conductor `v1.20.0-dev`、netomox-exp `v1.23.0-dev`)。
- [ ] T14: model-conductor の `ns_convert` は、`table_origin` を指定して `usecase` を省略すると 500 になる(`post_init_ns_convert_table` に `nil` が渡り `empty?` で例外。再現)。`copy_to_emulated_env` の `demo_step2-1.sh` は省略している。スキーマ検査とは別の不具合
- [ ] T15: topolint のエラーが分かりにくい(再現)。`null` が `""` と表示される。値の型違いがあると、`Mandatory choice` やキー欠落などの派生エラーが加わる
