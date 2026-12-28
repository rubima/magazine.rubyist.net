# 主に進行役のためのチートシート

- issue つくる
- 執筆者へ日程確認
- 記事申込・概要締切
- 記事目次・アウトライン締切
- 記事締切
- 執筆者の確認
- レビュー (詳細は下記)
- リリース (詳細は下記)
- 執筆者へ案内と御礼のメール
- リリースの案内
  - [ruby-list メーリングリスト](https://ml.ruby-lang.org/archives/list/ruby-list@ml.ruby-lang.org/)
  - [ruby-jp Slack](https://ruby-jp.github.io) の #general チャンネル
  - [@ruby-no-kai](https://x.com/rubynokai)。日本Rubyの会の方々など、ログインできる方に投稿を依頼する
- 読者プレゼント抽選タスク
  - 抽選
  - 当選案内
  - 抽選結果の更新
  - 出版社さんへの発送のお願い

# レビュー

執筆者からレビュー可能な状態になったと知らせがあれば、レビューを始めます。変更の必要な点があれば、執筆者に変更を依頼するか、軽微な変更で編集者がプルリクエスト元のレポジトリへの書き込み権限を持っている場合は直接変更します。

下記のような手順で、ビルドされた状態の記事を手元のブラウザで確認することができます。

## 新しい記事のブランチを取得してそこに移動する

初めての場合は、るびまのレポジトリを取得します。

```
$ git clone git@github.com:rubima/magazine.rubyist.net.git
$ cd magazine.rubyist.net
```

2度目以降の場合は、手元のレポジトリを更新します。

```
$ cd magazine.rubyist.net
$ git switch master
$ git pull
```

プルリクエスト元のブランチを取得します。下記では、GitHubの`example`アカウントの`newarticle`ブランチからプルリクエストが来ていると仮定しています。実際の作業時には適宜読み替えてください。

```
$ git remote add example https://github.com/example/magazine.rubyist.net.git
$ git fetch example newarticle
$ git switch newarticle
```

## 新しい記事のパスを推定する

新しい記事 (手元のブランチにはあるけれど公開されていない記事) を手元で閲覧する時のURLを、上記の作業をしたディレクトリで下記のように推定することができます。

```
$ bundle install
$ bundle exec jekyll build --future
$ ruby script/show_new_pages.rb --base http://localhost:4000
New pages:
http://localhost:4000/articles/1234/1234-NewArticle.html
```

## 公開日について

2026年リニューアル以降 (0067号〜) の記事は、`master`にマージした日がそのまま公開日として記事に表示されます (ビルド時に`_plugins/published_on.rb`がgitの履歴から自動取得します)。編集者が`created_on`を書き換える必要はありません。書き手が`created_on`を書いてきても、0067号以降は公開日に使われないので、そのままで構いません。

公開日は記事ページの「掲載」の日付、トップの新しい順、地域Ruby会議レポートの番号 (公開日順の自動採番) に使われます。0066号までの記事の公開日は`created_on`です。

## `authors:`と`guests:`を確認する

フロントマターの`authors:` (対談・インタビュー記事の語り手がいれば`guests:`も) が正しく書かれていることを確認します。記載が不足していれば著者に追記を依頼してください ([doc/writing_process.md](./writing_process.md)の「書式」を案内してください)。

- 記載できる項目は `name`・`github`・`role`・`profile` の 4 つです。
- 聞き手・訳・撮影などの役割がある場合は、`role:` を付けて `authors:` に含められます (どこまで載せるかは書き手の判断に委ねて構いません)。
- 編集後記や寄せ書きなど多数がひとことずつ書く記事は、`るびま編集部` (`github: rubima`) などの団体名義でまとめます。
- `profile:` の中に脚注の参照 (`[^1]` 等) が含まれていないこと、手元でビルドして記事ページの「書いた人」欄に名前・顔・紹介文が意図どおり表示されることを確認します。
- ヘッダの形式はプルリクエストの CI (`script/checker.rb`) でも検査されます。

## るびまlintをかける

原稿がるびまの[編集方針](https://github.com/rubima/magazine.rubyist.net/blob/master/doc/editing_policy.md)に従っているか、基本的な確認やオートコレクトをすることができます。新しい記事について、下記のように懸念のある項目を指摘してもらったり、

```
$ ./editing_tools/rubima-lint.rb articles/1234/_posts/2026-04-15-1234-NewArticle.md
```

下記のように自動的に修正可能な項目を修正しもらったりできます。

```
$ ./editing_tools/rubima-lint.rb -a articles/1234/_posts/2026-04-15-1234-NewArticle.md
```

## 原稿を編集しながら新しい記事を閲覧する

上記の作業をしたディレクトリで下記のコマンドを実行することで、上記で得られたURLから記事を閲覧できます。コマンドはCtrl-Cなどで停止します。

```
$ bundle install
$ bundle exec jekyll serve -I --future
```

## プルリクエストのプレビューを確認する
るびまのGitHub組織にはCloudflare Workers and PagesというGitHub Appsがインストールされていて、適宜プレビューを生成してくれます。プレビューの生成状況やURLについてはプルリクエストに追加されるコメントを参照してください。

プルリクエストに、「1 workflow awaiting approval」というコメントが表示されている場合には、GitHubによるマニュアル[Approving workflow runs from forks](https://docs.github.com/en/actions/how-tos/manage-workflow-runs/approve-runs-from-forks#approving-workflow-runs-on-a-pull-request-from-a-public-fork)に従って、特に、`/.github/workflows/`の内容に不明瞭な変更点が無いことを確かめた上で、「Approce workflows to run」ボタンをクリックします。

このGitHub Appで連携されているCloudflareのアカウントの詳細については、TODO

# リリース

個別の記事や新しい号数で公開する記事が公開可能になったらリリースします。下記の手順で `master` ブランチに merge/push された記事は、GitHub Actions が[ワークフロー](/.github/workflows/jekyll.yml)を実行することでビルド・デプロイされ、GitHub Pages として https://magazine.rubyist.net/ 以下に公開されます。

## 個別の記事としてリリースする場合 — 開巻と編集中（WIP）

1. 受け付けたリリース対象の記事の Pull Request を merge します
1. 新しい号の最初の記事を merge すると、GitHub Actions ([`.github/workflows/kaikan.yml`](/.github/workflows/kaikan.yml)) がその号の編集中（WIP）の表紙 (`wip: true` の `*-index.md`) を追加する Pull Request を自動で作成します (**開巻**)
   - この Pull Request を merge すると、対象号のページが「編集中」として公開され、以降その号のディレクトリに追加された記事は新しい順に自動で目次に並びます (号の表紙を手動で更新する必要はありません)
   - 編集中（WIP）の号の目次カードの紹介文は、各記事の `summary:` または本文冒頭から自動で表示されます ([紹介文のルール](./article_summaries.md))
   - 著者の顔アイコンは `authors:` の `github:` から自動で表示されるため、画像の事前取得は不要です
   - 記事を merge すると、GitHub Actions ([`.github/workflows/ogp.yml`](/.github/workflows/ogp.yml)) が差分のある OGP 画像だけを自動生成してコミット・反映します（編集部の作業は不要です。反映までの間も自動で `default.jpg` にフォールバックするためリンク切れにはなりません）
1. 下記の「リリース時に新しい記事のURLを確認する」手順で対象の記事の URL を取得して表示内容を確認します

## 新しい号数としてリリースする場合 — 刊行（Ship）

### 記事のリリース

1. リリース対象の記事のうち個別の記事としてリリースされていないものの Pull Request を merge します
1. 下記の「リリース時に新しい記事のURLを確認する」手順で対象の記事の URL を取得して表示内容を確認します

### 刊行用 Draft PR の作成と仕上げ

刊行の 1〜2 週間前に Draft PR を立てて、PR 上で巻頭言・編集後記・紹介文を持ち寄る運用にも対応しています。

1. GitHub Actions ([`.github/workflows/ship.yml`](/.github/workflows/ship.yml)) の `workflow_dispatch`（Actions タブ → `ship (prepare volume release)` → `Run workflow`）で号数（例: `0066`）と発行日（空欄なら当日）を指定して実行します
   - 対象号の表紙（`*-index.md`）から `wip: true` を外して発行日のファイル名・`short_title` へ更新し、`articles_in_volume` の初期値（並び順と仮の `comment`）を自動生成した Draft PR が作成されます
   - 巻頭言 (`*-<号数>-ForeWord.md`) と編集後記 (`*-<号数>-EditorsNote.md`) は未作成の場合のみ雛形が生成されます
   - 手元で同じ処理を実行したい場合は `ruby tools/ship.rb <号数> [発行日]` を実行します
   - 刊行前に新しい記事が追加された場合は、同じ号数で再実行すると、手書き済みの巻頭言・編集後記・`comment`・並び順・表紙本文などを壊さずに新記事だけを追記できます（再実行すると Pull Request 本文のチェックボックスのチェックはリセットされます）
   - 自動作成された直後の Draft Pull Request では GitHub の仕様上 CI が自動起動しません。ブランチに編集コミットを push するとチェックが走り出します
1. 自動作成された Draft PR のチェックリストに沿って中身を整えます
   - 巻頭言を準備・記載します
   - 表紙のフロントマター `articles_in_volume` の並び順と各記事の `comment`（初期値として `summary:` または本文冒頭の抜粋が入っています）を確認・調整します
     - 並び順の初期値は公開日の新しい順です。この順は号のページの目次（上にある記事ほど大きいカードで表示され、上位 2 本が大カードになります）だけでなく、トップページの「最新号」やバックナンバー一覧の記事の並びにも使われます。号の中で特に読んでほしい記事 (久しぶりの技術記事など) があれば、その行を上へ動かしてください (写真のスライドショーの順は変わりません)
     - 詳しい書式は下の「表紙の目次（`articles_in_volume`）の書き方」を、紹介文の優先順位・自動抜粋・文字数の目安は [doc/article_summaries.md](./article_summaries.md) を参照してください
   - 号の表紙写真を明示したい場合は、任意で `hero_image` (`/images/` からの相対パス。複数指定する場合は YAML の配列) を指定します
   - 編集後記 (`articles/<号数>/_posts/<発行日>-<号数>-EditorsNote.md`、`authors:` は `るびま編集部` / `github: rubima`) を記入します
   - 発行日（表紙ファイル名の日付・`short_title`）が月をまたいでズレていないか確認します（ズレていた場合は、新しい発行日を指定して `ship` ワークフローを再実行すると、手書き内容を保ったまま表紙・巻頭言・編集後記の日付が揃います）
1. Draft PR を Ready for review にして merge します
1. merge 後に GitHub Actions ([`.github/workflows/ogp.yml`](/.github/workflows/ogp.yml)) が巻頭言・編集後記・表紙の OGP 画像を自動で生成・反映します（編集部の作業は不要です）
1. 下記の「リリース時に新しい記事のURLを確認する」手順で表紙と編集後記の URL を取得して表示内容を確認します

#### 表紙の目次（`articles_in_volume`）の書き方

号の表紙のフロントマターに `articles_in_volume` の配列で目次を書きます（通常は `ship` が初期値を自動生成します）。

```yaml
articles_in_volume:
- id: /articles/0066/0066-ForeWord
  title: 巻頭言
  comment: るびま編集長 高橋征義からの 0066 号発行の挨拶です。
- id: /articles/first_step_ruby/FirstStepRuby
  comment: Ruby をはじめるにあたって必要な情報をご紹介します。本稿は Rubyist Magazine 常設記事です。
- id: /articles/0066/0066-NagaraRubyKaigi01Report
  comment: 2025 年 9 月に開催されたながら Ruby 会議 01 のレポートです。
- url: https://cosen.se/ruby-no-kai/RubyEventCheck
  title: RubyEventCheck
  comment: Ruby 関連、または Rubyist が興味を持ちそうなイベントをご紹介します。本稿は [日本 Ruby の会 公式 Wiki](https://cosen.se/ruby-no-kai/) にて常時更新されている同名ページへのリンクとなります。
- id: /articles/0066/0066-EditorsNote
  comment: 0066 号の刊行にあたって、編集部からのご挨拶をお届けします。
```

- **このリポジトリ内の記事**:
  - `id`（必須）: 記事の ID（原稿ファイルパスから日付部分を除いたもの）
  - `title`（任意）: 目次に表示するタイトル。省略時は記事フロントマターの `title` を使用
  - `comment`（任意）: 目次カード・トップ・シリーズ・OGP に表示する紹介文
- **外部サイトへのリンク**:
  - `url`（必須）・`title`（必須）・`comment`（任意）を指定します
- **行き先の無いお知らせ**（連載の休載など）:
  - `id` も `url` も書かず、`title`（必須）と `comment` だけを指定します（リンク無しのカードとして表示されます）
- **著者（`authors`）**: 各記事のフロントマターの `authors:` から自動取得するため、目次に `authors` は書きません
- **難易度**: 0066 号から廃止しました。新しい号の `comment` に `(難易度：低)` 等は書きません（過去号に付いているものは表示時に外して日付の隣に出します）
- **`comment` 内のリンク**: 外部リンク `[表示名](https://...)` に加え、過去記事へのリンク `[表示名]({{base}}{% post_url articles/号数/日付-記事名 %})` も使えます（号の表紙ではクリックできるリンクとして表示し、トップ・シリーズ・OGP では表示文字だけを取り込みます）
- 紹介文の優先順位・自動抜粋・編集後記の扱い・文字数や行数上限の詳細は [doc/article_summaries.md](./article_summaries.md) を参照してください（テンプレートの実装仕様は [`_includes/index_toc.md`](../_includes/index_toc.md?plain=1) 冒頭にあります）

### リリース時に新しい記事のURLを確認する

リリース対象の記事の Pull Request を merge して GitHub Actions によるページのビルトとデプロイが終わると、下記の手順でリリース対象の記事の URL を確認できます。

1. [`master`ブランチへの push をきっかけとして実行されたワークフローの一覧](https://github.com/rubima/magazine.rubyist.net/actions?query=branch%3Amaster+event%3Apush)から記事を公開した Pull Request に対応したものを見つける
1. 対象の「Merge pull request …」という表題をクリックする
1. 「build」ジョブと「deploy」ジョブのうち「build」をクリックする
1. 「Show new pages since previous deploy」ステップをクリックする

この手順で、下記のような情報が表示されます。表示された URL をクリックすることでデプロイされた記事を閲覧することもできます。

```
Show new pages since previous deploy
1 ▸ Run bundle exec ruby script/show_new_pages.rb
6 New pages:
7 https://magazine.rubyist.net/articles/ ...
```

このワークフローの現状の詳細は[`/.github/workflows/jekyll.yml`](/.github/workflows/jekyll.yml)で、実行されるスクリプトは[`script/show_new_pages.rb`](/script/show_new_pages.rb)で確認できます。

## リリース後の広報
新しい記事や新しい号数をリリースしたら、読者に知らせます。

- 編集者自身のSNSアカウントなどでアナウンスしたり、
- 日本Rubyの会のDiscordサーバーの`PROJECTS`カテゴリの`#rubima`チャンネルなどで依頼して、[@rubynokai](https://x.com/rubynokai)からアナウンスしてもらったり、

しましょう。
