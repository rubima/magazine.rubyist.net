# るびまを手元で動かす

`.ruby-version`に記載されたRubyのバージョンが必要です。

```
$ git clone git@github.com:rubima/magazine.rubyist.net.git
$ cd magazine.rubyist.net
$ bundle install
$ bundle exec jekyll serve -I --future
```

http://127.0.0.1:4000/ にローカル開発サーバーが起動し、Markdownから生成されたHTMLページを確認できます。

# るびまに記事を追加する

- 記事は、`articles/号数/_posts/yyyy-mm-dd-号数-記事名.md`として作成してください。
- 画像ファイルなどは`images/号数-記事名`以下に配置してください。
- ファイル名にある`yyyymmdd`の部分は、号数のリリース予定日です。これはるびま編集部が決めます。
- 記事名は、以下の要領で命名してください。
  - 表紙は`index`
  - 巻頭言は`ForeWord`
  - 編集後記は`EditorsNote`
  - 地域Ruby会議レポートは`hogehogeRubyKaigiXXReport`
  - その他の記事は適当な英語名で
- 記事を https://github.com/rubima/magazine.rubyist.net の `master` ブランチに対してPull Requestで出してください。
- 記事はMarkdownで書きます。後述する書式とローカル環境の構築の方法を参照して、ご自身の環境でレイアウトなどを確認されてからPull Requestを出していただけると助かります。

## 書式

記事はMarkdownで記します。具体的には、[kramdown](https://kramdown.gettalong.org/)を使っています。詳細な文法は[kramdownのSyntaxページ](https://kramdown.gettalong.org/syntax.html)を参照してください。

書き方について、いくつか注意点があります。

- 記事の先頭には以下のテンプレートを記してください。

```
---
layout: post
title: タイトル名
short_title: 短いタイトル名
tags: 後述
post_author: 書いた人（_data/authors.yml のキー。GitHub ユーザー名）
---
{% include base.html %}
```

- `post_author`については、下記の「著者台帳に自分を登録する」を参照してください。
- tagsについては、`号数`の他に種別を記してください。
  - 種別は、記事名と同じですが、地域Ruby会議の場合は`regionalRubyKaigi`も指定してください。
  - このtagで指定した内容に応じてバックナンバーの記事一覧を生成しています。このため、大文字小文字も厳密に区別します。
  - tagsの値は`"`で囲んでください（例: `tags: "0067 Book"`、号数だけなら`tags: "0067"`）。
    - `tags: 0067`のように号数だけを囲まずに書くと、YAMLが8進数の数字として読んでしまい、tagsが空になります。
- 公開日は書かなくて構いません。0067号からは、記事が本家の`master`にマージされた日がそのまま公開日になります (ビルド時にgitの履歴から引きます)。
  - 0066号までの記事の公開日は`created_on`に書いてあります。0067号以降の記事に`created_on`を書いても、公開日には使われません。
  - ファイル名の日付は書き始めた日やイベントの日で構いません。URLに入るので後から変えないでください。ただし、未来の日付にすると記事が公開されません。
- ヘッダの書き方はプルリクエストのCI（`script/checker.rb`）が検査します。号数を含むファイル名、`tags`の号数、`post_author`が台帳にあるか、0066号までは`created_on`の形を見ています。
- 地域Ruby会議レポートのタイトル形式は`RegionalRubyKaigi レポート (NUM) 〜〜`としてください。`(NUM)`はプレースホルダで、ビルド時に公開日の順で自動採番されます。
  - 複数の地域Ruby会議レポートが並行して進行している場合に、番号が重複したり飛んだりするのを防ぐためのものです。
- 過去記事へのリンクは`{{base}}{% post_url articles/号数/日付-記事名 %}`をURLとして指定してください。
  - リンクテキストに参照先の記事タイトルを使う場合は、`{% post_title articles/号数/日付-記事名 %}`を使うと、参照先の記事タイトルの変更に自動追従します。地域Ruby会議レポートの番号のように、ビルド時に変わる可能性のあるタイトルを参照するときに有用です。
- 画像へのリンクは`{{base}}{{site.baseurl}}/images/号数-記事名/ファイル名`をURLとして指定してください。
- 見出し（HTMLでいうと`H1`や`H2`など、Makrdownでいうと`#`や`##`など）は、第一レベル（HTMLでいうと`H1`タグ、Markdownでは`#`）は使わず、第二レベル（HTMLでいうと`H2`タグ以降、Markdownでは`##`以降）を使ってください。
  - 上記のヘッダに書いた`title`を第一レベルの見出しにしているためです。
- URLだけを記述しても自動リンクにはならないので、`<URL>`のようにURLを`<`と`>`で挟むようにしてください。
- 著者紹介は`_data/authors.yml`の`bio`に書いてください（後述）。記事ページの「書いた人」欄に表示されます。本文末尾に`著者について`の見出しを作る必要はなくなりました（作っても構いません）。
- GitHubのリンクを乗せる場合は`master`ではなく、該当バージョンへのリンクにするようにしてください。
  - `master`へのリンクは将来的に変更される可能性があるためです。
- 適宜、るびまlintをかけて、原稿が[るびまの編集方針](https://github.com/rubima/magazine.rubyist.net/blob/master/doc/editing_policy.md)に従っているか確認してみてください。指摘事項の表示には`./editing_tools/rubima-lint.rb articles/号数/_posts/yyyy-mm-dd-号数-記事名.md`というコマンドラインを、自動的に修正する場合には`-a`オプションを追加して`./editing_tools/rubima-lint.rb -a articles/号数/_posts/yyyy-mm-dd-号数-記事名.md`というコマンドラインを、実行してください。

## 著者台帳に自分を登録する

記事ページやトップページの「書いた人」欄（名前・顔・一言プロフィール）は、記事の`post_author`をキーにして`_data/authors.yml`（著者台帳）を引いて表示します。はじめて記事を書く方は、記事と同じPull Requestで台帳に自分の行を足してください。

```yaml
"upinetree":
  name: upinetree         # 記事一覧に出す名前。IDでも本名でも、載せたい方を書いてください。省略するとキーを表示します（任意）
  fullname: 松本拓也      # 記事の著者欄に「松本拓也 @upinetree」と併記する本名。載せたい方だけ書いてください（任意）
  github: upinetree       # GitHubユーザー名。顔はGitHubのアバターを使います
  x: upinetree            # X（旧Twitter）のユーザー名。GitHubに顔が無い場合はこちらの顔を使います（任意）
  bio: 新潟県長岡市出身のプログラマ。……   # 一言プロフィール。記事ページの「書いた人」欄に出ます（任意）
```

- キーは1人1つで、英数字のものにします。GitHubユーザー名を使い、GitHubを使っていない方はXのユーザー名を使ってください。
- `post_author`には台帳のキーだけを書きます。肩書き・`(@handle)`・「さん」は付けません。
- 連名の場合は`, `（カンマ）区切りで、一人ずつキーを書きます（例: `post_author: nobu09, mugitti9, nissyi-gh`）。
- 記事一覧に載せる名前は`name`で選べます。ID・本名・通り名のどれでも構いません（例: `name: chobishiba`、`name: 松本拓也`）。省略するとキー（ID）を載せます。
- 著者名に敬称は付きません。
- 顔を出したくない場合は`github`と`x`を書かないでください。名前の頭文字が表示されます。
- 顔の画像は編集部が`images/authors/`に用意します。執筆者が画像を用意する必要はありません。自前の画像を使いたい場合は`images/authors/`に置いて`icon: /images/authors/ファイル名`を書いてください。
