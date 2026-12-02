# サイト内検索の索引（Issue #129 / #163）。外の検索サービスは使わず、ビルド時に JSON を焼いて search.html の JS が引く。
#
# 二段に分ける（全記事の本文は文字だけで約 15MB あり、一枚にすると題で引くだけでも待たされるため）:
#   search.json          … 目録。号（号数 → 号の目次の URL）と記事（題・URL・号・公開日・書いた人）。Liquid のページ（/search.json）
#   search/body-N.json   … 本文の文字。記事 CHUNK 本ずつ、目録の記事と同じ順の配列。このプラグインが焼く
# JS は目録で号数と題・書いた人を先に引いて出し、本文の束は並べて取りに行き、届いた順に当たりを足す。
#
# 記事の並びは site.data.home.posts（新しい順・_plugins/home_data.rb）から号の目次（tags に index）を除いたもの。
# site.data.search に配る:
#   posts  … 目録に載せる記事（search.json が回す）
#   chunks … 本文の束の URL（"/search/body-0.json" …）。search.json が JS に渡す
#   chunk  … 一束の記事数
# 本文は記事の本文の HTML（レイアウト前の post.content）からタグを外し、空白を詰めたもの。md は読むだけで書き換えない

require "cgi"
require "json"

module Rubima
  module SearchIndex
    CHUNK = 70

    module_function

    def text_of(html)
      s = html.to_s.gsub(%r{<(script|style)\b.*?</\1>}mi, " ").gsub(/<[^>]+>/, " ")
      CGI.unescapeHTML(s).gsub(/[[:space:]]+/, " ").strip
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
          "posts" => posts,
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
