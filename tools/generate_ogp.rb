#!/usr/bin/env ruby
# OGP 画像（1200x630）を images/ogp/ に焼く。記事・号の目次ごとに一枚と、それ以外のページ用の default.jpg。
#
#   cd tools/ogp && npm install                       # 初回だけ（Playwright。手元の Chrome を使う）
#   bundle exec ruby tools/generate_ogp.rb                       # 中身が変わった OGP 画像だけ
#   bundle exec ruby tools/generate_ogp.rb --dry-run             # 焼く画像を並べるだけ
#   bundle exec ruby tools/generate_ogp.rb --force               # 全部焼き直し
#   bundle exec ruby tools/generate_ogp.rb --force --kind volume # 号の OGP 画像だけ焼き直し（article / volume / generic）
#   bundle exec ruby tools/generate_ogp.rb --only articles-0065-0065-ForeWord,default
#
# OGP 画像の中身は Jekyll にサイトを読ませて、plugin が配る値（_plugins/home_data.rb の headline・published_on・volume・
# author_list 等）から作る。サイトの画面と同じ値になるように、ここで決め事を持ち直さない。
# 組みは tools/ogp/card.html、撮影は tools/ogp/shoot.mjs（Playwright + Chrome。字は Google Fonts から読むのでネットが要る）。
#
# 焼いた画像はリポジトリにコミットする（Cloudflare のビルドに Chrome が無いため）。
# どの画像をどの中身で焼いたかは tools/ogp/digests.json に残し、次回は中身の変わった画像だけ焼く。
#
# 同じ画像を焼いても JPEG のバイト列は毎回少し揺れる（Chrome が可変フォントの字を描くたびに縁の画素が揃わない）。
# 揺れだけの差分をコミットに混ぜないよう、雛形（card.html・shoot.mjs）は画像ごとの digest に入れない。
# 雛形を変えたら警告だけ出すので、見た目の変わる画像を --force（--kind・--only で絞る）で焼く。--force で焼くと雛形の変更は済みになる。

require "jekyll"
require "json"
require "digest"
require "tmpdir"
require "open3"
require "fileutils"

ROOT = File.expand_path("..", __dir__)
OUT = File.join(ROOT, "images", "ogp")
OGP_DIR = File.join(ROOT, "tools", "ogp")
DIGESTS = File.join(OGP_DIR, "digests.json")
FORCE = ARGV.include?("--force")
DRY_RUN = ARGV.include?("--dry-run")
ONLY = (i = ARGV.index("--only")) ? ARGV[i + 1].to_s.split(",") : nil
KINDS = (i = ARGV.index("--kind")) ? ARGV[i + 1].to_s.split(",") : nil

# 号の目次の頭に毎号載る誌の紹介と同じ文
DESCRIPTION = "『るびま』は、Ruby に関する技術記事はもちろんのこと、\nRubyist へのインタビューやエッセイ、その他をお届けするウェブ雑誌です。"
# 常設のページ（First Step Ruby・バックナンバー）はファイル名に仮の日付（2000 年の元日）が付いている。創刊より前の日付は出さない
FOUNDED_ON = "2004-09-01"
# 号の OGP 画像の概要に並べる記事の数。本棚のカード（_plugins/home_data.rb の POP_ITEMS）と揃える
POP_ITEMS = 3

abort "先に cd tools/ogp && npm install" unless File.directory?(File.join(OGP_DIR, "node_modules", "playwright"))

def slug_of(post)
  post.id.delete_prefix("/").tr("/", "-")
end

def rel_image(path)
  path && "images/#{path.delete_prefix('/').delete_prefix('images/')}"
end

def author(person)
  { "name" => person["name"], "face" => person["icon"]&.delete_prefix("/"), "initial" => person["initial"] }
end

def volume_name(title)
  title.to_s.delete_prefix("Rubyist Magazine ").strip
end

def volume_card(post)
  v = post.data["volume"]
  posts = v["posts"]
  {
    "kind" => "volume",
    "num" => v["num"],
    "volume_name" => v["num"] ? nil : volume_name(post.data["special_title"] || v["title"]),
    # 未刊行の号は発行年月の場所に「編集中」。号のページの頭（_includes/volume/hero.html）と同じ
    "date" => v["wip"] ? "編集中" : v["date_label"],
    "items" => posts.first(POP_ITEMS).map { |p| p.data["title"].to_s },
    "rest" => posts.size > POP_ITEMS,
    "photos" => Array(v["cover_photos"]).first(4).map { |s| rel_image(s["image"]) },
  }
end

def article_card(post)
  headline = post.data["headline"].to_s.strip
  foreword = Array(post.data["tags"]).include?("ForeWord") && !headline.empty?
  {
    "kind" => "article",
    "title" => foreword ? headline : post.data["title"].to_s,
    "kicker" => foreword ? "巻頭言" : nil,
    "num" => post.data["volume_num"],
    "volume_name" => post.data["volume_label"] && volume_name(post.data["volume_label"]),
    "date" => (post.data["published_on"] if post.data["published_on"].to_s >= FOUNDED_ON),
    "authors" => Array(post.data["author_list"]).map { |a| author(a) },
    "photo" => rel_image(post.data["first_image"]),
    "photo_position" => post.data["thumbnail_position"],
  }
end

site = Jekyll::Site.new(Jekyll.configuration("source" => ROOT, "quiet" => true))
site.reset
site.read
site.generate

cards = site.posts.docs.map do |post|
  card = Array(post.data["tags"]).include?("index") && post.data["volume"] ? volume_card(post) : article_card(post)
  card.merge("slug" => slug_of(post))
end
cards << { "kind" => "generic", "slug" => "default", "description" => DESCRIPTION }

# OGP 画像の中身か、載せる画像が変われば焼き直す。画像は大きさだけ見る（差し替えはまず大きさが変わる）
template_digest = Digest::SHA256.hexdigest(%w[card.html shoot.mjs].map { |f| File.read(File.join(OGP_DIR, f)) }.join)
digest_of = lambda do |card|
  files = [card["photo"], *card["photos"], *Array(card["authors"]).map { |a| a["face"] }].compact
  sizes = files.map { |f| [f, File.size?(File.join(ROOT, f))] }
  Digest::SHA256.hexdigest(JSON.generate([card, sizes]))
end

saved = File.exist?(DIGESTS) ? JSON.parse(File.read(DIGESTS)) : {}
done = saved["cards"] || {}
todo = cards.select do |card|
  next ONLY.include?(card["slug"]) if ONLY
  next false if KINDS && !KINDS.include?(card["kind"])
  FORCE || done[card["slug"]] != digest_of.(card) || !File.exist?(File.join(OUT, "#{card['slug']}.jpg"))
end

if saved["template"] != template_digest && !FORCE
  warn "雛形（tools/ogp/card.html・shoot.mjs）が前に焼いた時から変わっています。中身の変わった画像しか焼きません。" \
       "見た目の変わる画像を --force で焼き直してください（--kind article,volume,generic か --only で絞れる）"
end

# macOS は名前の大文字小文字を区別しないので、slug の大文字小文字だけが変わると古い名前のファイルに上書きされる。
# git には古い名前のまま残り、区別する配信先（Linux）では og:image の URL と食い違う
slugs = cards.map { |c| c["slug"] }
stale = Dir[File.join(OUT, "*.jpg")].map { |f| File.basename(f, ".jpg") } - slugs
renamed, stale = stale.partition { |s| slugs.any? { |slug| slug.casecmp?(s) } }
warn "大文字小文字だけ違う名前の画像（git mv で slug の名前に直す）: #{renamed.join(', ')}" if renamed.any?
warn "対になるページの無い画像（記事を消した・動かした時の残り。要らなければ消す）: #{stale.join(', ')}" if stale.any?

if todo.empty?
  puts "焼き直す画像はありません（#{cards.size} 枚）"
  exit
end

if DRY_RUN
  puts todo.map { |c| c["slug"] }
  puts "焼く画像: #{todo.size} / #{cards.size} 枚（--dry-run なので焼いていない）"
  exit
end

FileUtils.mkdir_p(OUT)
shot = []
status = Dir.mktmpdir("rubima-ogp-") do |dir|
  list = File.join(dir, "cards.json")
  File.write(list, JSON.generate(todo))
  out, st = Open3.capture2("node", File.join(OGP_DIR, "shoot.mjs"), list, OUT)
  shot = out.lines.map(&:strip)
  st
end

by_slug = cards.to_h { |c| [c["slug"], c] }
shot.each { |slug| done[slug] = digest_of.(by_slug[slug]) }
done.select! { |slug, _| by_slug.key?(slug) }
template = FORCE && status.success? ? template_digest : saved["template"]
File.write(DIGESTS, JSON.pretty_generate({ "template" => template, "cards" => done.sort.to_h }) + "\n")

puts "焼いた: #{shot.size} / #{todo.size} 枚 -> #{OUT}"
exit(status.success? ? 0 : 1)
