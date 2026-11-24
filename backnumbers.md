---
layout: default
title: バックナンバー
wide: true
hide_title: true
listing: true
---

{% include base.html %}

{%- capture bn_lead -%}
2004 年の創刊号から全号を年ごとに並べています。シリーズ・連載単位で読みたい方は<a href="{{ base }}{{ site.baseurl }}/series/">シリーズ一覧</a>へ。
{%- endcapture -%}
{%- capture bn_meta -%}
{{ site.data.home.years_since }} 年・通算 {{ site.data.home.issue_count }} 号
{%- endcapture -%}
{% include listing_head.html eyebrow="Back Numbers" title="バックナンバー" lead=bn_lead meta=bn_meta %}

{%- comment -%} 右の柱 = 年の目次（Issue #112。HTML では先に置き、広い画面では CSS で右へ回す。画面の脇に貼り付き、読んでいる年が灯る。js/renewal.js の 7）。
    左 = 年ごとの段に、号の見開き（volume_spread.html）を一号一行で積む。号と年は site.data.home.volumes / volume_years
    （Ship 済みの号だけ）。年の id はヘッダのドロップダウン（#2008 等）と柱の目次の飛び先 {%- endcomment %}
<div class="bn-layout">
  <nav class="bn-years" aria-label="年で探す">
    <ol>
      {%- comment -%} 年表の目盛り: 号の無い年をまたぐ所（2020 → 2023 等）は間を少し空けて、時間の飛びを見せる {%- endcomment -%}
      {%- assign prev_y = nil -%}
      {%- for y in site.data.home.volume_years %}
      {%- assign gap = false -%}
      {%- if prev_y %}{% assign step = prev_y | minus: y %}{% if step > 1 %}{% assign gap = true %}{% endif %}{% endif %}
      <li{% if gap %} class="bn-gap"{% endif %}><a href="#{{ y }}">{{ y }}</a></li>
      {%- assign prev_y = y -%}
      {%- endfor %}
    </ol>
  </nav>
  <div class="backnumbers">
  {%- assign prev_year = nil -%}
  {%- for v in site.data.home.volumes -%}
    {%- if v.year != prev_year -%}
      {%- unless forloop.first %}</div></section>{% endunless %}
  <section class="bn-year">
    <h2 class="bn-year-label" id="{{ v.year }}">{{ v.year }}</h2>
    <div class="bn-spreads">
      {%- assign prev_year = v.year -%}
    {%- endif %}
      {% include volume_spread.html v=v %}
  {%- endfor %}
  </div></section>
  </div>
</div>
