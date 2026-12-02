# 検分帳（Issue #114）に載せるページの一覧を作る。号のページと、その号の記事ぜんぶ。
#
#   bundle exec ruby tools/review/pages.rb 0055 0056 … > tmp/review/pages.json
#   bundle exec ruby tools/review/pages.rb --all > tmp/review/pages.json   # 全号（編集部と共有する検分帳・Issue #128）
#
# --all は articles/ の下で記事を持つディレクトリを全部拾う。号かどうかはファイル名（*-index.md）ではなく
# tags に index を含む記事があるかで見るので、RubyKaja（2012-06-16-kaja.md）も一号として並ぶ。
# index の無いディレクトリ（backnumber・first_step_ruby）は号のページ無しで記事だけ載る。
#
# 一ページぶん: id・種類（volume / article）・号・URL・題・記事の frontmatter の著者（authors: / guests:）・
# 号の目次の紹介文・データの警告（GitHub が無い・紹介文が無い 等）。
# 画面の検査（はみ出し・読めない画像 等）は shoot.mjs が足す。紹介文の崩れは _site があれば tools/profile_lint.rb の結果も足す。

require "json"
require "yaml"
require "date"
require "open3"

ROOT = File.expand_path("../..", __dir__)
vols = ARGV.reject { |a| a.start_with?("-") }
if ARGV.include?("--all")
  # 数字の号を先に号数の順、特集号はその後ろに名前の順
  vols = Dir[File.join(ROOT, "articles", "*", "_posts")].map { |d| File.basename(File.dirname(d)) }
                                                         .reject { |v| Dir[File.join(ROOT, "articles", v, "_posts", "*.md")].empty? }
                                                         .sort_by { |v| [v.match?(/\A\d+\z/) ? 0 : 1, v.downcase] }
end
abort "使い方: bundle exec ruby tools/review/pages.rb <号> … | --all" if vols.empty?

def front(path)
  text = File.read(path)
  m = text.match(/\A---\s*\n(.*?\n)---\s*\n(.*)\z/m) or return [{}, text]
  [YAML.safe_load(m[1], permitted_classes: [Date, Time]) || {}, m[2]]
end

def person(e)
  {
    "name" => e["name"].to_s, "github" => e["github"], "x" => e["x"], "role" => e["role"],
    "profile" => e["profile"].to_s.gsub(/\s+/, " ").strip[0, 160],
  }
end

# 紹介文の崩れ（_site があれば）
lint = Hash.new { |h, k| h[k] = [] }
if File.directory?(File.join(ROOT, "_site"))
  tsv = File.join(ROOT, "tmp/review/profile_lint.tsv")
  Dir.mkdir(File.dirname(tsv)) unless File.directory?(File.dirname(tsv))
  Open3.capture3("bundle", "exec", "ruby", "tools/profile_lint.rb", "_site", "--tsv", tsv, chdir: ROOT)
  if File.exist?(tsv)
    File.readlines(tsv).drop(1).each do |l|
      rule, level, url, _title, name, snippet = l.chomp.split("\t")
      lint[url] << { "from" => "紹介文", "level" => level == "broken" ? "error" : "warn",
                     "msg" => "#{rule}: #{name} 「#{snippet.to_s[0, 60]}」" }
    end
  end
end

pages = []
vols.each do |vol|
  posts = Dir[File.join(ROOT, "articles", vol, "_posts", "*.md")].sort
  dir = vol.downcase   # URL と post id は dir が小文字になる（特集号 RubyKaigi2006 → /articles/rubykaigi2006/）
  index = posts.find { |p| front(p)[0]["tags"].to_s.split.include?("index") }
  toc = {}
  wip = false
  if index
    fm, = front(index)
    slug = File.basename(index, ".md").sub(/\A\d{4}-\d{2}-\d{2}-/, "")
    entries = Array(fm["articles_in_volume"])
    entries.each { |e| toc[e["id"]] = e if e["id"] }
    warns = []
    wip = fm["wip"] == true   # 編集中の号は目次を自動で集める（articles_in_volume を持たない）
    warns << { "from" => "データ", "level" => "error", "msg" => "articles_in_volume が無い（本文の目次のまま）" } if entries.empty? && !wip
    entries.each do |e|
      next unless e["comment"].to_s.strip.empty?

      warns << { "from" => "データ", "level" => "warn", "msg" => "目次の紹介文が空: #{e['title'] || e['id'] || e['url']}" }
    end
    pages << { "id" => "#{vol}-index", "kind" => "volume", "vol" => vol, "url" => "/articles/#{dir}/#{slug}.html",
               "title" => fm["title"], "count" => entries.size, "warnings" => warns }
  end

  posts.each do |path|
    next if path == index

    fm, = front(path)
    slug = File.basename(path, ".md").sub(/\A\d{4}-\d{2}-\d{2}-/, "")
    url = "/articles/#{dir}/#{slug}.html"
    authors = Array(fm["authors"]).map { |e| person(e) }
    guests = Array(fm["guests"]).map { |e| person(e) }
    entry = toc["/articles/#{dir}/#{slug}"]
    warns = []
    warns << { "from" => "データ", "level" => "error", "msg" => "authors: が無い" } if authors.empty?
    warns << { "from" => "データ", "level" => "error", "msg" => "post_author が残っている" } if fm["post_author"]
    (authors + guests).each do |a|
      next if a["role"]

      warns << { "from" => "データ", "level" => "info", "msg" => "GitHub が無い（顔は頭文字の丸）: #{a['name']}" } unless a["github"] || a["name"] =~ /編集部|実行委員|有志/
      warns << { "from" => "データ", "level" => "info", "msg" => "名乗りが ID のまま？: #{a['name']}" } if a["name"].match?(/\A[\x21-\x7e]+\z/) && a["name"] == (a["github"] || a["x"]) && !a["name"].match?(/\A(rubima)\z/)
    end
    warns << { "from" => "データ", "level" => "warn", "msg" => "号の目次に載っていない" } if index && !wip && entry.nil? && !fm["tags"].to_s.include?("ForeWord")
    warns.concat(lint[url])
    pages << {
      "id" => "#{vol}-#{slug}", "kind" => "article", "vol" => vol, "url" => url, "title" => fm["title"],
      "tags" => fm["tags"].to_s, "authors" => authors, "guests" => guests,
      "toc_comment" => entry && entry["comment"], "toc_title" => entry && entry["title"],
      "warnings" => warns,
    }
  end
end

puts JSON.pretty_generate(pages)
