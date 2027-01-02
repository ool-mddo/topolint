---
topic: schema-validation
type: plan
status: in-progress
related:
  - plans/netomox_exp_integration.md
  - todo/schema_followups.md
---

# topolint 計画: トポロジデータのYANGスキーマ検証

状態: P1 と P2(全層のスキーマ)は実装済み。実データに残るエラーは5章と8章を参照。P3 / P4 は [netomox_exp_integration](netomox_exp_integration.md)(実装と playground での結合確認まで。gem は公開済み、netomox-exp は未リリース)。最終更新: 2026-12-31。ツール名は `topolint`。

## 1. 目的

ool-mddo/playground で使う、RFC 8345 を拡張したトポロジJSONを、YANGスキーマで検証できるようにする。

- netomox-exp が生成するデータを検証する
- 個別に拡張・追加したデータの形式を検証する
- 使い方は3つ: CLI単体 / netomox-exp のAPI経由 / netomox-exp のデータ処理内の自動チェック

## 2. 決定事項

| # | 項目 | 決定 |
|---|---|---|
| D1 | 検証エンジン | libyang の `yanglint` を呼び出す |
| D2 | 組み込み方式 | RubyのライブラリとCLIを作り、netomox-exp に取り込む |
| D3 | 置き場所 | YANGとツールの両方を `topolint` に置く |
| D4 | YANG構成 | モジュール `mddo-topology` と、層ごとの submodule |
| D5 | 正本 | 外部JSON形式の正本は手書きのYANG。netomox はその実装と位置付ける |
| D6 | 空を表す既定値 | `""` や `-1` などは、当面YANG側で許容する |
| D7 | node直下の `flag` | データ側を直す方向で検討する(YANGでは定義しない) |
| D8 | 個別拡張 | 利用者がYANGファイルを追加指定する |
| D9 | netomox CIへの契約テスト追加 | 後回し(TODO T1) |
| D10 | 検査の範囲 | enum、一意性(リストキー)、型、必須など、データスキーマの定義で表せる検査はスキーマで行う。表せない整合性の検査は netomox-exp のデータ整合性チェックで行う |
| D11 | static route の next hop | IP アドレスか `discard` が必須。`""` と `AUTO/NONE(-1l)` はエラー(D6 の例外) |
| D12 | firewall ルールの `action` | 必須。`permit` / `deny` / `reject` だけで、`""` は認めない(D6 の例外) |
| D13 | リストキー | 現状の定義のとおり、重複はエラー(node の `prefix` を含む) |
| D14 | 保存時の検査 | netomox-exp が保存するトポロジには、自動でスキーマ検査をかける。`*-policy-parser` が送ってマージしたデータも含む |

### 選ばなかった案

| 項目 | 案 | 理由 |
|---|---|---|
| 検証エンジン | yangson(Python) | Rubyとの連携が別プロセスかAPIになる。例外で停止するため全件収集に工夫が必要そう(未確認) |
| 検証エンジン | JSON Schemaに変換 | `when` や参照の意味が落ちやすい |
| 組み込み | 別コンテナのRESTサービス | 運用対象が増える |
| 組み込み | netomox gem の `check` に統合 | netomox 本体が libyang に依存する |
| YANG構成 | 層ごとに別モジュール | JSONのプレフィックスが変わる |
| 正本 | `ATTR_DEFS` からYANGを生成 | 型・enum・必須・リストキーの情報がなく、追記量が多い。初回の雛形作りには有用 |
| 正本 | YANGからRubyを生成 | DSLとTopologyの両方を作り替えることになる |

YANGを正本にするのは、`firewall-policy-parser` や `model-conductor` が netomox を通さずJSONを作成・加工しており、netomox の定義だけでは契約にならないためでもある。

## 3. 調査・検証で分かったこと

### 3.1 YANGとツール

- YANGの拡張は継承ではなく `augment`(ノードの追加)。追加されたノードをさらに別モジュールから拡張できる。既存定義の変更は `deviation`。
- pyang 2.7.1 は多段 augment を統合して表示できるが、JSONデータは検証できない。DSDL経路は YANG 1.1 非対応で、`ietf-network` を含むと失敗する。`-f jtox` は試作モジュールで120秒以内に終了しなかった(原因は未調査)。
- yanglint は、型違い・未定義キー・必須欠落・`when` 違反を検出でき、複数件を報告した。
- RFC 8345 の参照は `require-instance false`。存在しない termination-point を指しても標準では通る。`deviation` で厳格化できる(yanglint で確認、yangson では未確認)。
- netomox-exp のベースイメージ(Debian trixie)では `libyang3-tools` 3.12.2 が apt の候補にある。試作で使ったのは 3.13.6。3.12.2 でも P1 のテストは通る。
- 必要な標準モジュールは `ietf-network`、`ietf-network-topology`、`ietf-inet-types`。mddo のデータは RFC の L2/L3 topology モジュールを使っていない。

### 3.2 実データ

対象: `mddo-fw`、`mddo-bgp`、`mddo-ospf` の `original_asis`。

- RFC 8345 の基本部分は、未知の拡張を無視する設定で3件ともエラーなし。
- layer3 ネットワークだけを仮のYANGで厳格検証した結果:
  - `mddo-ospf`: エラーなし
  - `mddo-fw`: `fhrp` と `firewall` は仮YANGに未定義。node直下の `flag` はプレフィックスがなく、RFC 7951 上の逸脱
  - `mddo-bgp`: エラー668件はすべて `_diff_state_`(network、node、termination-point、link、属性など)。取り除くとエラーなし
- この時点では layer3 以外の層は未検証(L1、L2 は P2 で確認した。5章)。

- netomox-exp の `yang/` には、RFC系のYANG(上の3モジュールを含む)と `topol23.jsonschema` / `.jtox` がある。mddo の拡張は定義されていない。

### 3.3 netomox

- 属性定義は、DSL(`lib/netomox/dsl/`)、Topology(`lib/netomox/topology/` の `ATTR_DEFS`)、`playground/docs/*.md` に分かれている。
- `ATTR_DEFS` が持つのは `int` / `ext` / `default` / `convert` だけ。入れ子の構造は各クラスのメソッド内にある。親クラスの定義が合成される例がある(`L3NodeAttributeBase` の `prefix`、`flag`)。
- 読み込み時に未知キーは落ち、欠けたキーは既定値で埋まる。型の不一致はログ出力のみ。
- 既存の検査(`netomox check`、netomox-exp の `StaticVerifier`)は参照整合性と意味の検査で、キー名や型のスキーマ検証はしない。

## 4. 設計

### 4.1 構成

```
topolint/
  yang/       mddo-topology.yang(層に属さない networks-attributes を含む)、
              層ごとの submodule、標準モジュール
  lib/, exe/  検証ライブラリとCLI
  contract/   netomox との契約テストと fixture
```

### 4.2 検証の動作

- netomox で読み込む前の生JSONを検証する(読み込むと未知キーが消えるため)。
- `_diff_state_` は検証前に取り除く。
- 役割分担: YANGは構造と型、既存の verify は参照と意味。
- 結果は netomox の `CheckResult`(severity / path / message)の形に合わせる。
- 自動チェックは `off` / `warn` / `strict` を切り替えられるようにし、初期値は `warn`。

### 4.3 netomox-exp への組み込み

- 検証APIは新規追加とし、既存のAPIは変更しない。
- 自動チェックは `POST .../topology` の保存直前(`lib/api/topologies/network/snapshot/topology.rb`)に入れる。netomox-exp の `lib/` で `topology.json` を保存するのはここだけで(2026-12-31 に確認)、policy-parser のデータをマージする経路も通る(D14)。
- イメージに `libyang3-tools` を追加する。

P3 / P4 の詳細は [netomox_exp_integration](netomox_exp_integration.md)。

### 4.4 スキーマの管理

- **契約テスト**(定義と実装の一致を確かめるテスト)
  1. netomox→YANG: 全属性を埋めたDSLの fixture を出力し、厳格検証する
  2. YANG→netomox: YANGに適合するJSONを読み込んで再出力し、消えたキーを検出する
  3. 網羅性: YANGの全ノードと netomox の全キーが fixture に現れることを確認する
- キー一覧は、YANG側は `yanglint -f tree`(`contract/support/yang_tree.rb`)、netomox側は属性クラスの属性表から取る。
- 層を追加するときは、層の契約テストと、`contract/schema_spec.rb` の対象一覧を追加する。`firewall` のように空だと出力されないキーがあるため、fixture はすべて埋める。
- **netomox 側の検出** (T1): netomox の CI (`contract.yaml`) が契約テストを実行する。属性を追加するときの流れは netomox の `CLAUDE.md`。
- **契約テストの範囲**: 対象は netomox のみ。`firewall-policy-parser` や `model-conductor` が作るJSONは、P4のPOST時チェックで検出する。
- **依存**: netomox は `topolint` のテスト時だけの依存にする。netomox 本体に実行時依存は足さない。
- **版管理**: YANGの `revision`、gemの版、対応する netomox の版の対応表を持つ。netomox-exp では Gemfile で版を固定する(`Gemfile.lock` はイメージに入らない)。

  | gem | YANG の `revision` | netomox |
  |---|---|---|
  | 0.1.1 | 2026-12-31 | v0.15.1 |
  | 0.2.0 | 2027-01-01 | v0.16.1 |
  | 0.3.0 (未公開。XML への変換を追加) | 2027-01-02 | v0.16.1 |

- **属性を追加する手順**: YANG → netomox の DSL と Topology → fixture と契約テスト → 両方をリリース → netomox-exp の版を更新。
- **試験中の属性**: 本体に入る予定なら、最初から `mddo-topology` の開発ブランチに置く。別モジュールにすると、正式化でJSONのプレフィックスが変わる。別モジュールは利用者固有の拡張に限る。
- **形式の変更**: YANGは現在の netomox の出力形式だけを定義する。旧形式の読み込みは netomox の `convert` に任せ、古いデータは再生成してから検証する。

### 4.5 YANGを書くときの注意

- 空の既定値(D6)を許容する。例: `node-type: ""` は素直な enum では落ちる。
- 複数の形があるリスト(BGPポリシーの条件やアクション)は `choice` で表現できる。キーのないリストや値が重複する leaf-list は `config false` が必要(BGP の `actions` / `conditions` で使用)。
- 型が揺れる値は `union` にする(`process-id` など)。OSPF area の `identifier` は現状ドット区切りの文字列だけ(T5)。
- netomox-exp がプレフィックス長付きで出力するアドレスがある(OSPF の `neighbor` の `ip-address`)。型は実データと生成コードで確認する。

## 5. 進め方

| 段階 | 内容 | 完了の目安 |
|---|---|---|
| P1 | 基本モジュール、`networks-attributes`、L3 の基本属性、CLI、L3 の契約テスト(`firewall` / `fhrp` は既知の除外) | `mddo-ospf` と `mddo-bgp`(`_diff_state_` 除去後)の layer3 だけを抽出したデータと、fixture を検証できる |
| P2 | 残りの層(L1、L2、OSPF、BGP proc、BGP AS、FW、FHRP) | 全層の契約テストと実データ確認が通る(除外なし)。`mddo-fw` の合格には6章の `flag` 修正が必要 |
| P3 | netomox-exp に検証APIを追加 | API経由で結果が取れる |
| P4 | `POST .../topology` の自動チェック | `warn` で動作する |

node直下の `flag` の修正(6章)は、P1 と並行して進められる。修正前のデータは、この項目がエラーになる。

### P1 の状況(2026-12-31)

- 実装: `yang/`、`lib/`、`exe/topolint`、`spec/`、`contract/`。
- `yanglint` 3.12.2(netomox-exp と同じベースイメージ)と 3.13.6 でテストが通る。
- 実データ(`mddo-fw` / `mddo-bgp` / `mddo-ospf` / `mddo-mregnw` の layer3 のみ):
  - `mddo-bgp`、`mddo-ospf`、`mddo-mregnw`: エラーなし
  - `mddo-fw`: `firewall` / `fhrp`(P2)と node直下の `flag`(6章)だけがエラー
- `static-route` のリストキーは `prefix next-hop interface`。

### P2 の状況(2026-12-31)

P2 は層ごとに分けて進める。

- [x] layer3 の `firewall` / `fhrp`: 契約テストの除外はなくなった。`mddo-fw` の layer3 は node直下の `flag`(6章)だけがエラー
- [x] L1、L2: `mddo-fw` / `mddo-bgp` / `mddo-ospf` / `mddo-mregnw` の `original_asis` でエラーなし。`switchport-mode` と `encapsulation` の enum は Batfish の定義を小文字にしたもの(netomox-exp がそのまま出力する)。`os-type` は netomox に定義がないため文字列
- [x] OSPF area: 実データの OSPF ネットワークはエラーなし。`neighbor` の `ip-address` はプレフィックス長付き。`redistribute` のリストキーは `protocol`(netomox-exp は重複を除かないので、重複するとエラー(8章)。実データでは未発生)。`identifier` はドット区切りの文字列だけ(整数の `0` はエラー)。`process-id` は数値か文字列
- [x] BGP proc、BGP AS: リストキーは `policy` / `statements` / `prefix-set` / `community-set` が `name`、`communities` が `community`、`as-path-set` が `group-name`、`as-path` が `name`。`actions` と `conditions` は1キーのオブジェクトの順序付きリストでキーがないため `config false`。`prefixes` も 0.2.0 からキーがない(D13 の例外)。実データのエラーは、整数の `statements/name`(`mddo-bgp`)と `null`(`mddo-mregnw`。`mddo-bgp` も再生成した直後は出る)(8章)。BGP の層がある実データは `mddo-bgp` と `mddo-mregnw` だけで(`mddo-ospf` にはない)、どちらもエラーが残る。`default`(policy)と `length`(route-filter)は必須(netomox 0.15.1 以前は、欠けると読み込みが例外になる)。route-filter の `prefix`、community の `action` / `name`、`asn` は、欠落を検出するためにスキーマで必須にした(`""` / `-1` は許容)

「全層の契約テストと実データ確認が通る」のうち、実データ確認は `flag`(6章)と8章の BGP の2件が残っている。

`firewall.pair` は netomox が生の Hash のまま保持するため、netomox との契約テストではキー名を検証できない。YANG のキー名の根拠は `playground/docs/firewall_node_attributes.md`(実データとも一致)。

D11〜D13 の補足:

- `prefix` の重複は文字列の完全一致で判定する(実データの `prefix` はすべて network address の形式)。
- D13 の例外: `prefix-set` の `prefixes` は重複を検査しない(0.2.0 から)。同じ `prefix` が `match-type` / `length` 違いで現れ、指定した leaf がそろわない要素は `unique` では検出できないため、リストキーをなくした(`prefix` は `mandatory`)。
- netomox は欠けた `action` を `""` で出力するため、`""` を認めると欠落を検出できない。firewall-policy-parser は `then { permit { ... } }` の形で `action` を出力しないことがあり、その場合はエラーになる。

## 6. node直下の `flag` の修正(D7)

使っている箇所:

- 生成: `firewall-policy-parser/src/parse_fw_policy.py`
- 参照・コピー: `model-conductor` の `layer3_conduit_builder.rb`、`ospf_conduit_builder.rb`
- テスト: `netomox-exp` の名前空間変換と `upper_layer3` の spec

移動先の候補は `mddo-topology:l3-node-attributes` の `flag`。「読む側を新旧両対応 → 生成側を切り替え → 旧対応を削除」の順で進める。複数リポジトリの変更になるため、着手前に影響範囲を調査し直す。

## 7. TODO

[schema_followups](../todo/schema_followups.md) に記録する(T1: netomox の CI への契約テスト追加、T2: 空の既定値の見直し、T3: 属性表の一本化、T4: netomox の `firewall.pair` 用クラスのキー名、T5: OSPF area の `identifier` の型、T6 以降: 検証で見つかった生成元や周辺ツールの不具合)。

## 8. 未決定・未確認

- node直下の `flag` を OSPF 層の node にコピーしている分の移動先(`ospf-area-node-attributes` が候補)
- リストキー以外で必須なのは、firewall ルールの `action`、BGP ポリシーの一部(5章)と `choice`(`actions` / `conditions` / `as-path`)だけ。ほかに必須にする項目があるか
- `firewall.pair` は片側だけでも通るが、netomox-exp の containerlab 変換は `secondary` を前提にしている(コードを読んだ判断)
- netomox-exp の `yang/` を `topolint` へ移すか、重複を残すか
- 参照整合性を `deviation` で厳格化するか、既存の verify に任せるだけにするか(現状の案は後者)
- 生成元や周辺ツールで見つかった不具合は [schema_followups](../todo/schema_followups.md) の T6 以降に記録した。整数の `statements/name`、BGP の `null`、policy の投入経路の形式は、生成元を直すか YANG で受け付けるかが未決定(推奨は生成元の修正)

## 参考

- [RFC 7951: JSON Encoding of Data Modeled with YANG](https://www.rfc-editor.org/info/rfc7951/)
- [libyang](https://github.com/CESNET/libyang)
