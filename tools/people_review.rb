# 人の名寄せ帳（確認シート）を焼く（Issue #101 の段取り 3）。
#
#   bundle exec ruby tools/people_census.rb    # 先に tmp/people/people.json を作る
#   bundle exec ruby tools/people_review.rb    # → tmp/people/review.html（Artifact として公開して taea が判定を付ける）
#
# 判定は公開した Artifact の db（collection: verdicts / doc id: 下の doc_id）に貯まる。
# doc id は束の slug（台帳キー・ハンドル・名前）から作るので、束ね直しても同じ人なら判定が付いたまま残る。

require "json"
require "digest"

ROOT = File.expand_path("..", __dir__)
src = File.join(ROOT, "tmp/people/people.json")
abort "#{src} がない。先に tools/people_census.rb を回してくれ" unless File.exist?(src)

def doc_id(slug) = "p-" + Digest::SHA1.hexdigest(slug)[0, 16]

rows = JSON.parse(File.read(src)).map do |p|
  {
    d: doc_id(p["slug"]), s: p["slug"], c: p["confidence"], l: p["ledger"], v: p["variants"],
    h: p["handles"], r: p["roles"], f: p["first"], t: p["last"], w: p["why"],
    a: p["articles"].map { |a| [a["vol"], a["title"], a["url"], a["mentions"].map { |m| [m["role"], m["source"], m["raw"]] }] },
  }
end

dups = rows.group_by { |r| r[:d] }.select { |_, v| v.size > 1 }
abort "slug がぶつかった: #{dups.values.map { |v| v.map { |r| r[:v].first } }.inspect}" unless dups.empty?

json = JSON.generate(rows).gsub("</", "<\\/")
html = File.read(File.join(ROOT, "tools/people_review.template.html")).sub("/*DATA*/") { json }
out = File.join(ROOT, "tmp/people/review.html")
File.write(out, html)
puts "#{rows.size} 人 → #{out}（#{html.bytesize / 1024} KB）"
