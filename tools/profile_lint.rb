# 著者・登場する人の紹介文（文末の著者枠）の崩れを洗い出す（PR #109 のコメント 2026-11-17 / Issue #101）。
# 焼いた _site を読む。md は読まない（frontmatter の profile も、本文から切り出した著者節も、表示された形で見る）。
#
#   bundle exec jekyll build && bundle exec ruby tools/profile_lint.rb            # _site を見る
#   bundle exec ruby tools/profile_lint.rb path/to/_site --tsv out.tsv            # 一件一行の TSV も書く
#
# 崩れ（直す）  … 紹介文の中の表・見出し・Hiki の残り・生の Markdown / Liquid / HTML が字のまま見えるもの
# 見ておく     … 崩れとは限らないが、著者枠の見た目が他と揃わないもの（長い・画像・定義リスト・人ごとに割れなかった節）
# 崩れが一件でもあれば終了コード 1（あとで check_renewal.rb に組み込む時の口）

require "nokogiri"

args = ARGV.dup
TSV = (i = args.index("--tsv")) ? args.slice!(i, 2).last : nil
SITE = File.expand_path(args.first || "_site")

RULES = {
  # 崩れ
  "table"    => [:broken, "表になっている（縦棒 | が表の区切りに読まれた等）"],
  "heading"  => [:broken, "見出しが入っている"],
  "hiki"     => [:broken, "Hiki の書き方が字のまま（行頭の「: 」「!」、[[…]]、''…''）"],
  "markdown" => [:broken, "Markdown が字のまま（**、](、__）"],
  "liquid"   => [:broken, "Liquid が字のまま（{{ / {%）"],
  "html"     => [:broken, "HTML のタグが字のまま（<br> 等が見えている）"],
  "hr"       => [:broken, "横線が入っている"],
  "pre"      => [:broken, "コードの枠が入っている"],
  # 見ておく
  "long"     => [:look, "長い（400 字超）"],
  "blocks"   => [:look, "段落・箇条書きが 4 つ以上"],
  "img"      => [:look, "画像が残っている（顔の無い人の写真・図）"],
  "dl"       => [:look, "定義リスト（Hiki の「:」の名残の組み方）"],
  "bare_url" => [:look, "URL がそのままリンクの字になっている"],
  "shared"   => [:look, "人ごとに割れず、節ごと一つの塊で出ている"],
}.freeze

def text_of(node)
  node.xpath(".//text()[not(ancestor::code) and not(ancestor::pre)]").map(&:text).join
end

def lint(node)
  found = []
  text = text_of(node)
  found << "table" if node.at_css("table")
  found << "heading" if node.at_css("h1, h2, h3, h4, h5, h6")
  found << "hiki" if text.match?(/^\s*[:!]\s|\[\[.+?\]\]|''.+?''/)
  found << "markdown" if text.match?(/\*\*|\]\(|(?<![A-Za-z0-9])__(?=\S)/)
  found << "liquid" if text.match?(/\{\{|\{%/)
  found << "html" if text.match?(%r{</?[a-z][a-z0-9]*(?:\s[^<>]*)?/?>}i)
  found << "hr" if node.at_css("hr")
  found << "pre" if node.at_css("pre")
  found << "long" if text.gsub(/\s+/, "").size > 400
  found << "blocks" if node.xpath("./p | ./ul | ./ol | ./dl | ./blockquote | ./div").size >= 4
  found << "img" if node.at_css("img")
  found << "dl" if node.at_css("dl")
  found << "bare_url" if node.css("a").any? { |a| a.text.strip.match?(%r{\Ahttps?://}) }
  found
end

rows = []
pages = Dir[File.join(SITE, "articles", "**", "*.html")].sort
pages.each do |path|
  doc = Nokogiri::HTML(File.read(path))
  url = path.sub(SITE, "")
  title = doc.at_css("title")&.text.to_s.sub(/ - Rubyist Magazine\z/, "")
  doc.css(".author-entry").each do |entry|
    note = entry.at_css(".author-note") or next
    name = entry.at_css(".sign-name > span")&.text.to_s.strip
    lint(note).each { |r| rows << [r, url, title, name, text_of(note).gsub(/\s+/, " ").strip[0, 80]] }
  end
  doc.css(".author-note-shared").each do |note|
    (["shared"] + lint(note)).each { |r| rows << [r, url, title, "（節ごと）", text_of(note).gsub(/\s+/, " ").strip[0, 80]] }
  end
end

notes = pages.sum { |p| File.read(p).scan(/class="article-body author-note(?:-shared)?"/).size }
puts "紹介文 #{notes} 件を見た（#{SITE.sub("#{Dir.pwd}/", '')}）"
%i[broken look].each do |level|
  puts "", (level == :broken ? "## 崩れ（直す）" : "## 見ておく")
  RULES.select { |_, (l, _)| l == level }.each do |rule, (_, label)|
    hits = rows.select { |r| r[0] == rule }
    next if hits.empty?

    puts "", "### #{rule} — #{label}: #{hits.size} 件"
    hits.first(8).each { |_, url, title, name, snip| puts "- #{url} #{name}「#{snip}」" }
    puts "- …ほか #{hits.size - 8} 件" if hits.size > 8
  end
end

if TSV
  File.write(TSV, (["rule\tlevel\turl\ttitle\tname\tsnippet"] + rows.map { |r| [r[0], RULES[r[0]][0], *r[1..]].join("\t") }).join("\n") + "\n")
  puts "", "→ #{TSV}"
end
exit(rows.any? { |r| RULES[r[0]][0] == :broken } ? 1 : 0)
