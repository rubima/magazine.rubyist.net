# 旧 Hiki レイアウト（写真を float で回り込ませる組み）の名残を記事 md から拭う。
#
#   bundle exec ruby tools/float_scars.rb 0045-0054            # 直す予定を数えるだけ（dry-run・既定）
#   bundle exec ruby tools/float_scars.rb 0045-0054 --write    # md を書き換える
#   bundle exec ruby tools/float_scars.rb all                  # 全号を数える（0045 / 0045-0054 / all / ファイルのパスを並べて渡せる）
#   bundle exec ruby tools/float_scars.rb 0045 --verbose       # 一か所ずつ行番号つきで出す
#   bundle exec ruby tools/float_scars.rb all --only=heading   # 傷の種類を絞る（dl,colon,br,heading,hr,fn をカンマで）
#
# 拭う傷は六つ（どれも機械で決め打ちできる形だけ。迷う形は「人の目」に出して触らない）:
#   dl      写真の次の行が「: 」だけ → kramdown が写真を dt・空の dd の定義リストにする（画面に「:」と空の箱が出る）。
#           その「:」の行を消す。写真は一枚ずつの段落になる。写真以外の後ろの「: 」（API の一覧などの本物の dl）は触らない
#   colon   見出し・罫線（----）・Liquid だけの行の次が「: ![写真](…)」→ dt の無い dd になれず、段落の頭に「:」が出る。行頭の「: 」だけ落とす。
#           写真（リンク包みも可）で始まる行だけ。見出しの後ろの「: 文」は「人の目」に出して残す
#   br      <br /> や全角空白だけの行が続く塊（回り込みを解くための空きの連打。空の段落に見える）。塊の空きが 2 つ以上なら塊ごと消す。
#           一つだけの行は、上か下の一番近い（空行でない）行が写真なら消す（写真の前後の回り込み解除）。それ以外は「人の目」に出して残す。
#           文の行末の <br />（Hiki の改行）は文中の改行なので触らない
#   heading 本文の頭の h2 がページの題と同じ（{% post_title … %}、または title / short_title と同じ字）なら消す。
#           消した後、次の h2 より前にある見出し（題の下の「はじめに」など）が全部 h3 より深ければ、一番浅いものが h2 になるまで上げる。
#           h2 が一つも残らなければ全体が対象になる。題のすぐ下が h2 の記事・h1 のある記事・setext 見出しのある記事は上げない
#   hr      Hiki の罫線「----」（ちょうど 4 つ）が上の行に空行なしでくっついている → kramdown は上の行を setext の h2 にする
#           （写真や「本当にありがとうございました。」が見出しになって柱の目次に並ぶ）か、上の段落の続きの字「—-」にする。
#           罫線の前に空行を一つ入れて hr に戻す（0037 RubyOnSouthAmerica 等。2026-11-23）
#   fn      脚注の定義「[^n]: …」の次の行が字下げ無しの続き（割れた URL・コマンド等）→ kramdown がそれ以降の定義を飲み込み、
#           本文の [^n+1] から先が生の字で出る。続きの行を 4 字下げて定義の中に戻し、次の定義との間に空行を置く（0037 / 0038 Hotlinks 等。2026-11-23）
#
# 本文（frontmatter より下）だけを見る。``` / ~~~ / {% highlight %} の中と字下げ 4 つ以上の行は触らない。
# 何度流しても結果は変わらない（直した後の md にはもう当たらない）。

require "yaml"
require "date"

ROOT = File.expand_path("..", __dir__)
KINDS = %w[dl colon br heading hr fn].freeze

args = ARGV.dup
WRITE = args.delete("--write")
VERBOSE = args.delete("--verbose")
only = args.find { |a| a.start_with?("--only=") }
args.delete(only) if only
ONLY = only ? only.sub("--only=", "").split(",") : KINDS
abort "知らない種類: #{(ONLY - KINDS).join(",")}" unless (ONLY - KINDS).empty?
abort "使い方: ruby tools/float_scars.rb <0045 | 0045-0054 | all | path...> [--write] [--verbose] [--only=dl,colon,br,heading,hr,fn]" if args.empty?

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

IMG_LINE = /\A\s{0,3}(\[)?!\[[^\]]*\]\([^)]*\)(?(1)\]\([^)]*\))\s*\z/ # 写真だけの行（リンク包みも可）
SPACER = /\A\s{0,3}(?:<br\s*\/?>|　|&nbsp;|[ \t])*(?:<br\s*\/?>|　|&nbsp;)(?:<br\s*\/?>|　|&nbsp;|[ \t])*\s*\z/i # <br> と全角空白だけの行

# 空きの行の目方: <br> は一つずつ、<br> の無い全角空白だけの行は一行で一つ
def spacer_units(l) = (n = l.scan(/<br/i).size).positive? ? n : 1
EMPTY_DD = /\A:\s*\z/
HR = /\A {0,3}(?:(?:-[ \t]*){3,}|(?:\*[ \t]*){3,}|(?:_[ \t]*){3,})\s*\z/ # 後方参照は Regexp.union で番号がずれるので使わない
LIQUID_ONLY = /\A\s*\{%.*%\}\s*\z/
NO_DT = Regexp.union(/\A(\#{1,6})\s/, HR, LIQUID_ONLY) # この行の次の「: 」は dt を持てない（段落の頭に「:」が出る）
ATX = /\A(\#{1,6})(\s+)(.*?)\s*\z/
POST_TITLE = /\A(?:\[WIP\]\s*)?\{%\s*post_title\s[^%]*%\}\s*\z/

def norm(s) = s.to_s.gsub(/[[:space:]]+/, "")

def near_title?(n, t)
  return false if n.size < 8 # 「編集後記」「書籍紹介」のような短い字は節の見出しのこともあるので題とみなさない
  return true if t.include?(n) || n.include?(t)
  pre = n.each_char.zip(t.each_char).take_while { |a, b| a == b }.size
  pre >= [6, (n.size * 0.6).ceil].max
end

# 触ってはいけない行（コードの中）の印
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
    l =~ /\A(?: {4}|\t)/ && !l.strip.empty? # 字下げのコード（雑に。消す対象は全部字下げ 3 以下）
  end
end

def blank?(l) = l.nil? || l.strip.empty?

# 消す行の集合を受けて、まわりの空行を整える（塊の両側が空行なら片方を落とす・両側が文なら空行一つに置き換える）
def apply_deletions(lines, del)
  out = []
  i = 0
  while i < lines.size
    unless del[i]
      out << lines[i]
      i += 1
      next
    end
    j = i
    loop do
      j += 1 while j < lines.size && del[j]
      k = j
      k += 1 while k < lines.size && blank?(lines[k])
      break unless k < lines.size && del[k]
      j = k
    end
    before = out.last
    after = lines[j]
    if !blank?(before) && !blank?(after) && !before.nil? && !after.nil?
      out << "\n"
    elsif blank?(before) && blank?(after) && !after.nil?
      j += 1 # 空行が二つ並ぶので後ろを落とす
    end
    i = j
  end
  out
end

def fix(src, title_keys)
  m = src.match(/\A(---\n.*?\n---\n)(.*)\z/m) or return [src, {}, []]
  head, body = m[1], m[2]
  lines = body.lines
  mask = code_mask(lines)
  hits = Hash.new { |h, k| h[k] = [] }
  eyes = []
  del = {}

  if ONLY.include?("dl")
    lines.each_with_index do |l, i|
      next if mask[i] || i.zero?
      next unless l.match?(EMPTY_DD) && lines[i - 1].match?(IMG_LINE)
      del[i] = true
      hits["dl"] << i
    end
  end

  if ONLY.include?("colon")
    lines.each_with_index do |l, i|
      next if mask[i] || i.zero? || mask[i - 1]
      next unless l =~ /\A:[ \t]+(\S.*)\z/m
      body = $1
      prev = lines[i - 1]
      unless prev.match?(NO_DT)
        next unless body.match?(/\A\[?!\[/)
        if blank?(prev) || prev.match?(EMPTY_DD) || (prev =~ /\A:[ \t]+(\S.*)/ && !$1.match?(/\A\[?!\[/))
          eyes << "colon #{head.lines.size + i + 1}行目 「: 写真」の前が #{prev.strip[0, 30].inspect}（本物の dl の続きかもしれないので触らない）"
          next
        end
        # 文（または前の写真）にくっついた「: 写真」→ 写真を独立の段落にする。間の <br /> だけの行は消す
        if prev.match?(SPACER) && i >= 2 && !blank?(lines[i - 2])
          del[i - 1] = true
          lines[i] = l.sub(/\A:[ \t]+/, "")
        else
          lines[i] = "\n" + l.sub(/\A:[ \t]+/, "")
        end
        hits["colon"] << i
        next
      end
      if body.match?(/\A\[?!\[/)
        lines[i] = l.sub(/\A:[ \t]+/, "")
        hits["colon"] << i
      else
        eyes << "colon #{head.lines.size + i + 1}行目 見出しの後の「: 文」（#{body.strip[0, 30].inspect}）"
      end
    end
  end

  if ONLY.include?("br")
    i = 0
    while i < lines.size
      unless !mask[i] && lines[i].match?(SPACER)
        i += 1
        next
      end
      run = [i]
      j = i + 1
      loop do
        k = j
        k += 1 while k < lines.size && blank?(lines[k])
        break unless k < lines.size && !mask[k] && lines[k].match?(SPACER)
        run << k
        j = k + 1
      end
      count = run.sum { |r| spacer_units(lines[r]) }
      (run.first..run.last).each { |r| del[r] = true unless del[r] }
      hits["br"] << [run.first, count]
      i = run.last + 1
    end
  end

  if ONLY.include?("hr")
    lines.each_with_index do |l, i|
      next if mask[i] || i.zero? || mask[i - 1]
      next unless l.match?(/\A----[ \t]*\n?\z/) && !blank?(lines[i - 1])
      lines[i] = "\n" + l
      hits["hr"] << i
    end
  end

  if ONLY.include?("fn")
    fn_def = /\A\n?\[\^[^\]]+\]:/ # 前の定義の直しで頭に空行を足された定義も拾う
    lines.each_with_index do |l, i|
      next if mask[i] || !l.match?(fn_def)
      j = i + 1
      # 続きの行: 字下げ無し・字下げ 1〜3（署名や AA。0009 Hotlinks）・字下げ 4 以上（kramdown はもう続きと読む）
      j += 1 while j < lines.size && !blank?(lines[j]) && !lines[j].match?(fn_def) &&
                   (!mask[j] || lines[j].match?(/\A(?: {4}|\t)/))
      # 崩れるのは続きの行の直後に次の定義が来る時だけ（最後の定義・空行で終わる定義は kramdown が正しく読む）
      next unless j > i + 1 && j < lines.size && lines[j].match?(fn_def)
      shallow = (i + 1...j).reject { |k| lines[k].match?(/\A(?: {4}|\t)/) }
      next if shallow.empty?
      # 続きの行に全部 4 字足す（字下げの差はコードや AA の形なので、深い行も一緒に下げて崩さない）
      (i + 1...j).each do |k|
        lines[k] = "    " + lines[k]
        hits["fn"] << k
      end
      # 字下げした続きの直後に次の定義が来ると、kramdown はそれも飲み込む。間に空行を一つ置く
      lines[j] = "\n" + lines[j]
    end
  end

  shift = 0
  if ONLY.include?("heading")
    hs = lines.each_index.select { |i| !mask[i] && lines[i].match?(ATX) }
    first = hs.first
    if first
      lv, text = lines[first].match(ATX).values_at(1, 3)
      titled = text.match?(POST_TITLE) || title_keys.include?(norm(text))
      level = ->(i) { lines[i].match(ATX)[1].size }
      nxt = hs[1]
      # 題に近い字の h2（「〜参加記」「関西 Ruby 会議 06」等）: 題に含まれる・題を含む・頭の 6 割以上が題と同じ。
      # しかも次の見出しが一段深い（題の下に「はじめに」をぶら下げる組み）時だけ題とみなす
      near = !titled && lv.size == 2 && nxt && level[nxt] > 2 && title_keys.any? { |t| near_title?(norm(text), t) }
      if near
        titled = true
        eyes << "heading 題に近い h2 を題とみなす（#{text[0, 40]}）"
      end
      if titled && lv.size <= 2
        del[first] = true
        rest = hs.drop(1)
        lead = rest.take_while { |i| level[i] > 2 }
        setext = lines.each_index.any? { |i| !mask[i] && i.positive? && lines[i].match?(/\A=+\s*\z/) && !blank?(lines[i - 1]) }
        if !lead.empty? && rest.none? { |i| level[i] == 1 } && !setext
          shift = lead.map(&level).min - 2
          lead.each { |i| lines[i] = lines[i].sub(/\A\#{#{shift}}/, "") }
        end
        deepest = rest.map(&level).max || 0
        hits["heading"] << [first, shift, lead.size, deepest]
        eyes << "heading 上げた後も h#{deepest} が残る" if deepest >= 5
      elsif titled
        eyes << "heading 頭の題が h#{lv.size}（#{text[0, 40]}）。h2 でないので触らない"
      end
    end
  end

  out = apply_deletions(lines, del)
  [head + out.join, hits, eyes]
end

totals = Hash.new(0)
touched = Hash.new(0)
FILES.each do |f|
  src = File.read(f)
  fm = (YAML.safe_load(src[/\A---\n(.*?)\n---\n/m, 1].to_s, permitted_classes: [Date]) rescue nil) || {}
  next if Array(fm["tags"]).include?("index") # 号の目次（index）は記事でないので触らない
  keys = [fm["title"], fm["short_title"]].compact.map { |t| norm(t) }.reject(&:empty?)
  dst, hits, eyes = fix(src, keys)
  next if hits.empty? && eyes.empty?
  rel = f.sub("#{ROOT}/", "")
  parts = KINDS.filter_map do |k|
    next if hits[k].empty?
    totals[k] += hits[k].size
    touched[k] += 1
    case k
    when "dl" then "dl #{hits[k].size}"
    when "colon" then "colon #{hits[k].size}"
    when "hr" then "hr #{hits[k].size}"
    when "fn" then "fn #{hits[k].size} 行"
    when "br" then "br #{hits[k].size} 塊（空き #{hits[k].sum { |_, c| c }} 個）"
    when "heading"
      _, sh, n, deep = hits[k][0]
      "heading 題を消す" + (sh.positive? ? "・見出し #{n} 本を #{sh} 段上げる（最深 h#{deep}）" : "（上げない）")
    end
  end
  puts "#{rel}: #{parts.join(" / ")}" unless parts.empty?
  puts "#{rel}: 人の目 #{eyes.size}" if parts.empty? && !eyes.empty?
  if VERBOSE || parts.empty?
    eyes.each { |e| puts "    人の目: #{e}" }
  end
  File.write(f, dst) if WRITE && dst != src
end

puts
puts "#{WRITE ? "直した" : "直す予定"}（#{FILES.size} 本を見た）:"
KINDS.each { |k| puts "  #{k.ljust(8)} #{touched[k]} 本 #{totals[k]} 箇所" if ONLY.include?(k) }
