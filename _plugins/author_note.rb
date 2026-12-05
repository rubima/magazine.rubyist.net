# 本文の「著者について」節をビルド時に切り出し、記事末の著者枠へ移す（Issue #44）。
# md は無改造のまま、記事ごとの著者紹介が当時の肩書きで残る。
#
# 記事（post.data）に足すもの:
#   article_content   … 記事レイアウト用の本文（紹介を除いた HTML）。post.content は RSS 用に全文のまま残す
#   author_note_anchors / author_list[n]["note_anchors"] … 移設した見出しの元の id。
#                       ありふれた見出しの id（著者について 等）は、節が無い記事にも置く（keep_plain_anchors）
#   author_list[n]["note"] … その人の紹介文。節の人名見出しを台帳と照合して、著者ごとに割り振る
#   author_note       … 誰にも割り振れなかった残り（「Special Thanx」等。照合できない節は丸ごと）
#
# 長すぎる節はエッセイに近いので本文に残す。Hotlinks の「プロフィール」はゲストの紹介なので対象外。
#
# frontmatter の authors: / guests: の profile:（その記事の時点の紹介文）があれば、それを note にする（Issue #101）。
# 本文に残った「著者について」節は、profile の無い人の分だけ今までどおり切り出す。

require 'cgi'

module Rubima
  module AuthorNote
    PLAIN_TITLES = %w[著者について 著者紹介 筆者について 筆者紹介 著者 執筆者 執筆者紹介 著者プロフィール 書いた人 書いた人たち].freeze
    TITLE_RE = /\A(?:#{PLAIN_TITLES.join("|")})(?:\z|[\s　（(:：]|というか)/
    HEADING_RE = %r{<h([1-6])\b[^>]*>(.*?)</h\1>}m
    # 節はここで終わる（見出し以外の境界）。kramdown の脚注は本文の末尾に付き、古い連載は文末にページ送りがある
    STOP_RE = %r{<div class="footnotes"|<hr\s*/?>|<p>(?:(?!</p>).)*(?:前|次)の?ページへ}m
    SKIP_TAGS = %w[index Hotlinks].freeze
    MAX_CHARS = 1200

    module_function

    def text_of(html)
      html.gsub(/<[^>]+>/, "").strip
    end

    def heading_ids(html)
      html.to_enum(:scan, HEADING_RE).filter_map do
        head = Regexp.last_match[0]
        id = head[/\bid\s*=\s*(["'])(.*?)\1/m, 2]
        CGI.unescapeHTML(id) if id
      end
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

    def from_profiles(post)
      people = Array(post.data["author_list"]) + Array(post.data["credit_list"]) + Array(post.data["guest_list"])
      return unless people.any? { |a| a["profile"] && !a["profile"].to_s.strip.empty? }

      md = post.site.find_converter_instance(Jekyll::Converters::Markdown)
      people.each do |a|
        text = a["profile"]
        next if text.nil? || text.to_s.strip.empty?

        # 本文と同じ書き方（{{base}} の画像・{% post_url %} 等）が使えるよう、Liquid を通してから Markdown にする
        text = render_liquid(post, text.to_s) if text.to_s.match?(/\{\{|\{%/)
        # 「[a](…) | [b](…)」の縦棒を kramdown が表の区切りに読むので、表示する時だけ文字にする（紹介文そのものは変えない）
        text = text.to_s.lines.map { |l| l.start_with?("|") ? l : l.gsub(/(?<!\\)\|/, "\\|") }.join
        a["note"] = md.convert(text).strip
      end
      post.data["profiles_used"] = true
    end

    # 紹介文の Liquid を記事と同じ変数で読む。base は _includes/base.html と同じ数え方（記事の URL の深さぶんの ../）
    def render_liquid(post, text)
      depth = post.url.split("/").size - 1
      depth += 1 if post.url.end_with?("/") && post.url != "/"
      base = depth <= 1 ? "." : Array.new(depth - 1, "..").join("/")
      payload = post.site.site_payload.merge("page" => post.to_liquid, "base" => base)
      info = { registers: { site: post.site, page: payload["page"] }, strict_filters: false, strict_variables: false }
      post.site.liquid_renderer.file("#{post.path}#profile").parse(text).render!(payload, info)
    rescue StandardError => e
      Jekyll.logger.warn "AuthorNote:", "profile の Liquid を読めません（#{post.relative_path}）: #{e.message}"
      text
    end

    # 顔が出る人は、紹介文の頭の本人の画像を外す（著者枠の顔と二重になる）
    def drop_leading_face(post)
      (Array(post.data["author_list"]) + Array(post.data["credit_list"]) + Array(post.data["guest_list"])).each do |a|
        next unless a["note"] && (a["icon"] || a["github"])

        a["note"] = a["note"].sub(%r{\A(\s*<p>)\s*<img\b[^>]*>\s*(?:<br\s*/?>\s*)?}, '\1')
      end
    end

    # profiles に移した紹介文は本文に無いので、RSS（post.content）の末尾に足し直す。記事ページは article_content を出す
    def append_profiles_to_feed(post)
      return unless post.data["profiles_used"]

      people = (Array(post.data["author_list"]) + Array(post.data["credit_list"]) + Array(post.data["guest_list"])).select { |a| a["note"] }
      return if people.empty?

      post.data["article_content"] ||= post.content.to_s
      post.content = post.content.to_s + "\n<h2>書いた人</h2>\n" +
                     people.map { |a| "<p><strong>#{CGI.escapeHTML(a['display'].to_s)}</strong></p>\n#{a['note']}" }.join("\n")
    end

    # 「### 書いた人」の下が書き手の名前だけの節は、紹介文ではなく本文の頭の署名（0057 とちぎ 07 等）。
    # 文末へ運ぶと紹介文の欄に名前だけが出るので、本文に残す（2026-11-20）。
    # 名前の後ろに「#### 写真提供」等の小見出しが続いても、頭が名前だけなら署名（0056 関西 2017。消去法で写真提供が紹介文にされていた）
    def byline?(inner, post)
      people = Array(post.data["author_list"]) + Array(post.data["credit_list"])
      names = people.flat_map { |a| [a["display"], a["name"], a["github"], a["x"]] }.compact.map { |n| n.to_s.downcase.gsub(/\s+/, "") }
      return false if names.empty?

      lead = inner.split(/(?=<h[2-6]\b)/).first.to_s
      tokens = CGI.unescapeHTML(text_of(lead)).downcase.split(/[、,，・\/／&＆\s]+|と(?=\S)/).map { |t| t.sub(/(?:さん|氏)\z/, "").delete_prefix("@") }.reject(&:empty?)
      tokens.any? && tokens.all? { |t| names.include?(t) }
    end

    def extract(post)
      from_profiles(post)
      cut_sections(post) unless (Array(post.data["tags"]) & SKIP_TAGS).any? || all_profiled?(post)
      keep_plain_anchors(post)
    end

    # 「著者について」等のありふれた見出しの id（#著者について）を、どの記事でも記事末の書いた人の枠に置く。
    # 流し込み（#114）で md から節が消えた記事でも、古いリンクの行き先が書いた人の枠になる。frontmatter には何も書かせない
    # （2026-11-23 taea 判。PR #124 の author_note_anchors を手で書く案の代わり）。本文に同じ id が残っていれば置かない
    def keep_plain_anchors(post)
      return if Array(post.data["tags"]).include?("index")
      return if Array(post.data["author_list"]).empty? && !post.data["author_note"]

      html = (post.data["article_content"] || post.content).to_s
      present = html.scan(/\bid\s*=\s*["']([^"']+)["']/).flatten.map { |id| CGI.unescapeHTML(id) }
      anchors = Array(post.data["author_note_anchors"])
      post.data["author_note_anchors"] = anchors + (PLAIN_TITLES - present - anchors)
    end

    # 書いた人の全員に profile があれば、本文に残した「筆者について」等は流し込みが選んで残した本文（0059 学習ガイド）。切り出さない
    def all_profiled?(post)
      authors = Array(post.data["author_list"])
      authors.any? && authors.all? { |a| a["note"] }
    end

    def cut_sections(post)
      html = post.content.to_s
      found = sections(html).reject { |_, _, _, inner| text_of(inner).empty? || text_of(inner).size > MAX_CHARS || byline?(inner, post) }
      return if found.empty?

      post.data["author_note_anchors"] = found.flat_map do |from, to, _, _|
        heading_ids(html[from...to][HEADING_RE])
      end
      found.reverse_each { |from, to, _, _| html = html[0...from] + html[to..] }
      post.data["article_content"] = html
      # profiles で紹介が決まった人には割り振らない
      post.data["author_note"] = assign(Array(post.data["author_list"]).reject { |a| a["note"] }, found.map(&:last).join("\n"))
    end

    # 紹介文を著者ごとに割り振り、割り振れなかった残りの HTML を返す。
    # 一人でも照合できない時は割らずに丸ごと返す（誤爆より塊のほうが安全）
    def assign(authors, note)
      return note if authors.empty?

      segments = split_by_person(note)
      owners = match_owners(segments, authors)
      if owners.size < authors.size
        return note unless authors.size == 1

        authors.first["note"] = note
        return nil
      end

      owners.each do |seg, author|
        author["note_anchors"] = Array(author["note_anchors"]) + heading_ids(seg[:head])
        author["note"] = [author["note"], seg[:body]].compact.join("\n")
      end
      rest = segments.reject { |seg| owners.key?(seg) }.map { |seg| "#{seg[:head]}#{seg[:body]}" }.join("\n").strip
      rest.empty? ? nil : rest
    end

    # 見出し（h2〜h4）で区切る。見出しより前の文章は head なしの塊になる
    def split_by_person(note)
      parts = note.split(%r{(?=<h[2-4]\b)})
      parts.map do |part|
        head = part[HEADING_RE]
        { head: head, body: head ? part.sub(head, "").strip : part.strip }
      end.reject { |seg| seg[:head].nil? && text_of(seg[:body]).empty? }
    end

    def normalize(text)
      text.to_s.downcase.gsub(/[\s　@]/, "")
    end

    # { 節 => 著者 }。見出しに名前か ID が入っていれば照合し、残りが一人同士なら消去法で結ぶ
    def match_owners(segments, authors)
      heads = segments.select { |seg| seg[:head] }
      owners = {}
      heads.each do |seg|
        text = normalize(text_of(seg[:head]))
        owner = (authors - owners.values).find do |a|
          a.values_at("key", "name", "fullname", "github", "x").compact.any? { |label| text.include?(normalize(label)) }
        end
        owners[seg] = owner if owner
      end
      left_heads = heads - owners.keys
      left_authors = authors - owners.values
      owners[left_heads.first] = left_authors.first if left_heads.size == 1 && left_authors.size == 1 && heads.size == authors.size
      owners
    end
  end
end

Jekyll::Hooks.register :posts, :post_convert do |post|
  Rubima::AuthorNote.extract(post)
  Rubima::AuthorNote.drop_leading_face(post)
  Rubima::AuthorNote.append_profiles_to_feed(post)
end
