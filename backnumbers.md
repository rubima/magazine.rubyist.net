---
layout: default
title: バックナンバー
wide: true
hide_title: true
---

{% include base.html %}

<h1 class="page-title">バックナンバー</h1>
<p class="series-lead">2004 年の創刊号から全号を年ごとに一覧できます。シリーズ・連載単位で読みたい方は<a href="{{ base }}{{ site.baseurl }}/series/">シリーズ一覧</a>へ。</p>

<section class="backnumbers">
  {%- assign volumes = site.tags.index | sort: "date" | reverse -%}
  {%- assign prev_year = '' -%}
  {%- for vol in volumes -%}
    {%- assign y = vol.date | date: "%Y" -%}
    {%- if y != prev_year -%}
      {%- unless forloop.first %}</div>{% endunless -%}
      <h3 class="year-label" id="{{ y }}">{{ y }}</h3>
      <div class="volume-tiles">
      {%- assign prev_year = y -%}
    {%- endif -%}
    <a class="vol-tile" href="{{ base }}{{ vol.url }}">
      <span class="vol-num">{{ vol.title | remove: 'Rubyist Magazine ' | remove: ' 号' }}</span>
      {%- if vol.wip -%}<span class="vol-wip">🚧 編集中</span>
      {%- else -%}<span class="vol-date">{{ vol.date | date: "%Y-%m" }}</span>{%- endif -%}
      {%- if vol.articles_in_volume -%}<span class="vol-count">記事 {{ vol.articles_in_volume | size }} 本</span>{%- endif -%}
    </a>
  {%- endfor -%}
  </div>
</section>
