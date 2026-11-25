# 旧 Hotlinks・対談の「__名前__ 発言」（名前を太字にして発言を続けた段落）を、0058 号以降の Hotlinks と同じ
# 定義リスト（名前 = dt・発言 = dd）に書き換える。字は一字も変えない（太字の印 __ を外して、名前を dt の行に分けるだけ）。
#
#   bundle exec ruby tools/talk_dl.rb 0045-0054            # 直す予定を数えるだけ（dry-run・既定）
#   bundle exec ruby tools/talk_dl.rb 0045-0054 --write    # md を書き換える
#   bundle exec ruby tools/talk_dl.rb all --verbose        # 全号を数えて、気になる所を一か所ずつ出す
#
# 決まりごと:
#   - 「__名前__ 」で始まる段落が 20 以上ある記事だけを対話の記事とみなす（地の文の頭がたまたま太字の記事は触らない）
#   - 段落の途中の行が「__名前__ 」で始まっていたら、そこで次の発言に割る
#   - 発言の段落の尻にくっついた写真だけの行・Liquid だけの行（{% isbn_image_right … %} 等）は、発言から出して独立の段落にする
#     （旧 Hiki の回り込みの名残。dd の中に入れると写真が発言の中に埋まる）。発言の途中の写真は「人の目」に出して dd の中に残す
#   - 名前の誤字（koirhiroo 等）は直さない
#   - 書き換えの前後を kramdown で HTML にして、字（タグと空白を除いた中身）が一字も変わっていないか確かめる。変わる記事は書かない
#
# 先に tools/float_scars.rb を流しておくこと（発言の直後の「: ![写真]」はあちらが段落に割る）。何度流しても結果は変わらない。

require "yaml"
require "date"
require "kramdown"

ROOT = File.expand_path("..", __dir__)
MIN_TALKS = 20

args = ARGV.dup
WRITE = args.delete("--write")
VERBOSE = args.delete("--verbose")
abort "使い方: ruby tools/talk_dl.rb <0045 | 0045-0054 | all | path...> [--write] [--verbose]" if args.empty?

def files_for(arg)
  all = Dir[File.join(ROOT, "articles/*/_posts/*.md")].sort
  case arg
  when "all" then all
  when /\A(\d{4})-(\d{4})\z/
    r = ($1..$2)
    all.select { |f| r.cover?(f[%r{articles/(\d{4})/}, 1].to_s) }
  when /\A\d{4}\z/ then all.select { |f| f.include?("articles/#{arg}/") }
  else
    path = File.expand_path(arg)
    File.file?(path) ? [path] : abort("見つからない: #{arg}")
  end
end

FILES = args.flat_map { |a| files_for(a) }.uniq

TALK = /\A__([^_\s][^_]{0,19}?)__[ \t　]+(\S.*)\z/m # 「__名前__ 発言」
IMG_LINE = /\A\s{0,3}(\[)?!\[[^\]]*\]\([^)]*\)(?(1)\]\([^)]*\))\s*(?:<br\s*\/?>)?\s*\z/i
LIQUID_ONLY = /\A\s*\{%.*%\}\s*\z/
BLOCKY = /\A(?:\d+\.\s|[-*+]\s|#|>|:|\||~~~|```| {4})/ # dd の頭に来ると別の組みに化ける字

def blank?(l) = l.nil? || l.strip.empty?

def code_mask(lines)
  fence = nil
  hl = false
  lines.map do |l|
    if hl
      hl = false if l =~ /\{%\s*endhighlight\s*%\}/
      next true
    end
    if fence
      fence = nil if l.strip.start_with?(fence)
      next true
    end
    if l =~ /\A\s{0,3}(```|~~~)/
      fence = $1
      next true
    end
    if l =~ /\{%\s*highlight\b/
      hl = true unless l =~ /\{%\s*endhighlight\s*%\}/
      next true
    end
    false
  end
end

# 本文を段落（空行で区切った行の塊）に分ける。コードの中は一つの塊として素通し
def paragraphs(lines)
  mask = code_mask(lines)
  out = []
  cur = []
  lines.each_with_index do |l, i|
    if !mask[i] && blank?(l)
      out << [:para, cur] unless cur.empty?
      out << [:blank, [l]]
      cur = []
    else
      cur << [l, mask[i]]
    end
  end
  out << [:para, cur] unless cur.empty?
  out
end

def talk_para?(para) = !para[0][1] && para[0][0].match?(TALK)

def convert(src)
  m = src.match(/\A(---\n.*?\n---\n)(.*)\z/m) or return [src, 0, []]
  head, body = m[1], m[2]
  blocks = paragraphs(body.lines)
  # 写真・Liquid だけの行のすぐ下から発言が始まる段落（旧 Hiki の回り込みの名残）は、写真を独立の段落として前に出す
  blocks = blocks.flat_map do |kind, para|
    next [[kind, para]] unless kind == :para
    k = para.index { |l, code| code || !(l.match?(IMG_LINE) || l.match?(LIQUID_ONLY)) }
    next [[kind, para]] unless k&.positive? && !para[k][1] && para[k][0].match?(TALK)
    [[:para, para[0...k]], [:blank, ["\n"]], [:para, para[k..]]]
  end
  talks = blocks.count { |k, p| k == :para && talk_para?(p) }
  return [src, 0, []] if talks < MIN_TALKS

  eyes = []
  n = 0
  line_no = head.lines.size
  out = []
  blocks.each do |kind, para|
    if kind == :blank || !talk_para?(para)
      out.concat(kind == :blank ? para : para.map(&:first))
      line_no += para.size
      next
    end
    # 発言ごとに割る
    entries = []
    para.each do |l, _|
      if l.match?(TALK) || entries.empty?
        entries << [l]
      else
        entries.last << l
      end
    end
    # 最後の発言の尻の写真・Liquid だけの行を外に出す
    tail = []
    last = entries.last
    tail.unshift(last.pop) while last.size > 1 && (last.last.match?(IMG_LINE) || last.last.match?(LIQUID_ONLY))
    pieces = entries.map do |e|
      name, said = e[0].match(TALK).values_at(1, 2)
      eyes << "#{line_no + 1}行目 発言の頭が組みに化けそう: #{said.strip[0, 30].inspect}" if said.match?(BLOCKY)
      e.drop(1).each { |c| eyes << "#{line_no + 1}行目 発言の途中に写真・Liquid の行: #{c.strip[0, 40].inspect}" if c.match?(IMG_LINE) || c.match?(LIQUID_ONLY) }
      n += 1
      # 名前が「----」だけ（名無しの聞き手）だと dt の行が罫線（hr）に化ける。尻の一字だけ \ で逃がす（出る字は同じ「—-」）
      name = "#{name[0..-2]}\\#{name[-1]}" if name.match?(/\A[-=*_ ]+\z/)
      # 発言の頭が組みの印（「+ の挙動は…」の + 等）だと、dd の中で箇条書き等に化ける。印の一字を \ で逃がす（出る字は同じ）。
      # 「1. 」は点を逃がす。逃がしたら字の比べで確かめるので、人の目には出さない（0020 Hotlinks・2026-11-24）
      if said.match?(BLOCKY)
        escaped = said.sub(/\A(\d+)\.(?=\s)/, '\1\\.').sub(/\A([-*+#>:|~`])/, '\\\\\1')
        if escaped != said
          eyes.pop
          said = escaped
        end
      end
      ["#{name}\n", ": #{said}", *e.drop(1)]
    end
    pieces.each_with_index do |pc, i|
      out << "\n" if i.positive?
      out.concat(pc)
    end
    tail.each { |t| out << "\n" << t }
    line_no += para.size
  end
  [head + out.join, n, eyes]
end

# kramdown で HTML にして、タグと空白を除いた字だけを比べる（太字の印 __ が消えるぶんは HTML では元々出ない）
def text_of(md)
  body = md.sub(/\A---\n.*?\n---\n/m, "")
  html = Kramdown::Document.new(body, input: "GFM", hard_wrap: false).to_html
  html.gsub(/<[^>]*>/, "").gsub(/&[a-z#0-9]+;/i) { |e| e }.gsub(/[[:space:]]+/, "")
end

total = 0
touched = 0
FILES.each do |f|
  src = File.read(f)
  dst, n, eyes = convert(src)
  next if n.zero?
  rel = f.sub("#{ROOT}/", "")
  same = text_of(src) == text_of(dst)
  puts "#{rel}: 発言 #{n}" + (same ? "" : " ⚠ 書き換えると字が変わる——書かない") + (eyes.empty? ? "" : "・人の目 #{eyes.size}")
  eyes.each { |e| puts "    人の目: #{e}" } if VERBOSE
  next unless same
  total += n
  touched += 1
  File.write(f, dst) if WRITE && dst != src
end

puts
puts "#{WRITE ? "直した" : "直す予定"}（#{FILES.size} 本を見た）: #{touched} 本 発言 #{total}"
