# 号の目次（*-index.md）から「この号の記事と、目次に書かれたその記事の紹介」を引く部品。
# 難易度（difficulty.rb）と説明文（summary.rb）が使う。md は読むだけで書き換えない。
#
# 目次の書き方は 2 通り:
#   - 本文: 「### …[題]({% post_url articles/NNNN/記事 %})」の見出しから次の見出しまで（0001〜0064 号）
#   - frontmatter: articles_in_volume の id と comment（0065 号）
# その号の記事にだけ配る。FirstStepRuby のような常設記事は毎号違う紹介が付くので配らない。

module Rubima
  module VolumeIndex
    VOLUME_DIR_RE = %r{\Aarticles/([^/]+)/_posts/}
    SECTION_RE = /^(?=\#{2,4}\s)/
    POST_URL_RE = %r{post_url\s+articles/([^/\s]+)/(\S+)\s*%\}}

    # 号の目次に載っている記事ごとに [記事, 目次の紹介の生テキスト] を渡す
    def self.each_entry(site)
      by_path = {}
      by_id = {}
      site.posts.docs.each do |post|
        by_path[post.relative_path] = post
        by_id[post.id] = post
      end

      site.posts.docs.each do |index|
        next unless Array(index.data["tags"]).include?("index")

        volume = index.relative_path[VOLUME_DIR_RE, 1] or next
        same_volume = ->(post) { post && post.relative_path[VOLUME_DIR_RE, 1] == volume }

        index.content.to_s.split(SECTION_RE).each do |sec|
          head, *rest = sec.lines
          m = head.to_s.match(POST_URL_RE) or next
          post = by_path["articles/#{m[1]}/_posts/#{m[2]}.md"]
          yield post, rest.join if same_volume.(post)
        end

        Array(index.data["articles_in_volume"]).each do |entry|
          next unless entry.is_a?(Hash)

          post = by_id[entry["id"].to_s]
          yield post, entry["comment"].to_s if same_volume.(post)
        end
      end
    end
  end
end
