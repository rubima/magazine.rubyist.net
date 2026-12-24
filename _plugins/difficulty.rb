# 号の目次に編集者が書いてきた「(難易度：…)」を、その号の記事に配る（0066 号から廃止。過去の分だけ出す）。
#
# 記事（post.data）に足すもの:
#   difficulty … 難易度の文字列（「低」「ある意味高い」など）。frontmatter に difficulty があればそちらを優先する

module Rubima
  class Difficulty < Jekyll::Generator
    safe true
    priority :high

    # 閉じ括弧の無い書き方にも倒れる
    PAREN_RE = /[（(]\s*難易度\s*[：:]\s*(.+?)\s*[)）]\s*$/
    LOOSE_RE = /難易度\s*[：:]\s*([^\n)）]+)/

    def generate(site)
      VolumeIndex.each_entry(site) do |post, text|
        next if post.data.key?("difficulty")

        value = extract(text) or next
        post.data["difficulty"] = value
      end
    end

    private

    def extract(text)
      m = text.match(PAREN_RE) || text.match(LOOSE_RE) or return nil
      # 値に md のリンクが混じることがある。文字だけ残す
      value = m[1].gsub(/\[([^\]]*)\]\([^)]*\)/, '\1').strip
      value.empty? ? nil : value
    end
  end
end
