#!/usr/bin/env ruby
# デザインの決め事（DESIGN.md・AGENTS.md「スタイリングの掟」）から外れた所を css/renewal.css と JS から洗い出す。ビルドは要らない。
#
#   ruby tools/design_lint.rb              # 掟違反と例外の一覧
#   ruby tools/design_lint.rb --summary            # 件数だけ
#   ruby tools/design_lint.rb --update-baseline    # 例外の件数を基準ファイルに書く（減った時に下げる）
#
# 掟違反（直す） … AGENTS.md に書いてある決め事を破っているもの。一件でもあれば終了コード 1
# 例外（見ておく）… :root のトークン（色・字の大きさ・行送り・字間・余白・動き・角丸・影・重なりの段）を通らない生の値。直すか、トークンに昇格させるか、例外として認めるかを人が決める。
#                   種類ごとの件数が基準（tools/design_lint_baseline.yml）より増えたら終了コード 1。新しい生の値を増やさず、減らす向きにだけ進めるための歯止め

require "yaml"

module DesignLint
  ROOT = File.expand_path("..", __dir__)
  CSS = "css/renewal.css"
  JS = %w[js/renewal.js js/search.js].freeze

  # 狭幅の折り目は 900px と 480px の二つ（min-width で書く 901px / 481px はその裏）。1120px / 1121px は本文の幅を柱に揃える折り目（AGENTS.md「設計方針」4）
  BREAKPOINTS = %w[480px 481px 900px 901px 1120px 1121px].freeze
  # 丸（50%）と錠剤形（999px）は形の指定で、トークンにしなくても意味が読める
  RADIUS_SHAPES = %w[50% 999px 0].freeze
  # 余白の段に乗せる性質。3px 以下の目の調整・負の張り出し・関数（calc() / clamp() / max() 等）の中は段の外に数えない。
  # var() と並べて書いた生の値（`13px var(--space-md)`）は数える
  SPACING = /\A(margin|padding)(-(top|right|bottom|left|block|inline|block-start|block-end|inline-start|inline-end))?\z|\A(row-|column-)?gap\z/

  # 例外の種類。基準ファイル（BASELINE）の鍵にもなるので、鍵を変えたら基準も書き直す
  KINDS = {
    color: "色が生の値",
    easing: "イージングが段の外（--ease-* を通らない）",
    duration: "時間が段の外（--dur-* を通らない）",
    font_size: "字の大きさが段の外（--text-* を通らない）",
    font_px: "字の大きさが px（px の箱の字なら構わない）",
    leading: "行送りが段の外（--leading-* を通らない）",
    tracking: "字間が段の外（--tracking-* を通らない）",
    font_family: "書体が生の値",
    radius: "角丸が生の値",
    shadow: "影が生の色で落ちている",
    z_index: "重なり順が層の外（--z-* を通らない 4 以上）",
    space: "余白が段の外（--space-* を通らない 4px 以上）",
    breakpoint: "折り目が決め事の外",
    js_state: "JS が付け外しする class が .is-* でない（状態なら .is-* に。目印の class なら構わない）",
  }.freeze
  BASELINE = "tools/design_lint_baseline.yml"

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
      # mask の色は透け具合だけが効く（黒でも白でも同じ）ので数えない
      value.scan(/#\h{3,8}\b|rgba?\([^)]*\)/) { |c| e[:color][c.gsub(/\s+/, " ")] << n } unless prop.match?(/mask/)
      if prop.match?(/\A(transition|animation)/)
        value.scan(/cubic-bezier\([^)]*\)|(?<![\w-])ease(?:-in-out|-in|-out)?\b/) { |m| e[:easing][m] << n }
        value.scan(/(?<![\w-])\d*\.?\d+m?s\b/) { |m| e[:duration][m] << n unless m.match?(/\A0m?s\z/) }
      end
      if prop == "font-size"
        e[:font_size][value] << n if value.match?(/\A(calc\([\d.]+rem \/ 16\)|[\d.]+rem)\z/)
        e[:font_px][value] << n if value.match?(/\A[\d.]+px\z/)
      end
      e[:leading][value] << n if prop == "line-height" && !value.match?(/\Avar\(|\A(0|normal|inherit)\z/)
      e[:tracking][value] << n if prop == "letter-spacing" && !value.match?(/\Avar\(|\A(0|normal|inherit)\z/)
      e[:font_family][value] << n if prop == "font-family" && !value.match?(/\Avar\(|\Ainherit\z/)
      e[:radius][value] << n if prop == "border-radius" && !value.start_with?("var(") && !RADIUS_SHAPES.include?(value)
      e[:shadow][value] << n if prop == "box-shadow" && value.match?(/#\h{3,8}\b|rgba?\(/)
      e[:z_index][value] << n if prop == "z-index" && value.match?(/\A\d+\z/) && value.to_i > 3
      if SPACING.match?(prop) && !value.start_with?("--")
        value.gsub(/(?<f>[\w-]*\((?:[^()]|\g<f>)*\))/, " ").split.each { |t| e[:space][t] << n if t.match?(/\A\d*\.?\d+px\z/) && t.to_f >= 4 }
      end
    end
    body.each do |line, n|
      next unless line =~ /@media\s*([^{]+)/
      query = $1.strip
      widths = query.scan(/\d+px/)
      e[:breakpoint][query] << n unless (widths - BREAKPOINTS).empty?
    end
    js_text.each do |path, text|
      text.each_line.with_index(1) do |line, n|
        line.scan(/classList\.(?:add|remove|toggle)\(['"]([\w-]+)/) do |(cls)|
          e[:js_state][cls] << "#{path}:#{n}" unless cls.start_with?("is-")
        end
      end
    end
    e
  end

  def inspect_all(root = ROOT)
    raw = File.read(File.join(root, CSS), encoding: "UTF-8")
    css = strip_comments(raw)
    _, body = split(css)
    offset = body.first ? body.first[1] - 1 : 0
    decls = declarations(body.map(&:first).join).each { |d| d[:line] += offset }
    js_text = JS.to_h { |p| [p, File.read(File.join(root, p), encoding: "UTF-8")] }
    [violations(raw, css, body, decls), exceptions(decls, body, js_text)]
  end

  def counts(exceptions)
    KINDS.keys.to_h { |id| [id.to_s, exceptions[id].values.sum(&:size)] }
  end

  def baseline(root = ROOT)
    path = File.join(root, BASELINE)
    File.exist?(path) ? YAML.safe_load_file(path) || {} : {}
  end

  # 基準より増えた例外。基準に無い種類は 0 件が基準
  def increases(exceptions, root = ROOT)
    base = baseline(root)
    counts(exceptions).filter_map { |id, now| [id, base.fetch(id, 0), now] if now > base.fetch(id, 0) }
  end

  # check_renewal.rb から呼ぶ。掟違反と、基準より増えた例外を一行ずつ返す
  def scan(root = ROOT)
    v, e = inspect_all(root)
    v.map { |kind, where, what| "デザインの掟: #{kind} — #{CSS} #{where} #{what}" } +
      increases(e, root).map { |id, base, now| "デザインの例外が増えた: #{KINDS[id.to_sym]} #{base} → #{now} 箇所（段から選ぶか、例外として認めるなら ruby tools/design_lint.rb --update-baseline）" }
  end

  def write_baseline(exceptions, root = ROOT)
    header = "# tools/design_lint.rb の例外の件数の上限。check_renewal.rb はこれより増えたら落とす。\n" \
             "# 減ったら ruby tools/design_lint.rb --update-baseline で下げて締める（手で書き換えない）\n"
    File.write(File.join(root, BASELINE), header + counts(exceptions).to_yaml.sub(/\A---\n/, ""))
  end

  def run(argv)
    summary = argv.include?("--summary")
    v, e = inspect_all
    if argv.include?("--update-baseline")
      write_baseline(e)
      puts "基準を書き直した: #{BASELINE}"
      return 0
    end
    base = baseline

    puts "== 掟違反（直す）: #{v.size} 件"
    v.each { |kind, where, what| puts "  #{kind}  #{where}  #{what}" } unless summary
    puts
    puts "== 例外（見ておく）"
    e.each do |id, values|
      uses = values.values.sum(&:size)
      limit = base.fetch(id.to_s, 0)
      mark = uses > limit ? "  ← 基準 #{limit} より増えた" : (uses < limit ? "  （基準 #{limit}。下げられる）" : "")
      puts "  #{KINDS[id]}: #{values.size} 種 / #{uses} 箇所#{mark}"
      next if summary
      values.sort_by { |_, ns| -ns.size }.each do |value, ns|
        where = ns.first(8).map { |x| x.is_a?(Integer) ? "L#{x}" : x }.join(" ")
        where += " …" if ns.size > 8
        puts format("    %4d  %-40s %s", ns.size, value[0, 60], where)
      end
    end
    grown = increases(e)
    lowered = counts(e).count { |id, now| now < base.fetch(id, 0) }
    puts
    puts "例外が基準より増えた種類が #{grown.size} 種類ある（#{BASELINE}）" unless grown.empty?
    puts "例外が減った。ruby tools/design_lint.rb --update-baseline で基準を下げる" if lowered.positive?
    v.empty? && grown.empty? ? 0 : 1
  end
end

exit DesignLint.run(ARGV) if $PROGRAM_NAME == __FILE__
