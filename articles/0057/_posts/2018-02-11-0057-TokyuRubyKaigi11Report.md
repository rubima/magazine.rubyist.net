---
layout: post
title: RegionalRubyKaigi レポート (64) Tokyu Ruby 会議 11
short_title: RegionalRubyKaigi レポート (64) Tokyu Ruby 会議 11
created_on: 2018-02-11
tags: 0057 TokyuRubyKaigi11Report regionalRubyKaigi
authors:
  - name: 三浦 美咲樹
    github: yukaina
    x: yukaina
---
{% include base.html %}

## はじめに

TokyuRuby 会議 11 は、東京での RegionalRuby 会議として、2017 年 7 月 29 日に開催されました。<br />
本記事はその様子をレポートしたものです。<br />

## 開催概要

 開催日
:  2017-7-29  (土) 13:30 - 19:30

 開催場所
:  株式会社 VOYAGE GROUP 様 会議室

 主催
:  Tokyu.rb

 参加者
:  およそ 80 名

 公式ページ
:  [http://regional.rubykaigi.org/tokyu11](http://regional.rubykaigi.org/tokyu11)

 公式ハッシュタグ
:  [#tqrk11](https://twitter.com/search?q=%23tqrk11&src=hash)

----

## TokyuRuby 会議とは

TokyuRuby 会議は、Ruby に興味のあるエンジニアが集うTokyu.rb が主催する LT 大会です。<br />
第一回からの特徴として、<br />

* 「お酒・食べ物の持ち寄り」
* 「その場で参加者から抽選で LT 発表者を選出する」
* 「基調講演は当日の投票で LT 王を選ぶ」
* 「基調講演は当日の投票で持ち寄られた食べ物から飯王を選ぶ」


などがあります。<br />
今回 11 では初の試みとして、飯王を 2 つに分け、単品飯王、合算飯王が用意されました。

----

## LT 大会の様子

### 開場 ~ オープニング

| 五十嵐邦明 ( Tokyu.rb )| 進行と会場に関するご案内|
| ビールスポンサー　サントリー様| ザ・プレミアム・モルツの美味しさの秘密|
| キャンペーンのご説明|
| 会場スポンサー　VOYAGE GROUP様| 会場説明|
| @yucao24hours ( Tokyu.rb )| 投票アプリ説明|


#### 委員長の挨拶

いつもより緊張感のある雰囲気で始まった実行委員長の挨拶。<br />
まず、残念なお報らせ<br />
Tokyu.rb のメイン会場として利用させてもらっていた大和路さんが 2 月末に閉店となってしまいました。<br />
残念ではありますが、これまでお世話になってきたことなど感謝の気持ちでの黙祷！<br />
そして、悪い報らせからの朗報。<br />
Tokyu.rb の幹事 @ginkouno さんが、大和路の元店員さんがいらっしゃるお店を発見したということでした。<br />
場所は、閉店した大和路の上の階のお店！次回はこのお店で開催を検討とのことでした。<br />
ここからは、いつもの雰囲気になって、<br />
諸注意等と挨拶の後、終焉を告げるもの( 5 分間の銅鑼を使ったタイマー係)は、次の LT 登壇者、
という告知をして乾杯の挨拶でした！<br />

#### プレモルセミナー

毎回恒例になっている、TokyuRuby Kaigi でしか見られないプレモルセミナー！<br />
プレモルに使われる天然水と渋谷の水道水との利き水<br />
多数の立候補の中から、じゃんけんで５名が選出され利き水に挑戦！<br />
回答の方は、A ３人、B ２人に解答が分かれ<br />
それぞれの選択した理由についてインタビュー、自信満々で臭いでわかるという方もいらっしゃいました。<br />
正解は A の3人の方々が正解でした！<br />
![プレモルセミナー.jpg]({{base}}{{site.baseurl}}/images/0057-TokyuRubyKaigi11Report/premoru.jpg)

### LT

今回の TokyuRuby Kaigi では、いつもよりも欲張って 30 以上のLTがあったので３部構成で行いました。

#### ライトニングトーク第一部

| 登壇者| タイトル|
|---|---|
|  k0kubun | [The Architecture of Haml 5](https://speakerdeck.com/k0kubun/the-architecture-of-haml-5)|
| 川村 徹 (@tkawa)| [JSON-LDとRails](http://qiita.com/tkawa/items/8d8a509858aae03dba84)|
|  cesare | Rails の辛みを回避するための処方箋|
|  ujihisa |  Vim|
| 上杉隆史| Ruby On Railsを利用したサービスで特定のユーザ(〇〇〇万人)に何らかの告知をするための効率的な方法|
| Akira Nonaka| [Rubyで電話する、電話を受ける](https://speakerdeck.com/anonaka/rubydedian-hua-wokakeru)|
| さとうたつや| [Ruby on Rails on Azure](https://speakerdeck.com/satoryu/ruby-on-rails-on-azure)|
|  shigemk2 | 別にRubyistではないのだけれどノリと勢いでRubyのOSSに貢献した気持ち|
|  onk | RuboCop: Ragnarok|
|  mozamimy | SSH configuration meets Ruby &lt;3|
| 抽選LT抽選/休憩|


#### ライトニングトーク第二部

| 登壇者| タイトル|
|---|---|
| esaスポンサー esa LLC様| エ(ゴ)サ|
| Tシャツスポンサー spice life様| TMIX, STEERSスポンサートーク|
| 安田篤史| 本当にあった怖いコード2017夏|
|  mtsmfm | [Rails System Test on Docker](https://speakerdeck.com/mtsmfm/rails-system-test-on-docker)|
| Shinichi Nakagawa(野球の人/Retty.Inc)| [Rubyではじめる野球データ分析(なおPython) #tqrk11](https://speakerdeck.com/shinyorke/rubydehazimeruye-qiu-detafen-xi-naopython-number-tqrk11)|
|  koic | [アプリがパッチにまみれたら](https://www.slideshare.net/koic/application-patches?ref=http://koic.hatenablog.com/entry/tqrk11)|
|  2celeb | とあるソシャゲのbotを1年間作り続けた話|
| joker1007| Rubyistの皆さん、まだMacで消耗してるの？|
|  cnosuke | Ruby + gRPCは果たして実用に耐えうるのだろうか|
|  sue445 | パーフェクトrubicure|
| @chiastolite| Rubyistなら知っておきたい広島のこと|
| 今　佑介| [Railsアプリの長期運用のコツ 未使用コードを削除せよ](https://www.slideshare.net/kon_yu/rails-78364554)|
|  抽選 LT 1~ 3|


#### ライトニングトーク第三部

| 登壇者| タイトル|
|---|---|
| 小川 伸一郎| 技術顧問にならないほうがいい3つの理由|
| iTume| Rubyに出会って人生変わっちゃった話|
| 中島 滋| [RSpecで非同期関数をテストする](https://speakerdeck.com/ledsun/rspectofei-tong-qi-guan-shu-tesuto)|
| 樽家昌也| [東急Ruby会議向け「rubyの細かい話」](https://www.slideshare.net/tarui/rubyruby-78364916)|
|  yancya | [どう書く日記](https://www.slideshare.net/yancyajp/ss-78364793)|
| 秒速284km| はじめて勉強会を運営して学んだこと Rails Developers Meetup 編|
|  茂木勇	 |  マストドンでCircleCI2.0を導入したらテスト時間が半分になったよー|
|  サキ | RSpec でメールサンプルの管理|
| 小芝 敏明| Ruby、Mastodon、そしてPawoo|
| 基調講演[単品飯王]|
| 基調講演[合算飯王]|
| 基調講演[LT王]|


----

### 抽選  LT

毎回恒例の抽選LTでは、いろいろな抽選方法が行われてきました。
そして、今回は @kishima さんから、ユニティちゃんによる抽選が行われました。
![抽選LT.jpg]({{base}}{{site.baseurl}}/images/0057-TokyuRubyKaigi11Report/tyusenlt.jpg)

### 投票結果

----

#### 飯王

![elt合算飯王.png]({{base}}{{site.baseurl}}/images/0057-TokyuRubyKaigi11Report/elt.png)
接戦の様子がうかがえる、途中経過。

##### 単品飯王

@arimo さんが念願の飯王に。<br />
これまでの TokyuRuby Kaigi でも、すてきな食べ物を提供していただいていましたが、<br />
おめでとうございます！

基調講演では、低温調理で、パンから作ったパン粉を使ったヒレカツについて、<br />
低温調理とはいえ、66 度以上のところに手を突っ込んで圧を感じながら調理したとのお話をしていただき、会場をザワつかせました。<br />

@arimo さんの喜びのツイートと飯王の料理はこちらをご覧ください<br />
[https://twitter.com/arimo/status/891231836411535362](https://twitter.com/arimo/status/891231836411535362)<br />
また、ブログはこちら。
[TokyuRubyKaigi11で手と時間を犠牲にして飯王になった #tqrk11](http://arimo.hatenablog.com/entry/tqrk11)

##### 合算飯王

初代「合算飯王」には、これまで5回もの飯王をとっている永世飯王@2celebさん。
とあるバーに差し入れとして持って行ったら、バーのお客さんに提供されてしまうほど美味しい「
牛肉のリエット」、<br />
3 時間ほど時間のかかるフランス東部地方の料理「ベッコフ」<br />
お菓子は未経験とのことですが票を獲得していた「クレームドブリュレ」などの料理を提供していただき、<br />
安定した票をあつめて、合算で最多得票を獲得となりました！<br />

基調講演では、今回の料理を選んだ経緯や思いについて、<br />
TokyuRuby Kaigi に来てくれる、いろんな人に食べてもらいたいという思いや、<br />
次回からは、「肉を増やしたい」といったことを話していただきました。

#### LT 王

今回の TokyuRuby Kaigi 11 では、受付スタッフとしても参加していた安田篤史さんが、
投票アプリに登録を忘れてしまうというハプニングも乗り越え、
2017 年夏にふさわしい怪談で、最多得票数を獲得して LT 王となりました。
![LT王.jpg]({{base}}{{site.baseurl}}/images/0057-TokyuRubyKaigi11Report/LT.jpg)

----

## おまけ:: TokyuRuby 会議を支える○○

### 飯

TokyuRuby 会議では恒例の飯 (お持ち寄り料理) も、これまで以上にたくさんお持ち寄りいただきました。

![夏休み00.jpg]({{base}}{{site.baseurl}}/images/0057-TokyuRubyKaigi11Report/00.jpg)
![開始早々飯テーブル01.jpg]({{base}}{{site.baseurl}}/images/0057-TokyuRubyKaigi11Report/01.jpg)

#### 飯王

飯王とは、TokyuRuby 会議 03 からはじまった、お持ち寄り料理に参加者が投票を行い、一番票を集めた参加者に贈られる TokyuRuby 会議の称号です！<br />
今回から、集計のルールを変更して_単品飯王_と_合算飯王_の二種類になりました。<br />
詳しくは、こちら「[飯王への道](https://goo.gl/Q9fc54)」をご覧ください。

### LT

#### LT 王

LT 王とは、発表された LT の中から投票を行い、一番票を集めた LT を発表した人に贈られる TokyuRuby 会議の称号です。

### スタッフ T シャツ

今回の T シャツデザインは、前回当日スタッフとしてお手伝いしてもらった [@tdakak](https://twitter.com/tdakak) さんにデザインしてもらいました。<br />
![stuff_t-shirts.jpg]({{base}}{{site.baseurl}}/images/0057-TokyuRubyKaigi11Report/stuff_t-shirts.jpg)

----

### 投票システム

TokyuRuby 会議 08 から引き続いて、PC 、スマフォから、コメント付きで投票ができるシステムが導入されています。

### 会場スポンサー

株式会社 VOYAGE GROUP 様<br />
いつも使わせていただいている大きな銅鑼、飲食もできるステキな会場と、休憩の出来る和室、アルコール・フリードリンクのご提供などなど、いつもありがとうございます。<br />
![会場スポンサー.jpg]({{base}}{{site.baseurl}}/images/0057-TokyuRubyKaigi11Report/suponser.jpg)

### TokyuRuby 会議実行委員長システム

TokyuRuby 会議 06 までは実行委員長は [@ginkouno](https://twitter.com/ginkouno) 、<br />
TokyuRuby 会議 07 では実行委員長は [@tatsuoSakurai](https://twitter.com/tatsuoSakurai) 、<br />
TokyuRuby 会議 08 では再び [@ginkouno](https://twitter.com/ginkouno) 、<br />
TokyuRuby 会議 09 では  [@yukaina](https://twitter.com/yukaina) 、<br />
TokyuRuby 会議 10 では  [@yucao24hours](https://twitter.com/yucao24hours) 、<br />
今回 TokyuRuby 会議 11 では 5 人目の実行委員長として __[@igaiga555](https://twitter.com/igaiga555)__ が実行委員長を務めました。<br />
次回の 12 の担当は未定です:)

## まとめ

開始前から、振舞われるビール、続々と持ち寄られる食べ物、<br />
実行委員長の挨拶から始まり、いつものように笑い、いつものようにツッコミが入る、<br />
いつもどおりのTokyuRuby Kaigi 11 でしたが、<br />
楽しく無事終えることができ本当に良かったです。<br />

参加してくださる皆様あっての TokyuRuby Kaigi だと再確認できたものになりました。<br />

次回の __TokyuRuby Kaigi__ は、ちょうど一年後 2018.07.29 （日） を予定しています。

----

## Tokyu.rb とは

2 ヶ月に 1 度位、目黒でしゃぶしゃぶかすきやきを食べる Rubyist の集団。<br />
お酒持ち込みのハッカソンも開催予定。 東急沿線でなくとも乗り入れ線沿線や、職場が沿線だったりする方も、全く関係が無い方も誰でも参加可能です。<br />
お気軽に [Facebook グループ](https://www.facebook.com/groups/928069233888488/)よりお越しください。 <br />

----

#### 著者について

### 三浦 美咲樹 ( [@yukaina](https://twitter.com/yukaina) )

![yukaina.png]({{base}}{{site.baseurl}}/images/0057-TokyuRubyKaigi11Report/yukaina.png)TokyuRuby 会議 11 るびま係。<br />
普段は Ruby on Rails でストックフォトサイトの開発しています。<br />


