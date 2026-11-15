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

{%- comment -%} 年ごとの段（Issue #37）。左に年の列、右に号の見開き（volume_spread.html）を一号一行で積む。号の順と年の数え方は site.data.home.volumes（号 index の日付）。
    年の id はヘッダのドロップダウン（#2008 等）の飛び先 {%- endcomment -%}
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
