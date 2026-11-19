# 記事の説明文（summary）をビルド時に決める（Issue #47-3・2026-11-11）
#
# <meta name="description"> が 885/887 本で空だった（抜粋が 1 行目の {% include base.html %} だけになるため）。
# 書き手・編集者に新しい欄を書かせず、すでにある文から機械で決める。新しく文を作ることはしない。
#
#   a. 号の目次の一言紹介（編集者が号を出す時に書いた文。難易度の括弧は外す）
#   b. 本文の冒頭の地の文（書き手が書いた最初の段落をそのまま切り出す。見出し・箇条書き・「開催日：」の並び・画像は飛ばす）
#   c. 無し → renewal_head.html がサイトの説明文（_config.yml の description）に倒す
#
# 記事（post.data）に足すもの:
#   summary        … 説明文（長ければ文の切れ目で約 120 字に詰めて「…」）
#   summary_source … index（a）/ lead（b）。検分用
#
# 使う場所: renewal_head.html の meta description / og:description、WIP 号の目次タイル（index_toc.md）

module Rubima
  class Summary < Jekyll::Generator
    safe true
    priority :high

    LIMIT = 120
    MIN_LEAD = 30 # これより短い段落は冒頭の文と見なさない（「発行日」のような見出し代わりの行）

    def generate(site)
      VolumeIndex.each_entry(site) do |post, text|
        next if post.data["summary"]

        value = clip(from_index(text))
        next if value.empty?

        post.data["summary"] = value
        post.data["summary_source"] = "index"
      end

      site.posts.docs.each do |post|
        next if post.data["summary"]
        next if Array(post.data["tags"]).include?("index") # 号の目次そのものは目次の羅列なので c に倒す

        value = clip(lead(post.content, definitions: Array(post.data["tags"]).include?("EditorsNote")))
        next if value.empty?

        post.data["summary"] = value
        post.data["summary_source"] = "lead"
      end
    end

    private

    # a. 目次の紹介から、書いた人の行・画像・難易度の括弧を外す
    def from_index(text)
      lines = text.lines.reject do |l|
        l =~ /\A\s*(書いた人|著者)\s*[：:]/ || l =~ /\A\s*(!\[|\{:)/
      end
      plain(lines.join.gsub(/[（(]\s*難易度\s*[：:].*?[)）]/m, ""))
    end

    # b. 本文の最初の地の文の段落
    def lead(content, definitions: false)
      paras = []
      cur = []
      fenced = false
      content.to_s.each_line do |line|
        # 編集後記は「名前\n: 本文」の定義リスト。名前を段落から分けて、本文を抜粋の候補にする。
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
        next if para.start_with?("**") && para.end_with?("**") # 太字だけの段落は告知（「本記事の最後にプレゼントのお知らせが…」）

        text = plain(para)
        return text if text.size >= MIN_LEAD
      end
      nil
    end

    # 地の文ではない行。ここで段落が切れる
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

    # md の記法を剥がして一行の素の文にする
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

    # 長ければ LIMIT 字以内の最後の「。」で切る。切れ目が前すぎれば字数で切って「…」
    def clip(text)
      text = text.to_s
      return text if text.size <= LIMIT

      head = text[0, LIMIT]
      cut = head.rindex("。")
      cut && cut >= LIMIT / 2 ? head[0..cut] : "#{head}…"
    end
  end
end
