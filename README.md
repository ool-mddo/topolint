# topolint

[ool-mddo](https://github.com/ool-mddo) のトポロジデータ(RFC 8345 を拡張した JSON)を、YANG スキーマで検証するツール。

**状態: 設計中。YANG モデルとツールはまだ実装していない。**

## このリポジトリが持つもの(予定)

- **YANG モデル** `mddo-topology`: トポロジ JSON の形式の正本
- **検証ライブラリと CLI**: libyang の `yanglint` を使う
- **契約テスト**: YANG と [netomox](https://github.com/ool-mddo/netomox) の実装が一致していることを確かめる

## 使い方の想定

- CLI 単体で JSON ファイルを検証する
- netomox-exp の API 経由で検証する
- netomox-exp のトポロジデータ処理の中で自動チェックする

## 開発

- `main` への直接の実装はせず、作業ブランチ(例: `v0.1.0-dev`)で作業する。ブランチ名にスラッシュは使わない。
- 文書の置き方と書式は [docs/README.md](docs/README.md)。

## 文書

- [スキーマ検証の計画](docs/work/plans/topology_schema_validation.md)
- [docs 索引](docs/README.md)
