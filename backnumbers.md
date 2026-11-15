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

{%- comment -%} 左の柱 = 年の目次（画面の脇に貼り付き、読んでいる年が灯る。js/renewal.js の 7）。
    右 = 年ごとの段に、号の見開き（volume_spread.html）を一号一行で積む。号と年は site.data.home.volumes / volume_years
    （Ship 済みの号だけ）。年の id はヘッダのドロップダウン（#2008 等）と柱の目次の飛び先 {%- endcomment %}
<div class="bn-layout">
  <nav class="bn-years" aria-label="年で探す">
    <ol>
      {%- for y in site.data.home.volume_years %}
      <li><a href="#{{ y }}">{{ y }}</a></li>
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
