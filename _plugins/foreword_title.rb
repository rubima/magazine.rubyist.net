# frozen_string_literal: true

# 巻頭言の題を記事の頭へ（2026-11-18 taea 案）。
#
# 巻頭言（tags に ForeWord）の本文は、頭の見出しに題を書いている（例: 0065 号「# 地域 Ruby 会議の変遷」・65 本中 62 本）。
# frontmatter の title は「0065 号 巻頭言」としか書かれないので、記事の頭の題は「地域 Ruby 会議の変遷」にし
# （号と「巻頭言」は肩書きが言う）、本文の頭の同じ見出しは記事ページから外す（題が二度出ないように）。md は無改造。
#
#   headline        … 巻頭言の題。_plugins/home_data.rb が md の頭の見出しから決める（記事の頭・<title>・og:title・RSS・号の目次が読む）
#   headline_id     … 元の見出しの id。記事の頭の h1 に引き継ぐ
#   article_content … ここで作る。頭の見出しを除いた本文（記事ページ用）。post.content は RSS 用に全文のまま残す
#
# 外すのは headline があり、本文の一番頭が見出し（h1〜h3）の時だけ。地の文から始まる巻頭言（0026・0044・0056 号）は何もしない
module Rubima
  module ForewordTitle
    LEAD_HEADING_RE = %r{\A\s*<h([1-3])\b[^>]*>(.*?)</h\1>\s*}m

    def self.apply(post)
      return unless post.data["headline"]

      html = (post.data["article_content"] || post.content).to_s
      m = html.match(LEAD_HEADING_RE) or return

      post.data["headline_id"] = Rubima::AuthorNote.heading_ids(m[0]).first
      post.data["article_content"] = html[m.end(0)..]
    end
  end
end

# author_note.rb（著者節の切り出し）の後に走る。article_content があればそれを、無ければ本文を削る
Jekyll::Hooks.register :posts, :post_convert do |post|
  Rubima::ForewordTitle.apply(post)
end
