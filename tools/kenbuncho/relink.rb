#!/usr/bin/env ruby
# 記事のリンクを直した後、そのページの「リンク切れ」だけを検分帳に送り直す。
# 全ページの撮り直し（README.md）の材料が無くても回せる。
#
#   bundle exec ruby tools/kenbuncho/relink.rb                       # origin/renewal から変わった記事（PR を出す前・マージ前）
#   bundle exec ruby tools/kenbuncho/relink.rb --since HEAD~1        # renewal でマージした直後（マージコミットの中身）
#   bundle exec ruby tools/kenbuncho/relink.rb articles/0043/_posts/2013-07-31-0043-RedDotRubyConf2013.md …
#   … --local      # 手元（wrangler dev）の D1 へ
#   … --no-build   # _site が手元の md と揃っている時
#   … --dry-run    # 調べて差分を見せるだけ。D1 に書かない
#
# 検分帳が見せるのは renewal（staging）なので、マージしない直しを送るとカードと画面が食い違う。
# 新しく足したページは D1 に行が無いので書けない（全ページの撮り直しで入る）。

require "json"
require "open3"
require "fileutils"

ROOT = File.expand_path("../..", __dir__)
HERE = __dir__
DB = "rubima-kenbuncho"
WORK = File.join(ROOT, "tmp/review/relink")

args = ARGV.dup
flag = ->(name) { !args.delete(name).nil? }
local = flag["--local"]
build = !flag["--no-build"]
dry = flag["--dry-run"]
since = (i = args.index("--since")) ? args.slice!(i, 2).last : nil
where = local ? "--local" : "--remote"

def sh(*cmd, chdir: ROOT)
  out, status = Open3.capture2(*cmd, chdir: chdir)
  abort "失敗: #{cmd.join(' ')}" unless status.success?
  out
end

def q(value) = "'#{value.to_s.gsub("'", "''")}'"

files = args
if files.empty?
  since ||= "origin/renewal"
  files = sh("git", "diff", "--name-only", since, "--", "articles").lines.map(&:chomp)
end
files = files.map { |f| File.expand_path(f, ROOT).delete_prefix("#{ROOT}/") }
             .select { |f| f.match?(%r{\Aarticles/[^/]+/_posts/[^/]+\.md\z}) && File.exist?(File.join(ROOT, f)) }
             .uniq
abort "送り直す記事がありません（renewal でマージした後なら --since HEAD~1）" if files.empty?

# md → URL は pages.rb と同じ組み方（号のディレクトリは URL では小文字）。id は pages.rb に任せる
vols = files.map { |f| f.split("/")[1] }.uniq
want = files.map { |f| "/articles/#{f.split('/')[1].downcase}/#{File.basename(f, '.md').sub(/\A\d{4}-\d{2}-\d{2}-/, '')}.html" }

sh("bundle", "exec", "jekyll", "build", "--quiet") if build
FileUtils.rm_rf(WORK)
FileUtils.mkdir_p(WORK)
manifest = File.join(WORK, "pages.json")
File.write(manifest, sh("bundle", "exec", "ruby", "tools/review/pages.rb", *vols))
pages = JSON.parse(File.read(manifest)).select { |p| want.include?(p["url"]) }
ids = pages.map { |p| p["id"] }
abort "pages.rb に該当のページがありません: #{want.join(' ')}" if ids.empty?

out = File.join(WORK, "links.json")
sh("node", "tools/review/links.mjs", manifest, out, "--only", ids.join(","))
fresh = JSON.parse(File.read(out))["pages"]

rows = JSON.parse(sh("npx", "wrangler", "d1", "execute", DB, where, "--json",
                     "--command", "SELECT id, links FROM pages WHERE id IN (#{ids.map { |i| q(i) }.join(', ')})", chdir: HERE))
before = rows.first["results"].to_h { |r| [r["id"], JSON.parse(r["links"])] }

count = ->(list, state) { list.count { |l| l["state"] == state } }
sql = []
ids.each do |id|
  # links.mjs は切れたリンクが一本も無いページを出力に載せない。載っていないページは空で上書きする
  now = fresh[id] || []
  unless before.key?(id)
    warn "#{id}: 検分帳にこのページの行が無い（全ページの撮り直しで入る）"
    next
  end
  was = before[id]
  puts "#{id}: 切れている #{count[was, 'dead']} → #{count[now, 'dead']}、要確認 #{count[was, 'unsure']} → #{count[now, 'unsure']}"
  sql << "UPDATE pages SET links = #{q(JSON.generate(now))} WHERE id = #{q(id)};"
end

if dry || sql.empty?
  puts dry ? "（--dry-run なので D1 には書いていない）" : "書き換えるページがありません"
  exit
end
file = File.join(WORK, "relink.sql")
File.write(file, sql.join("\n"))
sh("npx", "wrangler", "d1", "execute", DB, where, "--yes", "--file", file, chdir: HERE)
puts "検分帳の #{sql.size} ページを書き換えた"
