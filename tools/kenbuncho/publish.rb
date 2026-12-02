#!/usr/bin/env ruby
# 検分帳にページの一覧と画面写真を送って、Worker を出す（Issue #128）。
#
#   ruby tools/kenbuncho/publish.rb                 # 本番へ: 表を整える → 一覧を D1 に → 画面写真を R2 に → wrangler deploy
#   ruby tools/kenbuncho/publish.rb --local         # 手元（wrangler dev）の D1 / R2 へ。deploy はしない
#   ruby tools/kenbuncho/publish.rb --no-shots      # 画面写真は送らない（一覧と警告だけ入れ替える時）
#   ruby tools/kenbuncho/publish.rb --no-deploy     # データだけ送る
#   ruby tools/kenbuncho/publish.rb --deploy-only   # Worker だけ出す
#   … --from <dir> --links <file>                   # 材料の置き場を替える（試し用）
#
# 材料（先に作る。README.md の「撮り直し」）:
#   tmp/review/kenbun/data.json … shoot.mjs --thumb の出力（ページの一覧・警告・画面写真の名前）
#   tmp/review/kenbun/thumbs/   … 画面写真
#   tmp/review/links.json       … links.mjs の出力（リンク切れ。無ければ空で入れる）
#
# コメント・「見た」の印・名簿には触らない（pages と meta だけ入れ替える）。

require "json"
require "tmpdir"

ROOT = File.expand_path("../..", __dir__)
HERE = __dir__
DB = "rubima-kenbuncho"
BUCKET = "rubima-kenbuncho"
local = ARGV.include?("--local")
where = local ? "--local" : "--remote"

def run(*cmd)
  puts "$ #{cmd.join(' ')}"
  system(*cmd, chdir: HERE) or abort "失敗: #{cmd.first(4).join(' ')} …"
end

def q(value)
  value.nil? ? "NULL" : "'#{value.to_s.gsub("'", "''")}'"
end

unless ARGV.include?("--deploy-only")
  from = ARGV.include?("--from") ? File.expand_path(ARGV[ARGV.index("--from") + 1]) : File.join(ROOT, "tmp/review/kenbun")
  data_path = File.join(from, "data.json")
  abort "#{data_path} がありません。先に shoot.mjs --thumb を回してください（README.md）" unless File.exist?(data_path)
  data = JSON.parse(File.read(data_path))
  links_path = ARGV.include?("--links") ? File.expand_path(ARGV[ARGV.index("--links") + 1]) : File.join(ROOT, "tmp/review/links.json")
  links = File.exist?(links_path) ? JSON.parse(File.read(links_path)) : { "pages" => {} }
  warn "tmp/review/links.json がありません。リンク切れは空で入れます" unless File.exist?(links_path)

  run "npx", "wrangler", "d1", "execute", DB, where, "--yes", "--file", "schema.sql"

  sql = ["DELETE FROM pages;"]
  uploads = []
  data["pages"].each_with_index do |p, i|
    people = Array(p["authors"]).map { |a| { name: a["name"], github: a["github"], role: a["role"] } } +
             Array(p["guests"]).map { |a| { name: a["name"], github: a["github"], role: a["role"] || "登場" } }
    key = p["id"].gsub(/[^\w.-]/, "_")
    thumb = p.dig("shots", "thumb")
    file = thumb && File.join(from, thumb)
    shot = file && File.exist?(file) ? "shots/#{key}.jpg" : nil
    uploads << { key: shot, file: file } if shot
    sql << "INSERT INTO pages (id, vol, kind, url, title, authors, warnings, links, shot, shot_at, sort) VALUES (" \
           "#{q(p['id'])}, #{q(p['vol'])}, #{q(p['kind'])}, #{q(p['url'])}, #{q(p['title'])}, #{q(JSON.generate(people))}, " \
           "#{q(JSON.generate(p['warnings'] || []))}, #{q(JSON.generate(links['pages'][p['id']] || []))}, #{q(shot)}, #{q(p['shotAt'])}, #{i});"
  end
  sql << "INSERT OR REPLACE INTO meta (key, value) VALUES ('generated_at', #{q(data['generatedAt'])});"
  sql << "INSERT OR REPLACE INTO meta (key, value) VALUES ('links_at', #{q(links['generatedAt'])});"

  Dir.mktmpdir("kenbuncho") do |dir|
    File.write(File.join(dir, "pages.sql"), sql.join("\n"))
    run "npx", "wrangler", "d1", "execute", DB, where, "--yes", "--file", File.join(dir, "pages.sql")
    puts "ページ #{data['pages'].size} 件を入れ替えた"
    unless ARGV.include?("--no-shots") || uploads.empty?
      File.write(File.join(dir, "shots.json"), JSON.generate(uploads))
      run "npx", "wrangler", "r2", "bulk", "put", BUCKET, where, "--filename", File.join(dir, "shots.json"), "--content-type", "image/jpeg"
      puts "画面写真 #{uploads.size} 枚を送った"
    end
  end
end

run "npx", "wrangler", "deploy" unless local || ARGV.include?("--no-deploy")
