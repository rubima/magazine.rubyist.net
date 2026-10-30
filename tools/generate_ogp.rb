#!/usr/bin/env ruby
# 仮 OGP 画像ジェネレータ（リニューアル試作）
#
# 全記事の frontmatter からタイトル・著者を、本文から最初の写真を拾い、
# 1200x630 の OGP 画像を images/ogp/ に焼く。
#
#   ruby tools/generate_ogp.rb          # 差分だけ（元記事より新しい画像はスキップ）
#   ruby tools/generate_ogp.rb --force  # 全部焼き直し
#
# 【仮実装の注意】
# - ImageMagick (magick) とヒラギノ角ゴシック（macOS）に依存。
#   本番はデザインテンプレート確定後に CI 生成 or Worker 動的生成へ引っ越す想定。
# - 出力はリポジトリにコミットする運用（CF Pages のビルド環境に magick が無いため）。

require 'yaml'
require 'fileutils'

ROOT  = File.expand_path('..', __dir__)
OUT   = File.join(ROOT, 'images', 'ogp')
FONT_B = '/System/Library/Fonts/ヒラギノ角ゴシック W6.ttc'
FONT_R = '/System/Library/Fonts/ヒラギノ角ゴシック W3.ttc'
FORCE = ARGV.include?('--force')

BG     = '#faf9f7'
INK    = '#37352f'
SUB    = '#9b9a97'
ACCENT = '#b8273f'

FileUtils.mkdir_p(OUT)

AUTHORS = YAML.load_file(File.join(ROOT, '_data', 'authors.yml'))

# post_author（台帳キーのカンマ区切り）を表示名にする。台帳に無ければキーのまま
def author_names(raw)
  raw.to_s.split(/\s*[,、]\s*/).reject(&:empty?).map do |key|
    ((AUTHORS[key] || {})['name'] || key).tr('　', ' ')
  end.join('・')
end

def first_image(body)
  body.scan(%r{/images/([^\s\)"'#\?]+)}) do |m|
    cand = m[0]
    next if cand.include?('title_mark')
    next unless cand =~ /\.(png|jpe?g|gif|webp)\z/i
    f = File.join(ROOT, 'images', cand)
    return f if File.exist?(f)
  end
  nil
end

posts = Dir.glob(File.join(ROOT, 'articles', '**', '_posts', '*.md')).sort
done = skipped = failed = 0

posts.each do |path|
  src = File.read(path)
  next unless src =~ /\A---\s*\n(.*?)\n---\s*\n(.*)\z/m
  fm_raw, body = $1, $2
  fm = YAML.safe_load(fm_raw, permitted_classes: [Date]) rescue nil
  next unless fm && fm['title']

  rel  = path.sub(ROOT + '/', '')
  dir  = File.dirname(File.dirname(rel))                        # articles/0065
  name = File.basename(rel, '.md').sub(/\A\d{4}-\d{2}-\d{2}-/, '')
  slug = "#{dir}/#{name}".gsub('/', '-')                        # articles-0065-0065-Foo
  out  = File.join(OUT, "#{slug}.jpg")

  if !FORCE && File.exist?(out) && File.mtime(out) > File.mtime(path)
    skipped += 1
    next
  end

  title  = fm['title'].to_s
  author = author_names(fm['post_author'])
  photo  = first_image(body)

  footer = author.empty? ? 'Rubyist Magazine' : "#{author} ・ Rubyist Magazine"

  cmd = ['magick', '-size', '1200x630', "xc:#{BG}"]
  text_w = 1040
  if photo
    text_w = 560
    cmd += ['(', photo, '-resize', '520x630^', '-gravity', 'center', '-extent', '520x630', ')',
            '-gravity', 'east', '-composite']
  end
  cmd += ['-fill', ACCENT, '-draw', 'rectangle 0,0 16,630']
  # ブランド（左上）
  cmd += ['(', '-gravity', 'NorthWest', '-background', 'none', '-fill', ACCENT, '-font', FONT_B,
          '-pointsize', '36', 'label:るびま。', ')',
          '-gravity', 'NorthWest', '-geometry', '+64+48', '-composite']
  # タイトル（左揃え・自動折返し・最大64pt）
  cmd += ['(', '-gravity', 'NorthWest', '-background', 'none', '-fill', INK, '-font', FONT_B,
          '-define', 'caption:max-pointsize=64',
          '-size', "#{text_w}x330", "caption:#{title}", ')',
          '-gravity', 'NorthWest', '-geometry', '+64+140', '-composite']
  # フッタ（著者 ・ Rubyist Magazine）
  cmd += ['(', '-gravity', 'NorthWest', '-background', 'none', '-fill', SUB, '-font', FONT_R,
          '-define', 'caption:max-pointsize=24',
          '-size', "#{text_w}x36", "caption:#{footer}", ')',
          '-gravity', 'SouthWest', '-geometry', '+64+44', '-composite']
  cmd += ['-quality', '85', out]

  if system(*cmd, err: File::NULL)
    done += 1
  else
    failed += 1
    warn "NG: #{rel}"
  end
end

puts "done=#{done} skipped=#{skipped} failed=#{failed} -> #{OUT}"
