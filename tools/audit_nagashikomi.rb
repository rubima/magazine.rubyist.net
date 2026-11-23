# 流し込み後の品質監査（Issue #114）。
#
#   bundle exec ruby tools/audit_nagashikomi.rb                 # authors: を持つ全記事を検査
#   bundle exec ruby tools/audit_nagashikomi.rb 0025-0034       # 号の範囲を指定して検査
#   bundle exec ruby tools/audit_nagashikomi.rb 0015 0016       # 号を個別指定して検査
#   bundle exec ruby tools/audit_nagashikomi.rb --base master   # 比較対象の git ref（既定: origin/master）
#
# 検査すること:
#   1. 著者節の原文情報落ち: 元の記事（origin/master）の「著者について」節が本文から移設されている時、
#      元の節にあった URL / @handle / 画像 / 見出しの括弧書きが、現在の profile: にも本文にも残っていなければ報告
#   2. GitHub ID 付け漏れ: tools/people_merges.yml で sure: ok かつ有効な github: がある人物に github: が抜けていれば報告
#   3. 禁止キー・基本整合: post_author 残存・x: / url: 混入・authors: 内重複・目次コメントへの「書いた人」混入

require "yaml"
require "date"
require "open3"

ROOT = File.expand_path("..", __dir__)
BASE_REF = begin
  idx = ARGV.index("--base")
  idx ? ARGV[idx + 1] : "origin/master"
end

vol_args = []
i = 0
while i < ARGV.size
  if ARGV[i] == "--base"
    i += 2
    next
  elsif ARGV[i].start_with?("-")
    i += 1
    next
  elsif (m = ARGV[i].match(/\A(\d{4})-(\d{4})\z/))
    (m[1].to_i..m[2].to_i).each { |n| vol_args << format("%04d", n) }
  else
    vol_args << ARGV[i]
  end
  i += 1
end

def split_fm(text)
  m = text.match(/\A---\s*\n(.*?\n)---\s*\n(.*)\z/m)
  return [nil, text] unless m

  [YAML.safe_load(m[1], permitted_classes: [Date, Time]), m[2]]
end

def git_show(ref, rel)
  out, st = Open3.capture2("git", "-C", ROOT, "show", "#{ref}:#{rel}")
  st.success? ? out : nil
end

NOTE_HEADING_RE = /\A\#{2,4}\s*(?:記事本文の)?(?:著者について|著者紹介|筆者について|筆者紹介|書いた人|書いた人たち|執筆者紹介|著者プロフィール|著者・訳者について|訳者について|翻訳者について)\s*\z/
ROLE_ONLY_PAREN_RE = /\A[(（]\s*(?:著|訳|翻訳|編集|編|訳・編集)\s*[)）]\z/

merges = YAML.safe_load(File.read(File.join(ROOT, "tools/people_merges.yml"))) || []
name_to_gh = {}
merges.each do |m|
  next unless m["sure"] == "ok"

  gh = m["github"].to_s.strip
  next if gh.empty? || gh == "-"

  Array(m["names"]).each { |n| name_to_gh[n.to_s] = gh }
  name_to_gh[m["key"].to_s] = gh if m["key"]
end

# 意図的に戻さない既知の例外（壊れた URL・読み仮名など）
KNOWN_IGNORED_TOKENS = [
  "http:://www.jamboree.jp/",
  "://www.jamboree.jp/"
].freeze

md_files =
  if vol_args.any?
    vol_args.flat_map { |v| Dir.glob(File.join(ROOT, "articles", v, "_posts", "*.md")).sort }
  else
    Dir.glob(File.join(ROOT, "articles", "*", "_posts", "*.md")).sort
  end

errors = []
warnings = []
checked = 0

md_files.each do |path|
  rel = path.sub("#{ROOT}/", "")
  text = File.read(path)
  fm, body = split_fm(text)
  next unless fm.is_a?(Hash)

  is_index = Array(fm["tags"].to_s.split).include?("index") || rel.end_with?("-index.md")

  if is_index
    next unless fm["articles_in_volume"].is_a?(Array)

    checked += 1
    fm["articles_in_volume"].each_with_index do |entry, idx|
      next unless entry.is_a?(Hash)

      c = entry["comment"].to_s
      if c.match?(/\A\s*(?:(?:書いた|訳した|翻訳した|編集した|和訳・編集した|編集・訳した|まとめた)人|取りまとめ)\s*[:：]/)
        errors << "[INDEX_CREDIT_IN_COMMENT] #{rel}[#{idx}] #{entry["title"]}: #{c[0, 80]}"
      end
    end
    next
  end

  # 未流し込み記事は対象外（号指定されていない場合）
  next if vol_args.empty? && !fm.key?("authors") && !fm.key?("guests")

  checked += 1
  errors << "[POST_AUTHOR_LEFT] #{rel}" if fm.key?("post_author")

  authors = Array(fm["authors"]).grep(Hash)
  guests = Array(fm["guests"]).grep(Hash)

  # authors 内重複
  anames = authors.map { |a| a["name"] }
  errors << "[DUP_AUTHORS] #{rel}: #{anames.inspect}" if anames.uniq.size != anames.size

  (authors + guests).each do |person|
    n = person["name"].to_s
    errors << "[FORBIDDEN_KEY_X] #{rel}: #{n}" if person.key?("x")
    errors << "[FORBIDDEN_KEY_URL] #{rel}: #{n}" if person.key?("url")

    exp_gh = name_to_gh[n]
    if exp_gh && person["github"].nil?
      errors << "[MISSING_GITHUB] #{rel}: #{n} -> people_merges.yml has github: #{exp_gh}"
    end
  end

  next if rel.include?("Hotlinks")

  # origin/master との著者節比較（移設で落ちた原文情報の検出）
  old_txt = git_show(BASE_REF, rel)
  next unless old_txt

  _, old_body = split_fm(old_txt)
  next if old_body == body

  ol = old_body.lines
  start_idx = ol.index { |l| l.strip.match?(NOTE_HEADING_RE) }
  next unless start_idx
  # 著者節が本文にまだ丸ごと残っていれば移設していないのでスキップ
  next if body.include?(ol[start_idx].strip)

  lvl = ol[start_idx][/\A#+/].size
  finish_idx = ((start_idx + 1)...ol.size).find do |j|
    (h = ol[j][/\A(\#{1,6})\s/, 1]) && h.size <= lvl || ol[j].match?(/\A(?:-{4,}|\*{3,})\s*\z|\A\[\^[^\]]+\]:/)
  end || ol.size
  sec_lines = ol[(start_idx + 1)...finish_idx]

  # 移設先の profile: + 現在の本文（kept で残った Special Thanx 等も含む）の両方を照合対象にする
  profiles_text = (authors + guests).map { |a| "#{a["name"]}\n#{a["profile"]}" }.join("\n")
  present_text = "#{profiles_text}\n#{body}"
  present_norm = present_text.gsub(/[\s　]/, "")

  sec_lines.each do |l|
    c = l.strip
    next if c.empty?

    # 1. URL / @handle / 画像の欠落チェック
    tokens = c.scan(%r{https?://[^\s)>"\]]+|(?<![A-Za-z0-9_.])@[A-Za-z0-9_]+|!\[[^\]]*\]\([^)]+\)})
    tokens.each do |tok|
      next if KNOWN_IGNORED_TOKENS.any? { |ig| tok.include?(ig) }
      # Markdown のエスケープ（\@ や \_）を揃えて照合
      unesc = tok.gsub("\\_", "_")
      next if present_text.include?(tok) || present_text.include?(unesc)

      # GitHub プロフィール URL が github: 欄にそのまま入っている場合も原文リンク落ちとして報告（CLAUDE.md 2026-11-24 判）
      errors << "[DROPPED_TOKEN] #{rel}: #{tok}  (原文: #{c[0, 100]})"
    end

    # 2. 見出しの括弧書き（役割だけ (著)/(訳) や読み仮名のみは除く）の欠落チェック
    if c.start_with?("#") && (pm = c.match(/[(（]\s*([^)）]+?)\s*[)）]/))
      paren_body = pm[1].strip
      next if ROLE_ONLY_PAREN_RE.match?("(#{paren_body})")
      next if paren_body.match?(/\A[ぁ-んー\s　]+\z/) # 読み仮名のみ（0027 榊祐介 等の既知除外）
      next if KNOWN_IGNORED_TOKENS.any? { |ig| paren_body.include?(ig) }

      # 括弧の中身のプレーンテキストが present_norm に無ければ報告
      plain_inner = paren_body.gsub(/\[([^\]]*)\]\([^)]*\)/, '\1').gsub(/[\s　\\]/, "")
      unless plain_inner.empty? || present_norm.include?(plain_inner)
        warnings << "[DROPPED_HEADING_NOTE] #{rel}: (#{paren_body})  (原文: #{c[0, 100]})"
      end
    end
  end
end

puts "監査完了: #{checked} ファイル検査（比較元: #{BASE_REF}）"
puts "  エラー: #{errors.size} 件 / 警告: #{warnings.size} 件"
if errors.any?
  puts "\n## エラー（要修正）"
  errors.uniq.each { |e| puts "- #{e}" }
end
if warnings.any?
  puts "\n## 警告（要確認）"
  warnings.uniq.each { |w| puts "- #{w}" }
end

exit(errors.empty? ? 0 : 1)
