# frozen_string_literal: true

# 部品見本（proto/parts/index.html）を組む。試作サイト（Cloudflare のビルド。環境変数 WORKERS_CI）と、
# 手元の RUBIMA_PARTS=1（proto/parts/build.rb が立てる）の時だけ動く。本家のビルドと check_renewal では何もしない。
#   - exclude から proto を外し、proto の中は見本の一枚だけを組む（ほかの試作と build.rb は写さない）
#   - DESIGN.md「共通の部品」の表を読んで site.parts_groups に配る（組の名前・部品名 key・名前・使う所・決め事）。
#     key は名前の欄の最初の `…`。見本の側（proto/parts/index.html）はこれで case を引く
# jekyll serve は _plugins の変更を拾わず、表も立ち上げた時に一度だけ読むので、ここか DESIGN.md の表を直したら serve を立て直す。
require "cgi"

module RubimaParts
  def self.enabled?
    !ENV["WORKERS_CI"].to_s.empty? || !ENV["RUBIMA_PARTS"].to_s.empty?
  end

  def self.inline_md(text)
    CGI.escapeHTML(text.strip).gsub(/`([^`]+)`/) { "<code>#{Regexp.last_match(1)}</code>" }
  end

  def self.groups(design)
    section = design[/^## 共通の部品\n(.*?)(?=^## )/m, 1] or raise "DESIGN.md に「## 共通の部品」が無い"
    section.split(/^### /).drop(1).map do |chunk|
      title, *lines = chunk.lines
      parts = lines.grep(/^\|/).drop(2).map do |row|
        name, where, rule = row.strip.delete_prefix("|").delete_suffix("|").split("|").map(&:strip)
        { "key" => name[/`([^`]+)`/, 1], "name" => inline_md(name), "where" => inline_md(where), "rule" => inline_md(rule) }
      end
      { "title" => title.strip, "parts" => parts }
    end
  end
end

Jekyll::Hooks.register :site, :after_init do |site|
  next unless RubimaParts.enabled?

  proto = File.join(site.source, "proto")
  others = Dir.children(proto).reject { |n| n == "parts" }.map { |n| "proto/#{n}" }
  others += Dir.children(File.join(proto, "parts")).reject { |n| n == "index.html" }.map { |n| "proto/parts/#{n}" }
  site.exclude = site.exclude - ["proto"] + others
  site.config["parts_groups"] = RubimaParts.groups(File.read(File.join(site.source, "DESIGN.md"), encoding: "UTF-8"))
end
