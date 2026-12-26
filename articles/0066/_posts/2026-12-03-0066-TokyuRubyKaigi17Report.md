---
layout: post
title: RegionalRubyKaigi レポート (NUM) TokyuRuby 会議 17 レポート
short_title: RegionalRubyKaigi レポート (NUM) TokyuRuby 会議 17 レポート
tags: 0066 tqrk regionalRubyKaigi
post_author: garammasala29
created_on: 2026-12-03
---
{% include base.html %}

## はじめに

TokyuRuby 会議 17 は東京での Regional RubyKaigi として、2026 年 11 月 29 日に開催されました。<br>
本記事はその様子をレポートしたものです。登壇者のお名前の表記は connpass のイベントページに従っています。

## 開催概要

### 開催日

2026 年 11 月 29 日 (日曜日) 14:00 - 19:30

### 開催場所

株式会社アンドパッド様 (ANDPAD STADIUM)

### 主催

Tokyu.rb

### 参加者数

およそ 50 名

### 公式ページ

[TokyuRuby 会議 17](https://tokyurubykaigi.github.io/tokyu17/)

### 公式タグ ・ X (旧 Twitter)

\#tqrk17

## TokyuRuby 会議とは

TokyuRuby 会議は Ruby に興味のあるエンジニアが集う Tokyu.rb が主催する LT 大会です。<br>
第一回からの特徴として、

* 「食べ物・お酒を持ち寄る」
* 「その場で抽選を行い参加者から LT 発表者を選出する」
* 「基調講演は当日の投票で選ぶ」

などがあります。<br>
今回は 17 本の LT と 3 本の抽選 LT が行われ、最後に投票で選ばれた飯王・酒王・ LT 王のみなさんによる基調講演がありました。

## 開会式

実行委員長のなおさんの挨拶で TokyuRuby 会議 17 が開会しました。

<img src="{{base}}{{site.baseurl}}/images/0066-TokyuRubyKaigi17Report/opening.webp" alt="開会の様子" width="500" height="281" style="height: auto;" loading="lazy">

実行委員長挨拶のあと、スポンサーのみなさんによるスポンサートークが行われました。

* **株式会社アンドパッド 様**<br>
  素晴らしい会場を提供してくださいました
* **イタンジ株式会社 様**<br>
  不動産業界の業務を Ruby で支える取り組みを紹介してくださいました
* **株式会社 mov 様**<br>
  恒例の漫才こそ見られませんでしたが、検索機能の実装事例を紹介してくださいました
* **株式会社リブセンス 転職ドラフト 様**<br>
  美味しいビールの提供とともに乾杯の音頭をとってくださいました

<img src="{{base}}{{site.baseurl}}/images/0066-TokyuRubyKaigi17Report/andpad_sign.webp" alt="会場入口の TokyuRuby 会議 17 の案内看板" width="250" height="333" style="height: auto;" loading="lazy">
<img src="{{base}}{{site.baseurl}}/images/0066-TokyuRubyKaigi17Report/kanpai.webp" alt="会場のみんなで乾杯する様子" width="450" height="338" style="height: auto;" loading="lazy">

## LT の様子

### この Rails コードを書いた時の筆者の気持ちを答えよ AI 編

* 発表者：igaiga さん

トップバッターは igaiga さん。<br>
AI に書かせた Rails のコードをレビューする中で気づいた、サービスクラスを作りすぎる傾向や jbuilder を採用する際のトレードオフなど、AI の出力に人間がどうフィードバックするかを話してくださいました。<br>
初めてのトップバッターだったそうですが、さすがの安定感で、会の幕開けにふさわしい発表でした。

<img src="{{base}}{{site.baseurl}}/images/0066-TokyuRubyKaigi17Report/igaiga.webp" alt="発表する igaiga さん" width="500" height="281" style="height: auto;" loading="lazy">

### 戻るボタンで閉じる設定 1 行のモーダルダイアログ

* 発表者：tkawa さん
* 資料：[スライド](https://docs.google.com/presentation/d/117SXg1ac_efGxz0E4hfZH1bz-WeBtwmX/edit?usp=sharing)

X の投稿画面のように、開くと URL が変わり、ブラウザの戻るボタンで閉じられるモーダルを Rails で作る方法の紹介です。<br>
Turbo Frame を使う従来の方法では難しかった点を、宣言的なリンクの設定で解決するアプローチで、別タブで普通のページとしても開けるのが利点とのことでした。<br>
「モーダルの細かい便利なところに気づけた」という感想も寄せられていました。

<img src="{{base}}{{site.baseurl}}/images/0066-TokyuRubyKaigi17Report/tkawa.webp" alt="発表する tkawa さん" width="500" height="282" style="height: auto;" loading="lazy">

### 情報収集の 10 年をふりかえる

* 発表者：Shu Oogawara さん
* 資料：[スライド](https://speakerdeck.com/expajp/looking-back-on-my-decade-of-information-gathering)

Twitter のリストや RSS リーダーなど、10 年間の情報収集のやり方の変遷を振り返り、AI で RSS の記事を絞り込んで Slack に流す自作アプリ「RabbitYard」をご紹介いただきました。<br>
脆弱性情報の収集に苦労している参加者からは、選択肢の一つとしてありがたいという声もありました。

<img src="{{base}}{{site.baseurl}}/images/0066-TokyuRubyKaigi17Report/expajp.webp" alt="発表する Shu Oogawara さん" width="500" height="282" style="height: auto;" loading="lazy">

### OSS のプレゼンテーションツール「QuickPresenter」開発秘話

* 発表者：ko16 さん

Rust で作ったクロスプラットフォームのプレゼンテーションツール「QuickPresenter」の紹介です。<br>
アプリの中に WebSocket サーバーを持たせ、クラウドを通さずローカルネットワークだけで聴衆のリアクションを表示できる仕組みです。<br>
発表中は会場からのリアクションがリアルタイムにスクリーンへ流れ、「使ってみたい」という声が多く寄せられました。

<img src="{{base}}{{site.baseurl}}/images/0066-TokyuRubyKaigi17Report/ko16.webp" alt="発表する ko16 さん" width="500" height="281" style="height: auto;" loading="lazy">

### RubyConf Africa で基調講演をした話

* 発表者：おおくらまさふみ さん

ケニアで開かれた RubyConf Africa で、初心者向けの基調講演をした話です。<br>
現地での体験やサファリの写真が紹介され、ナイロビの街並みが二子玉川に似ている!? という話題で会場が盛り上がりました。

<img src="{{base}}{{site.baseurl}}/images/0066-TokyuRubyKaigi17Report/okuramasafumi.webp" alt="発表する おおくらまさふみ さん" width="500" height="282" style="height: auto;" loading="lazy">

### 長い式を食べさせて ruby 他 を落とす

* 発表者：鍋谷武典 さん

Ruby にとても長い式を食べさせて異常終了させる検証の発表です。<br>
括弧や足し算、べき乗を大量に連ねた式で、OS やパーサーによって落ち方やエラーメッセージが違う様子が紹介されました。<br>
物騒な言葉が並ぶスライドに、会場からは笑いが起きていました。<br>
発想の面白さに加えて、バグも見つかるのが素晴らしいという感想もありました。

<img src="{{base}}{{site.baseurl}}/images/0066-TokyuRubyKaigi17Report/nabeya.webp" alt="発表する 鍋谷武典 さん" width="500" height="281" style="height: auto;" loading="lazy">

### AI が難しいコードを提示してきたときどうする？

* 発表者：村上 佳久 さん
* 資料：[解説記事](https://qiita.com/muranet/items/d77c49067a436117f501)

AI が理解しづらいコードを出してくる原因を、読み手の知識不足、コードの複雑さ、前提情報の不足、AI の誤りの 4 つに分けて整理した発表です。<br>
対策として、メソッド名を尋ねる、小さなステップに分けさせる、といった質問の仕方を提案していました。<br>
AI あるあるなコードに悩んでいるのは自分だけじゃないと分かり、私自身も紹介された質問の仕方を試してみようと思いました。

<img src="{{base}}{{site.baseurl}}/images/0066-TokyuRubyKaigi17Report/murakami.webp" alt="発表する 村上 佳久 さん" width="500" height="281" style="height: auto;" loading="lazy">

### TokyuRubyKaigi がきっかけで PicoRuby を始めて、気づいたら人に喜んで貰えるソフトウェアが作れる様になってた

* 発表者：hamachang さん

昨年の TokyuRuby 会議をきっかけに PicoRuby を始め、C 言語もはんだ付けも未経験から、小さなデバイスで動くソフトウェア「[AREA512](https://github.com/engneer-hamachan/area512)」を作るまでの道のりの発表です。<br>
GitHub のスターや海外からのプルリクエストが集まるようになった経緯や、「心の中の kishima さん」に助けられた話に、会場は温かい空気に包まれました。<br>
投票アプリには「いい話」「エモい」という感想が並び、LT 王の投票では 1 票差の 2 位でした。

<img src="{{base}}{{site.baseurl}}/images/0066-TokyuRubyKaigi17Report/hamachang.webp" alt="発表する hamachang さん" width="500" height="281" style="height: auto;" loading="lazy">

### ruby.wasm tree shaking

* 発表者：ledsun さん
* 資料：[スライド](https://www.docswell.com/s/ledsun/KY8XPV-2026-11-29-164432)

ruby.wasm のアプリのバイナリサイズを、段階的な最適化で小さくしていく検証の発表です。<br>
不要な部分を少しずつ削っていく過程が紹介され、最終的には Brotli 圧縮の効果が大きかったとのことでした。

<img src="{{base}}{{site.baseurl}}/images/0066-TokyuRubyKaigi17Report/ledsun.webp" alt="発表する ledsun さん" width="500" height="281" style="height: auto;" loading="lazy">

### PicoRuby.wasm と Funicular で cfp-review-app をつくった話

* 発表者：makicamel さん
* 資料：[スライド](https://speakerdeck.com/makicamel/cfp-review-app)

カンファレンスのプロポーザルを読む負担を減らすため、Google スプレッドシートをデータソースにしたサーバーレスなレビューアプリを作った話です。<br>
PicoRuby.wasm と Funicular でフロントエンドを作り、1 タブを 1 テーブルとして扱う設計で、スプレッドシートをバックエンドにしたい人たちから共感の声が上がっていました。

<img src="{{base}}{{site.baseurl}}/images/0066-TokyuRubyKaigi17Report/makicamel.webp" alt="発表する makicamel さん" width="500" height="281" style="height: auto;" loading="lazy">

### 抽選 LT

発表者とスポンサー以外の参加者から抽選で 3 名が選ばれ、準備なしの 3 分間 LT を行いました。<br>
抽選には、kishima さんが PicoBC で作った抽選アプリが使われました。

<img src="{{base}}{{site.baseurl}}/images/0066-TokyuRubyKaigi17Report/lottery_app.webp" alt="kishima さんの抽選アプリ" width="500" height="282" style="height: auto;" loading="lazy">

**yuki3738 さん**<br>
当選した kaiba さんの代打として、海外の楽器サイトで自分の生まれ年のジャズベースを手に入れた話

<img src="{{base}}{{site.baseurl}}/images/0066-TokyuRubyKaigi17Report/lottery_1.webp" alt="kaiba さんの代打で発表する yuki3738 さん" width="500" height="281" style="height: auto;" loading="lazy">

**kawakubox さん**<br>
年末恒例のクエ鍋会の告知

<img src="{{base}}{{site.baseurl}}/images/0066-TokyuRubyKaigi17Report/lottery_2.webp" alt="クエ鍋会を告知する kawakubox さん" width="500" height="282" style="height: auto;" loading="lazy">

**gaku さん**<br>
New Relic のエラー通知から AI で修正までつなげる仕組みの紹介

<img src="{{base}}{{site.baseurl}}/images/0066-TokyuRubyKaigi17Report/lottery_3.webp" alt="発表する gaku さん" width="500" height="282" style="height: auto;" loading="lazy">

### 作戦名：ROMA 復興大作戦

* 発表者：satoryu さん
* 資料：[スライド](https://speakerdeck.com/satoryu/roma-revival)

Kaigi on Rails 2026 での a_matsuda さんのトークを受けて、長年休眠状態にあった Ruby 製の分散 Key-Value ストア「ROMA」の復興に挑んだ話です。<br>
TokyuRuby 会議 17 を「作戦決行日」と定める「イベント駆動開発」で、LT に応募した 2 時間後に最初のプルリクエストを出し、Claude Code を相棒に約 3 週間で 159 本のプルリクエストをマージ、今も復興に取り組み続けているそうです。

<img src="{{base}}{{site.baseurl}}/images/0066-TokyuRubyKaigi17Report/satoryu.webp" alt="発表する satoryu さん" width="500" height="281" style="height: auto;" loading="lazy">

### Roppongi.rb を支える技術

* 発表者：ryosk7 さん
* 資料：[スライド](https://speakerdeck.com/ryosk7/roppongi-rb-o-sasaeru-gijutsu)

再始動から 2 年半、毎月開催を続けている Roppongi.rb を支えているのは、技術ではなく参加者・会場・スポンサーといった人たちだったという話です。<br>
後半では、Raspberry Pi 5 とスマートフォンだけで、HDMI でつないだスライドとカメラ映像、音声を合成して YouTube Live に配信できる開発中のツール「Stephania」が紹介され、会場から驚きの声が上がっていました。<br>
コミュニティを立ち上げたばかりの参加者からは、続けていくモチベーションになったという感想も寄せられました。

<img src="{{base}}{{site.baseurl}}/images/0066-TokyuRubyKaigi17Report/ryosk7.webp" alt="発表する ryosk7 さん" width="500" height="281" style="height: auto;" loading="lazy">

### 秘密鍵のはなし

* 発表者：sylph01 さん

鍵屋の講習で学んだ知識をもとに、物理的な錠前の仕組みとセキュリティを解説した発表です。<br>
錠前はあくまで侵入を遅らせるためのもの、という考え方などが紹介されました。<br>
ここには書けない話も多く、会場は大いに盛り上がりました。

### 物理的 Ruby

* 発表者：kishima さん

「物理的 AI」をテーマに、PicoRuby をベースにしたマイコン向け OS と、センサーネットワークを組むための gem の紹介です。<br>
デモでは、両手に付けたセンサーを傾けたり振ったりするたびに、画面のキャラクターが動き、音の高さや音色が変わったりドラムが鳴ったりする様子が披露されました。<br>
センサーのデータがリアルタイムにグラフで流れる画面とあわせて、キャラクターのかわいさも話題になっていました。

<img src="{{base}}{{site.baseurl}}/images/0066-TokyuRubyKaigi17Report/kishima.webp" alt="発表する kishima さん" width="500" height="281" style="height: auto;" loading="lazy">

### おまえは今まで食ったタピオカの数をおぼえているのか?

* 発表者：yokomaru さん

タピオカドリンクのタピオカの数を数えるため、PicoRuby で電子工作に挑んだ発表です。<br>
光のセンサーでタピオカの通過を検知しようとするものの、タピオカの透明さや吸い込む速さに苦戦する様子に会場は大爆笑でした。<br>
「タピオカの数を数えたいという執念を感じた」という感想も寄せられていました。

<img src="{{base}}{{site.baseurl}}/images/0066-TokyuRubyKaigi17Report/yokomaru.webp" alt="発表する yokomaru さん" width="500" height="282" style="height: auto;" loading="lazy">

### AI と麻雀アプリを作ったら、Ruby の設計で悩んだ話

* 発表者：くにえだ さん

久しぶりの麻雀で役を忘れていたことをきっかけに、手牌から役を当てるクイズアプリを AI と作った話です。<br>
牌や役のデータを Ruby のクラスでどう表現するかに悩んだ過程が紹介されました。<br>
AI がコードを書いてくれる時代だからこそ、人がしっかり考えて設計することの大切さを改めて感じました。

<img src="{{base}}{{site.baseurl}}/images/0066-TokyuRubyKaigi17Report/kunieda.webp" alt="発表する くにえだ さん" width="500" height="281" style="height: auto;" loading="lazy">

### Machine Live on PicoRuby

* 発表者：Toshio Maki さん
* 資料：[技術解説の記事](https://qiita.com/Kirika/items/6d429d005a1bafa9f6bb)

LT の大トリは PicoRuby で動く音楽デバイスでのライブです。<br>
C++ のコンポーネントを使いつつ、操作はすべて Ruby で制御する仕組みで、ボタンで音を変えながら演奏する姿に、会場もノリノリでした。<br>
会場も参加するライブは銅鑼の音で締めくくられ、LT 王の投票でも 3 位に入りました。

<img src="{{base}}{{site.baseurl}}/images/0066-TokyuRubyKaigi17Report/kirika_k2.webp" alt="発表する Toshio Maki さん" width="500" height="281" style="height: auto;" loading="lazy">

## 料理・お酒の様子

食べ物と飲み物は持ち込み形式で、ビールはビールスポンサーの転職ドラフト様にご提供いただきました。

<img src="{{base}}{{site.baseurl}}/images/0066-TokyuRubyKaigi17Report/beer.webp" alt="転職ドラフト様のビール" width="500" height="375" style="height: auto;" loading="lazy">

今年も手作りの料理がたくさん並びました。

kaiba さんの島寿司は青唐がほのかに香る漬けで、早々に売り切れていました。<br>
ほかにも u1tnk さんのプルドポークとチーズケーキ (プルーンの手作りジャム付き)、shokola さんの大葉と甘辛鶏のおにぎり、youchan さんのひとくちキッシュなどが並びました。

お酒は ginkouno さんの超濃厚ヨーグルト酒や、もとひろさんの日本酒「メガネ専用」、expajp さんのプロセッコなどが持ち寄られました。<br>
a_matsuda さんの熟成日本酒の熱燗も人気でした。<br>
ノンアルコールビールやソフトドリンク、コーヒーなども用意されていました。

<img src="{{base}}{{site.baseurl}}/images/0066-TokyuRubyKaigi17Report/food_shimazushi.webp" alt="島寿司などの料理が並ぶテーブル" width="350" height="262" style="height: auto;" loading="lazy">
<img src="{{base}}{{site.baseurl}}/images/0066-TokyuRubyKaigi17Report/food_table.webp" alt="持ち寄りの料理が並ぶテーブル" width="350" height="262" style="height: auto;" loading="lazy">
<img src="{{base}}{{site.baseurl}}/images/0066-TokyuRubyKaigi17Report/food_line.webp" alt="料理を取り分ける参加者" width="350" height="262" style="height: auto;" loading="lazy">

<img src="{{base}}{{site.baseurl}}/images/0066-TokyuRubyKaigi17Report/app_pulledpork.webp" alt="u1tnk さんのプルドポーク" width="200" height="200" style="height: auto;" loading="lazy">
<img src="{{base}}{{site.baseurl}}/images/0066-TokyuRubyKaigi17Report/app_quiche.webp" alt="youchan さんのひとくちキッシュ" width="200" height="200" style="height: auto;" loading="lazy">
<img src="{{base}}{{site.baseurl}}/images/0066-TokyuRubyKaigi17Report/app_onigiri.webp" alt="shokola さんのおにぎり" width="200" height="200" style="height: auto;" loading="lazy">
<img src="{{base}}{{site.baseurl}}/images/0066-TokyuRubyKaigi17Report/app_yogurtsake.webp" alt="ginkouno さんの超濃厚ヨーグルト酒" width="200" height="200" style="height: auto;" loading="lazy">

<img src="{{base}}{{site.baseurl}}/images/0066-TokyuRubyKaigi17Report/app_rubyjam.webp" alt="kishima さんの手作り Ruby ジャムとクラッカー" width="200" height="200" style="height: auto;" loading="lazy">
<img src="{{base}}{{site.baseurl}}/images/0066-TokyuRubyKaigi17Report/app_carpaccio.webp" alt="gaku さんのサーモンのカルパッチョ" width="200" height="200" style="height: auto;" loading="lazy">
<img src="{{base}}{{site.baseurl}}/images/0066-TokyuRubyKaigi17Report/app_megane.webp" alt="もとひろさんの日本酒「メガネ専用」" width="200" height="200" style="height: auto;" loading="lazy">
<img src="{{base}}{{site.baseurl}}/images/0066-TokyuRubyKaigi17Report/app_prosecco.webp" alt="expajp さんのプロセッコ" width="200" height="200" style="height: auto;" loading="lazy">

## 投票アプリ

飯王・酒王・ LT 王の投票には、もとひろさんが中心となって開発した投票アプリが使われました。<br>
GitHub アカウントでログインし、持ち寄った料理やお酒を写真と説明付きで登録できます。<br>
今年はマイページでのエントリー確認や、投票の取り消しといった機能が追加されました。

イベントの最中には、u1tnk さん・もとひろさんがその場でアプリを改修し、エントリーした内容や写真をあとから編集できる機能などを追加してくれました。<br>
イベントを楽しみながら、その場でアプリがどんどん良くなっていく様子は、さすがの一言でした！

<img src="{{base}}{{site.baseurl}}/images/0066-TokyuRubyKaigi17Report/app_top.webp" alt="投票アプリのトップ画面" width="200" height="433" style="height: auto;" loading="lazy">
<img src="{{base}}{{site.baseurl}}/images/0066-TokyuRubyKaigi17Report/app_entry.webp" alt="投票アプリの酒王の登録画面" width="200" height="433" style="height: auto;" loading="lazy">
<img src="{{base}}{{site.baseurl}}/images/0066-TokyuRubyKaigi17Report/app_result.webp" alt="投票アプリの飯王の結果画面" width="200" height="433" style="height: auto;" loading="lazy">

## 飯王・酒王・ LT 王決定

今回も飯王・酒王・ LT 王が参加者の投票によって決定しました。<br>
王に選ばれたみなさんには、アクリルブロックの賞品と、時間制限なしで話せる基調講演の枠が贈られました。<br>
結果発表は、実行委員長のなおさんと司会の小川さんが行いました。

<img src="{{base}}{{site.baseurl}}/images/0066-TokyuRubyKaigi17Report/kings.webp" alt="LT 王を発表する司会の小川さんと実行委員長のなおさん" width="500" height="282" style="height: auto;" loading="lazy">

### 飯王

単品飯王は kaiba さんの島寿司です。<br>
抽選 LT に当たっても代打を立てて飯王での登壇に備えるほどの気合いの入りようでした。<br>
基調講演では、ホルモンや静岡おでん、そして今回の島寿司のための寿司修行まで、飯王を目指して挑戦を重ねてきた日々を振り返り、ついに悲願を達成した喜びを語ってくれました。

<img src="{{base}}{{site.baseurl}}/images/0066-TokyuRubyKaigi17Report/king_kaiba.webp" alt="賞品を受け取った kaiba さん" width="500" height="375" style="height: auto;" loading="lazy">

合算飯王はプルドポークとチーズケーキを持ってきてくれた u1tnk さんです。<br>
ここ 2 年は続けて 2 位だったそうで、念願の受賞となりました。<br>
基調講演で語られたのは、今回のプルドポークができるまでの試作の話です。<br>
レシピ通りにいかない肉や鍋の大きさとの格闘を聞いて、あのとろとろの仕上がりの裏側が見えました。

<img src="{{base}}{{site.baseurl}}/images/0066-TokyuRubyKaigi17Report/king_u1tnk.webp" alt="賞品を受け取った u1tnk さん" width="500" height="375" style="height: auto;" loading="lazy">

### 酒王

酒王は超濃厚ヨーグルト酒を持ってきてくれた ginkouno さんです。<br>
TokyuRuby 会議 15 でもヨーグルトのお酒で酒王に選ばれていて、2 年ぶりの受賞となりました。<br>
基調講演は一般参加の楽しさに始まり、お客さんの体格を見てご飯の量を決める定食屋や「奇跡のラーメン屋」など、おすすめのお店の紹介へと続きます。<br>
まるで寄席の持ちネタのような軽妙な語り口に、会場からは何度も笑いが起きていました。

<img src="{{base}}{{site.baseurl}}/images/0066-TokyuRubyKaigi17Report/king_ginkouno.webp" alt="賞品を受け取った ginkouno さん" width="500" height="380" style="height: auto;" loading="lazy">

### LT 王

LT 王は yokomaru さんです。<br>
基調講演では、開発中の街でしりとりをしながら散歩するサービスを紹介してくれました。<br>
写真や位置情報を扱うためのセキュリティの工夫も考えられていて、リリースが今から楽しみです。

<img src="{{base}}{{site.baseurl}}/images/0066-TokyuRubyKaigi17Report/king_yokomaru.webp" alt="賞品を受け取った yokomaru さん" width="500" height="375" style="height: auto;" loading="lazy">

受賞されたみなさん、本当におめでとうございます！

## TokyuRuby 会議スタッフメンバー

今回はなおさんが初めて実行委員長を務めました。

* 実行委員長：なお
* 司会：小川伸一郎
* 会計：タナカユウヤ
* アナウンス：関学
* 広報：濵口昌武
* グッズ制作：shokola
* しおり制作、会計・開発サポート：u1tnk
* 投票アプリ開発：もとひろ
* 抽選 LT：kishima
* るびま担当：garammasala29

## まとめ

料理やお酒をみんなで持ち寄って、その中から飯王や酒王まで決めてしまうのは、TokyuRuby 会議ならではの楽しさです。<br>
AI がなんでもやってくれる時代だからこそ、手間をかけた料理や、ものづくりを楽しむ LT の数々があたたかく感じられ、やはりコミュニティっていいなと思いました。

会場スポンサー：株式会社アンドパッド様<br>
ビールスポンサー：株式会社リブセンス 転職ドラフト様<br>
運営スポンサー：株式会社 mov 様、イタンジ株式会社様<br>
esa スポンサー：esa LLC 様

スポンサー各社様、ご支援ありがとうございました！

素晴らしい発表をしてくれた登壇者のみなさん、そして自慢の料理とお酒を持ち寄ってくださった参加者のみなさん、本当にありがとうございました！

## Tokyu.rb とは

Tokyu 沿線を軸に (沿線外の参加も大歓迎)、Rubyist を中心とした技術者がオフラインで集まるコミュニティです。<br>
食事やお酒を楽しみつつ、Ruby の話題で盛り上がったり、新しい仲間との出会いを楽しんだりしています。<br>
まずは [Facebook](https://www.facebook.com/groups/928069233888488/) グループからお気軽にご参加ください。

## 著者について

ガラムマサラ ([@garammasala29](https://x.com/garammasala29))<br>
TokyuRuby 会議 17 るびま担当。フィヨルドブートキャンプを経て、看護師から Web エンジニアにキャリアチェンジ。<br>
UI/UX に興味があり、今回は投票アプリのデザインも触りました。
