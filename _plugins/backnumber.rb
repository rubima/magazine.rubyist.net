# 本文の末尾の「連載一覧」「バックナンバー」節をビルド時に切り出し、記事の文末（書いた人の枠の後ろ）へ移す（Issue #137）。
# md は無改造のまま、記事を読み終えるまで連載の一覧が割り込まないようにする。
#
# 対象: 見出しが「… 連載一覧」「… バックナンバー」で、直後が一つの箇条書き（各行がリンク一つか、太字の今の回一つ）の節。
#       約 170 本の連載記事が {% for post in site.tags.X %} でこの形を組んでいる。形が違えば何もしない（本文に残す）
#
# 記事（post.data）に足すもの:
#   article_content … 記事レイアウト用の本文（節を除いた HTML）。post.content は RSS 用に全文のまま残す
#   backnumber      … { "id" => 元の見出しの id, "title" => 連載名, "items" => [{ "href", "num", "ord", "label", "current", "parent_of_here" }] }
#                     連載名は見出しから「連載一覧」等を外したもの（「バックナンバー」だけの見出しは題に共通する頭）。
#                     各回の題は、連載名の繰り返しを畳み「【第 N 回】」を num に分ける。今読んでいる回は current
#                     子ページ（親の回の URL に「-…」を足したもの。添削のソースコード・CGI 入門の 2 ページ目等）は一覧に載せない。
#                     子ページを読んでいる時は親の回を current に灯す（Issue #156）

require 'cgi'

module Rubima
  module Backnumber
    HEADING_RE = %r{<h([2-4])\b([^>]*)>(.*?)</h\1>}m
    TITLE_RE = /\A(.*?)\s*(?:連載一覧|バックナンバー)\z/m
    LIST_RE = %r{\A\s*<ul>(.*?)</ul>}m
    LI_RE = %r{<li>(.*?)</li>}m
    NUM_RE = /\A[【\[]?\s*第\s*(\d+)\s*回\s*[】\]]?\s*/

    module_function

    def text_of(html)
      CGI.unescapeHTML(html.gsub(/<[^>]+>/, "")).gsub(/\s+/, " ").strip
    end

    # 箇条書きの一行を { href, text } に。リンク一つ（今の回は太字）だけの行でなければ nil
    def item(li)
      inner = li.strip.sub(%r{\A<p>(.*)</p>\z}m, '\1').strip
      if (m = inner.match(%r{\A<a\b[^>]*\bhref="([^"]*)"[^>]*>(.*?)</a>\z}m))
        { "href" => CGI.unescapeHTML(m[1]), "text" => text_of(m[2]) }
      elsif (m = inner.match(%r{\A<strong>(.*?)</strong>\z}m))
        { "href" => nil, "text" => text_of(m[1]) }
      end
    end

    # 題に共通する頭（連載名）。閉じていない「【第 1」や「第 」の尻尾を落とし、語の途中なら空白まで戻す
    def common_head(texts)
      return "" if texts.size < 2

      head = texts.reduce { |a, b| a[0, (0...[a.size, b.size].min).find { |i| a[i] != b[i] } || [a.size, b.size].min] }
      head = head.sub(/[【\[][^】\]]*\z/, "").sub(/第\s*\d*\s*\z/, "")
      head = head[0...(head.rindex(/\s/) || 0)] unless head.empty? || texts.all? { |t| t[head.size].nil? || t[head.size].match?(/[\s【\[第]/) }
      head.strip
    end

    # 一回分の題から連載名の繰り返しを畳み、「【第 N 回】」を num に分ける。
    # 連載名の直後が語の続きなら畳まない
    def label_of(text, trim)
      rest = text
      if !trim.empty? && rest.start_with?(trim) && rest[trim.size].to_s.match?(/[\s　【\[（(第\-―:：]/)
        cut = rest[trim.size..]
        # 「ActiveLdap を使ってみよう」のように連載名が文の頭（直後がかな）なら、畳むと文が欠けるので残す
        rest = cut unless cut.lstrip.match?(/\A\p{Hiragana}/)
      end
      rest = rest.sub(/\A[\s　\-―:：]+/, "").strip
      num = rest[NUM_RE, 1]
      label = num ? rest.sub(NUM_RE, "").sub(/\A[\s　]+/, "").strip : rest
      label = label.sub(/\A[【\[]([^】\]]*)[】\]]\z/, '\1')   # 「【最終回】」「【前編】」だけの題は括弧を外す
      # 「プログラマーのための YAML 入門 (初級編)」の「(初級編)」だけでは題にならないので畳まない（Issue #156）
      return { "num" => num, "label" => text } if label.match?(/\A[(（][^)）]*[)）]\z/)
      # 題の頭に薄く添える「第 N 回」（題が「第 N 回」だけなら添えない・Issue #156）
      ord = num && !label.empty? ? "第 #{num} 回" : nil
      label = "第 #{num} 回" if label.empty? && num
      { "num" => num, "ord" => ord, "label" => label.empty? ? text : label }
    end

    def current?(href, post)
      return true if href.nil?

      path = href.sub(%r{\A(?:\.\.?/)+}, "/").sub(/\.html\z/, "").sub(/[?#].*\z/, "")
      path == post.url.sub(/\.html\z/, "")
    end

    # 回の URL の名前（今の回は href が無いので記事の URL から）
    def slug_of(item, post)
      (item["href"] || post.url).sub(/[?#].*\z/, "").split("/").last.to_s.sub(/\.html\z/, "")
    end

    # 子ページを外す。子ページを読んでいる時は親の回を灯す
    def drop_children(items, post)
      slugs = items.map { |i| slug_of(i, post) }
      parent = ->(s) { slugs.find { |o| o != s && s.start_with?("#{o}-") } }
      here = items.find { |i| i["current"] }
      if here && (ps = parent[slug_of(here, post)])
        items.each { |i| i["current"] = i["parent_of_here"] = slug_of(i, post) == ps }
      end
      items.reject { |i| parent[slug_of(i, post)] }
    end

    def extract(post)
      return if Array(post.data["tags"]).include?("index")

      html = (post.data["article_content"] || post.content).to_s
      html.to_enum(:scan, HEADING_RE).map { Regexp.last_match }.reverse_each do |h|
        title = text_of(h[3])
        next unless (t = title.match(TITLE_RE))
        next unless (list = html[h.end(0)..].match(LIST_RE))
        next if list[1].include?("<ul") || list[1].include?("<ol")

        items = list[1].scan(LI_RE).map { |(li)| item(li) }
        next if items.empty? || items.any?(&:nil?)

        name = t[1].strip
        head = common_head(items.map { |i| i["text"] })
        name = head if name.empty?
        trim = t[1].strip.empty? ? head : name
        items.each do |i|
          i.merge!(label_of(i["text"], trim))
          i["current"] = current?(i["href"], post)
        end
        items = drop_children(items, post)

        id = h[2][/\bid\s*=\s*(["'])(.*?)\1/m, 2]
        post.data["backnumber"] = {
          "id" => id && CGI.unescapeHTML(id),
          "title" => name.empty? ? title : name,
          "items" => items
        }
        post.data["article_content"] = html[0...h.begin(0)] + html[(h.end(0) + list.end(0))..]
        return
      end
    end
  end
end

# 書いた人の節の切り出し（author_note.rb）の後に走らせる
Jekyll::Hooks.register :posts, :post_convert, priority: :low do |post|
  Rubima::Backnumber.extract(post)
end
