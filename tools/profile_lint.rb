# 著者・登場する人の紹介文（文末の著者枠）の崩れを洗い出す（PR #109 のコメント 2026-11-17 / Issue #101・#110）。
# 焼いた _site を読む。md は読まない（frontmatter の profile も、本文から切り出した著者節も、表示された形で見る）。
#
#   bundle exec jekyll build && bundle exec ruby tools/profile_lint.rb            # _site を見る
#   bundle exec ruby tools/profile_lint.rb path/to/_site --tsv out.tsv            # 一件一行の TSV も書く
#
# 崩れ（直す）  … 紹介文の中の表・見出し・Hiki の残り・生の Markdown / Liquid / HTML が字のまま見えるもの、行き先の無いリンク・画像
# 見ておく     … 崩れとは限らないが、著者枠の見た目が他と揃わないもの（長い・画像・定義リスト・人ごとに割れなかった節）
# 崩れが一件でもあれば終了コード 1。check_renewal.rb も同じ規則で崩れを落とす（ProfileLint.scan）

require "nokogiri"
require "uri"

module ProfileLint
  RULES = {
    # 崩れ
    "table"    => [:broken, "表になっている（縦棒 | が表の区切りに読まれた等）"],
    "heading"  => [:broken, "見出しが入っている"],
    "hiki"     => [:broken, "Hiki の書き方が字のまま（行頭の「: 」「!」、[[…]]、''…''）"],
    "markdown" => [:broken, "Markdown / kramdown が字のまま（**、](、__、{:、[^）"],
    "liquid"   => [:broken, "Liquid が字のまま（{{ / {%）"],
    "html"     => [:broken, "HTML のタグや文字参照が字のまま（<br>・&amp; 等が見えている）"],
    "hr"       => [:broken, "横線が入っている"],
    "pre"      => [:broken, "コードの枠が入っている"],
    "empty"    => [:broken, "紹介文の枠が空"],
    "anchor"   => [:broken, "ページ内リンクの行き先が無い（脚注の中身が消えた等）"],
    "dead_rel" => [:broken, "サイト内リンクの行き先が無い（base の数え違い等）"],
    "img_404"  => [:broken, "画像のファイルが無い"],
    "credit"   => [:broken, "写真提供のお礼が人の紹介文になっている（節の割り振り違い）"],
    # 見ておく
    "long"     => [:look, "長い（400 字超）"],
    "blocks"   => [:look, "段落・箇条書きが 4 つ以上"],
    "img"      => [:look, "画像が残っている（顔の無い人の写真・図）"],
    "dl"       => [:look, "定義リスト（Hiki の「:」の名残の組み方）"],
    "bare_url" => [:look, "URL がそのままリンクの字になっている"],
    "interwiki" => [:look, "Hiki の InterWiki（ruby-man: 等）のままで行き先が無い（当時のまま残す）"],
    "shared"   => [:look, "人ごとに割れず、節ごと一つの塊で出ている"],
    "shared_heading" => [:look, "節ごとの塊に見出しがある（割れなかった人名・写真提供など）"],
    "dup"      => [:look, "節ごとの塊に、上の書いた人と同じ名前がまた出ている（二重の紹介）"],
  }.freeze

  module_function

  def text_of(node)
    node.xpath(".//text()[not(ancestor::code) and not(ancestor::pre)]").map(&:text).join
  end

  def local_target(page, href)
    target = File.expand_path(URI::DEFAULT_PARSER.unescape(href.split(/[?#]/).first), File.dirname(page))
    href.end_with?("/") ? File.join(target, "index.html") : target
  end

  def lint(node, doc, page)
    found = []
    text = text_of(node)
    found << "table" if node.at_css("table")
    found << "heading" if node.at_css("h1, h2, h3, h4, h5, h6")
    found << "hiki" if text.match?(/^\s*[:!]\s|\[\[.+?\]\]|''.+?''/)
    found << "markdown" if text.match?(/\*\*|\]\(|(?<![A-Za-z0-9])__(?=\S)|\{:|\[\^/)
    found << "liquid" if text.match?(/\{\{|\{%/)
    found << "html" if text.match?(%r{</?[a-z][a-z0-9]*(?:\s[^<>]*)?/?>|&(?:[a-z]+|#\d+);}i)
    found << "hr" if node.at_css("hr")
    found << "pre" if node.at_css("pre")
    found << "empty" if text.strip.empty? && !node.at_css("img")
    found << "long" if text.gsub(/\s+/, "").size > 400
    found << "blocks" if node.xpath("./p | ./ul | ./ol | ./dl | ./blockquote | ./div").size >= 4
    found << "img" if node.at_css("img")
    found << "dl" if node.at_css("dl")
    found << "bare_url" if node.css("a").any? { |a| a.text.strip.match?(%r{\Ahttps?://}) }
    hrefs = node.css("a[href]").map { |a| a["href"] }
    found << "anchor" if hrefs.any? { |h| h.start_with?("#") && h.size > 1 && !doc.at_xpath("//*[@id=#{xpath_string(URI::DEFAULT_PARSER.unescape(h[1..]))}]") }
    found << "interwiki" if hrefs.any? { |h| h.match?(/\A[a-z][\w+.-]*:/i) && !h.match?(/\A(?:https?|mailto|ftp):/i) }
    found << "dead_rel" if hrefs.any? { |h| !h.match?(/\A(?:[a-z][\w+.-]*:|#|\/\/)/i) && !File.file?(local_target(page, h)) }
    found << "img_404" if node.css("img[src]").any? { |img| !img["src"].match?(%r{\A(?:https?:)?//|\Adata:}i) && !File.file?(local_target(page, img["src"])) }
    found
  end

  def xpath_string(s)
    s.include?("'") ? "concat('#{s.split("'").join("', \"'\", '")}')" : "'#{s}'"
  end

  # [[規則, URL, 題, 名前, 抜粋], ...] と、見た紹介文の数を返す
  def scan(site)
    rows = []
    notes = 0
    Dir[File.join(site, "articles", "**", "*.html")].sort.each do |path|
      doc = Nokogiri::HTML(File.read(path))
      url = path.delete_prefix(site)
      title = doc.at_css("title")&.text.to_s.sub(/ - Rubyist Magazine\z/, "")
      snip = ->(note) { text_of(note).gsub(/\s+/, " ").strip[0, 80] }
      names = []
      doc.css(".author-entry").each do |entry|
        name = entry.at_css(".sign-name > span")&.text.to_s.strip
        names << name
        note = entry.at_css(".author-note") or next
        notes += 1
        found = lint(note, doc, path)
        found << "credit" if text_of(note).match?(/写真(?:の|を)?提供/)
        found.each { |r| rows << [r, url, title, name, snip.call(note)] }
      end
      doc.css(".author-note-shared").each do |note|
        notes += 1
        found = ["shared"] + lint(note, doc, path).map { |r| r == "heading" ? "shared_heading" : r }
        found << "dup" if names.any? { |n| n.size >= 2 && note.text.include?(n) }
        found.each { |r| rows << [r, url, title, "（節ごと）", snip.call(note)] }
      end
    end
    [rows, notes]
  end

  def broken?(row)
    RULES.fetch(row[0])[0] == :broken
  end
end

if $PROGRAM_NAME == __FILE__
  args = ARGV.dup
  tsv = (i = args.index("--tsv")) ? args.slice!(i, 2).last : nil
  site = File.expand_path(args.first || "_site")
  rows, notes = ProfileLint.scan(site)

  puts "紹介文 #{notes} 件を見た（#{site.sub("#{Dir.pwd}/", '')}）"
  %i[broken look].each do |level|
    puts "", (level == :broken ? "## 崩れ（直す）" : "## 見ておく")
    ProfileLint::RULES.select { |_, (l, _)| l == level }.each do |rule, (_, label)|
      hits = rows.select { |r| r[0] == rule }
      next if hits.empty?

      puts "", "### #{rule} — #{label}: #{hits.size} 件"
      hits.first(8).each { |_, url, _title, name, snip| puts "- #{url} #{name}「#{snip}」" }
      puts "- …ほか #{hits.size - 8} 件" if hits.size > 8
    end
  end

  if tsv
    File.write(tsv, (["rule\tlevel\turl\ttitle\tname\tsnippet"] + rows.map { |r| [r[0], ProfileLint::RULES[r[0]][0], *r[1..]].join("\t") }).join("\n") + "\n")
    puts "", "→ #{tsv}"
  end
  exit(rows.any? { |r| ProfileLint.broken?(r) } ? 1 : 0)
end
