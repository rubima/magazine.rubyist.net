# 名寄せの束どうしで、同じ人が二つ以上の束に割れていないかを探す（Issue #101）。
#   bundle exec ruby tools/people_dups.rb
# 束ごとに 台帳キー・GitHub・X・本文のハンドル（id:）と、3 字以上の名前（name:）を並べ、
# 同じ値が二つ以上の束に出てくる組を挙げる。id: の一致はほぼ同じ人、name: の一致は同姓の別人もありうる。
require "json"
require "yaml"

ROOT = File.expand_path("..", __dir__)
people = JSON.parse(File.read(File.join(ROOT, "tmp/people/people.json")))
ids = JSON.parse(File.read(File.join(ROOT, "tmp/people/ids.json"))).to_h { |r| [r["slug"], r] }
ledger = YAML.safe_load(File.read(File.join(ROOT, "_data/authors.yml"))) || {}

def norm(s) = s.to_s.unicode_normalize(:nfkc).downcase.gsub(/[\s・.@_-]/, "")

tokens = Hash.new { |h, k| h[k] = [] }
people.each do |p|
  next if p["confidence"] == "collective"

  r = ids[p["slug"]] || {}
  t = []
  p["ledger"].each do |k|
    l = ledger[k] || {}
    t << "id:#{norm(k)}"
    t << "id:#{norm(l['github'])}" if l["github"]
    t << "id:#{norm(l['x'])}" if l["x"]
    t << "name:#{norm(l['name'])}" if l["name"]
    t << "name:#{norm(l['fullname'])}" if l["fullname"]
  end
  t << "id:#{norm(r.dig('github', 'id'))}" if r.dig("github", "id")
  Array(r["x"]).each { |x| t << "id:#{norm(x)}" }
  p["handles"].each { |h| t << "id:#{norm(h)}" }
  p["variants"].each do |v, _|
    n = norm(v.sub(/(?:さん|氏)\z/, ""))
    t << (n.match?(/\A[a-z0-9]+\z/) ? "id:#{n}" : "name:#{n}") if n.size >= 3
  end
  t.uniq.reject { |x| x.end_with?(":") }.each { |x| tokens[x] << p["slug"] }
end

seen = {}
tokens.sort.each do |k, slugs|
  slugs = slugs.uniq
  next if slugs.size < 2 || seen[slugs.sort]

  seen[slugs.sort] = true
  desc = slugs.map do |s|
    p = people.find { |q| q["slug"] == s }
    "#{s}[#{p['confidence']}](#{p['variants'].map(&:first).first(3).join('/')}・#{p['articles'].size}本)"
  end
  puts "#{k}\n    #{desc.join("\n    ")}"
end
