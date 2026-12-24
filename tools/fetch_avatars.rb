#!/usr/bin/env ruby
# 著者アバターのスナップショット
#
# 記事の frontmatter（authors: / guests:）の github: を舐めて、著者のアバターを images/authors/<login>.webp に 160px 角で焼く。
# _plugins/home_data.rb がこのファイルの実在を見て icon に昇格させる。焼いていない人は GitHub への直リンクで出る。
#
#   ruby tools/fetch_avatars.rb              # 無いものだけ
#   ruby tools/fetch_avatars.rb --force      # 全部焼き直し
#
# 【運用の注意】
# - generate_ogp.rb と同じく ImageMagick (magick) 依存・macOS ローカルで実行してコミットする運用
# - 本人のアカウント削除や改名で取れなくなったアバターは、既に焼いてあるものがそのまま残る（消すのは人の判断）

require 'yaml'
require 'date'
require 'fileutils'
require 'open3'
require 'net/http'
require 'uri'

ROOT  = File.expand_path('..', __dir__)
OUT   = File.join(ROOT, 'images', 'authors')
SIZE  = 160
FORCE = ARGV.include?('--force')

FileUtils.mkdir_p(OUT)

def fetch(url, limit = 5)
  raise "too many redirects: #{url}" if limit.zero?
  uri = URI(url)
  req = Net::HTTP::Get.new(uri)
  res = Net::HTTP.start(uri.host, uri.port, use_ssl: true) { |h| h.request(req) }
  case res
  when Net::HTTPRedirection then fetch(res['location'], limit - 1)
  when Net::HTTPSuccess     then res.body
  else raise "HTTP #{res.code}"
  end
end

# 160px 角の webp に整形。GitHub 既定の identicon（2 色）はアバターとして扱わない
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

logins = Dir.glob(File.join(ROOT, 'articles', '**', '_posts', '*.md')).flat_map do |path|
  next [] unless File.read(path) =~ /\A---\s*\n(.*?)\n---\s*\n/m
  fm = YAML.safe_load($1, permitted_classes: [Date]) rescue nil
  next [] unless fm
  (Array(fm['authors']) + Array(fm['guests'])).select { |a| a.is_a?(Hash) }.map { |a| a['github'].to_s.strip }
end.reject(&:empty?).uniq.sort

logins.each do |login|
  out = File.join(OUT, "#{login}.webp")
  next if !FORCE && File.exist?(out)
  begin
    puts "github  #{login.ljust(20)} #{bake(fetch("https://github.com/#{login}.png?size=#{SIZE * 2}"), out)}"
  rescue => e
    puts "github  #{login.ljust(20)} ERROR #{e.message}"
  end
end
