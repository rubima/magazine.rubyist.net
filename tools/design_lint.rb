#!/usr/bin/env ruby
# デザインの決め事（DESIGN.md・AGENTS.md「スタイリングのルール」）から外れた所を css/renewal.css と JS から洗い出す。ビルドは要らない。
#
#   ruby tools/design_lint.rb              # ルール違反・見ておく例外の一覧と、認めた例外の件数
#   ruby tools/design_lint.rb --summary    # 件数だけ
#
# ルール違反（直す） … AGENTS.md に書いてある決め事を破っているもの
# 例外              … :root のトークン（色・字の大きさ・行送り・字間・余白・動き・角丸・影・重なり）を通らない生の値
#   認めた例外      … 許可の一覧（tools/design_lint_allow.yml）に場所（セレクタと値）ごと理由つきで載っているもの。件数だけ出す
#   見ておく        … 許可の一覧に無いもの。トークンから選び直すか、理由を書いて許可の一覧に載せる
# ルール違反・見ておく例外・許可の一覧にあるのに CSS / JS に無い行のどれかがあれば終了コード 1（check_renewal.rb も落ちる）。
# 値だけでなく場所で照らすのは、同じ値の崩れが別の所に出た時に素通りさせないため

require "set"
require "yaml"

module DesignLint
  ROOT = File.expand_path("..", __dir__)
  CSS = "css/renewal.css"
  JS = %w[js/renewal.js js/search.js].freeze
  ALLOW = "tools/design_lint_allow.yml"

  # 狭幅のブレークポイントは 900px と 480px の二つ（min-width で書く 901px / 481px はその裏）。1120px / 1121px は本文の幅をサイドバーに揃えるブレークポイント（AGENTS.md「設計方針」4）
  BREAKPOINTS = %w[480px 481px 900px 901px 1120px 1121px].freeze
  # 丸（50%）と錠剤形（999px）は形の指定で、トークンにしなくても意味が読める
  RADIUS_SHAPES = %w[50% 999px 0].freeze
  # 余白のトークンに乗せる性質。3px 以下の目の調整・負の張り出し・関数（calc() / clamp() / max() 等）の中はトークンの外に数えない。
  # var() と並べて書いた生の値（`13px var(--space-md)`）は数える
  SPACING = /\A(margin|padding)(-(top|right|bottom|left|block|inline|block-start|block-end|inline-start|inline-end))?\z|\A(row-|column-)?gap\z/
  # ブレークポイントと JS の例外は宣言のセレクタを持たないので、許可の一覧ではこの名で場所を指す
  MEDIA = "@media"

  # 例外の種類。許可の一覧（ALLOW）の鍵にもなるので、鍵を変えたら一覧も書き直す
  KINDS = {
    color: "色が生の値",
    easing: "イージングがトークンの外（--ease-* を通らない）",
    duration: "時間がトークンの外（--dur-* を通らない）",
    font_size: "字の大きさがトークンの外（--text-* を通らない）",
    font_px: "字の大きさが px（px の箱の字なら構わない）",
    leading: "行送りがトークンの外（--leading-* を通らない）",
    tracking: "字間がトークンの外（--tracking-* を通らない）",
    font_family: "書体が生の値",
    radius: "角丸が生の値",
    shadow: "影が生の色で落ちている",
    z_index: "重なり順が層の外（--z-* を通らない 4 以上）",
    space: "余白がトークンの外（--space-* を通らない 4px 以上）",
    breakpoint: "ブレークポイントが決め事の外",
    js_state: "JS が付け外しする class が .is-* でない（状態なら .is-* に。目印の class なら構わない）",
  }.freeze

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

  # 許可の一覧と照らすセレクタの形。改行と字下げを一つの空白に畳む
  def normalize(selector)
    selector.gsub(/\s+/, " ").strip
  end

  # 宣言をひとつずつ、属するセレクタと行番号つきで返す。入れ子は AGENTS.md で禁じているので @media / @layer の一段だけ見ればよい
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
        out << { selector: normalize(stack.last.to_s), prop: prop.strip, value: value.strip, line: buf_line } if value && prop.strip.match?(/\A-?-?[\w-]+\z/)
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

  # 例外を { kind:, selector:, value:, at: } の並びで返す。at は CSS なら行番号、JS なら "path:行"
  def exceptions(decls, body, js_text)
    e = []
    add = ->(kind, d, value) { e << { kind: kind, selector: d[:selector], value: value, at: d[:line] } }
    decls.each do |d|
      next if d[:prop].start_with?("--")
      value, prop = d[:value], d[:prop]
      # mask の色は透け具合だけが効く（黒でも白でも同じ）ので数えない
      value.scan(/#\h{3,8}\b|rgba?\([^)]*\)/) { |c| add.(:color, d, c.gsub(/\s+/, " ")) } unless prop.match?(/mask/)
      if prop.match?(/\A(transition|animation)/)
        value.scan(/cubic-bezier\([^)]*\)|(?<![\w-])ease(?:-in-out|-in|-out)?\b/) { |m| add.(:easing, d, m) }
        value.scan(/(?<![\w-])\d*\.?\d+m?s\b/) { |m| add.(:duration, d, m) unless m.match?(/\A0m?s\z/) }
      end
      if prop == "font-size"
        add.(:font_size, d, value) if value.match?(/\A(calc\([\d.]+rem \/ 16\)|[\d.]+rem)\z/)
        add.(:font_px, d, value) if value.match?(/\A[\d.]+px\z/)
      end
      add.(:leading, d, value) if prop == "line-height" && !value.match?(/\Avar\(|\A(0|normal|inherit)\z/)
      add.(:tracking, d, value) if prop == "letter-spacing" && !value.match?(/\Avar\(|\A(0|normal|inherit)\z/)
      add.(:font_family, d, value) if prop == "font-family" && !value.match?(/\Avar\(|\Ainherit\z/)
      add.(:radius, d, value) if prop == "border-radius" && !value.start_with?("var(") && !RADIUS_SHAPES.include?(value)
      add.(:shadow, d, value) if prop == "box-shadow" && value.match?(/#\h{3,8}\b|rgba?\(/)
      add.(:z_index, d, value) if prop == "z-index" && value.match?(/\A\d+\z/) && value.to_i > 3
      if SPACING.match?(prop) && !value.start_with?("--")
        value.gsub(/(?<f>[\w-]*\((?:[^()]|\g<f>)*\))/, " ").split.each { |t| add.(:space, d, t) if t.match?(/\A\d*\.?\d+px\z/) && t.to_f >= 4 }
      end
    end
    body.each do |line, n|
      next unless line =~ /@media\s*([^{]+)/
      query = $1.strip
      e << { kind: :breakpoint, selector: MEDIA, value: query, at: n } unless (query.scan(/\d+px/) - BREAKPOINTS).empty?
    end
    js_text.each do |path, text|
      text.each_line.with_index(1) do |line, n|
        line.scan(/classList\.(?:add|remove|toggle)\(['"]([\w-]+)/) do |(cls)|
          e << { kind: :js_state, selector: path, value: cls, at: "#{path}:#{n}" } unless cls.start_with?("is-")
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

  # 許可の一覧を [{ why:, kind:, selector:, value: }] に開く。一覧の形は tools/design_lint_allow.yml の頭のコメント
  def allowlist(root = ROOT)
    path = File.join(root, ALLOW)
    return [] unless File.exist?(path)
    (YAML.safe_load_file(path) || []).flat_map do |group|
      (group["at"] || {}).flat_map do |kind, places|
        raise "#{ALLOW}: 知らない種類 #{kind}（#{KINDS.keys.join(' / ')} のどれか）" unless KINDS.key?(kind.to_sym)
        places.map { |sel, value| { why: group["why"], kind: kind.to_sym, selector: normalize(sel.to_s), value: value.to_s } }
      end
    end
  end

  # 例外を、許可の一覧にある物（認めた例外）と無い物（見ておく）に分け、一覧にあるのに使われていない行も返す
  def sort_out(exceptions, allow)
    key = ->(x) { [x[:kind], x[:selector], x[:value]] }
    allowed_keys = allow.to_set { |a| key.(a) }
    allowed, unlisted = exceptions.partition { |x| allowed_keys.include?(key.(x)) }
    used = exceptions.to_set { |x| key.(x) }
    [allowed, unlisted, allow.reject { |a| used.include?(key.(a)) }]
  end

  def where(x)
    x[:at].is_a?(Integer) ? "#{CSS}:#{x[:at]}" : x[:at]
  end

  # check_renewal.rb から呼ぶ。ルール違反・見ておく例外・使われていない許可を一行ずつ返す
  def scan(root = ROOT)
    v, e = inspect_all(root)
    _, unlisted, stale = sort_out(e, allowlist(root))
    v.map { |kind, at, what| "デザインのルール: #{kind} — #{CSS} #{at} #{what}" } +
      unlisted.map { |x| "デザインの例外が許可の一覧に無い: #{KINDS[x[:kind]]} — #{where(x)} #{x[:selector]} { #{x[:value]} }（トークンから選ぶか、理由を書いて #{ALLOW} に載せる）" } +
      stale.map { |a| "許可の一覧にあるのに使われていない: #{a[:kind]} #{a[:selector]} { #{a[:value]} }（#{ALLOW} から消す）" }
  end

  def run(argv)
    summary = argv.include?("--summary")
    v, e = inspect_all
    allowed, unlisted, stale = sort_out(e, allowlist)

    puts "== ルール違反（直す）: #{v.size} 件"
    v.each { |kind, at, what| puts "  #{kind}  #{at}  #{what}" } unless summary
    puts
    puts "== 見ておく（許可の一覧に無い例外）: #{unlisted.size} 箇所"
    unlisted.group_by { |x| x[:kind] }.each do |kind, xs|
      puts "  #{KINDS[kind]}: #{xs.size} 箇所"
      xs.each { |x| puts "    #{where(x)}  #{x[:selector]} { #{x[:value]} }" } unless summary
    end
    unless stale.empty?
      puts
      puts "== 許可の一覧にあるのに使われていない: #{stale.size} 行（#{ALLOW} から消す）"
      stale.each { |a| puts "    #{a[:kind]}  #{a[:selector]} { #{a[:value]} }" } unless summary
    end
    puts
    puts "== 認めた例外（#{ALLOW}）: #{allowed.size} 箇所"
    allowed.group_by { |x| x[:kind] }.each { |kind, xs| puts "  #{KINDS[kind]}: #{xs.size} 箇所" }
    v.empty? && unlisted.empty? && stale.empty? ? 0 : 1
  end
end

exit DesignLint.run(ARGV) if $PROGRAM_NAME == __FILE__
