# 人の X / GitHub / HP の候補を、本文のリンクと GitHub の登録から集めて裏を取る（Issue #101）。
#
#   bundle exec ruby tools/people_census.rb   # 先に tmp/people/people.json
#   bundle exec ruby tools/people_ids.rb      # → tmp/people/ids.json（gh api の結果は tmp/people/github_cache.json に貯める）
#
# 名前だけで検索して当てずっぽうに結ぶことはしない。手がかりは次の三つだけ:
#   - その人の著者節・プロフィール節・名前の横に書かれたリンクとハンドル（本人が書いたもの）
#   - taea の判定（tools/people_merges.yml の x / github）
#   - GitHub のプロフィールに登録された X（twitter_username）
# 確度:
#   sure    … 判定済み / GitHub の twitter_username が本人の X と一致 / 著者節の github.com/<id> がそのユーザー
#   likely  … 本人の X と同じ綴りの GitHub ユーザーがいる（twitter 欄は空）。別人の可能性あり

require "json"
require "yaml"
require "open3"

ROOT = File.expand_path("..", __dir__)
OUT = File.join(ROOT, "tmp/people")
CACHE = File.join(OUT, "github_cache.json")
NOT_PEOPLE = %w[ruby rails rubygems jekyll github sponsors orgs features about topics collections marketplace settings site login].freeze

people = JSON.parse(File.read(File.join(OUT, "people.json")))
merges = YAML.safe_load(File.read(File.join(ROOT, "tools/people_merges.yml"))) || []
ledger = YAML.safe_load(File.read(File.join(ROOT, "_data/authors.yml"))) || {}
cache = File.exist?(CACHE) ? JSON.parse(File.read(CACHE)) : {}

def gh_user(id, cache)
  key = id.downcase
  return cache[key] if cache.key?(key)

  out, _err, st = Open3.capture3("gh", "api", "users/#{id}")
  cache[key] = st.success? ? JSON.parse(out).slice("login", "name", "twitter_username", "blog", "type", "avatar_url", "html_url") : nil
end

def norm(id) = id.to_s.downcase.sub(/\A@/, "")

targets = people.reject { |p| %w[out_of_scope collective].include?(p["confidence"]) }
plans = targets.map do |p|
  names = p["variants"].map(&:first)
  m = merges.find { |r| (Array(r["names"]) & names).any? || (r["key"] && r["key"].to_s.downcase == p["slug"].to_s.downcase) } || {}
  led = p["ledger"].map { |k| ledger[k] || {} }
  links = p["links"]
  x = (links.flat_map { |u| u.scan(%r{(?:twitter|x)\.com/(?:#!/)?@?([A-Za-z0-9_]{1,15})}i).flatten } +
       [m["x"]] + led.map { |l| l["x"] }).compact.map { |i| norm(i) }.reject { |i| %w[intent share home search hashtag].include?(i) }.uniq
  gh_link = links.flat_map { |u| u.scan(%r{github\.com/([A-Za-z0-9-]{1,39})}i).flatten }.map { |i| norm(i) }.reject { |i| NOT_PEOPLE.include?(i) }.uniq
  gh_given = ([m["github"]] + led.map { |l| l["github"] }).compact.map { |i| norm(i) }.uniq
  handles = p["handles"].map { |h| norm(h) }
  urls = links.reject { |u| u.match?(%r{(?:twitter|x|github)\.com|wikipedia|google\.|youtube|slideshare|speakerdeck|connpass|doorkeeper|atnd|rubykaigi|ruby-lang|rubyist|amazon}i) }
  { p: p, x: x, gh_link: gh_link, gh_given: gh_given, handles: handles, urls: urls.first(3), merge: m }
end

lookups = plans.flat_map { |pl| pl[:gh_link] + pl[:gh_given] + pl[:x] + pl[:handles] }.uniq.reject { |i| cache.key?(i) }
warn "GitHub に問い合わせる: #{lookups.size} 件（キャッシュ済み #{cache.size}）"
lookups.each_slice(8) do |batch|
  batch.map { |id| Thread.new { gh_user(id, cache) } }.each(&:join)
end
File.write(CACHE, JSON.pretty_generate(cache))

result = plans.map do |pl|
  p = pl[:p]
  xs = pl[:x].dup
  github = nil
  # 1. 判定済み・台帳
  pl[:gh_given].each { |id| (u = cache[id]) && github ||= { id: u["login"], sure: "sure", by: "判定・台帳" } }
  # 2. GitHub の twitter_username が本人の X と一致
  (pl[:gh_link] + pl[:handles] + xs).uniq.each do |id|
    u = cache[id] or next
    next unless u["type"] == "User" && u["twitter_username"] && (xs + pl[:handles]).include?(norm(u["twitter_username"]))

    github ||= { id: u["login"], sure: "sure", by: "GitHub の X 欄が @#{u['twitter_username']}" }
    xs |= [norm(u["twitter_username"])]
  end
  # 3. 著者節に github.com/<id> がある（リポジトリの持ち主が本人とは限らないので、一つだけの時に限る）
  if !github && pl[:gh_link].size == 1 && (u = cache[pl[:gh_link].first]) && u["type"] == "User"
    github = { id: u["login"], sure: "sure", by: "著者節の GitHub リンク" }
  end
  # 4. 本人の X / ハンドルと同じ綴りの GitHub ユーザー（twitter 欄は空か別）
  unless github
    (xs + pl[:handles]).uniq.each do |id|
      u = cache[id] or next
      next unless u["type"] == "User"

      github ||= { id: u["login"], sure: "likely", by: "@#{id} と同じ綴りの GitHub ユーザー（#{u['name'] || '名前なし'}）" }
    end
  end
  gh_user = github && cache[github[:id].downcase]
  {
    slug: p["slug"], x: xs, github: github, urls: (pl[:urls] + [gh_user&.dig("blog")]).compact.reject(&:empty?).uniq.first(3),
    key: pl[:merge]["key"] || p["ledger"].first || github&.dig(:id) || xs.first,
  }
end

File.write(File.join(OUT, "ids.json"), JSON.pretty_generate(result))
sure = result.count { |r| r[:github]&.dig(:sure) == "sure" }
likely = result.count { |r| r[:github]&.dig(:sure) == "likely" }
xonly = result.count { |r| !r[:github] && r[:x].any? }
none = result.count { |r| !r[:github] && r[:x].empty? }
puts "対象 #{result.size} 人: GitHub 確定 #{sure} / GitHub たぶん #{likely} / X だけ #{xonly} / 手がかりなし #{none}"
