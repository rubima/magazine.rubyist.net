---
layout: default
title: シリーズ一覧
wide: true
hide_title: true
---

{% include base.html %}

<h1 class="page-title">シリーズ一覧</h1>
<p class="series-lead">るびま 20 年分の記事を、連載・コーナー単位で読み返せます。</p>

{% assign groups = "interview|インタビュー,report|レポート,serial|連載,corner|コーナー・常設" | split: "," %}
{% for g in groups %}
{%- assign gkey = g | split: "|" | first -%}
{%- assign glabel = g | split: "|" | last -%}
<h2 class="series-group-label">{{ glabel }}</h2>
<div class="series-cards">
{%- for s in site.data.series -%}
{%- if s.group == gkey -%}
{%- assign posts = site.tags[s.tag] -%}
<a class="series-card" href="{{ base }}{{ site.baseurl }}/series/{{ s.tag }}/">
<p class="series-card-title">{{ s.title }}</p>
<p class="series-card-desc">{{ s.description }}</p>
<p class="series-card-count">{{ posts | size }} 本</p>
</a>
{%- endif -%}
{%- endfor -%}
</div>
{% endfor %}
