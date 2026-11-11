# 過去の難易度を記事に配る（Issue #36）
#
# 難易度は 0001 号（2004）から 0065 号（2025）まで、号の目次に編集者が手で書いてきた一言。
# 「低」「中」のほかに「ジンバブエ」「鳥めし弁当」のような自由回答も多く、20 年ぶんの味がある。
# 0066 号から廃止（2026-11-03 ねこさんと相談）。過去の分は歴史資料として、号の目次に加えて記事ページにも出す。
#
# 引き方（md は無改造。号の目次を読むだけ）:
#   - 目次の本文: 「### … [題]({% post_url articles/NNNN/記事 %})」の見出しから次の見出しまでにある「(難易度：…)」
#   - 目次の frontmatter: articles_in_volume の comment にある「(難易度：…)」（0065 号）
#   - その号の記事にだけ配る。FirstStepRuby のような常設記事は毎号違う値が付くので配らない
#
# 記事（post.data）に足すもの:
#   difficulty … 難易度の文字列（「低」「ある意味高い」など）。目次に無い記事には足さない
#                frontmatter に difficulty があればそちらを優先する（上書きしない）

module Rubima
  class Difficulty < Jekyll::Generator
    safe true
    priority :high

    VOLUME_DIR_RE = %r{\Aarticles/([^/]+)/_posts/}
    SECTION_RE = /^(?=\#{2,4}\s)/
    POST_URL_RE = %r{post_url\s+articles/([^/\s]+)/(\S+)\s*%\}}
    # 「(難易度：低)」「（難易度：高。一言）」。閉じ括弧の無い書き方にも倒れる
    PAREN_RE = /[（(]\s*難易度\s*[：:]\s*(.+?)\s*[)）]\s*$/
    LOOSE_RE = /難易度\s*[：:]\s*([^\n)）]+)/

    def generate(site)
      by_path = {}
      by_id = {}
      site.posts.docs.each do |post|
        by_path[post.relative_path] = post
        by_id[post.id] = post
      end

      site.posts.docs.each do |index|
        tags = Array(index.data["tags"])
        next unless tags.include?("index")

        volume = index.relative_path[VOLUME_DIR_RE, 1] or next

        sections(index.content).each do |dir, name, value|
          give(by_path["articles/#{dir}/_posts/#{name}.md"], volume, value)
        end

        Array(index.data["articles_in_volume"]).each do |entry|
          next unless entry.is_a?(Hash)

          value = extract(entry["comment"].to_s) or next
          give(by_id[entry["id"].to_s], volume, value)
        end
      end
    end

    private

    # 目次の本文を見出しで割り、[記事のディレクトリ, 記事のファイル名, 難易度] を返す
    def sections(content)
      content.to_s.split(SECTION_RE).filter_map do |sec|
        m = sec.lines.first.to_s.match(POST_URL_RE) or next
        value = extract(sec) or next
        [m[1], m[2], value]
      end
    end

    def extract(text)
      m = text.match(PAREN_RE) || text.match(LOOSE_RE) or return nil
      # 値に md のリンクが混じることがある（0033 号「[ktkr](http://…)」）。文字だけ残す
      value = m[1].gsub(/\[([^\]]*)\]\([^)]*\)/, '\1').strip
      value.empty? ? nil : value
    end

    def give(post, volume, value)
      return unless post
      return unless post.relative_path[VOLUME_DIR_RE, 1] == volume # その号の記事だけ
      return if post.data.key?("difficulty")

      post.data["difficulty"] = value
    end
  end
end
