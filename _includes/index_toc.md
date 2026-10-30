{% comment %}
このファイルを各号の表紙の原稿から include して各号目次を生成します。

各号の表紙の原稿のフロントマターに articles_in_volume キーの配列として、下記のような一覧を記載します。この例では号数を 9999 としています。

articles_in_volume:
- id: /articles/9999/9999-Liquid-on-Jekyll
  title: Liquid タグを使ってみた
  authors: liquid さん
  comment: るびまで Jekyll の Liquid タグを勉強する記事です。(難易度：例)
- url: https://www.example.com
  title: 例示用のサイト
  comment: 目次に例示用のサイトを含める例です。

対象の記事がこのレポトリにある場合、
- id キーで記事の ID (原稿のファイルのパスから日付部分を除いたもの) を指定します (必須)
- title キーで目次に使用するタイトルを指定します。指定されていない場合は対象の原稿のフロントマターの title キーを利用します
- authors キーで目次に表示する著者リストを指定します (必須)。目次に著者を表示しない場合には `""` を指定します
- comment キーがある場合は目次に表示します

対象の記事が外部のサイトの場合、
- url キーでURLを指定します (必須)
- title キーで目次に使用するタイトルを指定します (必須)
- authors キーがある場合は目次に表示します
- comment キーがある場合は目次に表示します

【リニューアル試作】出力をリストからタイルグリッドに変更。
- 記事本文の最初の画像をタイルのサムネイルに使う（title_mark.gif は除外）
- comment 中の「(難易度：低)」等はバッジ化して本文からは取り除く

【WIP 号の自動収集】articles_in_volume が無い（= wip の）号では、
同じ号ディレクトリ配下の公開済み記事を新しい順に自動で並べる。
著者は記事を push するだけでよく、目次のキュレーションは Ship 時に編集部が行う。
{% endcomment %}
{%- unless page.articles_in_volume -%}
{%- assign vol_prefix = page.id | remove: 'index' -%}
<div class="article-tiles">
{%- for p in site.posts -%}
{%- if p.id == page.id -%}{%- continue -%}{%- endif -%}
{%- unless p.id contains vol_prefix -%}{%- continue -%}{%- endunless -%}
{%- assign tile_img = '' -%}
{%- assign parts = p.content | split: '/images/' -%}
{%- for part in parts offset: 1 -%}
{%- assign cand = part | split: ')' | first | split: '"' | first | split: ' ' | first | split: '#' | first -%}
{%- unless cand contains 'title_mark' -%}{%- assign tile_img = cand -%}{%- break -%}{%- endunless -%}
{%- endfor -%}
<a class="tile" href="{{ base }}{{ p.url }}">
{%- if tile_img != '' -%}
<div class="tile-img"><img src="{{ base }}{{ site.baseurl }}/images/{{ tile_img }}" alt="" loading="lazy" onerror="this.parentNode.style.display='none'"></div>
{%- endif -%}
<div class="tile-body">
<p class="tile-date">{{ p.date | date: "%Y-%m-%d" }} 公開</p>
<p class="tile-title">{{ p.title }}</p>
{%- if p.author_list.size > 0 -%}<p class="tile-authors">{%- include author_names.html authors=p.author_list -%}</p>{%- endif -%}
</div>
</a>
{%- endfor -%}
</div>
{%- else -%}
<div class="article-tiles">
{%- for x in page.articles_in_volume -%}
{%- if x.id -%}
{%- assign target = site.posts | find: "id", x.id -%}
{%- if target -%}
{%- assign tile_title = x.title | default: target.title -%}
{%- assign tile_img = '' -%}
{%- assign parts = target.content | split: '/images/' -%}
{%- for part in parts offset: 1 -%}
{%- assign cand = part | split: ')' | first | split: '"' | first | split: ' ' | first | split: '#' | first -%}
{%- unless cand contains 'title_mark' -%}{%- assign tile_img = cand -%}{%- break -%}{%- endunless -%}
{%- endfor -%}
{%- assign lv = '' -%}{%- assign lvc = '' -%}
{%- if x.comment contains '難易度：超絶' -%}{%- assign lv = '超絶' -%}{%- assign lvc = 'lv-ultra' -%}
{%- elsif x.comment contains '難易度：高' -%}{%- assign lv = '高' -%}{%- assign lvc = 'lv-high' -%}
{%- elsif x.comment contains '難易度：中' -%}{%- assign lv = '中' -%}{%- assign lvc = 'lv-mid' -%}
{%- elsif x.comment contains '難易度：低' -%}{%- assign lv = '低' -%}{%- assign lvc = 'lv-low' -%}
{%- endif -%}
{%- assign comment_clean = x.comment | split: '(難易度' | first | split: '（難易度' | first -%}
<a class="tile" href="{{ base }}{{ target.url }}">
{%- if tile_img != '' -%}
<div class="tile-img"><img src="{{ base }}{{ site.baseurl }}/images/{{ tile_img }}" alt="" loading="lazy" onerror="this.parentNode.style.display='none'"></div>
{%- endif -%}
<div class="tile-body">
{%- if lv != '' -%}<span class="self-start rounded-full px-2.5 py-0.5 text-[11px] font-bold tracking-[0.05em] {{ lvc }}">難易度 {{ lv }}</span>{%- endif -%}
<p class="tile-title">{{ tile_title }}</p>
{%- if x.authors and x.authors != "" -%}<p class="tile-authors">{{ x.authors }}</p>{%- endif -%}
{%- if x.comment -%}<p class="tile-comment">{{ comment_clean }}</p>{%- endif -%}
</div>
</a>
{%- else -%}
<div class="tile"><div class="tile-body"><p class="tile-title">⚠️ 目次原稿の articles_in_volume で id が {{ x.id }} の記事がありません…</p></div></div>
{%- endif -%}
{%- else -%}
<a class="tile" href="{{ x.url }}">
<div class="tile-body">
<p class="tile-title">{{ x.title }} ↗</p>
{%- if x.authors and x.authors != "" -%}<p class="tile-authors">{{ x.authors }}</p>{%- endif -%}
{%- if x.comment -%}<p class="tile-comment">{{ x.comment }}</p>{%- endif -%}
</div>
</a>
{%- endif -%}
{%- endfor -%}
</div>
{%- endunless -%}
