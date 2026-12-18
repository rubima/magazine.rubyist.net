{% comment %}
このファイルを各号の表紙の原稿から include して各号目次を生成します。

各号の表紙の原稿のフロントマターに articles_in_volume キーの配列として、下記のような一覧を記載します。この例では号数を 9999 としています。

articles_in_volume:
- id: /articles/9999/9999-Liquid-on-Jekyll
  title: Liquid タグを使ってみた
  comment: るびまで Jekyll の Liquid タグを勉強する記事です。
- url: https://www.example.com
  title: 例示用のサイト
  comment: 目次に例示用のサイトを含める例です。

対象の記事がこのリポジトリにある場合、
- id キーで記事の ID (原稿のファイルのパスから日付部分を除いたもの) を指定します (必須)
- title キーで目次に使用するタイトルを指定します。指定されていない場合は対象の原稿のフロントマターの title キーを利用します
- comment キーがある場合は目次に表示します (紹介文のルールは doc/article_summaries.md を参照)
- 著者は各記事のフロントマターの authors: から自動取得するため、目次に authors は記載しません

対象の記事が外部のサイトの場合、
- url キーでURLを指定します (必須)
- title キーで目次に使用するタイトルを指定します (必須)
- comment キーがある場合は目次に表示します

行き先の無いお知らせ（連載の休載など）の場合、
- id も url も書かず、title キーだけ指定します (必須)。目次にはリンク無しで題と comment だけ出ます

【リニューアル】振り分けは _plugins/home_data.rb が済ませて page.volume_toc に配る（目次原稿の順は変えない）。
articles_in_volume が無い（= wip の）号では、同じ号ディレクトリの記事を新しい順に自動で並べる。

このファイルは Markdown の中に置かれるので、空行を出さない（kramdown が HTML の塊を途中で切る）。
{% endcomment %}
{%- assign toc = page.volume_toc -%}
<div class="vol-toc">
{%- for e in toc.missing -%}
<p class="vol-toc-missing">⚠️ 目次原稿の articles_in_volume で id が {{ e.id }} の記事がありません…</p>
{%- endfor -%}
{%- if toc.features.size > 0 -%}
<div class="vol-cards vol-cards-2 vol-cards-feature">
{%- for e in toc.features -%}{%- include volume/toc_card.html e=e summary=true -%}{%- endfor -%}
</div>
{%- endif -%}
{%- if toc.middle.size > 0 -%}
<div class="vol-cards vol-cards-3">
{%- for e in toc.middle -%}{%- include volume/toc_card.html e=e summary=true mix=true -%}{%- endfor -%}
</div>
{%- endif -%}
{%- comment -%} 常設記事・外部リンク・編集後記は、小さいカードの段があればその格子の続きに詰める（段の空き枠を埋める）。
無ければ自前の 4 列の格子で組む {%- endcomment -%}
{%- assign toc_rows = toc.extras | concat: toc.afterwords -%}
{%- capture extra_cards -%}
{%- for e in toc_rows -%}
<div class="card vol-card vol-card-text{% if e.nolink %} vol-card-nolink{% endif %}">
{%- if e.nolink -%}
<h2 class="card-heading">{{ e.title }}</h2>
{%- elsif e.external -%}
<h2 class="card-heading"><a class="vol-card-link" href="{{ e.url }}" target="_blank" rel="noopener">{{ e.title }}<span class="vol-extra-out" aria-label="（外部サイト）">↗</span></a></h2>
{%- else -%}
<h2 class="card-heading"><a class="vol-card-link" href="{{ base }}{{ e.post.url }}">{% if e.kind == "afterword" %}編集後記{% else %}{{ e.title }}{% endif %}</a></h2>
{%- endif -%}
{%- assign extra_excerpt = false -%}
{%- assign extra_summary = e.summary_html -%}{%- if extra_summary -%}{%- assign extra_summary = extra_summary | replace: "__RUBIMA_TOC_BASE__", base -%}{%- endif -%}
{%- if e.kind == "afterword" and extra_summary == nil -%}
{%- if e.post.summary -%}{%- assign extra_summary = e.post.summary | escape -%}{%- endif -%}
{%- if e.post.summary_source == "lead" -%}{%- assign extra_excerpt = true -%}{%- endif -%}
{%- endif -%}
{%- if extra_summary -%}<p class="card-summary">{{ extra_summary }}{%- if extra_excerpt -%}{%- assign ending = extra_summary | slice: -1, 1 -%}{%- unless ending == "…" -%}…{%- endunless -%}{%- endif -%}</p>{%- endif -%}
{%- comment -%} 書いた人: 編集後記は記事の著者（るびま編集部）を必ず。ほかは目次原稿の authors の字 → "" なら出さない → 記事の著者 {%- endcomment -%}
{%- assign row_authors = e.post.author_list -%}
{%- if e.kind != "afterword" and e.authors_text -%}<p class="tile-authors">{%- if row_authors.size > 0 -%}<span class="chip-stack">{%- for a in row_authors limit:2 -%}{% include author_face.html a=a %}{%- endfor -%}</span>{%- endif -%}<span class="chip-name">{{ e.authors_text }}</span></p>
{%- elsif e.kind != "afterword" and e.no_authors -%}
{%- elsif row_authors.size > 0 -%}{%- include tile_authors.html authors=row_authors -%}
{%- endif -%}
<span class="vol-card-fill" aria-hidden="true"></span>
{%- if forloop.last -%}<span class="vol-extra-end-rule" aria-hidden="true"></span>{%- endif -%}
</div>
{%- endfor -%}
{%- endcapture -%}
{%- if toc.rest.size > 0 -%}
<div class="vol-cards vol-cards-4{% if toc_rows.size > 0 %} vol-extras{% endif %}">
{%- for e in toc.rest -%}{%- include volume/toc_card.html e=e mix=true -%}{%- endfor -%}
{{ extra_cards }}
</div>
{%- elsif toc_rows.size > 0 -%}
<div class="vol-cards vol-cards-4 vol-extras">
{{ extra_cards }}
</div>
{%- endif -%}
</div>
