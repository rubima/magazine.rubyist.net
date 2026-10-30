# 本文の「著者について」節をビルド時に切り出し、記事末の著者枠へ移す（Issue #44）。
# md は無改造のまま、記事ごとの著者紹介が当時の肩書きで残る。
#
# 記事（post.data）に足すもの:
#   author_note       … 切り出した節の HTML（見出しは除く。複数あれば連結）
#   author_note_title … 定型でない見出し（「筆者について というか 猫について」等）。定型なら nil
#
# 長すぎる節はエッセイに近いので本文に残す。Hotlinks の「プロフィール」はゲストの紹介なので対象外。

module Rubima
  module AuthorNote
    PLAIN_TITLES = %w[著者について 著者紹介 筆者について 筆者紹介 著者 執筆者 執筆者紹介 著者プロフィール 書いた人 書いた人たち].freeze
    TITLE_RE = /\A(?:#{PLAIN_TITLES.join("|")})(?:\z|[\s　（(:：]|というか)/
    HEADING_RE = %r{<h([1-6])\b[^>]*>(.*?)</h\1>}m
    # 節はここで終わる（見出し以外の境界）。kramdown の脚注は本文の末尾に付き、古い連載は文末にページ送りがある
    STOP_RE = %r{<div class="footnotes"|<hr\s*/?>|<p>(?:(?!</p>).)*(?:前|次)ページへ}m
    SKIP_TAGS = %w[index Hotlinks].freeze
    MAX_CHARS = 1200

    module_function

    def text_of(html)
      html.gsub(/<[^>]+>/, "").strip
    end

    # [[開始, 終了, 見出し, 中身], ...] を返す
    def sections(html)
      heads = html.to_enum(:scan, HEADING_RE).map { Regexp.last_match }
      heads.each_with_index.filter_map do |m, i|
        title = text_of(m[2])
        next unless title.match?(TITLE_RE)

        following = heads[(i + 1)..]
        finish = section_end(html, m, following)
        # 紹介文まで見出しになっている md がある（## 著者について の次の行も ##）。中身が空なら次の見出しも節に含める
        finish = section_end(html, m, following[1..] || []) if text_of(html[m.end(0)...finish]).empty?
        [m.begin(0), finish, title, html[m.end(0)...finish].strip]
      end
    end

    def section_end(html, heading, following)
      nxt = following.find { |h| h[1].to_i <= heading[1].to_i }
      finish = nxt ? nxt.begin(0) : html.size
      stop = html.index(STOP_RE, heading.end(0))
      stop && stop < finish ? stop : finish
    end

    def extract(post)
      return if (Array(post.data["tags"]) & SKIP_TAGS).any?

      html = post.content.to_s
      found = sections(html).reject { |_, _, _, inner| text_of(inner).empty? || text_of(inner).size > MAX_CHARS }
      return if found.empty?

      found.reverse_each { |from, to, _, _| html = html[0...from] + html[to..] }
      post.content = html
      post.data["author_note"] = found.map(&:last).join("\n")
      title = found.first[2]
      post.data["author_note_title"] = PLAIN_TITLES.include?(title) ? nil : title
    end
  end
end

Jekyll::Hooks.register :posts, :post_convert do |post|
  Rubima::AuthorNote.extract(post)
end
