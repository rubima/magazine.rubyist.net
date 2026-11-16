# 名寄せ帳の判定（全回）と、最終の結果（tmp/people/ids.json）を突き合わせる（Issue #101）。
#
#   Artifact の db の verdicts / round2 / round3 を tmp/people/audit/<collection>/ に落としてから
#   bundle exec ruby tools/people_audit.rb
#
# メモや欄に書いたもの（X / GitHub / HP / 台帳キー）が最終の結果に入っていない札を挙げる。
# 「違う・not found・削除・別人」などの打ち消しがメモにある ID は、入っていなくて正しいので挙げない。

require "json"

ROOT = File.expand_path("..", __dir__)
DIR = File.join(ROOT, "tmp/people/audit")
people = JSON.parse(File.read(File.join(ROOT, "tmp/people/people.json")))
ids = JSON.parse(File.read(File.join(ROOT, "tmp/people/ids.json"))).to_h { |r| [r["slug"], r] }

def norm(s) = s.to_s.downcase.sub(/\A@/, "")
NEG = /違う|not ?found|notfound|消えて|削除|別人|外す|わからない|分からない/

find = lambda do |d|
  names = Array(d["names"])
  people.find { |p| (p["variants"].map(&:first) & names).any? } ||
    people.find { |p| p["slug"] == d["slug"] || p["handles"].include?(norm(d["slug"])) }
end

problems = []
%w[verdicts round2 round3].each do |round|
  Dir[File.join(DIR, round, "*.json")].sort.each do |f|
    d = JSON.parse(File.read(f))
    d = d["data"] || d
    memo = d["memo"].to_s
    p = find.(d)
    unless p
      problems << [round, d["slug"], "束が見つからない", memo]
      next
    end
    r = ids[p["slug"]] || {}
    fx = Array(r["x"]).map { |x| norm(x) }
    fg = norm(r.dig("github", "id"))
    fu = Array(r["urls"]).map { |u| u.downcase.sub(%r{/\z}, "") }
    issues = []
    # メモの X
    memo.scan(%r{(?:x|twitter)\.com/@?([A-Za-z0-9_]+)}i).flatten.each do |x|
      seg = memo[/[^\/;]*#{Regexp.escape(x)}[^\/;]*/i].to_s
      next if seg.match?(NEG) && !seg.match?(/合って|これで良さ/)
      issues << "X #{x} が入っていない（いま: #{fx.join(',').then { |s| s.empty? ? 'なし' : s }}）" unless fx.include?(norm(x))
    end
    # メモ・欄の GitHub
    ghs = memo.scan(%r{github\.com/([A-Za-z0-9-]+)}i).flatten
    ghs << d["github"] unless d["github"].to_s.empty?
    ghs.uniq.each do |g|
      next if memo[/[^\/;]*#{Regexp.escape(g)}[^\/;]*/i].to_s.match?(/違う|別人/)
      issues << "GitHub #{g} が入っていない（いま: #{fg.empty? ? 'なし' : fg}）" unless fg == norm(g)
    end
    # メモの HP（X / GitHub 以外の URL）
    memo.scan(%r{https?://[^\s;）)]+}).reject { |u| u.match?(%r{(?:x|twitter|github)\.com|rubima-renewal}) }.each do |u|
      issues << "HP #{u} が入っていない（いま: #{fu.empty? ? 'なし' : fu.join(' ')}）" unless fu.include?(u.downcase.sub(%r{/\z}, ""))
    end
    # HP を消す指示
    if memo.match?(/HP.*(削除|外す|消し)/) && !memo.match?(/OK|ok|合ってる|これで良/) && !fu.empty?
      issues << "HP を消す指示があるのに残っている: #{fu.join(' ')}"
    end
    # 台帳キー
    k = d["key"].to_s
    issues << "台帳キー #{k} が入っていない（いま: #{r['key'] || p['ledger'].first || 'なし'}）" if !k.empty? && ![r["key"], *p["ledger"]].compact.map { |x| norm(x) }.include?(norm(k)) && !r.empty?
    problems << [round, p["slug"], issues.join(" / "), memo] unless issues.empty?
  end
end

problems.each { |round, slug, issue, memo| puts "[#{round}] #{slug}: #{issue}\n    メモ: #{memo}" }
puts "", "要確認 #{problems.size} 件"
