# frozen_string_literal: true

# 試作サイトの見本（入口 proto/index.html と、proto/<SHOWCASES>/index.html）を組む。
# 試作サイト（Cloudflare のビルド。環境変数 WORKERS_CI）と、手元の RUBIMA_PARTS=1（proto/parts/build.rb が立てる）の時だけ動く。
# 本家のビルドと check_renewal では何もしない。
#   - exclude から proto を外し、proto の中は入口と見本の index.html だけを組む（ほかの試作と build.rb は写さない）
#   - DESIGN.md「共通の部品」の表を読んで site.parts_groups に配る（組の名前・部品名 key・名前・使う所・決め事）。
#     key は名前の欄の最初の `…`。見本の側（proto/parts/index.html）はこれで case を引く
#   - css/renewal.css の :root を読んで site.token_groups に配る（RubimaTokens.groups の頭のコメント）
#   - 本文の組版見本（proto/typeset/）には、記事の本文から md の語彙ごとに一つずつ抜いた HTML を page.typeset_groups に配る（RubimaTypeset）
# jekyll serve は _plugins の変更を拾わず、表も CSS も立ち上げた時に一度だけ読むので、ここか DESIGN.md の表か :root を直したら serve を立て直す。
require "cgi"
require "strscan"
require "uri"

module RubimaParts
  # exclude は前方一致で効くので、見本のディレクトリ名をほかの試作（a/ b/ c/ …）の名前で始めない（body は b に弾かれる）
  SHOWCASES = %w[parts tokens typeset kun folds].freeze

  def self.enabled?
    !ENV["WORKERS_CI"].to_s.empty? || !ENV["RUBIMA_PARTS"].to_s.empty?
  end

  def self.inline_md(text)
    CGI.escapeHTML(text.strip).gsub(/`([^`]+)`/) { "<code>#{Regexp.last_match(1)}</code>" }
  end

  def self.groups(design)
    section = design[/^## 共通の部品\n(.*?)(?=^## )/m, 1] or raise "DESIGN.md に「## 共通の部品」が無い"
    section.split(/^### /).drop(1).map do |chunk|
      title, *lines = chunk.lines
      parts = lines.grep(/^\|/).drop(2).map do |row|
        name, where, rule = row.strip.delete_prefix("|").delete_suffix("|").split("|").map(&:strip)
        { "key" => name[/`([^`]+)`/, 1], "name" => inline_md(name), "where" => inline_md(where), "rule" => inline_md(rule) }
      end
      { "title" => title.strip, "parts" => parts }
    end
  end
end

module RubimaTokens
  # 組の並びと、名前の頭でどの組に入れるか。kind は見本の側（proto/tokens/index.html）が case で引く。
  # どの組にも入らないトークンは最後の「そのほか」に落ちる（:root に新しい系統を足したらここにも足す）
  GROUPS = [
    { "key" => "color", "title" => "色", "kind" => "color", "match" => /\A--color-/ },
    { "key" => "spine", "title" => "本棚の背表紙", "kind" => "color", "match" => /\A--spine-/ },
    { "key" => "fn", "title" => "脚注の番号を灯す色", "kind" => "color", "match" => /\A--fn-lit-/ },
    { "key" => "code", "title" => "コードの色", "kind" => "color", "match" => /\A--code-/ },
    { "key" => "font", "title" => "書体", "kind" => "font", "match" => /\A--(font|feature)-/ },
    { "key" => "text", "title" => "字の大きさ", "kind" => "text", "match" => /\A--text-/ },
    { "key" => "leading", "title" => "行送り", "kind" => "leading", "match" => /\A--leading-/ },
    { "key" => "tracking", "title" => "字間", "kind" => "tracking", "match" => /\A--tracking-/ },
    { "key" => "space", "title" => "余白", "kind" => "space", "match" => /\A--space-/ },
    { "key" => "container", "title" => "幅", "kind" => "plain", "match" => /\A--(container|page)-/ },
    { "key" => "radius", "title" => "角丸", "kind" => "radius", "match" => /\A--radius-/ },
    { "key" => "shadow", "title" => "影", "kind" => "shadow", "match" => /\A--shadow-/ },
    { "key" => "z", "title" => "重なり順", "kind" => "plain", "match" => /\A--z-/ },
    { "key" => "motion", "title" => "動き", "kind" => "motion", "match" => /\A--(ease|dur)-/ },
    { "key" => "other", "title" => "そのほか", "kind" => "plain", "match" => /./ },
  ].freeze

  # css/renewal.css の :root を三つ読む: 頭の :root（ライト）・:root[data-theme="dark"]（ダークの差し替え）・
  # linear() の @supports（バネの本物）。トークンごとに name / light / dark（差し替えが無ければ nil）/
  # light_raw・dark_raw（var() を解いた値。色見本を固定の色で塗る用）/ note（同じ行の後ろのコメント）/
  # lead（宣言の前の行だけのコメント。いくつかのトークンにまたがる説明が多い）/
  # supports（@supports で差し替える値）を持たせて、GROUPS の組に分ける。
  # 動きの組だけは ease と dur を名前の後ろ半分（settle / pop …）で組にした pairs も持つ
  def self.groups(css)
    light = declarations(block(css, /^:root \{\n/, /^\}/))
    dark = declarations(block(css, /^:root\[data-theme="dark"\] \{\n/, /^\}/))
    supports = declarations(block(css, /^@supports \(transition-timing-function: linear\(0, 1\)\) \{\n  :root \{\n/, /^  \}/))
    light_map = light.to_h { |d| [d["name"], d["value"]] }
    dark_map = light_map.merge(dark.to_h { |d| [d["name"], d["value"]] })
    dark_names = dark.map { |d| d["name"] }

    tokens = light.reject { |d| d["name"] == "color-scheme" }.map do |d|
      name = d["name"]
      {
        "name" => name,
        "light" => d["value"],
        "dark" => dark_names.include?(name) ? dark_map[name] : nil,
        "light_raw" => resolve(d["value"], light_map),
        "dark_raw" => resolve(dark_map[name], dark_map),
        "supports" => supports.find { |s| s["name"] == name }&.fetch("value"),
        "note" => d["note"],
        "lead" => d["lead"],
      }
    end

    GROUPS.filter_map do |g|
      members = tokens.select { |t| t["name"].match?(g["match"]) }
      tokens -= members
      next if members.empty?

      group = g.reject { |k, _| k == "match" }.merge("tokens" => members)
      if g["kind"] == "motion"
        group["pairs"] = members.group_by { |t| t["name"].sub(/\A--(ease|dur)-/, "") }.map do |key, ts|
          { "key" => key, "ease" => ts.find { |t| t["name"].start_with?("--ease-") }, "dur" => ts.find { |t| t["name"].start_with?("--dur-") } }
        end
      end
      group
    end
  end

  def self.block(css, head, tail)
    start = css.index(head) or raise "css/renewal.css に #{head.source} が無い"
    body = css[(start + css[start..][head].size)..]
    body[0, body.index(tail)]
  end

  # 宣言とコメントを頭から読む。同じ行の後ろのコメントはその宣言の note、宣言の前の行だけのコメントは次の宣言の lead
  def self.declarations(src)
    ss = StringScanner.new(src)
    out = []
    pending = nil
    until ss.eos?
      next if ss.skip(/\s+/)

      if ss.scan(%r{/\*(.*?)\*/}m)
        pending = squash(ss[1])
      elsif ss.scan(/(--[\w-]+|color-scheme)\s*:\s*(.*?);/m)
        decl = { "name" => ss[1], "value" => ss[2].gsub(/\s+/, " ").strip, "lead" => pending, "note" => nil }
        pending = nil
        decl["note"] = squash(ss[1]) if ss.scan(%r{[ \t]*/\*(.*?)\*/})
        out << decl
      else
        ss.getch
      end
    end
    out
  end

  def self.squash(comment)
    comment.gsub(/\s+/, " ").strip
  end

  def self.resolve(value, map, depth = 0)
    return value if depth > 8

    value.gsub(/var\((--[\w-]+)\)/) { map.key?(Regexp.last_match(1)) ? resolve(map[Regexp.last_match(1)], map, depth + 1) : Regexp.last_match(0) }
  end
end

module RubimaTypeset
  # 組と、本文の中から拾う語彙。css は Nokogiri の CSS セレクタ、siblings はその後ろに続けて抜く要素の数
  # （見出しの後の段落のように、間合いごと見せたい物）。ok は拾う条件の上乗せ（大きすぎる・空っぽの物を避ける）。
  # 記事は新しい順に見て、最初に当たった一つを使う。号の index は見ない
  GROUPS = [
    { "title" => "見出し", "items" => [
      { "key" => "h2", "label" => "h2（節）", "css" => "h2", "siblings" => 1 },
      { "key" => "h3", "label" => "h3", "css" => "h3", "siblings" => 1 },
      { "key" => "h4", "label" => "h4", "css" => "h4", "siblings" => 1 },
      { "key" => "h5", "label" => "h5", "css" => "h5", "siblings" => 1 },
      { "key" => "heading-icon", "label" => "話者アイコンつきの見出し（.heading-icon）", "css" => "h2:has(img), h3:has(img), h4:has(img)", "siblings" => 1, "ok" => ->(n) { !n.text.strip.empty? } },
    ] },
    { "title" => "地の文", "items" => [
      { "key" => "p", "label" => "段落", "css" => "p", "siblings" => 1, "ok" => ->(n) { n.element_children.empty? && n.text.size.between?(120, 400) && n.next_element&.name == "p" } },
      { "key" => "inline", "label" => "文中のリンク・code", "css" => "p", "ok" => ->(n) { n.at_css("a") && n.at_css("code") && n.text.size.between?(60, 400) } },
      { "key" => "strong", "label" => "強調（strong・em）", "css" => "p", "ok" => ->(n) { n.at_css("strong") && n.text.size.between?(60, 400) } },
    ] },
    { "title" => "並べる", "items" => [
      { "key" => "ul", "label" => "箇条書き（入れ子）", "css" => "ul:has(li ul)", "ok" => ->(n) { n.css("li").size <= 12 && n.ancestors("table, .footnotes").empty? } },
      { "key" => "ol", "label" => "番号つき", "css" => "ol", "ok" => ->(n) { n.css("li").size.between?(3, 8) && n.ancestors(".footnotes").empty? } },
      { "key" => "dl", "label" => "定義の並び・対話（dl）", "css" => "dl", "ok" => ->(n) { n.css("dt").size.between?(2, 6) && !n.at_css("dt").text.strip.start_with?("聞き手") } },
      { "key" => "rec-note", "label" => "インタビューの収録メモ（最初の dt が「聞き手」の dl。JS が .rec-note を付ける）", "css" => "dl", "ok" => ->(n) { n.first_element_child&.name == "dt" && n.first_element_child.text.strip.start_with?("聞き手") } },
      { "key" => "table", "label" => "表", "css" => "table", "ok" => ->(n) { n.css("tr").size.between?(3, 10) && n.css("th").any? } },
    ] },
    { "title" => "引用とコード", "items" => [
      { "key" => "blockquote", "label" => "引用", "css" => "blockquote", "ok" => ->(n) { n.text.strip.size.between?(40, 500) } },
      { "key" => "code-ruby", "label" => "コードの板（Ruby の色分け）", "css" => "div.language-ruby.highlighter-rouge", "ok" => ->(n) { n.text.lines.size.between?(6, 24) } },
      { "key" => "code-plain", "label" => "コードの板（色分けなし）", "css" => "pre", "ok" => ->(n) { n.parent.name != "div" && n["class"].to_s.empty? && n.text.lines.size.between?(3, 15) } },
      { "key" => "screen", "label" => "端末の画面（pre.screen）", "css" => "pre.screen", "ok" => ->(n) { n.text.lines.size <= 15 } },
    ] },
    { "title" => "写真", "items" => [
      { "key" => "photo", "label" => "写真一枚", "css" => "p:has(img)", "ok" => ->(n) { n.text.strip.empty? && n.css("img").size == 1 && n.at_css("img")["class"].nil? } },
      { "key" => "photo-row", "label" => "写真だけの段落（.photo-row）", "css" => "p:has(img + img)", "ok" => ->(n) { n.text.strip.empty? && n.css("img").size.between?(2, 4) && n.css("img[class]").empty? } },
      { "key" => "book", "label" => "書影の回り込み（img.right）", "css" => "p:has(img.right)", "siblings" => 1 },
    ] },
    { "title" => "脚注・区切り・埋め込み", "items" => [
      { "key" => "footnote", "label" => "脚注", "css" => "p:has(sup[role=doc-noteref])", "footnotes" => true, "ok" => ->(n) { n.css("sup[role=doc-noteref]").size == 1 && n.text.size < 300 } },
      { "key" => "hr", "label" => "区切りの罫（hr）", "css" => "hr", "siblings" => 1, "prev" => true, "ok" => ->(n) { n.next_element&.name == "p" && n.previous_element&.name == "p" } },
      { "key" => "iframe", "label" => "埋め込み（iframe）", "css" => "iframe[src*='youtube']" },
    ] },
  ].freeze

  def self.groups(site, page)
    require "nokogiri"
    posts = site.posts.docs.reject { |d| Array(d.data["tags"]).include?("index") }.reverse
    parsed = {}
    doc_of = ->(post) { parsed[post] ||= Nokogiri::HTML5.fragment((post.data["article_content"] || post.content).to_s) }
    base = Array.new(page.url.count("/") - 1, "..").join("/")

    GROUPS.map do |g|
      items = g["items"].map do |item|
        hit = nil
        posts.each do |post|
          node = doc_of.call(post).css(item["css"]).find { |n| item["ok"].nil? || item["ok"].call(n) }
          next unless node

          hit = [post, node]
          break
        end
        next item.slice("key", "label").merge("html" => nil) unless hit

        post, node = hit
        nodes = [node]
        nodes.unshift(node.previous_element) if item["prev"]
        (item["siblings"] || 0).times { nodes << nodes.last.next_element if nodes.last&.next_element }
        html = nodes.compact.map { |n| n.to_html }.join("\n")
        if item["footnotes"]
          ref = node.at_css("sup[role=doc-noteref] a")&.[]("href").to_s.delete_prefix("#")
          li = doc_of.call(post).at_css(".footnotes li[id='#{ref}']")
          html += %(\n<div class="footnotes" role="doc-endnotes"><ol>#{li&.to_html}</ol></div>) if li
        end
        item.slice("key", "label").merge("html" => relink(html, post.url, base), "title" => post.data["title"].to_s, "url" => post.url)
      end
      { "title" => g["title"], "items" => items }
    end
  end

  # 抜いた HTML の相対の src / href を、記事の場所から見本のページの場所へ付け替える。画像は遅れて読ませる
  def self.relink(html, post_url, base)
    frag = Nokogiri::HTML5.fragment(html)
    frag.css("[src], [href]").each do |el|
      %w[src href].each do |attr|
        v = el[attr]
        next if v.nil? || v.empty? || v.start_with?("#", "//", "data:", "mailto:") || v.match?(/\A[a-z][a-z0-9+.-]*:/i)

        el[attr] = base + URI.join("http://x#{post_url}", v).path
      end
    end
    frag.css("img").each { |img| img["loading"] = "lazy"; img["decoding"] = "async" }
    frag.css("iframe").each { |f| f["loading"] = "lazy" }
    frag.to_html
  end
end

Jekyll::Hooks.register :site, :after_init do |site|
  next unless RubimaParts.enabled?

  proto = File.join(site.source, "proto")
  others = Dir.children(proto).reject { |n| n == "index.html" || RubimaParts::SHOWCASES.include?(n) }.map { |n| "proto/#{n}" }
  RubimaParts::SHOWCASES.each do |dir|
    others += Dir.children(File.join(proto, dir)).reject { |n| n == "index.html" }.map { |n| "proto/#{dir}/#{n}" }
  end
  site.exclude = site.exclude - ["proto"] + others
  site.config["parts_groups"] = RubimaParts.groups(File.read(File.join(site.source, "DESIGN.md"), encoding: "UTF-8"))
  site.config["token_groups"] = RubimaTokens.groups(File.read(File.join(site.source, "css", "renewal.css"), encoding: "UTF-8"))
  site.config["typeset_count"] = RubimaTypeset::GROUPS.sum { |g| g["items"].size }
end

# 記事はページより先に描かれるので、見本のページを描く直前には記事の本文の HTML が揃っている
Jekyll::Hooks.register :pages, :pre_render do |page, payload|
  next unless RubimaParts.enabled? && page.data["showcase"] == "typeset"

  groups = RubimaTypeset.groups(page.site, page)
  page.data["typeset_groups"] = groups
  payload["page"]["typeset_groups"] = groups
end
