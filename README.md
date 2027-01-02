# topolint

[ool-mddo](https://github.com/ool-mddo) のトポロジデータ(RFC 8345 を拡張した JSON)を、YANG スキーマで検証するツール。

**状態: 開発中(gem は 0.3.0 を公開)。layer1、layer2、layer3(`firewall` / `fhrp` を含む)、OSPF area、BGP proc、BGP AS と `networks-attributes` を検証できる。**

## このリポジトリが持つもの

- **YANG モデル** `mddo-topology`: トポロジ JSON の形式の正本
- **検証ライブラリと CLI** (Ruby): libyang の `yanglint` を使う
- **契約テスト**: YANG と [netomox](https://github.com/ool-mddo/netomox) の実装が一致していることを確かめる

## 必要なもの

- Ruby 3.4 以上と json gem 2.13 以上(Ruby 3.4 に同梱の版は古いので `gem install json`)
- `yanglint`(Debian / Ubuntu の `libyang3-tools`)。パスは環境変数 `TOPOLINT_YANGLINT` で指定できる

## インストール

GitHub Packages(`ool-mddo`)で配布する。public の gem でも、取得には `read:packages` 権限のあるトークン(personal access token (classic))が必要。

```ruby
# Gemfile
source 'https://rubygems.pkg.github.com/ool-mddo' do
  gem 'topolint', '0.3.0'
end
```

```bash
bundle config set --global https://rubygems.pkg.github.com/ool-mddo <GitHub のユーザー名>:<トークン>
bundle install
bundle exec topolint topology.json
```

`yanglint` は gem に含まれないので、別途インストールする。json gem のビルドが必要な環境では、C コンパイラも要る。

## 使い方

リポジトリから実行する場合の例(gem でインストールした場合は `topolint` コマンド)。

```bash
exe/topolint topology.json
exe/topolint -n layer1 -n layer2 -n layer3 topology.json    # 指定したネットワークだけを検証
exe/topolint --yang my-extension.yang --format json topology.json
exe/topolint --to-xml topology.json > topology.xml          # XML に変換
```

終了コード: `0` 問題なし / `1` スキーマ違反 / `2` 検証できない(ファイルやスキーマの誤り、yanglint が60秒以内に終わらないなど)。

同じ値が重複する配列(`flag` など)のエラーは、yanglint の出力の制約で、パスに node 名などが含まれない。

`--yang` で指定するファイルと同じディレクトリに、同梱モジュールと同じ名前のファイルは置けない。

検査するのは、型、enum、未定義のキー、必須項目、一覧の重複など、YANG の定義で表せるもの。参照先の有無などの整合性は netomox / netomox-exp の verify で検査する。

`_diff_state_` は検証前に取り除く。netomox で読み込んで再出力する前の JSON を渡すこと。

| オプション | 内容 |
|---|---|
| `-n`, `--network NAME` | 指定したネットワークだけを対象にする (複数指定可) |
| `-y`, `--yang FILE` | 追加の YANG モジュール (複数指定可) |
| `-f`, `--format FORMAT` | 検査結果の形式。`text` (既定) または `json` |
| `-x`, `--to-xml` | 検査して、違反がなければ XML (RFC 7950 のエンコーディング) を出力する |

### XML への変換

`--to-xml` はファイルを 1 つだけ指定する。標準出力には XML だけを出すので、ファイルにリダイレクトできる。違反があれば XML は出力せず、検査結果を標準エラーに出して終了コード `1` になる。`_diff_state_` と空の一覧は XML に含まれない。順序に意味がない一覧は、JSON と並び順が変わることがある。

ライブラリでは `Topolint::Validator#to_xml` で変換できる ([構成と設計](docs/architecture.md) の 3 章)。

手元に `yanglint` がない場合は、Docker で実行できる。

```bash
docker build -t topolint-dev .
docker run --rm -v "$PWD":/topolint:ro -v /path/to/topology.json:/data/topology.json:ro \
  topolint-dev exe/topolint --network layer3 /data/topology.json
```

netomox-exp の API 経由の検証と、保存時の自動チェックは実装し、playground で結合確認した([計画](docs/plans/netomox_exp_integration.md)。netomox-exp 側は未リリース)。

## テスト

netomox を `../netomox` に置いて実行する(場所は `NETOMOX_PATH` で変更できる)。

```bash
bundle install
bundle exec rake spec    # spec/ (単体) と contract/ (netomox との契約テスト)
bundle exec rake rubocop
```

netomox-exp と同じベースイメージで実行する場合:

```bash
docker build -t topolint-dev .
docker run --rm -v "$PWD":/topolint -v "$PWD/../netomox":/netomox:ro -e NETOMOX_PATH=/netomox topolint-dev \
  sh -c 'git config --global --add safe.directory /netomox && bundle install && bundle exec rake spec'
```

## CI とリリース

GitHub Actions で次を実行する(`.github/workflows/`)。

- `test.yaml`: push と pull request で、rspec(契約テストを含む)と RuboCop。netomox は固定したタグを checkout する。
- `packages.yaml`: `lib/topolint/version.rb` が変わる push で、テストの後に gem を作り、GitHub Packages(`ool-mddo`)に登録する。開発ブランチではプレリリース版、`main` では正式版を公開する。

gem の版の付け方とリリースの手順は [docs/release.md](docs/release.md)(netomox と共通)。

## 開発

- `main` への直接の実装はせず、作業ブランチ(例: `v0.1.2-dev`)で作業する。ブランチ名にスラッシュは使わない。
- 文書の置き方と書式は [docs/README.md](docs/README.md)。

## ライセンス

[MIT](LICENSE)

## 文書

- [構成と設計](docs/architecture.md)
- [スキーマ検証の計画](docs/plans/topology_schema_validation.md)
- [docs 索引](docs/README.md)
