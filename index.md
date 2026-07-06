---
layout: default
title: るびま
wide: true
hide_title: true
---

{% include base.html %}

{% assign volumes = site.tags.index | sort: "date" | reverse %}
{% assign latest = volumes | first %}

<section class="hero" id="latest">
  <p class="hero-eyebrow">最新号</p>
  <h1 class="hero-title">{{ latest.title }}</h1>
  <p class="hero-meta">{{ latest.date | date: "%Y年%-m月" }}発行{% if latest.articles_in_volume %} ・ 記事 {{ latest.articles_in_volume | size }} 本{% endif %}</p>
  <p class="hero-desc">『Rubyist Magazine』、略して『るびま』は、Rubyist の Rubyist による、Rubyist とそうでない人のためのウェブ雑誌です。</p>
  <a class="hero-cta" href="{{ base }}{{ latest.url }}">この号を読む</a>
  <div class="hero-photos">
  {%- assign shown = 0 -%}
  {%- for x in latest.articles_in_volume -%}
    {%- if shown >= 4 -%}{%- break -%}{%- endif -%}
    {%- unless x.id -%}{%- continue -%}{%- endunless -%}
    {%- assign target = site.posts | find: "id", x.id -%}
    {%- if target == nil -%}{%- continue -%}{%- endif -%}
    {%- assign parts = target.content | split: '/images/' -%}
    {%- assign img = '' -%}
    {%- for part in parts offset: 1 -%}
      {%- assign cand = part | split: ')' | first | split: '"' | first | split: ' ' | first | split: '#' | first -%}
      {%- unless cand contains 'title_mark' -%}{%- assign img = cand -%}{%- break -%}{%- endunless -%}
    {%- endfor -%}
    {%- if img != '' -%}
    <a href="{{ base }}{{ target.url }}"><img src="{{ base }}{{ site.baseurl }}/images/{{ img }}" alt="" loading="lazy" onerror="this.parentNode.style.display='none'"></a>
    {%- assign shown = shown | plus: 1 -%}
    {%- endif -%}
  {%- endfor -%}
  </div>
</section>

<section class="backnumbers" id="backnumbers">
  <h2>バックナンバー</h2>
  {%- assign prev_year = '' -%}
  {%- for vol in volumes -%}
    {%- assign y = vol.date | date: "%Y" -%}
    {%- if y != prev_year -%}
      {%- unless forloop.first %}</div>{% endunless -%}
      <h3 class="year-label">{{ y }}</h3>
      <div class="volume-tiles">
      {%- assign prev_year = y -%}
    {%- endif -%}
    <a class="vol-tile" href="{{ base }}{{ vol.url }}">
      <span class="vol-num">{{ vol.title | remove: 'Rubyist Magazine ' | remove: ' 号' }}</span>
      <span class="vol-date">{{ vol.date | date: "%Y-%m" }}</span>
      {%- if vol.articles_in_volume -%}<span class="vol-count">記事 {{ vol.articles_in_volume | size }} 本</span>{%- endif -%}
    </a>
  {%- endfor -%}
  </div>
</section>

<div class="home-faq" markdown="1">

## FAQ

### 一般

- Q. るびま、って「ネギま！」のぱくりですか？
- A. 違います。多分。「るびま」を考えた人たちは「ネギま！」を知りませんでした (または、言われるまで気付かなかった)。

- Q. るびまは誰が運営しているの？
- A. 有志の Rubyist からなる るびま編集部 によって運営されています。

- Q. 日本 Ruby の会との関係は？
- A. 創刊当時は、日本 Ruby の会の活動の一環として日本 Ruby の会有志によって編集作業が行われていました。現在は、有志による るびま編集部 の活動を日本 Ruby の会が後援・サポートするという関係となっています。

- Q. 日本 Ruby の会発足とるびま創刊号発行は同時なの？（CNET の記事より）
- A. 違います。発足は 2004 8/8, 創刊号の発行は 2004 9/10 です。

- Q. 何が嬉しくてやってんの？
- A. 執筆者、編集者によります。営利目的じゃありません。

- Q. 月刊なんですか？
- A. 違います。

- Q. じゃぁ、何時出すんですか？
- A. 出せそうだと思ったら出します。

- Q. るびま編集部 にはどうやったら入れるの？
- A. 「[るびまを刊行するお手伝いがしたい](https://github.com/rubima/magazine.rubyist.net/blob/master/CONTRIBUTING.md#るびまを刊行するお手伝いがしたい)」に沿ってご参加ください。

- Q. るびまに宣伝を出したいんだけれど。
- A. 可能です。詳しくは るびま編集部 までご連絡ください。

- Q. るびまの読者プレゼントに提供したいものがあるんだけれど。
- A. 歓迎します。るびま編集部 までご連絡ください。

- Q. 問い合わせはどこにすればいいの？
- A. るびま編集部 にお願いします。

</div>
