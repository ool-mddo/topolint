# CLAUDE.md

## プロジェクト概要

**topolint** は、ool-mddo のトポロジデータ(RFC 8345 を拡張した JSON)を YANG スキーマで検証するツール。
YANG モデル、検証ライブラリと CLI、netomox との契約テストをこのリポジトリで持つ。

構成と現行の設計は [docs/architecture.md](docs/architecture.md)。

現状は全層(layer1〜3、OSPF area、BGP proc / AS)のスキーマと、netomox-exp への組み込み(P3 / P4。topolint の gem は 0.1.1 を公開済み、netomox-exp 側は未リリース、[計画](docs/plans/netomox_exp_integration.md))まで実装済み。設計・決定事項・進め方は
[docs/plans/topology_schema_validation.md](docs/plans/topology_schema_validation.md) を参照。

## 守ること(決定事項の要点)

- **外部 JSON 形式の正本は YANG**(手書き)。netomox はその実装と位置付ける。
- **モジュールは `mddo-topology` 1つ**、層ごとは submodule。別モジュールに分けると JSON のプレフィックスが変わる。別モジュールは利用者固有の拡張だけに使う。
- **検証エンジンは libyang の `yanglint`**。ライブラリと CLI は Ruby で作り、netomox-exp に取り込む。
- **netomox で読み込む前の生 JSON を検証する**(読み込むと未知キーが消え、欠けた値が既定値で埋まる)。
- `_diff_state_` は検証前に取り除く。
- 空を表す既定値(`""`、`-1` など)は、当面 YANG 側で許容する。例外: static route の next hop(IP か `discard`)と firewall ルールの `action` は必須。
- enum、一意性(リストキー)、型、必須など、YANG の定義で表せる検査はスキーマで行う。表せない整合性の検査は netomox-exp 側に任せる。
- node 直下の `flag` はデータ側を直す方針。YANG では定義しない。
- netomox と netomox-exp の既存インタフェースは変えない。netomox 本体に実行時の依存を足さない。
- 役割分担: YANG は構造と型、netomox / netomox-exp の verify は参照と意味の検査。

## コマンド

```bash
bundle exec rake spec              # 単体テスト (spec/) と契約テスト (contract/)
bundle exec rake rubocop           # lint
exe/topolint --network layer3 topology.json
```

`yanglint` が PATH にない場合は `TOPOLINT_YANGLINT` で指定する。Dockerfile は netomox-exp と同じベースイメージ。

層(submodule)を追加するときは、`yang/mddo-topology.yang` の `include`、`contract/` の契約テストと `schema_spec.rb` の対象一覧、`spec/` の制約テストをあわせて追加する。型は netomox の定義だけでなく、netomox-exp の生成コードと実データで確認する。

## YANG ツールの注意

- submodule から他の submodule を `include` しない(YANG 1.1 では不要で、libyang が警告を出し、CLI の出力とテストが崩れる)。
- pyang は JSON データを検証できない。DSDL 経路は YANG 1.1 非対応。`-f jtox` は試作で終了しなかった。
- IP アドレス/プレフィックス長に `inet:ip-prefix` を使わない(正規化でホスト部が落ち、別の値が重複扱いになる)。
- `yanglint` のエラーは複数行になることがある(union 型など)。
- RFC 8345 の参照は `require-instance false` なので、存在しない参照先も標準では通る。
- netomox は `firewall.pair` を生の Hash のまま保持する。`pair` 配下の専用クラスは使われておらずキー名も実データと違うので、YANG の根拠にしない。
- 空のときに `to_data` が出力しないキーがある(例: `firewall`)。契約テストの fixture は全属性を埋める。

## 関連リポジトリ

| 場所 | 内容 |
|---|---|
| `../netomox` | データモデルの Ruby 実装(DSL: `lib/netomox/dsl/`、読み込み: `lib/netomox/topology/`) |
| `../playground` | 統合実行環境。実データは `topologies/`(自動生成なので編集しない) |
| `../playground/repos/netomox-exp` | 組み込み先の API サーバ |

`../playground/{configs,queries,topologies}/{biglobe_deform,nttcom-trial-2022}` は読まない
(広い Grep / Glob の対象にも含めない)。

## ブランチとコミット

- 実装は作業ブランチ(現在は `v0.1.2-dev`。`main` にマージしたブランチは remote で自動削除される)で行い、`main` に直接コミットしない。
- ブランチ名にスラッシュを使わない(playground の CI がブランチ名をイメージのタグにするため)。

## リリース

gem の版の付け方と公開・リリースの手順は [docs/release.md](docs/release.md)。netomox と共通の手順なので、
この手順を維持し、手順や `.github/workflows/packages.yaml` を変えるときは netomox にも同じ変更を入れる。
開発ブランチの `version.rb` はプレリリース版 (`X.Y.Z.pre1`) にする。

## ドキュメント

- `docs/` 直下と `docs/design_notes/` は現行仕様・設計、作業メモは `docs/{plans,investigations,todo}/`。
- 文書には front matter を付け、新規作成・状態変更時は [docs/README.md](docs/README.md) の索引も更新する。
- コミット前に、関連する文書の `status` と本文、docs/architecture.md、この CLAUDE.md、README.md が変更内容と食い違っていないか確認する。
