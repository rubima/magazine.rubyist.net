# frozen_string_literal: true

# 巻頭言の記事ページで、本文の頭の見出し（タイトル）を外す。タイトルは記事の頭に出すので二度出さない。
# 地の文から始まる巻頭言は何もしない。
#
#   headline_id     … 元の見出しの id。記事の頭の h1 に引き継ぐ
#   article_content … 頭の見出しを除いた本文（記事ページ用）。post.content は RSS 用に全文のまま残す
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

# author_note.rb の後に走る
Jekyll::Hooks.register :posts, :post_convert do |post|
  Rubima::ForewordTitle.apply(post)
end
