#!/usr/bin/env ruby
# 開巻(kaikan): 記事はあるのに index が無い号を見つけて、WIP index を自動で置く
#
#   ruby tools/kaikan.rb          # 不足分を生成
#   ruby tools/kaikan.rb --check  # 生成せず、不足している号の番号だけ出力（CI 判定用）
#
# GitHub Actions（.github/workflows/kaikan.yml）から呼ばれ、
# 新しい号の最初の記事が push された時に WIP index の PR を自動で出す。

require 'date'
require 'fileutils'

ROOT  = File.expand_path('..', __dir__)
CHECK = ARGV.include?('--check')

missing = []

Dir.glob(File.join(ROOT, 'articles', '[0-9][0-9][0-9][0-9]', '_posts')).sort.each do |posts_dir|
  vol = File.basename(File.dirname(posts_dir))            # "0066"
  has_articles = Dir.glob(File.join(posts_dir, '*.md')).any? { |f| File.basename(f) !~ /-index\.md\z/ }
  has_index    = Dir.glob(File.join(posts_dir, '*-index.md')).any?
  missing << vol if has_articles && !has_index
end

if CHECK
  puts missing.join(' ')
  exit
end

missing.each do |vol|
  path = File.join(ROOT, 'articles', vol, '_posts', "#{Date.today}-index.md")
  File.write(path, <<~MD)
    ---
    layout: post
    title: Rubyist Magazine #{vol} 号
    short_title: #{vol}号（編集中）
    tags: #{vol} index
    wip: true
    ---
    {% include base.html %}

    この号は現在**編集中**です。記事は書き上がりしだい随時公開されており、記事が揃ったところで巻頭言とともに正式リリースされます。

    ## 公開済みの記事

    {% include index_toc.md %}

    ## おねがい

    Rubyist Magazine では、この号に載る記事を執筆してくださる方を随時歓迎しています。詳しくは [CONTRIBUTING.md](https://github.com/rubima/magazine.rubyist.net/blob/master/CONTRIBUTING.md) をご覧ください。
  MD
  puts "開巻: #{vol} 号 -> #{path}"
end

puts '開巻すべき号はありません' if missing.empty?
