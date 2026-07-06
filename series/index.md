---
layout: default
title: シリーズ一覧
wide: true
hide_title: true
---

{% include base.html %}

<header class="series-head">
  <p class="volume-eyebrow">Series</p>
  <h1 class="series-title">シリーズ一覧</h1>
  <p class="series-desc">るびま 20 年分の記事を、連載・コーナー単位で読み返せます。</p>
</header>

{% assign groups = "interview|インタビュー|Rubyist の声を聞く,report|レポート|全国の Ruby コミュニティの現場から,serial|連載|じっくり学ぶ技術連載,corner|コーナー・常設|各号おなじみの顔ぶれ" | split: "," %}
{% for g in groups %}
{%- assign gparts = g | split: "|" -%}
<section class="series-group">
  <h2 class="series-group-label">{{ gparts[1] }}</h2>
  <p class="series-group-desc">{{ gparts[2] }}</p>
  <div class="series-cards">
  {%- for s in site.data.series -%}
  {%- if s.group == gparts[0] -%}
  {% include series_card.html s=s %}
  {%- endif -%}
  {%- endfor -%}
  </div>
</section>
{% endfor %}
