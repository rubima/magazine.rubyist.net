# frozen_string_literal: true

# 試作サイトの見本（入口 proto/index.html・部品見本 proto/parts/index.html・トークン一覧 proto/tokens/index.html）を組む。
# 試作サイト（Cloudflare のビルド。環境変数 WORKERS_CI）と、手元の RUBIMA_PARTS=1（proto/parts/build.rb が立てる）の時だけ動く。
# 本家のビルドと check_renewal では何もしない。
#   - exclude から proto を外し、proto の中は入口と見本の index.html だけを組む（ほかの試作と build.rb は写さない）
#   - DESIGN.md「共通の部品」の表を読んで site.parts_groups に配る（組の名前・部品名 key・名前・使う所・決め事）。
#     key は名前の欄の最初の `…`。見本の側（proto/parts/index.html）はこれで case を引く
#   - css/renewal.css の :root を読んで site.token_groups に配る（RubimaTokens.groups の頭のコメント）
# jekyll serve は _plugins の変更を拾わず、表も CSS も立ち上げた時に一度だけ読むので、ここか DESIGN.md の表か :root を直したら serve を立て直す。
require "cgi"
require "strscan"

module RubimaParts
  SHOWCASES = %w[parts tokens].freeze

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
end
