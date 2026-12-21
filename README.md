# rubima

> 『Rubyist Magazine』、略して『るびま』は、Rubyist の Rubyist による、Rubyist とそうでない人のためのウェブ雑誌です。

<div style="text-align: right;">
「るびま」トップページより
</div>

るびま編集部にようこそ。

本リポジトリは、[るびま](https://magazine.rubyist.net)を刊行・運営していくためのリポジトリです。

## るびまにコントリビュートする

るびま編集部では、編集部に参加してくれる方やるびまに記事を書いてくださる方を募集しています。

また、記事の誤りについての報告やるびまの運営に関するアイデアも歓迎しています。

[CONTRIBUTING.md](/CONTRIBUTING.md)をお読みいただき、ぜひ可能な形でるびまの運営にご協力ください！

## デザイン（2026-12-25 リニューアル版）

サイトの見た目の拠りどころは [DESIGN.md](/DESIGN.md)（コンセプト・五箇条・共通の部品）です。
部品・トークン・本文の組み・るびまくん・ブレークポイントは、実物を並べた試作サイトの見本で確かめられます: https://rubima-renewal.igiari.workers.dev/proto/ （作り方は [proto/README.md](/proto/README.md)）

- 部品見本: https://rubima-renewal.igiari.workers.dev/proto/parts/
- トークン一覧: https://rubima-renewal.igiari.workers.dev/proto/tokens/
- 本文の組版見本: https://rubima-renewal.igiari.workers.dev/proto/typeset/
- るびまくん: https://rubima-renewal.igiari.workers.dev/proto/kun/
- ブレークポイントの見本: https://rubima-renewal.igiari.workers.dev/proto/folds/

## るびまの進行プロセス

[/doc/editing_process.md](/doc/editing_process.md)

### リリース方法

次の手順で行います。

1. 受け付けたリリース対象の記事の Pull Request を merge します（新しい号の最初の記事を merge すると、編集中（WIP）の号ページの Pull Request が自動で作成されます）。
2. 号の記事が揃ったら、表紙と編集後記を整えて刊行（Ship）の Pull Request を master 向けに作成したのち merge します。

GitHub Actions を利用して master にマージされたものから github pages にて公開されます。

## ライセンス

[るびま記事のライセンスについて](license.md)
