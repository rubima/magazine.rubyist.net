# 記事の説明文（summary）を、すでにある文から決める。新しく文は作らない。
#
#   a. 号の目次の一言紹介（難易度の括弧は外す。記事の summary: より優先）
#   b. 記事フロントマターの summary:
#   c. 本文の冒頭の地の文
#   d. 無し → renewal_head.html がサイトの説明文に倒す
#
# 記事（post.data）に足すもの:
#   summary        … 説明文（長ければ文の切れ目で約 120 字に詰めて「…」）
#   summary_source … index（a）/ lead（c）。b は未設定

module Rubima
  class Summary < Jekyll::Generator
    safe true
    priority :high

    LIMIT = 120
    MIN_LEAD = 30 # これより短い段落は見出し代わりの行（「発行日」等）と見なす

    def generate(site)
      VolumeIndex.each_entry(site) do |post, text|
        next if post.data["summary_source"] == "index"

        value = clip(from_index(text))
        next if value.empty?

        post.data["summary"] = value
        post.data["summary_source"] = "index"
      end

      site.posts.docs.each do |post|
        next unless post.data["summary"].to_s.strip.empty?
        next if Array(post.data["tags"]).include?("index")

        value = clip(lead(post.content, definitions: Array(post.data["tags"]).include?("EditorsNote")))
        next if value.empty?

        post.data["summary"] = value
        post.data["summary_source"] = "lead"
      end
    end

    private

    def from_index(text)
      lines = text.lines.reject do |l|
        l =~ /\A\s*(書いた人|著者)\s*[：:]/ || l =~ /\A\s*(!\[|\{:)/
      end
      plain(lines.join.gsub(/[（(]\s*難易度\s*[：:].*?[)）]/m, ""))
    end

    def lead(content, definitions: false)
      paras = []
      cur = []
      fenced = false
      content.to_s.each_line do |line|
        # 編集後記は「名前」の次の行に「: 本文」の定義リスト。本文を抜粋の候補にする
        if definitions && line.match?(/\A:[ \t]+/)
          paras << cur
          cur = []
          line = line.sub(/\A:[ \t]+/, "")
        end
        fence = line.match?(/\A\s*(```|~~~)/)
        fenced = !fenced if fence
        if fence || fenced || skip_line?(line)
          paras << cur
          cur = []
        else
          cur << line
        end
      end
      paras << cur

      paras.each do |ls|
        para = ls.join.strip
        next if para.empty?
        next if para.start_with?("**") && para.end_with?("**")

        text = plain(para)
        return text if text.size >= MIN_LEAD
      end
      nil
    end

    def skip_line?(line)
      s = line.strip
      s.empty? ||
        s =~ /\A\#{1,6}\s/ ||                 # 見出し
        s =~ /\A([-*+]|\d+\.)\s/ ||           # 箇条書き
        s =~ /\A[>|:]/ ||                     # 引用・表・定義リストの説明
        s =~ /\A(\{%|\{\{|\{:|!\[|<)/ ||      # Liquid・属性・画像・HTML
        s =~ /\A[^\s。、]{1,15}\s*[：:]/ ||   # 「開催日：」「書いた人：」のような見出し付きの行
        s =~ /\A[-=*_]{3,}\z/                 # 区切り線
    end

    def plain(text)
      text.to_s
          .gsub(/!\[[^\]]*\]\([^)]*\)/, "")
          .gsub(/\[([^\]]*)\]\([^)]*\)/, '\1')
          .gsub(/\[\^[^\]]*\]/, "")
          .gsub(/\{%.*?%\}|\{\{.*?\}\}/m, "")
          .gsub(/<[^>]+>/, "")
          .gsub(/(\*\*|__|`)/, "")
          .gsub(/(.)[ \t]*\n\s*(.)/) do
            a = Regexp.last_match(1)
            b = Regexp.last_match(2)
            # 行の継ぎ目: 英数字に接する所だけ空白を残す（「もちろん\nRuby の父」→「もちろん Ruby の父」）
            [a, b].any? { |c| c.match?(/\A[A-Za-z0-9]\z/) } ? "#{a} #{b}" : "#{a}#{b}"
          end
          .gsub(/[ \t　]+/, " ")
          .strip
    end

    def clip(text)
      text = text.to_s
      return text if text.size <= LIMIT

      head = text[0, LIMIT]
      cut = head.rindex("。")
      cut && cut >= LIMIT / 2 ? head[0..cut] : "#{head}…"
    end
  end
end
