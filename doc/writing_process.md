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
- ファイル名にある`yyyy-mm-dd`の部分は、書き始めた日やイベントの日などで構いません。URLに含まれるため後から変えないでください。ただし、未来の日付にすると記事が公開されません。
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

```yaml
---
layout: post
title: タイトル名
tags: "0067 シリーズ名"
authors:
  - name: 書いた人の名前
    github: GitHubユーザー名
    profile: |
      一言プロフィール
---
{% include base.html %}
```

- `authors:`（および対談・インタビューの語り手を記す`guests:`）の書き方については、下記の「著者・登場する人を書く」を参照してください。
- `short_title:`は省略可能です（記載しても構いません）。
- tagsについては、`号数`の他に種別を記してください。
  - 種別は、記事名と同じですが、地域Ruby会議の場合は`regionalRubyKaigi`も指定してください。
  - このtagで指定した内容に応じてシリーズ別の記事一覧などを生成しています。このため、大文字小文字も厳密に区別します。
  - tagsの値は`"`で囲んでください（例: `tags: "0067 Book"`、号数だけなら`tags: "0067"`）。
    - `tags: 0067`のように号数だけを囲まずに書くと、YAMLが8進数の数字として読んでしまい、tagsが空になります。
- 公開日は書かなくて構いません。0067号からは、記事が本家の`master`にマージされた日がそのまま公開日になります (ビルド時にgitの履歴から引きます)。
  - 0066号までの記事の公開日は`created_on`に書いてあります。0067号以降の記事に`created_on`を書いても、公開日には使われません。
- 記事の説明文（検索・SNSや目次カードに表示）は号の目次や本文冒頭から自動で決まるため、通常はフロントマターに書く必要はありません（詳しくは[紹介文のルール](./article_summaries.md)を参照してください）。
- ヘッダの書き方はプルリクエストのCI（`script/checker.rb`）が検査します。号数を含むファイル名、`tags`の号数、`authors:`の形式（`x:`を書いていないことも含む）、0066号までは`created_on`の形を見ています。
- 地域Ruby会議レポートのタイトル形式は`RegionalRubyKaigi レポート (NUM) 〜〜`としてください。`(NUM)`はプレースホルダで、ビルド時に公開日の順で自動採番されます。
  - 複数の地域Ruby会議レポートが並行して進行している場合に、番号が重複したり飛んだりするのを防ぐためのものです。
- 過去記事へのリンクは`{{base}}{% post_url articles/号数/日付-記事名 %}`をURLとして指定してください。
  - リンクテキストに参照先の記事タイトルを使う場合は、`{% post_title articles/号数/日付-記事名 %}`を使うと、参照先の記事タイトルの変更に自動追従します。地域Ruby会議レポートの番号のように、ビルド時に変わる可能性のあるタイトルを参照するときに有用です。
- 画像へのリンクは`{{base}}{{site.baseurl}}/images/号数-記事名/ファイル名`をURLとして指定してください。
- 見出し（HTMLでいうと`H1`や`H2`など、Makrdownでいうと`#`や`##`など）は、第一レベル（HTMLでいうと`H1`タグ、Markdownでは`#`）は使わず、第二レベル（HTMLでいうと`H2`タグ以降、Markdownでは`##`以降）を使ってください。
  - 上記のヘッダに書いた`title`を第一レベルの見出しにしているためです。
- URLだけを記述しても自動リンクにはならないので、`<URL>`のようにURLを`<`と`>`で挟むようにしてください。
- 著者紹介はフロントマターの`authors:`の`profile:`に書いてください（後述）。記事ページの「書いた人」欄に表示されます。本文末尾に`著者について`の見出しを作る必要はなくなりました（作っても構いません）。
- GitHubのリンクを乗せる場合は`master`ではなく、該当バージョンへのリンクにするようにしてください。
  - `master`へのリンクは将来的に変更される可能性があるためです。
- 適宜、るびまlintをかけて、原稿が[るびまの編集方針](https://github.com/rubima/magazine.rubyist.net/blob/master/doc/editing_policy.md)に従っているか確認してみてください。指摘事項の表示には`./editing_tools/rubima-lint.rb articles/号数/_posts/yyyy-mm-dd-号数-記事名.md`というコマンドラインを、自動的に修正する場合には`-a`オプションを追加して`./editing_tools/rubima-lint.rb -a articles/号数/_posts/yyyy-mm-dd-号数-記事名.md`というコマンドラインを、実行してください。

## 著者・登場する人を書く

記事ページやトップページ、各号の目次の「書いた人」欄（名前・顔・プロフィール）は、記事のフロントマターの`authors:`（対談・インタビューの語り手は`guests:`）から表示します。別ファイルへの登録は不要で、記事ごとに完結します。

```yaml
authors:
  - name: 松本拓也        # この記事での名乗り。本名・ハンドル等、載せたい表記を敬称なしで書きます（必須）
    github: upinetree     # GitHubユーザー名。プロフィールへのリンクと顔アイコンに使います（任意）
    role: 訳              # 聞き手・訳・注釈・編集など役割がある場合のみ書きます（任意）
    profile: |            # この記事の時点の自己紹介。Markdownが使えます（任意）
      新潟県長岡市出身のプログラマ。……
```

- 記載できる項目は `name`・`github`・`role`・`profile` の 4 つです。
  - `x:`（X / 旧Twitter）や `url:`（個人サイト）の欄は設けません。載せたいアカウントやURLがあれば、`profile:`の中に通常のMarkdownリンクとして書いてください。
- 顔アイコンはGitHubのアバターを使用します。顔を出したくない場合やGitHubアカウントが無い場合は`github:`を省略してください（名前の頭文字が表示されます）。
- 連名の場合は配列で一人ずつ並べます。
- 団体名義の場合は`name:`のみを書きます（例: `- name: 〇〇 Ruby 会議 01 実行委員会`）。
- 著者名に敬称（「さん」等）は付けません。
- `profile:`の中には脚注の参照（`[^1]`など）を書かないでください。本文側の脚注定義と切り離されて正しく表示されなくなります。また、見出しや表・コードブロックも避けてください。
- 対談・インタビュー記事などで、書き手とは別に語り手を紹介したい場合は、聞き手を`authors:`（`role: 聞き手`）、語り手を`guests:`に同じ形式（`name`・`github`・`profile`）で書きます。

```yaml
authors:
  - name: 高橋征義
    github: takahashim
    role: 聞き手
guests:
  - name: まつもとゆきひろ
    github: matz
    profile: |
      プログラミング言語 Ruby の生みの親。
```
