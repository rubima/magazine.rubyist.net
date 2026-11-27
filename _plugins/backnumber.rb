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

    # 題の頭の連載名を畳めるか。直後が語の続きなら畳まない。
    # 「ActiveLdap を使ってみよう」のように連載名が文の頭（直後がかな）なら、畳むと文が欠けるので畳まない
    def trimmable?(text, trim)
      !trim.empty? && text.start_with?(trim) && text[trim.size].to_s.match?(/[\s　【\[（(第\-―:：]/) &&
        !text[trim.size..].lstrip.match?(/\A\p{Hiragana}/)
    end

    # 題の尻の「前編」「後編」（「【後編】」「（前編）」も）と、括弧に入った「(初級編)」「【検証編】」の類
    HALF_RE = /\A(.*?)[\s　]*(?:[【\[（(][\s　]*([^】\]）)\s　]{1,6}編)[\s　]*[】\]）)]|([前中後]編))\z/

    # 一回分の題を { num, ord, label } に。連載名の繰り返しを畳み、回の印（「第 N 回」「最終回」「前編」「後編」「(初級編)」の類）を ord に分けて
    # 題の頭に薄く添える（Issue #156）。印を外して題が残らなければ、題には連載名（name）を出す（「第 2 回　build Ruby on Windows」）。
    # 「第 N 回」があれば前編・後編は題に残す（「第 33 回　大場さん夫妻 前編」）
    def label_of(text, trim, name)
      rest = text
      rest = rest[trim.size..] if trimmable?(text, trim)
      rest = rest.sub(/\A[\s　\-―:：]+/, "").strip
      num = rest[NUM_RE, 1]
      label = num ? rest.sub(NUM_RE, "").sub(/\A[\s　]+/, "").strip : rest
      label = label.sub(/\A[【\[]([^】\]]*)[】\]]\z/, '\1')   # 「【最終回】」だけの題は括弧を外す
      ord = num ? "第 #{num} 回" : nil
      if !num && (m = label.match(HALF_RE))
        ord = m[2] || m[3]
        label = m[1].strip
      elsif label == "最終回"
        ord = label
        label = ""
      end
      # 「プログラマーのための YAML 入門 (初級編)」の「(初級編)」だけでは題にならないので、連載名を戻す
      label = "#{name} #{label}" if label.match?(/\A[(（][^)）]*[)）]\z/)
      label = name if label.empty? && ord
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
      html.to_enum(:scan, HEADING_RE).map { Regexp.last_match }.reverse_each.with_index do |h, nth|
        title = text_of(h[3])
        next unless (list = html[h.end(0)..].match(LIST_RE))
        next if list[1].include?("<ul") || list[1].include?("<ol")

        items = list[1].scan(LI_RE).map { |(li)| item(li) }
        next if items.empty? || items.any?(&:nil?)

        items.each { |i| i["current"] = current?(i["href"], post) }
        if (t = title.match(TITLE_RE))
          name = t[1].strip
        else
          # 見出しが「連載一覧」で終わらなくても、本文の最後の節が今の回を含む箇条書き一つだけなら連載の一覧
          # （0029 jpmobile の「jpmobile + Rails 2.3.x で作る携帯サイト入門」・Issue #156）
          next unless nth.zero? && html[(h.end(0) + list.end(0))..].strip.empty? && items.any? { |i| i["current"] }
          name = title
        end
        items = drop_children(items, post)

        head = common_head(items.map { |i| i["text"] })
        trim = name.empty? ? head : name
        name = head if name.empty?
        # 連載名で畳めない回が一つでもあれば、どの回も畳まず元の題のまま出す（前編だけ「前編」になるのを避ける・Issue #156）
        trim = "" unless items.all? { |i| trimmable?(i["text"], trim) }
        items.each { |i| i.merge!(label_of(i["text"], trim, name)) }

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
