---
topic: schema-validation
type: plan
status: in-progress
related:
  - plans/topology_schema_validation.md
  - todo/schema_followups.md
---

# netomox-exp への組み込み計画(P3 / P4)

状態: topolint 0.1.1 を GitHub Packages に公開した。netomox-exp は手順0〜4を実装してコミットした(未 push、未リリース)。手順5の結合確認は完了。再開するときは7章の後の「進捗」と「再開の手順」を読む。最終更新: 2026-12-31。

## 1. 範囲

- P3: netomox-exp に、スキーマ検証の API を追加する。
- P4: `POST /topologies/:network/:snapshot/topology` の保存時に自動で検査する(D14)。
- 対象外: 生成元の不具合の修正([TODO](../todo/schema_followups.md) T6 以降)、netomox と model-conductor の変更。
- 既存の API の動作と応答は変えない。

## 2. 前提(コードで確認)

以下のパスは `playground/repos/` からの相対。

- topology の保存は `netomox-exp/lib/api/topologies/network/snapshot/topology.rb` の1箇所。生成した場合も、POST されたデータ(policy のマージ結果を含む)もここを通る。
- 既存の `GET .../topology/verify` は netomox で読み込んだ後の整合性検査で、スキーマ検査とは対象が違う。
- `Topolint::Result#to_h` は netomox の `CheckResult` と同じく `checkup` と `messages` を持つ。
- model-conductor は、2xx 以外の応答を `nil` にするだけで呼び出し元に伝えない(`mddo_rest_api_client.rb` の `error_response?` / `fetch_response`)。
- netomox-exp の `.dockerignore` は `Gemfile.lock` を除外するため、イメージの gem の版は Gemfile の指定で決まる。
- playground の compose は固定タグのイメージを使い、netomox-exp の `lib/` を bind mount する。新しい `lib/` と古いイメージの組み合わせが起こり得る。
- 実行時間: `mddo-*` の `original_asis`(68〜416KB)で、CLI の起動込みで約0.2秒(手元の yanglint 3.13.6)。

## 3. 検証 API(P3)

| 案 | 長所 | 短所 |
|---|---|---|
| **新しいパス `verify_schema`(推奨)** | 既存に影響せず、対象(生の JSON)が明確 | パスが増える |
| 既存の `/verify` に統合 | 検査の入口が1つ | 応答は層別で `target` を使う形のため、既存 API の変更になる |

推奨案では `/:layer` より先に mount する。

| メソッドとパス | 内容 |
|---|---|
| `GET .../topology/verify_schema` | 保存済みの `topology.json` を検証する |

- パラメータ: `layer`(任意。network 名)。省略時は全体。
- 登録前のデータを送って検証する `POST` は、今回は作らない(11章)。手元のファイルは CLI で検証できる。
- 応答: `Topolint::Result#to_h`。違反があっても 200。
- エラー: ファイルや layer がない場合は 404、検証できない(yanglint や gem がない)場合は 503。

## 4. 自動チェック(P4)

- 位置: 保存(上書き)の直前。
- 検査するデータ: `JSON.parse(JSON.generate(data))`。保存される内容と同じ形にする。保存には元のデータを使う。
- 設定: 環境変数 `NETOMOX_EXP_SCHEMA_CHECK=off|warn|strict`。未設定と不正値は `warn`。playground の compose にも追加する。

| 状況 | `warn` | `strict` |
|---|---|---|
| 違反なし | 保存 | 保存 |
| 違反あり | 保存し、警告ログ | 保存せず 422(本文は検証結果) |
| 検証できない | 保存し、エラーログ | 保存せず 503 |

- yanglint のタイムアウトも「検証できない」として扱う。
- ログには network / snapshot、件数、先頭10件を出す。全件は `GET verify_schema` で取る。POST の応答は保存データの返送なので変えない。

`warn` の結果の出し先:

| 案 | 長所 | 短所 |
|---|---|---|
| **ログ + `GET verify_schema`(推奨)** | 応答が変わらない | 呼び出し元には自動で伝わらない |
| 応答ヘッダに件数を付ける | 本文は変わらず、呼び出し元が知れる | 読む側がまだない |
| 結果ファイルを保存する | 履歴が残る | snapshot のディレクトリの内容が変わる |

- `require 'topolint'` は初回の検証時に行い、`LoadError` も「検証できない」として扱う(古いイメージで API が起動しなくなるのを避ける)。

**`strict` は実装するが、有効化は別に判断する。** model-conductor が失敗を伝えないため、拒否すると「成功に見えるデータの欠落」になる。上書きの拒否では古いデータが残る。`mddo-fw` / `mddo-bgp` / `mddo-mregnw` には既知のエラーもある。有効化の条件は次のとおり。

1. model-conductor が保存の失敗を呼び出し元に伝える。
2. T6〜T11、T13 が解消されている。
3. `warn` の運用で新しいエラーが出ない。

## 5. topolint の取り込み方

公開先は GitHub の `ool-mddo/topolint`。LICENSE は MIT、gem は public で配布する。gem 0.1.1 を公開し、netomox-exp の参照を公開版に切り替えた(2026-12-31)。

### 公開前: ローカルで作った gem を使った(現在は使わない)

```bash
# topolint で
gem build topolint.gemspec
# netomox-exp で
gem unpack /path/to/topolint-0.1.1.gem --target local_gems
gem specification /path/to/topolint-0.1.1.gem --ruby > local_gems/topolint-0.1.1/topolint.gemspec
```

```ruby
# netomox-exp の Gemfile
gem 'topolint', path: 'local_gems/topolint-0.1.1'
```

- この手順で `bundle install --local` が通り、`topolint` が YANG を読んで検証できることを、scratchpad で確認した。その後、仮のイメージと playground でも動くことを確認した(本番の `Dockerfile` では未確認)。
- `local_gems/` は netomox-exp の `.dockerignore` の対象外なので、イメージに入る。
- 版番号を変えずに作り直すと古い内容と区別できないので、作り直すときは版を上げる。
- `local_gems/` は commit しない。このため、依存を追加した netomox-exp の変更は、公開版に切り替えるまで push しない(CI とイメージのビルドが失敗する)。

### 公開後

| 案 | 長所 | 短所 |
|---|---|---|
| **A. GitHub Packages の gem(採用)** | netomox と同じ認証と指定方法 | public でも取得に認証が必要。公開の設定が必要 |
| B. git 参照(tag 固定) | 公開作業が少ない | イメージに git が必要 |
| C. netomox-exp にコピー | remote なしで始められる | 二重管理になり、YANG の正本が曖昧になる |
| D. Docker の multi-stage でコピー | gem の公開が不要 | 元イメージの公開と、CI 用の別手段が必要 |

- Gemfile で `source` を GitHub Packages に指定し、版を固定する(rubygems.org の同名の gem を取り込まないため)。

### 共通

- `libyang3-tools` は、Dockerfile の実行時パッケージに追加する(build 後に削除する層には入れない)。
- netomox-exp の CI は、`ubuntu-latest` のまま実行せず、本番と同じベースイメージ(`ruby:3.4.12-slim`)のコンテナで実行する。

| 案 | 長所 | 短所 |
|---|---|---|
| **コンテナで実行(採用)** | 本番と同じ Ruby と yanglint でテストできる | `ruby/setup-ruby` の gem キャッシュが使えなくなる |
| 今の環境に yanglint だけ追加 | 変更が小さい | 版が本番とずれる。`libyang3-tools` が入るかは未確認 |

## 6. 変更対象

| リポジトリ | 変更 |
|---|---|
| topolint | yanglint のタイムアウト(`lib/` と spec)、LICENSE、gemspec の `license`、README、CLAUDE.md。公開時に workflow |
| netomox-exp | 新規: `local_gems/`(当面。commit しない)、検査クラス、`verify_schema` の API、spec。変更: `topology.rb`(mount と呼び出し)、Gemfile(.lock)、Dockerfile、CI の workflow、API の文書 |
| playground | compose の環境変数、`.env` のイメージタグと変数 |

## 7. 手順

各段階は分けて commit し、公開後に別々の PR にする。

| # | 内容 | 完了条件 |
|---|---|---|
| 0 | topolint の v0.1.1 をローカルで用意(タイムアウト、LICENSE、`gem build`) | gem に YANG が含まれ、展開して `bundle install --local` が通る |
| 1 | netomox-exp に依存を追加(Gemfile、Dockerfile、CI)。動作は変えない | 既存の spec が通り、イメージ内で `topolint` が動く |
| 2 | イメージ内(yanglint 3.12.2)で実行時間と並列実行を計測 | 許容できることを確認し、記録する |
| 3 | `GET verify_schema` | 正常、違反、404、503 の spec が通る |
| 4 | 自動チェック(3モード) | `off` で従来と同じ動作になる |
| 5 | playground のイメージタグ(当面はローカルでビルドしたもの)と環境変数を同時に更新 | 生成、名前空間変換、policy 投入が通り、`warn` のログが出る |
| 6 | `warn` で運用し、出たエラーを TODO と照合 | 未分類のエラーがない |
| 7 | topolint を `ool-mddo/topolint` に push して gem を公開し、netomox-exp の参照を切り替える(`local_gems/` は削除)。実施時期は別に指示 | netomox-exp の CI とイメージのビルドが通る |

切り戻し: 4以降は `NETOMOX_EXP_SCHEMA_CHECK=off`。3は mount を外す。

### 進捗(2026-12-31)

作業ブランチは netomox-exp が `v1.23.0-dev`、playground が `netomox-exp-schema-check`。

- 手順0: タイムアウト(60秒)と MIT の LICENSE を追加。gem は 0.1.1。
- 手順1、3、4: 実装済み。CI の workflow は未実行(topolint の公開までは失敗する)。
- 手順2: コンテナ(yanglint 3.12.2、8 CPU)で `mddo-*` の `original_asis` を検査した時間。1回は中央値 0.02〜0.06秒、10並列は全体で 0.1〜0.3秒。
- 手順5: compose の環境変数と `.env` を変更し、playground を起動して結合確認をした(下の「結合確認の結果」)。
- 結合確認には、`v1.22.0` のイメージに変更を重ねた仮のイメージを使った。
- 手順7の切り替え後、netomox-exp の RuboCop と spec(308件)、本番の `Dockerfile` のビルドが通り、ビルドしたイメージで検査できることを確認した。netomox-exp の GitHub Actions は未実行。
- topolint の GitHub Actions(`test.yaml`、`packages.yaml`)を追加した。公開は netomox と同じ action を使い、`main` で `version.rb` が変わったときだけ動く。`main` へのマージ(PR #1)で `packages.yaml` が動き、0.1.1 を公開した。公開したパッケージから `gem` をインストールして検査できることを確認した。

### 結合確認の結果(2026-12-31)

`warn` で、デモスクリプトを使わず API を順に呼んだ。データは試験後に元に戻した。containerlab は対象外。

| ネットワーク | 段階 | 違反 | 内容 |
|---|---|---|---|
| `mddo-ospf` | 生成 | 0 | |
| `mddo-mregnw` | 生成 | 44 | BGP の `null`(T8) |
| `mddo-bgp` | 生成 | 22 | `cluster-id` / `peer-group` の `null`(T8) |
| `mddo-bgp` | BGP policy 投入 | 122 | T8 の 22件、文字列の数値と `match-type` / `length`(T6)、それに伴う `actions` の choice 欠落 28件(T15) |
| `mddo-bgp` | 外部 AS の結合(`pni_te`)、`emulated_asis` への変換 | 8 | 整数の `statements/name`(T7)と、それに伴うキー欠落 |
| `mddo-fw` | 生成、FW policy の解析 | 0 | |
| `mddo-fw` | FW policy 投入、`emulated_asis` への変換 | 6 | node 直下の `flag`(T13) |

- 外部 AS の結合で件数が減るのは、netomox を通して再出力されるため。投入直後のデータの問題は残っている。
- conduit、candidate、preallocated の snapshot は未確認(`refocus_topology` の `21_generate_conduit.sh` は conduit も保存するので、手順6で見る)。
- 試した段階では、未分類の違反はない。「検査できない」のログは出ていない。違反があっても保存は成功した。
- 初回は ghcr.io の認証情報の期限切れで `netoviz2:v0.4.0` を取得できず、`v0.3.1` を指定した。認証の更新後、`.env` のまま起動し、`netoviz2` の画面の取得と `summary` API(4ネットワーク)が 200 になることを確認した(ブラウザでの描画は未確認)。
- `ns_convert` は `usecase` を省略すると model-conductor が 500 を返す(T14)。`mddo-bgp` は `"usecase": ""` を指定して通した。
- 再生成していない保存済みの `original_asis` の違反は、`mddo-mregnw` が70件(T8)、`mddo-bgp` が20件(T7)。上の表と件数が違うのはデータが違うため。

### 再開の手順

| リポジトリ | ブランチ | 状態 |
|---|---|---|
| topolint(このリポジトリ) | `v0.1.2-dev` | 0.1.1 を `main` にマージして公開済み |
| `../playground/repos/netomox-exp` | `v1.23.0-dev` | 未 push。公開版の topolint への切り替えは未コミット |
| `../playground` | `netomox-exp-schema-check` | 未 push。compose と `.env` だけを変更。netomox-exp のサブモジュールの参照は更新していない |

次にやること(どれも指示を受けてから):

1. 手順6: `warn` で運用し、出たエラーを TODO と照合する。
2. 手順7の残り: netomox-exp の変更をコミットして push し、CI とイメージの公開を確認する。playground の netomox-exp サブモジュールの参照を更新する。

手元の環境:

- テストには `yanglint` が必要(`libyang3-tools`)。PATH にない場合は `TOPOLINT_YANGLINT` で指定する。
- netomox-exp の `bundle install` には GitHub Packages の認証(`BUNDLE_RUBYGEMS__PKG__GITHUB__COM`)が必要。テストは `BUNDLE_WITH=test bundle exec rspec`。
- 認証情報なしで netomox-exp のイメージを試す場合は、`ghcr.io/ool-mddo/netomox-exp:v1.22.0` を元に、`lib/` を消してから作業ツリーをコピーし、`libyang3-tools` を入れて `bundle install --local` する(`Gemfile.lock` は元のイメージのものを残す)。手元の `v1.23.0-dev` タグはこの方法で作った仮のイメージで、本番の `Dockerfile` で作ったものではない。

## 8. テスト

- netomox-exp の `spec_helper` の既定は `off` にする(既存の spec が毎回 yanglint を起動しないように)。
- モードごとの分岐はスタブで確認する。`strict` の拒否では、既存のファイルが変わらないことも確認する。
- 実際の yanglint を使う結合テストは少数にする: 正常なデータ、node 直下の `flag`、数値が文字列の policy。

## 9. リスク

| リスク | 対応 |
|---|---|
| 古いイメージで検査されないまま保存が続く | エラーログで分かるようにし、手順5で同時に更新する |
| 既知の違反でログが増える | 先頭10件に制限する |
| yanglint が戻らないと POST も戻らない(タイムアウトがない) | topolint にタイムアウトを追加する(手順0に含める) |
| ベースイメージ更新で yanglint の版が変わる | topolint のテストを再実行する |

## 10. 決定事項(2026-12-31)

| # | 事項 | 決定 |
|---|---|---|
| 1 | topolint の公開 | GitHub の `ool-mddo/topolint`、MIT、gem は public。公開するまではローカルで作った gem を使う |
| 2 | `strict` | 実装だけして、有効化は別に判断する |
| 3 | API | `GET verify_schema`。違反時も 200 |
| 4 | `strict` の応答コード | 違反は 422、検証できない場合は 503 |
| 5 | `warn` の出力 | ログと `GET` だけ |
| 6 | 環境変数名 | `NETOMOX_EXP_SCHEMA_CHECK`(netomox-exp 固有の設定のため) |
| 7 | netomox-exp の CI | 本番と同じベースイメージのコンテナで実行する |
| 8 | playground の compose と `.env` | 変更を範囲に含める |

## 11. 今後の拡張として想定すること

今回の範囲には含めない。

- `POST .../topology/verify_schema`: リクエストの `topology_data` を、保存せずに検証する。
  - 使う場面: 手で編集・拡張したデータを、snapshot を上書きせずに確認する。CLI や yanglint を手元に持たない利用者やツールが、API で確認する。`strict` を有効にするときの登録前確認。
  - 追加するときに決めること: 個別拡張の YANG(D8)の指定方法(指定できないと、独自の属性は未定義のキーとしてエラーになる)。`GET` と同じく `layer` と応答形式を使う。
