# 部品見本（proto/parts/index.html）を組む。サイトの本体と同じ Jekyll で、proto/ を exclude から外した設定を重ねてビルドする。
#   bundle exec ruby proto/parts/build.rb          # tmp/proto-site/ に出す
#   bundle exec ruby proto/parts/build.rb serve    # 同じ設定で jekyll serve（http://127.0.0.1:4002/proto/parts/）
# DESIGN.md「共通の部品」の表を読んで site.parts_groups に配る。見本の側は表の部品名（最初の `…`）で引く。
require "cgi"
require "fileutils"
require "yaml"

Encoding.default_external = Encoding::UTF_8   # LANG の無い端末でも DESIGN.md を UTF-8 で読む
ROOT = File.expand_path("../..", __dir__)
OUT_CONFIG = File.join(ROOT, "tmp", "proto", "_config.yml")
DEST = File.join(ROOT, "tmp", "proto-site")

def inline_md(text)
  CGI.escapeHTML(text.strip).gsub(/`([^`]+)`/) { "<code>#{$1}</code>" }
end

def parts_groups(design)
  section = design[/^## 共通の部品\n(.*?)(?=^## )/m, 1] or abort "DESIGN.md に「## 共通の部品」が無い"
  section.split(/^### /).drop(1).map do |chunk|
    title, *lines = chunk.lines
    parts = lines.grep(/^\|/).drop(2).map do |row|
      name, where, rule = row.strip.delete_prefix("|").delete_suffix("|").split("|").map(&:strip)
      { "key" => name[/`([^`]+)`/, 1], "name" => inline_md(name), "where" => inline_md(where), "rule" => inline_md(rule) }
    end
    { "title" => title.strip, "parts" => parts }
  end
end

config = YAML.load_file(File.join(ROOT, "_config.yml"))
# proto/ の中で組むのは見本の一枚だけ。ほかの試作はそのまま写さない
others = Dir.children(File.join(ROOT, "proto")).reject { |n| n == "parts" }.map { |n| "proto/#{n}" }
others += Dir.children(File.join(ROOT, "proto", "parts")).reject { |n| n == "index.html" }.map { |n| "proto/parts/#{n}" }
overlay = {
  "exclude" => config["exclude"] - ["proto"] + others,
  "parts_groups" => parts_groups(File.read(File.join(ROOT, "DESIGN.md"))),
}
FileUtils.mkdir_p(File.dirname(OUT_CONFIG))
File.write(OUT_CONFIG, overlay.to_yaml)

command = ARGV.first == "serve" ? %w[serve --port 4002] : %w[build]
Dir.chdir(ROOT)
exec("bundle", "exec", "jekyll", *command, "--config", "_config.yml,#{OUT_CONFIG}", "--destination", DEST)
