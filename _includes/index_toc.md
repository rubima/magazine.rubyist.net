{% comment %}
このファイルを各号の表紙の原稿から include して各号目次を生成します。

各号の表紙の原稿のフロントマターに articles_in_volume キーの配列として、下記のような一覧を記載します。この例では号数を 9999 としています。

articles_in_volume:
- id: /articles/9999/9999-Liquid-on-Jekyll
  title: Liquid タグを使ってみた
  authors: liquid さん
  comment: るびまで Jekyll の Liquid タグを勉強する記事です。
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

【リニューアル】出力をリストから「雑誌の目次」の組みに変更（Issue #4）。
振り分けは _plugins/home_data.rb が済ませて page.volume_toc に配る（目次原稿の順は変えない）:
- 巻頭言 … 一番上に一行で。題は巻頭言の本文の頭の見出しから引く
- 記事 … トップの最新記事と同じカード。上の記事ほど大きく（大 2 列 → 中 3 列 → 小 4 列）
- 常設記事・外部リンク（First Step Ruby・RubyEventCheck）… 下に一行ずつ
- 編集後記 … 一番下に本文をそのまま載せる（個別ページへのリンクつき）
- comment 中の「(難易度：低)」等は外して、日付の隣に小さな字で出す（難易度は 0065 号まで。0066 号から廃止・Issue #36）

【WIP 号の自動収集】articles_in_volume が無い（= wip の）号では、
同じ号ディレクトリ配下の公開済み記事を新しい順に自動で並べる。
著者は記事を push するだけでよく、目次のキュレーションは Ship 時に編集部が行う。
紹介文は _plugins/summary.rb が本文の冒頭から切り出したもの（Issue #47-3）。
編集後記の場所には「この号は現在編集中です」のお知らせを置く。

このファイルは Markdown の中に置かれるので、空行を出さない（kramdown が HTML の塊を途中で切る）。
{% endcomment %}
{%- assign toc = page.volume_toc -%}
<div class="vol-toc">
{%- for e in toc.missing -%}
<p class="vol-toc-missing">⚠️ 目次原稿の articles_in_volume で id が {{ e.id }} の記事がありません…</p>
{%- endfor -%}
{%- for e in toc.forewords -%}
<a class="vol-lead" href="{{ base }}{{ e.post.url }}">
<span class="vol-lead-label">巻頭言</span>
<span class="vol-lead-body">
{%- if e.headline -%}<span class="vol-lead-title">{{ e.headline }}</span>{%- endif -%}
{%- assign lead_summary = e.summary | default: e.post.summary -%}
{%- if lead_summary -%}<span class="vol-lead-summary">{{ lead_summary | escape }}</span>{%- endif -%}
{%- if e.post.author_list.size > 0 -%}<span class="tile-authors"><span class="chip-stack">{%- for a in e.post.author_list limit:3 -%}{% include author_face.html a=a %}{%- endfor -%}</span><span class="chip-name">{%- include author_names.html authors=e.post.author_list -%}</span></span>
{%- elsif e.authors_text -%}<span class="tile-authors"><span class="chip-name">{{ e.authors_text }}</span></span>{%- endif -%}
</span>
<span class="vol-lead-go">読む{% include icon_chevron.html %}</span>
</a>
{%- endfor -%}
{%- if toc.features.size > 0 -%}
<div class="vol-cards vol-cards-2 vol-cards-feature">
{%- for e in toc.features -%}{%- include volume/toc_card.html e=e summary=true -%}{%- endfor -%}
</div>
{%- endif -%}
{%- if toc.middle.size > 0 -%}
<div class="vol-cards vol-cards-3">
{%- for e in toc.middle -%}{%- include volume/toc_card.html e=e summary=true -%}{%- endfor -%}
</div>
{%- endif -%}
{%- if toc.rest.size > 0 -%}
<div class="vol-cards vol-cards-4">
{%- for e in toc.rest -%}{%- include volume/toc_card.html e=e -%}{%- endfor -%}
</div>
{%- endif -%}
{%- if toc.extras.size > 0 -%}
<ul class="vol-extras">
{%- for e in toc.extras -%}
<li>
{%- if e.external -%}
<a href="{{ e.url }}" target="_blank" rel="noopener"><span class="vol-extra-title">{{ e.title }}<span class="vol-extra-out" aria-label="（外部サイト）">↗</span></span>
{%- else -%}
<a href="{{ base }}{{ e.post.url }}"><span class="vol-extra-title">{{ e.title }}</span>
{%- endif -%}
{%- if e.summary -%}<span class="vol-extra-summary">{{ e.summary | escape }}</span>{%- endif -%}
</a>
</li>
{%- endfor -%}
</ul>
{%- endif -%}
{%- for e in toc.afterwords -%}
<section class="vol-note">
<h3 class="vol-note-title">編集後記</h3>
{%- if e.html -%}<div class="vol-note-body">{{ e.html }}</div>{%- endif -%}
<p class="vol-note-more"><a class="section-more" href="{{ base }}{{ e.post.url }}">編集後記のページへ{% include icon_chevron.html %}</a></p>
</section>
{%- endfor -%}
{%- if page.wip -%}
<div class="vol-wip-note" role="note">{% include icon_wip.html %}<p><strong>この号は現在編集中です。</strong>これからも記事が追加されます。お楽しみに。</p></div>
{%- endif -%}
</div>
