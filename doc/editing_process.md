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

0067号からの記事は、`master`にマージした日がそのまま公開日になります (ビルド時に`_plugins/published_on.rb`がgitの履歴から引きます)。編集者が`created_on`を書き換える必要はありません。書き手が`created_on`を書いてきても、0067号以降は公開日に使われないので、そのままで構いません。

公開日は記事ページの「掲載」の日付、トップの新しい順、地域Ruby会議レポートの番号 (公開日順の自動採番) に使われます。0066号までの記事の公開日は`created_on`です。

## `post_author`と著者台帳を確認する

フロントマターの`post_author`に書かれた名前 (連名なら一人ずつ) が`_data/authors.yml`にあることを確認します。無ければ著者に追記を依頼します (はじめて書く方は必ずここで引っかかります。[doc/writing_process.md](./writing_process.md)の「著者台帳に自分を登録する」を案内してください)。手元でビルドして記事ページの「書いた人」欄に名前と顔が出ていれば OK です。台帳に無い名前は`bundle exec jekyll build`が警告を出します。

## トップで推したい記事を選ぶ (任意)

トップページの「最新号」の記事一覧は、巻頭言・First Step Ruby・編集後記を除いた新しい順です。号の中で特に読んでほしい記事 (久しぶりの技術記事など) があれば、その記事のフロントマターに`pickup: true`を一行足すと、一覧の先頭に上がります (写真のスライドショーの順は変わりません)。何も書かなければ新しい順のままです。複数の記事に付けた場合は、付けた記事どうしが新しい順で先頭に並びます。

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

# リリース

個別の記事や新しい号数で公開する記事が公開可能になったらリリースします。下記の手順で `master` ブランチに merge/push された記事は、GitHub Actions が[ワークフロー](/.github/workflows/jekyll.yml)を実行することでビルド・デプロイされ、GitHub Pages として https://magazine.rubyist.net/ 以下に公開されます。

## 個別の記事としてリリースする場合

1. 受け付けたリリース対象の記事の Pull Request を merge します
1. 新しい著者がいれば `ruby tools/fetch_avatars.rb` で顔の画像を `images/authors/` に焼いてコミットします (焼く前でも GitHub のアバターは直リンクで表示されます)
1. 下記の「リリース時に新しい記事のURLを確認する」手順で対象の記事の URL を取得して表示内容を確認します

## 新しい号数としてリリースする場合
### 表紙と編集後記の準備

1. 編集に参加した人から編集後記を集めておきます

TODO: 編集後記を集める方法を考える。Git に慣れている人が多ければ早めに新規号数用のブランチと Pull Request を作っておいて、記事の公開後に `master` ブランチから merge しなおすのが良いかもしれない。

### 記事のリリース

1. リリース対象の記事のうち個別の記事としてリリースされていないものの Pull Request を merge します
1. 下記の「リリース時に新しい記事のURLを確認する」手順で対象の記事の URL を取得して表示内容を確認します

### 表紙と編集後記のリリース

1. 上記の記事の公開作業を反映した最新の `master` ブランチから号数に対応したブランチ (0066 号なら `0066`) を作成します。ブランチ内で:
1. 表紙の原稿を作成します
   1. `articles/<号数>/_posts/<発行日のyyyy>-<mm>-<dd>-index.md` というファイル名のファイルを作ります。前の号からコピーしてもよいでしょう
   1. フロントマターの `tags` キーを `<号数> index` とします。`index` タグはサイドバーの各号目次の表示を抑制します
   1. フロントマターの `articles_in_volume` キー内に今号に含める記事を列挙します
      - `id` として、上記の手順で推定した記事のパス (`/articles/…`) を記入します
      - それぞれの記事に必要な情報については、[`_includes/index_toc.md` ファイル](../_includes/index_toc.md?plain=1)の冒頭を参照してください
   1. 目次を表示したい場所に、`{% include index_toc.md %}` という行を挿入します
   1. 目次以外の内容を記入します
1. 編集後記を作成します
1. 「0066号の表紙・編集後記」として Pull Request を作成します
1. Pull Request を merge します
1. 下記の「リリース時に新しい記事のURLを確認する」手順で表紙と編集後記の URL を取得して表示内容を確認します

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
