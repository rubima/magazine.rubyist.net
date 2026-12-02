# サイト内検索の索引（Issue #129 / #163）。外の検索サービスは使わず、ビルド時に JSON を焼いて search.html の JS が引く。
#
# 二段に分ける（全記事の本文は文字だけで約 15MB あり、一枚にすると題で引くだけでも待たされるため）:
#   search.json          … 目録。号（号数 → 号の目次の URL）と記事（題・URL・号・公開日・書いた人・検索用人物キー）。Liquid のページ（/search.json）
#   search/body-N.json   … 本文の文字（NFKC 正規化済み）。記事 CHUNK 本ずつ、目録の記事と同じ順の配列。このプラグインが焼く
# JS は目録で号数と題・書いた人を先に引いて出し、本文の束は並列数を抑えて取りに行き、届いた順に当たりを足す。
#
# 記事の並びは site.data.home.posts（新しい順・_plugins/home_data.rb）から号の目次（tags に index）を除いたもの。
# site.data.search に配る:
#   posts  … 目録に載せる記事（search.json が回す。各要素は整形済み Hash）
#   chunks … 本文の束の URL（"/search/body-0.json" …）。search.json が JS に渡す
#   chunk  … 一束の記事数
# 本文は記事の本文の HTML（レイアウト前の post.content）から Nokogiri で script/style・コメントを除いてテキスト化し、
# ブロック要素の境目に空白を補って NFKC 正規化したもの。md は読むだけで書き換えない

require "json"
require "nokogiri"

module Rubima
  module SearchIndex
    CHUNK = 70
    BLOCK_TAGS = "br, p, div, li, dt, dd, tr, td, th, h1, h2, h3, h4, h5, h6, blockquote, pre, hr, section, article, figcaption".freeze

    module_function

    def text_of(html)
      frag = Nokogiri::HTML.fragment(html.to_s)
      frag.css("script, style").remove
      frag.css(BLOCK_TAGS).each { |node| node.add_next_sibling(" ") }
      frag.text.unicode_normalize(:nfkc).gsub(/[[:space:]]+/, " ").strip
    end

    def full_title(post)
      title = post.data["title"].to_s
      headline = post.data["headline"].to_s.strip
      headline.empty? ? title : "#{title}：#{headline}"
    end

    def author_fields(post)
      authors = Array(post.data["author_list"])
      credits = Array(post.data["credit_list"])
      guests = Array(post.data["guest_list"])

      # 表示用の著者名: author_list が主。聞き手・訳・編集のみの記事（author_list が空）は credit_list にフォールバック
      shown_people = authors.empty? ? credits : authors
      shown = shown_people.map { |x| x["name"].to_s.strip }.reject(&:empty?).uniq
      shown_str = shown.join("・")
      shown_low = shown_str.unicode_normalize(:nfkc).downcase

      # 検索用の追加キー: 全関係者（author/credit/guest）の name / fullname / github のうち表示名に含まれない語
      extras = (authors + credits + guests).flat_map { |x| [x["name"], x["fullname"], x["github"]] }
        .map { |s| s.to_s.strip }
        .reject(&:empty?)
        .uniq
        .reject { |s| shown_low.include?(s.unicode_normalize(:nfkc).downcase) }

      [shown_str, extras.join(" ")]
    end

    def entry_of(post)
      shown, extra = author_fields(post)
      entry = {
        "t" => full_title(post),
        "u" => post.url,
        "v" => post.data["volume_num"],
        "d" => post.data["published_on"],
        "a" => shown,
      }
      entry["vl"] = post.data["volume_label"] if entry["v"].nil? && !post.data["volume_label"].to_s.empty?
      entry["ak"] = extra unless extra.empty?
      entry
    end

    class Generator < Jekyll::Generator
      safe true
      priority :lowest   # home_data.rb（:low）が site.data.home.posts を並べた後

      def generate(site)
        home = site.data["home"] or return
        posts = home["posts"].reject { |p| Array(p.data["tags"]).include?("index") }
        pages = posts.each_slice(CHUNK).each_with_index.map do |slice, i|
          page = Jekyll::PageWithoutAFile.new(site, site.source, "search", "body-#{i}.json")
          page.content = ""
          page.data["layout"] = nil
          page.data["search_posts"] = slice
          page.data["sitemap"] = false
          site.pages << page
          page
        end
        site.data["search"] = {
          "posts" => posts.map { |p| Rubima::SearchIndex.entry_of(p) },
          "chunks" => pages.map(&:url),
          "chunk" => CHUNK,
        }
      end
    end
  end
end

# 本文は記事を描き終えてからでないと取れないので、書き出しの直前に束の中身を入れる
Jekyll::Hooks.register :site, :post_render do |site|
  site.pages.each do |page|
    posts = page.data["search_posts"] or next
    page.output = JSON.generate(posts.map { |p| Rubima::SearchIndex.text_of(p.content) })
  end
end
