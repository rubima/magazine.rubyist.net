# 人の X / GitHub / HP の候補を、本文のリンクと GitHub の登録から集めて裏を取る（Issue #101）。
#
#   bundle exec ruby tools/people_census.rb   # 先に tmp/people/people.json
#   bundle exec ruby tools/people_ids.rb      # → tmp/people/ids.json（gh api の結果は tmp/people/github_cache.json に貯める）
#
# 名前だけで検索して当てずっぽうに結ぶことはしない。手がかりは次の三つだけ:
#   - その人の著者節・プロフィール節・名前の横に書かれたリンクとハンドル（本人が書いたもの）
#   - taea の判定（tools/people_merges.yml の x / github）
#   - GitHub のプロフィールに登録された X（twitter_username）
# HP（url）は個人のサイト・ブログだけに絞る（2026-11-16 taea 判: 勤務先・団体・SNS は載せない）:
#   - X / GitHub の URL は HP から外して、それぞれの欄へ回す
#   - 生きていない URL（404・410・名前が引けない）は落とす（結果は tmp/people/url_cache.json）
#   - 残すのは GitHub のプロフィールの blog 欄（本人の申告）か、ブログの場所（はてな・tDiary 等）か、
#     ホスト名やパスに本人の ID が入っているものだけ。それ以外（会社・団体・イベント）は落とす
# 判定（people_merges.yml の x / github / url）があればそれが最優先。"-" は「無い」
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
URL_CACHE = File.join(OUT, "url_cache.json")
url_cache = File.exist?(URL_CACHE) ? JSON.parse(File.read(URL_CACHE)) : {}
BLOG_HOST_RE = /hatena|tdiary|diary|blog|wordpress|medium\.com|note\.(?:com|mu)|zenn\.dev|qiita\.com|github\.io|fc2\.com|jugem|livedoor|ameblo|exblog|seesaa|cocolog|tumblr|hateblo|sakura\.ne\.jp|~/i
NOT_PERSONAL_RE = %r{facebook\.com|instagram\.com|linkedin\.com|(?:twitter|x)\.com|github\.com|geocities}i

# 200 番台・300 番台・403（ロボットよけ）は生きている扱い。404・410・つながらないは死んでいる
def alive?(url, cache)
  return cache[url] unless cache[url].nil?

  out, _e, _s = Open3.capture3("curl", "-s", "-L", "-o", "/dev/null", "-w", "%{http_code}", "--max-time", "8", "-A", "Mozilla/5.0", url)
  code = out.to_i
  cache[url] = code.between?(200, 399) || [401, 403, 405, 429].include?(code)
end

def gh_user(id, cache)
  key = id.downcase
  return cache[key] if cache.key?(key)

  out, _err, st = Open3.capture3("gh", "api", "users/#{id}")
  cache[key] = st.success? ? JSON.parse(out).slice("login", "name", "twitter_username", "blog", "type", "avatar_url", "html_url") : nil
end

def norm(id) = id.to_s.downcase.sub(/\A@/, "")

targets = people.reject { |p| %w[out_of_scope collective skipped].include?(p["confidence"]) }
plans = targets.map do |p|
  names = p["variants"].map(&:first)
  m = merges.find { |r| r["sure"].to_s != "no" && r["sure"] != false && (Array(r["names"]) & names).any? || (r["key"] && r["key"].to_s.downcase == p["slug"].to_s.downcase) } || {}
  led = p["ledger"].map { |k| ledger[k] || {} }
  links = p["links"]
  x = (Array(p["x_handles"]) + links.flat_map { |u| u.scan(%r{(?:twitter|x)\.com/(?:#!/)?@?([A-Za-z0-9_]{1,15})}i).flatten } +
       [m["x"]] + led.map { |l| l["x"] }).compact.map { |i| norm(i) }.reject { |i| %w[intent share home search hashtag].include?(i) }.uniq
  gh_link = links.flat_map { |u| u.scan(%r{github\.com/([A-Za-z0-9-]{1,39})}i).flatten }.map { |i| norm(i) }.reject { |i| NOT_PEOPLE.include?(i) }.uniq
  gh_given = ([m["github"]] + led.map { |l| l["github"] }).compact.map { |i| norm(i) }.uniq
  handles = p["handles"].map { |h| norm(h) }
  evidence = handles.dup   # 本文に @ 付きで書かれたハンドル（名前そのものではない手がかり）
  # ブログ・プロフィールの URL に入っている ID（d.hatena.ne.jp/<id>・<id>.hatenablog・<id>.tdiary.net・coderwall.com/<id>）も GitHub の候補
  handles |= links.flat_map { |u|
    [u[%r{d\.hatena\.ne\.jp/([A-Za-z0-9_-]{3,})}i, 1], u[%r{//([A-Za-z0-9-]{3,})\.(?:hatenablog|hateblo|hatenadiary|tdiary)\.}i, 1],
     u[%r{coderwall\.com/([A-Za-z0-9_-]{3,})}i, 1]]
  }.compact.map { |i| norm(i).tr("_", "-") }
  # 名前の揺れの中の英数の表記（ko1・sughimsi・takkanm）と台帳キーも ID の候補にする（2026-11-16 漏れていた）
  handles |= (names + [m["key"]] + p["ledger"]).compact.map(&:to_s).select { |n| n.match?(/\A@?[A-Za-z0-9][A-Za-z0-9_-]{1,38}\z/) }.map { |n| norm(n) }
  urls = links.reject { |u| u.match?(%r{(?:twitter|x|github)\.com|wikipedia|google\.|youtube|slideshare|speakerdeck|connpass|doorkeeper|atnd|rubykaigi|ruby-lang|rubyist|amazon}i) }
  # 判定の上書き（"-" は無し）
  over = ->(k) { v = m[k].to_s; v.empty? ? nil : v }
  x = over.("x") == "-" ? [] : over.("x") ? [norm(over.("x"))] : x   # 判定の X があればそれだけ（候補の別アカウントは捨てる）
  gh_given = [over.("github")].compact.map { |i| norm(i) } if over.("github")
  { p: p, x: x, gh_link: over.("github") ? [] : gh_link, gh_given: gh_given, gh_none: over.("github") == "-",
    evidence: evidence, x_over: over.("x"),
    handles: handles, urls: urls, url_over: over.("url"), merge: m }
end

lookups = plans.flat_map { |pl| pl[:gh_link] + pl[:gh_given] + pl[:x] + pl[:handles] }.uniq.reject { |i| i == "-" || cache.key?(i) }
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
  #    本人の X は本文のリンク・@ 付きのハンドル・判定・台帳から来たものに限る。名前そのもの（babie）から作った候補では
  #    「同じ綴りを二回見ているだけ」で裏付けにならないので使わない（4 の「たぶん」に回る。2026-11-17 直し）
  (pl[:gh_link] + pl[:handles] + xs).uniq.each do |id|
    u = cache[id] or next
    next unless u["type"] == "User" && u["twitter_username"] && (xs + pl[:evidence]).include?(norm(u["twitter_username"]))

    github ||= { id: u["login"], sure: "sure", by: "GitHub の X 欄が @#{u['twitter_username']}" }
    xs |= [norm(u["twitter_username"])] unless pl[:x_over]   # 判定で X が決まっていれば足さない（江渡さん）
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
  github = nil if pl[:gh_none]
  # 二回目の判定（ID の確認）で OK が出た「たぶん」は確定に上げる
  github = github.merge(sure: "sure", by: "#{github[:by]} → taea 確認済み") if github && github[:sure] == "likely" && pl[:merge]["id_ok"]
  gh_user = github && cache[github[:id].downcase]
  # 確定した GitHub のプロフィールに本人が書いた X は、本人の X（判定で X が決まっていればそちらが優先）
  if github && github[:sure] == "sure" && gh_user&.dig("twitter_username") && !pl[:x_over] && !pl[:merge]["x"].to_s.start_with?("-")
    xs |= [norm(gh_user["twitter_username"])]
  end
  blog = gh_user&.dig("blog").to_s.strip
  blog = "https://#{blog}" unless blog.empty? || blog.match?(%r{\Ahttps?://})
  ids = (xs + pl[:handles] + [github&.dig(:id), pl[:merge]["key"]]).compact.map(&:downcase).select { |i| i.size >= 3 }.uniq
  # SNS の URL は HP にせず X の欄へ
  ([blog] + pl[:urls]).each do |u|
    if (t = u.to_s[%r{(?:twitter|x)\.com/(?:#!/)?@?([A-Za-z0-9_]{1,15})}i, 1]) && !%w[intent share home search].include?(t.downcase)
      xs |= [norm(t)] unless pl[:merge]["x"] == "-"
    end
  end
  personal = pl[:urls].select { |u| u.match?(BLOG_HOST_RE) || ids.any? { |i| u.downcase.include?(i) } }
  candidates = ([blog].reject(&:empty?) + personal).reject { |u| u.match?(NOT_PERSONAL_RE) }.uniq
  urls =
    if pl[:url_over] == "-" then []
    elsif pl[:url_over] then [pl[:url_over]]
    else candidates.select { |u| alive?(u, url_cache) }.first(2)
    end
  {
    # 名寄せ帳に見せる手がかり（ID には紐づいていないもの）: @ハンドル・本文のリンク
    clues: (p["handles"].map { |h| "@#{h}" } + p["links"].first(3)).uniq,
    decided_none: pl[:merge]["x"] == "-" || pl[:merge]["github"] == "-",
    slug: p["slug"], x: xs, github: github, urls: urls,
    key: pl[:merge]["key"] || p["ledger"].first || github&.dig(:id) || xs.first,
  }
end

File.write(URL_CACHE, JSON.pretty_generate(url_cache))
File.write(File.join(OUT, "ids.json"), JSON.pretty_generate(result))
sure = result.count { |r| r[:github]&.dig(:sure) == "sure" }
likely = result.count { |r| r[:github]&.dig(:sure) == "likely" }
xonly = result.count { |r| !r[:github] && r[:x].any? }
none = result.count { |r| !r[:github] && r[:x].empty? }
puts "対象 #{result.size} 人: GitHub 確定 #{sure} / GitHub たぶん #{likely} / X だけ #{xonly} / 手がかりなし #{none}"
