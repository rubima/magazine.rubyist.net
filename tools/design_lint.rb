#!/usr/bin/env ruby
# デザインの決め事（DESIGN.md・AGENTS.md「スタイリングの掟」）から外れた所を css/renewal.css と JS から洗い出す。ビルドは要らない。
#
#   ruby tools/design_lint.rb              # 掟違反と例外の一覧
#   ruby tools/design_lint.rb --summary    # 件数だけ
#
# 掟違反（直す） … AGENTS.md に書いてある決め事を破っているもの。一件でもあれば終了コード 1
# 例外（見ておく）… :root のトークン（色・字の大きさ・行送り・字間・余白・動き・角丸・影・重なりの段）を通らない生の値。直すか、トークンに昇格させるか、例外として認めるかを人が決める。
#                   件数が増えていないかを PR の前後で見比べる使い方を想定している（終了コードには効かない）

module DesignLint
  ROOT = File.expand_path("..", __dir__)
  CSS = "css/renewal.css"
  JS = %w[js/renewal.js js/search.js].freeze

  # 狭幅の折り目は 900px と 480px の二つ（min-width で書く 901px / 481px はその裏）。1120px / 1121px は本文の幅を柱に揃える折り目（AGENTS.md「設計方針」4）
  BREAKPOINTS = %w[480px 481px 900px 901px 1120px 1121px].freeze
  # 丸（50%）と錠剤形（999px）は形の指定で、トークンにしなくても意味が読める
  RADIUS_SHAPES = %w[50% 999px 0].freeze
  # 余白の段に乗せる性質。3px 以下の目の調整・負の張り出し・calc() の中は段の外に数えない
  SPACING = /\A(margin|padding)(-(top|right|bottom|left|block|inline|block-start|block-end|inline-start|inline-end))?\z|\A(row-|column-)?gap\z/

  module_function

  # コメントを空白に潰す。改行は残すので行番号がずれない
  def strip_comments(text)
    text.gsub(%r{/\*.*?\*/}m) { |c| c.gsub(/[^\n]/, " ") }
  end

  # :root のトークン定義（@layer base より前）と、部品の側（それ以降）に分ける
  def split(css)
    lines = css.lines
    start = lines.index { |l| l.start_with?("@layer base {") } || 0
    [lines[0...start], lines[start..].each_with_index.map { |l, i| [l, start + i + 1] }]
  end

  # 宣言をひとつずつ、属するセレクタと行番号つきで返す。入れ子は掟で禁じているので @media / @layer の一段だけ見ればよい
  def declarations(css)
    out = []
    stack = []
    buf = +""
    line_no = 1
    buf_line = 1
    css.each_char do |ch|
      case ch
      when "{"
        stack.push(buf.strip)
        buf = +""
      when "}"
        stack.pop
        buf = +""
      when ";"
        prop, value = buf.split(":", 2)
        out << { selector: stack.last.to_s, prop: prop.strip, value: value.strip, line: buf_line } if value && prop.strip.match?(/\A-?-?[\w-]+\z/)
        buf = +""
      else
        buf_line = line_no if buf.strip.empty? && !ch.match?(/\s/)
        buf << ch
      end
      line_no += 1 if ch == "\n"
    end
    out
  end

  def violations(raw, css, body, decls)
    v = []
    dark_explicit = raw[/:root\[data-theme="dark"\] \{(.*?)\n\}/m, 1].to_s.scan(/(--[\w-]+):\s*([^;]+);/).to_h
    dark_auto = raw[/:root:not\(\[data-theme="light"\]\) \{(.*?)\n  \}/m, 1].to_s.scan(/(--[\w-]+):\s*([^;]+);/).to_h
    (dark_explicit.keys | dark_auto.keys).each do |key|
      next if dark_explicit[key] == dark_auto[key]
      v << ["ダークの :root 二か所が食い違う", key, "[data-theme=dark] #{dark_explicit[key] || '(無し)'} / prefers-color-scheme #{dark_auto[key] || '(無し)'}"]
    end
    body.each do |line, n|
      v << ["部品の側に素の prefers-color-scheme", n, line.strip] if line.include?("prefers-color-scheme")
      v << ["CSS の入れ子（&）", n, line.strip] if line.include?("&")
    end
    decls.map { |d| d[:selector] }.uniq.each do |sel|
      sel.scan(/\.[a-z][\w-]*(?:__|--)[\w-]+/).each { |c| v << ["BEM の __ / -- を使った class", sel, c] }
    end
    decls.group_by { |d| d[:selector] }.each do |sel, ds|
      serif = ds.find { |d| d[:prop] == "font-family" && d[:value].match?(/--font-(serif|display)/) }
      next unless serif
      props = ds.map { |d| d[:prop] }
      missing = %w[letter-spacing font-feature-settings].reject { |p| props.include?(p) }
      v << ["明朝に字間・詰めが添えられていない", serif[:line], "#{sel}（#{missing.join('・')} が無い）"] unless missing.empty?
    end
    v
  end

  def exceptions(decls, body, js_text)
    e = Hash.new { |h, k| h[k] = Hash.new { |hh, kk| hh[kk] = [] } }
    decls.each do |d|
      next if d[:prop].start_with?("--")
      value, n, prop = d[:value], d[:line], d[:prop]
      value.scan(/#\h{3,8}\b|rgba?\([^)]*\)/) { |c| e["色が生の値"][c.gsub(/\s+/, " ")] << n }
      if prop.match?(/\A(transition|animation)/)
        value.scan(/cubic-bezier\([^)]*\)|(?<![\w-])ease(?:-in-out|-in|-out)?\b/) { |m| e["イージングが段の外（--ease-* を通らない）"][m] << n }
        value.scan(/(?<![\w-])\d*\.?\d+m?s\b/) { |m| e["時間が段の外（--dur-* を通らない）"][m] << n unless m.match?(/\A0m?s\z/) }
      end
      if prop == "font-size"
        e["字の大きさが段の外（--text-* を通らない）"][value] << n if value.match?(/\A(calc\([\d.]+rem \/ 16\)|[\d.]+rem)\z/)
        e["字の大きさが px（px の箱の字なら構わない）"][value] << n if value.match?(/\A[\d.]+px\z/)
      end
      e["行送りが段の外（--leading-* を通らない）"][value] << n if prop == "line-height" && !value.match?(/\Avar\(|\A(0|normal|inherit)\z/)
      e["字間が段の外（--tracking-* を通らない）"][value] << n if prop == "letter-spacing" && !value.match?(/\Avar\(|\A(0|normal|inherit)\z/)
      e["書体が生の値"][value] << n if prop == "font-family" && !value.match?(/\Avar\(|\Ainherit\z/)
      e["角丸が生の値"][value] << n if prop == "border-radius" && !value.start_with?("var(") && !RADIUS_SHAPES.include?(value)
      e["影が生の色で落ちている"][value] << n if prop == "box-shadow" && value.match?(/#\h{3,8}\b|rgba?\(/)
      e["重なり順が層の外（--z-* を通らない 4 以上）"][value] << n if prop == "z-index" && value.match?(/\A\d+\z/) && value.to_i > 3
      if SPACING.match?(prop) && !value.match?(/\(|--/)
        value.split.each { |t| e["余白が段の外（--space-* を通らない 4px 以上）"][t] << n if t.match?(/\A\d*\.?\d+px\z/) && t.to_f >= 4 }
      end
    end
    body.each do |line, n|
      next unless line =~ /@media\s*([^{]+)/
      query = $1.strip
      widths = query.scan(/\d+px/)
      e["折り目が決め事の外"][query] << n unless (widths - BREAKPOINTS).empty?
    end
    js_text.each do |path, text|
      text.each_line.with_index(1) do |line, n|
        line.scan(/classList\.(?:add|remove|toggle)\(['"]([\w-]+)/) do |(cls)|
          e["JS が付け外しする class が .is-* でない（状態なら .is-* に。目印の class なら構わない）"][cls] << "#{path}:#{n}" unless cls.start_with?("is-")
        end
      end
    end
    e
  end

  def inspect_all(root = ROOT)
    raw = File.read(File.join(root, CSS))
    css = strip_comments(raw)
    _, body = split(css)
    offset = body.first ? body.first[1] - 1 : 0
    decls = declarations(body.map(&:first).join).each { |d| d[:line] += offset }
    js_text = JS.to_h { |p| [p, File.read(File.join(root, p))] }
    [violations(raw, css, body, decls), exceptions(decls, body, js_text)]
  end

  # check_renewal.rb から呼ぶ。掟違反だけを一行ずつ返す（例外は落とさない）
  def scan(root = ROOT)
    inspect_all(root).first.map { |kind, where, what| "デザインの掟: #{kind} — #{CSS} #{where} #{what}" }
  end

  def run(argv)
    summary = argv.include?("--summary")
    v, e = inspect_all

    puts "== 掟違反（直す）: #{v.size} 件"
    v.each { |kind, where, what| puts "  #{kind}  #{where}  #{what}" } unless summary
    puts
    puts "== 例外（見ておく）"
    e.each do |kind, values|
      uses = values.values.sum(&:size)
      puts "  #{kind}: #{values.size} 種 / #{uses} 箇所"
      next if summary
      values.sort_by { |_, ns| -ns.size }.each do |value, ns|
        where = ns.first(8).map { |x| x.is_a?(Integer) ? "L#{x}" : x }.join(" ")
        where += " …" if ns.size > 8
        puts format("    %4d  %-40s %s", ns.size, value[0, 60], where)
      end
    end
    v.empty? ? 0 : 1
  end
end

exit DesignLint.run(ARGV) if $PROGRAM_NAME == __FILE__
