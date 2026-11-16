# 名寄せ帳（Artifact）で付けた判定を tools/people_merges.yml に書き戻す（Issue #101）。
#
#   1. Artifact の db（collection: verdicts）を JSON に落とす（Claude が ArtifactData の list + out_dir で落とす）
#   2. bundle exec ruby tools/people_apply_verdicts.rb tmp/people/verdicts/verdicts
#
# 判定は束（verdict の names）に当たる行へ入る。当たる行が無ければ行を足す。
#   verdict ok    → sure: ok（人の目で確かめた）
#   verdict split → sure: split（混ざっている。memo に誰が別人か。割る作業は手で names を直す）
#   verdict ask   → ask: true
#   memo に「一応確認」「知らない人」「聞く」がある → ask: true（ねこさんに聞くリストへ）
#   memo の x.com / github.com / その他の URL → x / github / url（台帳の候補）
# 行の並びと書式（一行一組のフロー形式）はこの道具が揃える。手で直した行もそのまま読み直す。

require "json"
require "yaml"

ROOT = File.expand_path("..", __dir__)
DIR = ARGV[0] or abort "使い方: ruby tools/people_apply_verdicts.rb <verdicts の JSON があるディレクトリ> [ids]"
ID_ROUND = ARGV[1] == "ids"   # 二回目（ID の確認）の判定なら、OK は「ID も確かめた」（id_ok: true）
YML = File.join(ROOT, "tools/people_merges.yml")

HEADER = File.read(YML)[/\A(?:#.*\n|\n)*/]
rows = YAML.safe_load(File.read(YML)) || []
rows.each { |r| r["sure"] = "no" if r["sure"] == false }

verdicts = Dir[File.join(DIR, "*.json")].map { |f| j = JSON.parse(File.read(f)); j["data"] || j }

def ids_in(memo, host_re)
  memo.to_s.scan(%r{https?://(?:www\.)?#{host_re}/@?([A-Za-z0-9_.-]+)}i).flatten.uniq
end

verdicts.each do |v|
  names = Array(v["names"])
  key = (v["key"].to_s.empty? ? v["slug"] : v["key"]).to_s.downcase
  # 「別人」の印の行（sure: no）には当てない。当てると別人どうしが束になる
  row = rows.find { |r| r["sure"].to_s != "no" && !r["only_in"] && !r["expands"] && (Array(r["names"]) & names).any? } ||   # 記事限りの名前・連名の行には当てない
        (names.empty? && rows.find { |r| Array(r["names"]).empty? && r["key"].to_s.downcase == key })   # 名前の無い束（ハンドルだけの人）はキーで
  unless row
    row = { "names" => names }
    rows << row
  end
  row["names"] = (Array(row["names"]) + names).uniq
  case v["verdict"]
  when "ok"
    row["sure"] = "ok"
    row["id_ok"] = true if ID_ROUND
  when "wrongid" then row["sure"] = "ok"; row["id_ok"] = true   # 正しい ID はメモから x / github / url に入る
  when "split" then row["sure"] = "split"
  when "ask" then row["ask"] = true
  end
  row["ask"] = true if v["memo"].to_s.match?(/一応確認|知らない人|知らん人|聞く/)
  row["key"] = v["key"] unless v["key"].to_s.empty?
  x = ids_in(v["memo"], /(?:x|twitter)\.com/)
  gh = ids_in(v["memo"], /github\.com/)
  other = v["memo"].to_s.scan(%r{https?://[^\s;）)]+}).reject { |u| u.match?(%r{(?:x|twitter|github)\.com|rubima-renewal}) }
  row["x"] = x.first if x.any?
  row["github"] = gh.first if gh.any?
  row["url"] = other.first if other.any?
  row["github"] = v["github"] unless v["github"].to_s.empty?   # 三回目: taea が知っている人の GitHub ID
  (row["id_ok"] = true; row["sure"] = "ok") unless v["github"].to_s.empty?   # taea が GitHub を書いた = 束も ID も確かめた
  row["memo"] = v["memo"] unless v["memo"].to_s.empty?
end

# 名前の無い同じキーの行が重なっていたら一つにまとめる
rows = rows.group_by { |r| Array(r["names"]).empty? ? "key:#{r['key'].to_s.downcase}" : r.object_id }.values.map { |rs| rs.reduce { |a, b| a.merge(b) } }

ORDER = %w[names key sure skip only_in expands ask id_ok unsure fullname x github url why memo].freeze   # unsure: 確証は無いが紐づけておく（taea 判）
def flow(v)
  case v
  when Array then "[" + v.map { |x| flow(x) }.join(", ") + "]"
  when true, false then v.to_s
  else
    s = v.to_s
    s.match?(/\A[^\s\-?:,\[\]{}#&*!|>'"%@`][^:#,\[\]{}]*\z/) && !s.match?(/\A(?:yes|no|true|false|null|~|on|off|\d[\d.]*)\z/i) ? s : s.to_json
  end
end

body = rows.map do |r|
  "- { " + ORDER.select { |k| r.key?(k) && !(r[k].nil? || r[k] == "") }.map { |k| "#{k}: #{flow(r[k])}" }.join(", ") + " }"
end
File.write(YML, HEADER + body.join("\n") + "\n")
YAML.safe_load(File.read(YML))   # 書いたものが読めるか
puts "#{verdicts.size} 件の判定を書き戻した → #{YML}（#{rows.size} 行）"
