# 何ページかに割った記事の「ページ送り」を部品（nav.page-nav）に組み替える。
# article_content だけを加工し、post.content は RSS 用に元のまま残す。
#
# 対象は二つの書き方（形が違えば何もしない）:
#   番号: 「[ [1](…) | 2 | [3](…) ]」の一行。「|」を kramdown が表の区切りと読み、一行の表になる。リンクの無い番号が今のページ
#   送り: 「[前のページへ](…)」「[目次へ](…)」「[次のページへ](…)」だけの段落。字の揺れは PARA_ROLES にある物だけ拾う

require 'cgi'

module Rubima
  module PageNav
    TABLE_RE = %r{<table>\s*<tbody>\s*<tr>((?:(?!</tr>).)*)</tr>\s*</tbody>\s*</table>\s*}m
    CELL_RE = %r{<td[^>]*>(.*?)</td>}m
    LINK_RE = %r{\A<a\b[^>]*\bhref="([^"]*)"[^>]*>\s*(\d+)\s*</a>\z}m
    NUM_PARA_RE = %r{<p>(\[(?:(?!</p>).)*\])</p>\s*}m
    # 字を足すのは、段落がそれだけのリンクでできていても本文の普通のリンクと取り違えようがない物に限る。
    # 「付録ページへ」は付録が最後のページの次に置かれた記事の、次のページへの送り
    PARA_ROLES = {
      "前のページへ" => :prev, "前ページへ" => :prev,
      "目次へ" => :toc, "目次ページへ" => :toc,
      "次のページへ" => :next, "次ページへ" => :next, "付録ページへ" => :next
    }.freeze
    PARA_LABEL = Regexp.union(PARA_ROLES.keys)
    PARA_RE = %r{<p>((?:\s*<a\b[^>]*>(?:#{PARA_LABEL.source})</a>\s*)+)</p>\s*}m
    PARA_LINK_RE = %r{<a\b[^>]*\bhref="([^"]*)"[^>]*>(#{PARA_LABEL.source})</a>}

    CHEVRON = {
      left: '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M15.41 7.41 14 6l-6 6 6 6 1.41-1.41L10.83 12z"/></svg>',
      right: '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M10 6 8.59 7.41 13.17 12l-4.58 4.59L10 18l6-6z"/></svg>'
    }.freeze
    TOC_ICON = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M3 13h2v-2H3v2zm0 4h2v-2H3v2zm0-8h2V7H3v2zm4 4h14v-2H7v2zm0 4h14v-2H7v2zM7 7v2h14V7H7z"/></svg>'

    module_function

    # 番号の並びでなければ nil
    def numbered(cells)
      return nil if cells.size < 2
      return nil unless cells.first.lstrip.start_with?("[") && cells.last.rstrip.end_with?("]")

      pages = cells.map do |c|
        inner = c.strip.sub(/\A\[\s*/, "").sub(/\s*\]\z/, "").strip
        if (m = inner.match(LINK_RE))
          { "num" => m[2].to_i, "href" => CGI.unescapeHTML(m[1]) }
        elsif inner.match?(/\A\d+\z/)
          { "num" => inner.to_i, "href" => nil }
        end
      end
      return nil if pages.any?(&:nil?)
      return nil unless pages.count { |p| p["href"].nil? } == 1
      return nil unless pages.map { |p| p["num"] } == (1..pages.size).to_a

      pages
    end

    def link(href, cls, label, dir)
      icon = CHEVRON[dir]
      body = dir == :left ? "#{icon}<span>#{label}</span>" : "<span>#{label}</span>#{icon}"
      %(<a class="#{cls}" href="#{CGI.escapeHTML(href)}" rel="#{dir == :left ? 'prev' : 'next'}">#{body}</a>)
    end

    def side(href, cls, label, dir)
      href ? link(href, cls, label, dir) : %(<span class="#{cls}" aria-hidden="true"></span>)
    end

    def render_numbered(pages)
      cur = pages.index { |p| p["href"].nil? }
      prev = cur.positive? ? pages[cur - 1]["href"] : nil
      nxt = pages[cur + 1]&.fetch("href")
      nums = pages.map do |p|
        if p["href"]
          %(<li><a href="#{CGI.escapeHTML(p['href'])}" aria-label="#{p['num']} ページ目">#{p['num']}</a></li>)
        else
          %(<li><span class="is-current" aria-current="page" aria-label="#{p['num']} ページ目（このページ）">#{p['num']}</span></li>)
        end
      end
      %(<nav class="page-nav" aria-label="ページ送り">) +
        side(prev, "page-nav-prev", "前のページ", :left) +
        %(<ol class="page-nav-nums" role="list">#{nums.join}</ol>) +
        side(nxt, "page-nav-next", "次のページ", :right) +
        %(</nav>\n\n)
    end

    def render_para(links)
      prev = links[:prev]
      toc = links[:toc]
      nxt = links[:next]
      mid = toc ? %(<a class="page-nav-toc" href="#{CGI.escapeHTML(toc)}">#{TOC_ICON}<span>目次</span></a>) : %(<span class="page-nav-toc" aria-hidden="true"></span>)
      %(<nav class="page-nav" aria-label="ページ送り">) +
        side(prev, "page-nav-prev", "前のページ", :left) + mid +
        side(nxt, "page-nav-next", "次のページ", :right) +
        %(</nav>\n\n)
    end

    def transform(html)
      out = html.gsub(TABLE_RE) do |whole|
        pages = numbered(Regexp.last_match(1).scan(CELL_RE).flatten)
        pages ? render_numbered(pages) : whole
      end
      out = out.gsub(NUM_PARA_RE) do |whole|
        pages = numbered(Regexp.last_match(1).split("|"))
        pages ? render_numbered(pages) : whole
      end
      out.gsub(PARA_RE) do |whole|
        found = Regexp.last_match(1).scan(PARA_LINK_RE).map { |href, label| [PARA_ROLES[label], href] }
        roles = found.map(&:first)
        next whole if roles.uniq.size != roles.size

        render_para(found.to_h { |role, href| [role, CGI.unescapeHTML(href)] })
      end
    end

    def apply(post)
      return if Array(post.data["tags"]).include?("index")

      html = (post.data["article_content"] || post.content).to_s
      out = transform(html)
      post.data["article_content"] = out unless out == html
    end
  end
end

# author_note.rb・backnumber.rb と同じく、変換の後の article_content に掛ける
Jekyll::Hooks.register :posts, :post_convert, priority: :low do |post|
  Rubima::PageNav.apply(post)
end
