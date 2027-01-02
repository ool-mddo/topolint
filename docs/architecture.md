---
topic: schema-validation
type: spec
related:
  - plans/topology_schema_validation.md
  - plans/netomox_exp_integration.md
  - todo/schema_followups.md
---

# topolint の構成と設計

topolint は、ool-mddo のトポロジデータ(RFC 8345 を拡張した JSON)を YANG スキーマで検証する。
この文書は現行の構成と設計を説明する。使い方は [README](../README.md)、決定事項と経緯は [計画](plans/topology_schema_validation.md) を参照。

## 1. 位置づけ

```mermaid
flowchart LR
  gen["生成元<br>netomox-exp / *-policy-parser<br>model-conductor"] -->|topology JSON| exp["netomox-exp<br>(保存・API)"]
  exp -->|検証を依頼| lint["topolint"]
  file["手元の JSON ファイル"] -->|CLI| lint
  lint --> yl["yanglint (libyang)"]
  yang["YANG: mddo-topology"] --> yl
  netomox["netomox<br>(データモデルの実装)"] -.->|契約テスト| yang
```

| 役割 | 担当 |
|---|---|
| 外部 JSON 形式の正本(構造、型、enum、必須、一覧の重複) | `mddo-topology`(このリポジトリ、手書き) |
| その形式の読み書き | netomox |
| 参照整合性と意味の検査 | netomox / netomox-exp の verify |

netomox は読み込み時に未知のキーを捨て、欠けた値を既定値で埋める。このため topolint は、**netomox を通す前の生 JSON** を検証する。

実行時に netomox には依存しない(テストだけで使う)。実行に必要なのは Ruby 3.4 以上、json gem 2.13 以上、`yanglint` である。

## 2. リポジトリの構成

| パス | 内容 |
|---|---|
| `yang/` | `mddo-topology` と層ごとの submodule、標準モジュール(`ietf-network`、`ietf-network-topology`、`ietf-inet-types`) |
| `lib/topolint/` | 検証ライブラリと CLI |
| `exe/topolint` | CLI の起動スクリプト |
| `spec/` | ライブラリ、CLI、YANG の制約の単体テスト |
| `contract/` | netomox との契約テスト |
| `Dockerfile` | 開発・テスト用(netomox-exp と同じベースイメージ) |
| `.github/workflows/` | テスト(`test.yaml`)と gem の公開(`packages.yaml`) |

## 3. 検証ライブラリと CLI

### 3.1 クラス

| 要素 | ファイル | 役割 |
|---|---|---|
| `Topolint::Validator` | `validator.rb` | 入力の前処理、`yanglint` の実行、出力の解析、XML への変換 |
| `Topolint::Preprocessor` | `preprocessor.rb` | 対象ネットワークの抽出、`_diff_state_` の除去 |
| `Topolint::Result` / `Message` | `result.rb` | 検証結果 |
| `Topolint::CLI` | `cli.rb` | 引数の解釈、ファイルの読み込み、出力と終了コード |

```ruby
require 'topolint'

validator = Topolint::Validator.new(extra_modules: [], timeout: 60)
result = validator.validate(data, networks: ['layer3']) # data は JSON.parse した Hash
result.valid? # => true / false
result.to_h   # => { checkup: 'yang schema check', messages: [{ severity:, path:, message: }] }

converted = validator.to_xml(data, networks: [])
converted.output # => XML の文字列 (違反があれば nil で、messages に内容が入る)
```

`to_h` の形は netomox の `CheckResult` に合わせている。

### 3.2 検証の流れ

1. `ietf-network:networks` のオブジェクトがない入力は、`yanglint` を呼ばずにエラーにする(`yanglint` は空のオブジェクトを受け付けるため)。
2. `networks` の指定があれば、そのネットワークだけを残す。
3. すべての階層の `_diff_state_` を取り除く。入力の Hash は変更しない。
4. 一時ファイルに書き出し、`yanglint -t data` を実行する。
5. 成功ならエラーなし。失敗なら stderr をログ単位(複数行あり)に分け、severity、メッセージ、パスを取り出して重複を除く。

`to_xml` は、1〜3 の前処理をした上で `yanglint -f xml -o <一時ファイル>` を実行する (RFC 7950 のエンコーディング)。`_diff_state_` と空の一覧は出力されない。`ordered-by user` のないリストと leaf-list は並び順が変わることがある。順序に意味がある `import-policy` などには `ordered-by user` を付ける。`actions` などの `config false` のリストは指定できないので、順序が保たれることをテスト (`spec/converter_spec.rb`) で確認する。

### 3.3 「違反」と「検査できない」の区別

データの問題でない失敗を、検証結果にも「問題なし」にもしないために、`Topolint::ExecutionError` にする。

- `yanglint` を実行できない
- 制限時間内に終わらない(プロセスグループごと強制終了する)
- スキーマの読み込みに失敗するなど、データのエラーが1件も読み取れない

指定したネットワークがない場合は `Topolint::NetworkNotFound` になる。

CLI の `--to-xml` は `to_xml` を使い、XML を標準出力に、違反の内容を標準エラーに出す (対象は 1 ファイル)。

CLI の終了コードは `0`(問題なし)、`1`(違反あり)、`2`(検査できない)。複数ファイルでは、検査できないファイルがあっても残りを検査する。重複キーを持つ JSON と、UTF-8 でないファイルは読み込まない。

### 3.4 利用者の拡張

`--yang`(`extra_modules`)で、独自の YANG モジュールを追加できる。拡張は `augment` で書く。例は [spec/fixtures/my-extension.yang](../spec/fixtures/my-extension.yang)。

追加モジュールのディレクトリは `yanglint` の検索パスに入る。同梱スキーマが気付かれずに差し替わらないように、同梱モジュールと同じ名前のファイルがあるディレクトリは拒否する。

## 4. スキーマ

### 4.1 モジュール構成

モジュールは `mddo-topology` の1つで、`ietf-network` と `ietf-network-topology` を `augment` する。モジュール名が JSON のキーのプレフィックス(`mddo-topology:`)になるため、層はモジュールを分けず submodule にする。

| submodule | 対象 |
|---|---|
| `common` | 層に属さない `networks-attributes`、共通の型 |
| `l1` / `l2` / `l3` | layer1〜3。`l3` は `firewall` と `fhrp` を含む |
| `ospf-area` | OSPF area |
| `bgp-proc` / `bgp-as` | BGP process、BGP AS |

submodule どうしは `include` しない。

各層は同じ形をとる。

- `network-types` に `<層>-network` の presence container を足す。
- network、node、termination-point、link に `<層>-…-attributes` を足し、`when` でその network type に限定する。

### 4.2 型の方針

| 方針 | 内容 |
|---|---|
| 空を表す既定値 | netomox が出力する `""` や `-1` は `union` で許容する。例外は static route の `next-hop` と firewall ルールの `action` |
| IP アドレスとプレフィックス長 | `ip-with-length` を使う。`inet:ip-prefix` は正規化でホスト部が落ちるため使わない |
| 一覧の重複 | リストキーで検査する |
| キーのない順序付き一覧 | BGP の `actions` / `conditions` は `choice` を持つ `config false` のリスト |
| netomox が解釈しない部分 | `firewall.pair` は netomox が Hash のまま保持するため、キー名の根拠は playground の仕様書 |

### 4.3 スキーマで検査しないこと

- 参照先の有無(RFC 8345 の参照は `require-instance false`)
- 複数の要素にまたがる意味の整合性

## 5. テスト

| 種類 | 場所 | 確かめること |
|---|---|---|
| 単体 | `spec/` | ライブラリ、CLI、層ごとの制約(通すべき値と落とすべき値) |
| 契約 | `contract/` | YANG と netomox の一致 |

契約テストは次を確かめる。

- YANG と netomox の属性クラスのキーが一致する。
- netomox の DSL が生成するデータと、netomox が既定値で埋めたデータが検証を通る。
- netomox で読み込んで再出力しても、属性が消えない。
- YANG の最上位の定義すべてに契約テストがある(`schema_spec.rb`)。

YANG 側のキーは `yanglint -f tree` の出力から取る([yang_tree.rb](../contract/support/yang_tree.rb))。対象は netomox だけで、他のツールが直接作る JSON は実データの検証で見つける。

## 6. netomox-exp への組み込み

netomox-exp は topolint を gem として取り込む(netomox-exp 側は未リリース。経緯と残作業は [組み込み計画](plans/netomox_exp_integration.md))。コードは netomox-exp 側にある。

| 機能 | 動作 |
|---|---|
| `GET /topologies/<network>/<snapshot>/topology/verify_schema` | 保存済みの `topology.json` を検証する。`layer` で network を指定できる |
| 保存時の検査 | `POST .../topology` の保存直前に検査する |

保存時の検査は `NETOMOX_EXP_SCHEMA_CHECK` で切り替える。

| 値 | 違反あり | 検査できない |
|---|---|---|
| `off` | 検査しない | 検査しない |
| `warn`(既定) | 保存してログに出す | 保存してログに出す |
| `strict` | 保存せず 422 | 保存せず 503 |

`strict` は、model-conductor が保存の失敗を呼び出し元に伝えないため、まだ有効にしない。

## 7. 変更するとき

- **属性を追加する:** YANG → netomox の DSL と Topology → fixture と契約テスト、の順に直す。型は netomox の定義だけでなく、netomox-exp の生成コードと実データで確認する。
- **層を追加する:** `mddo-topology.yang` の `include`、`contract/` の契約テストと `schema_spec.rb` の対象一覧、`spec/` の制約テストを合わせて追加する。
- **版:** gem の版、YANG の `revision`、対応する netomox の版は [計画の4.4章](plans/topology_schema_validation.md) で管理する。CI の netomox の `ref` も合わせて更新する。

## 8. 既知の制限

- 値が重複する配列(`flag` など)のエラーは、パスに node 名などが含まれない。
- `null` はメッセージで `""` と表示される。型違いがあると、派生したエラー(`Mandatory choice` など)が加わる([TODO](todo/schema_followups.md) T15)。
