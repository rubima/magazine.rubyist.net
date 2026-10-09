#!/usr/bin/env ruby
# 著者アバターのスナップショット（Issue #30）
#
# _data/authors.yml を舐めて、著者の顔を images/authors/ に 160px 角の webp で焼く。
#   github: がある人 … https://github.com/<login>.png を取る → images/authors/<login>.webp
#   x: がある人      … GitHub の顔が無い（または既定の identicon の）人だけ X の顔を取る → images/authors/x-<handle>.webp
# _plugins/home_data.rb がこのファイルの実在を見て icon に昇格させるので、yml に icon: を書く必要はない。
#
#   ruby tools/fetch_avatars.rb              # 無いものだけ
#   ruby tools/fetch_avatars.rb --force      # 全部焼き直し
#   ruby tools/fetch_avatars.rb --x-map m.json   # X の顔の URL を手で渡す（{"handle": "https://pbs.twimg.com/.../xxx_normal.jpg"}）
#
# X の顔の URL は X API v2（users/by?usernames=…&user.fields=profile_image_url）で引く。
# 環境変数 X_BEARER_TOKEN があれば自分で引き、無ければ --x-map を使う（どちらも無ければ X は飛ばす）。
#
# 【運用の注意】
# - generate_ogp.rb と同じく ImageMagick (magick) 依存・macOS ローカルで実行してコミットする運用
# - 本人のアカウント削除や改名で取れなくなった顔は、既に焼いてあるものがそのまま残る（消すのは人の判断）

require 'yaml'
require 'json'
require 'fileutils'
require 'open3'
require 'net/http'
require 'uri'

ROOT  = File.expand_path('..', __dir__)
OUT   = File.join(ROOT, 'images', 'authors')
SIZE  = 160
FORCE = ARGV.include?('--force')
XMAP  = (i = ARGV.index('--x-map')) ? JSON.parse(File.read(ARGV[i + 1])) : {}
TOKEN = ENV['X_BEARER_TOKEN']

FileUtils.mkdir_p(OUT)

def fetch(url, limit = 5)
  raise "too many redirects: #{url}" if limit.zero?
  uri = URI(url)
  req = Net::HTTP::Get.new(uri)
  req['Authorization'] = "Bearer #{TOKEN}" if uri.host == 'api.x.com' && TOKEN
  res = Net::HTTP.start(uri.host, uri.port, use_ssl: true) { |h| h.request(req) }
  case res
  when Net::HTTPRedirection then fetch(res['location'], limit - 1)
  when Net::HTTPSuccess     then res.body
  else raise "HTTP #{res.code}"
  end
end

# 160px 角の webp に整形。GitHub 既定の identicon（2 色）は顔として扱わない
def bake(bytes, out)
  tmp = "#{out}.src"
  File.binwrite(tmp, bytes)
  colors, = Open3.capture2('magick', 'identify', '-format', '%k', "#{tmp}[0]")
  if colors.to_i <= 2
    File.delete(tmp)
    return :identicon
  end
  _, err, st = Open3.capture3('magick', "#{tmp}[0]", '-resize', "#{SIZE}x#{SIZE}^", '-gravity', 'center',
                              '-extent', "#{SIZE}x#{SIZE}", '-strip', '-quality', '85', out)
  File.delete(tmp)
  st.success? ? :ok : (warn(err); :failed)
end

ledger = YAML.load_file(File.join(ROOT, '_data', 'authors.yml'))
entries = ledger.map { |key, v| [key, v || {}] }

# --- GitHub ---
gh_face = {}   # login => true（顔が取れた or 既にある）
entries.map { |_, v| v['github'] }.compact.reject(&:empty?).uniq.each do |login|
  out = File.join(OUT, "#{login}.webp")
  if !FORCE && File.exist?(out)
    gh_face[login] = true
    next
  end
  begin
    r = bake(fetch("https://github.com/#{login}.png?size=#{SIZE * 2}"), out)
    gh_face[login] = (r == :ok)
    puts "github  #{login.ljust(20)} #{r}"
  rescue => e
    puts "github  #{login.ljust(20)} ERROR #{e.message}"
  end
end

# --- X（GitHub の顔が無い人だけ）---
need = entries.select { |_, v| h = v['x'].to_s; !h.empty? && !gh_face[v['github']] }
             .map { |_, v| v['x'] }.uniq
need.reject! { |h| !FORCE && File.exist?(File.join(OUT, "x-#{h}.webp")) }

urls = XMAP.dup
if TOKEN && (missing = need - urls.keys).any?
  missing.each_slice(100) do |batch|
    data = JSON.parse(fetch("https://api.x.com/2/users/by?usernames=#{batch.join(',')}&user.fields=profile_image_url"))
    Array(data['data']).each { |u| urls[u['username']] = u['profile_image_url'] }
    Array(data['errors']).each { |e| puts "x       #{e['value'].to_s.ljust(20)} not found" }
  end
end

need.each do |h|
  url = urls[h] or (puts "x       #{h.ljust(20)} skipped (URL 不明。X_BEARER_TOKEN か --x-map を)"; next)
  if url.include?('default_profile')
    puts "x       #{h.ljust(20)} default (顔なし)"
    next
  end
  big = url.sub(/_normal(\.\w+)\z/, '_400x400\1')
  begin
    r = bake(fetch(big), File.join(OUT, "x-#{h}.webp"))
    puts "x       #{h.ljust(20)} #{r}"
  rescue => e
    puts "x       #{h.ljust(20)} ERROR #{e.message}"
  end
end
