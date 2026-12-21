# 部品見本（proto/parts/index.html）を手元で組む。組み方の中身は _plugins/parts_showcase.rb（RUBIMA_PARTS=1 で動く）。
#   bundle exec ruby proto/parts/build.rb          # tmp/proto-site/ に出す
#   bundle exec ruby proto/parts/build.rb serve    # 同じ設定で jekyll serve（http://127.0.0.1:4002/proto/parts/）
ROOT = File.expand_path("../..", __dir__)
DEST = File.join(ROOT, "tmp", "proto-site")

command = ARGV.first == "serve" ? %w[serve --port 4002] : %w[build]
Dir.chdir(ROOT)
exec({ "RUBIMA_PARTS" => "1" }, "bundle", "exec", "jekyll", *command, "--destination", DEST)
