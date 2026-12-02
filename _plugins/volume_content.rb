# frozen_string_literal: true

require "nokogiri"
require "uri"

# 号のページでは「目次」の見出しを外し、その下の記事名を一段上げる。
# 原稿の「## 目次」は tools/people_flow.rb が移行の目印に使うため、表示時に加工する。
module Rubima
  module VolumeContent
    # special: 号数の無い特集号（preRubyKaigi2010 等）。目次の前後の地の文を創刊号のあいさつと同じ組みにする
    def volume_content(html, special = false)
      body = Nokogiri::HTML.fragment(html)
      # 号ページに残った kramdown 自動目次（#markdown-toc。Ruby200SpecialEn・RubyKaja）を外す。
      # 号ページはカード目次や見出し構成が主役なので、冒頭の素の箇条書きは出さない（2026-12-02 taea 判）。
      # #markdown-toc 自体へのアンカーは空の span に残す
      body.css("#markdown-toc").each do |toc|
        anchor = Nokogiri::XML::Node.new("span", body.document)
        anchor["id"] = toc["id"]
        anchor["class"] = "toc-anchor"
        toc.replace(anchor)
      end
      body.children.to_a.each do |heading|
        next unless heading.name.match?(/\Ah[2-3]\z/)
        next unless heading.text.strip == "目次" ||
                    (heading.text.strip == "公開済みの記事" && heading.next_element&.matches?(".vol-toc"))

        level = heading.name.delete_prefix("h").to_i
        following = heading.next_element
        while following
          next_level = following.name[/\Ah([1-6])\z/, 1]&.to_i
          break if next_level && next_level <= level

          following.name = "h#{next_level - 1}" if next_level
          following = following.next_element
        end
        id = heading["id"]
        linked = id && body.css('a[href]').any? { |a| URI::DEFAULT_PARSER.unescape(a["href"]) == "##{id}" }
        if linked
          # RubyKaja 特集号の自動目次は、自分自身の「目次」へもリンクする
          heading.name = "span"
          heading.content = ""
        else
          heading.remove
        end
      end
      # 0001〜0004 号の目次原稿の頭の「## Rubyist Magazine 0002号」: 号数は頭の題字の段が言うので外す。
      # 創刊号（0001 号）の「Rubyist Magazine 創刊号」は創刊のあいさつの節なので、目次の前まで（あいさつの文）を
      # section.vol-greeting にくるんで紙面いっぱいに置く（2026-11-28 taea 判）
      body.children.to_a.each do |heading|
        next unless heading.name == "h2" && heading.text.strip.match?(/\ARubyist Magazine\s*(?:\d+\s*号|創刊号)\z/)

        if heading.text.include?("創刊号")
          section = Nokogiri::XML::Node.new("section", body.document)
          section["class"] = "vol-greeting"
          following = heading.next_sibling
          heading.add_previous_sibling(section)
          section.add_child(heading)
          while following
            break if following.element? && (following.name.match?(/\Ah[1-6]\z/) || following.matches?(".vol-toc"))

            node = following
            following = node.next_sibling
            section.add_child(node)
          end
        else
          # 見出しの id（#rubyist-magazine-0002号 へのリンク）は空の span に残す
          heading.name = "span"
          heading.content = ""
        end
      end
      # 特集号: 目次の前の地の文（見出しの無い前書き）と、目次のすぐ後ろの地の文（次の見出しまで）を、
      # 創刊号のあいさつと同じ section.vol-greeting にくるむ（紙面いっぱい・下に罫線。2026-11-29 taea 判）
      if special && (toc = body.children.find { |n| n.element? && n.matches?(".vol-toc") })
        before = toc.xpath("preceding-sibling::node()").to_a
        if before.none? { |n| n.element? && n.name.match?(/\Ah[1-6]\z/) } && before.any? { |n| n.element? && n.name == "p" }
          wrap_greeting(body, before, "vol-greeting")
        end
        after = []
        node = toc.next_sibling
        while node && !(node.element? && (node.name.match?(/\Ah[1-6]\z/) || node.name == "section" || node.matches?(".vol-toc")))
          after << node
          node = node.next_sibling
        end
        wrap_greeting(body, after, "vol-greeting vol-greeting-after") if after.any? { |n| n.element? && n.name == "p" }
      end
      # 直書きの案内を「見出し | 本文」に。原稿と既存の見出し id、本文の順序はそのまま引き継ぐ。
      body.children.to_a.each do |heading|
        next unless heading.name.match?(/\Ah[2-3]\z/) && %w[次号予告 おねがい レポーター紹介].include?(heading.text.strip)

        level = heading.name.delete_prefix("h").to_i
        section = Nokogiri::XML::Node.new("section", body.document)
        # 見出しが 6 字以上（「レポーター紹介」）の号は、左の列を広げる印。同じ号の案内は全部その幅に揃える（CSS の :has）
        section["class"] = heading.text.strip.size > 5 ? "vol-notice is-wide" : "vol-notice"
        content = Nokogiri::XML::Node.new("div", body.document)
        content["class"] = "vol-notice-body"
        following = heading.next_sibling
        heading.add_previous_sibling(section)
        heading["class"] = [heading["class"], "vol-notice-title"].compact.join(" ")
        section.add_child(heading)
        section.add_child(content)
        while following
          next_level = following.name[/\Ah([1-6])\z/, 1]&.to_i
          break if next_level && next_level <= level

          node = following
          following = node.next_sibling
          content.add_child(node)
        end
      end
      # 特集号の地の文（目次・案内・前書きの間に続く本文。Ruby200SpecialEn のメッセージ集、kaigi_on_rails 等の目次の無い号の本文）を
      # section.vol-prose にくるむ。紙面いっぱいの幅で一段に流し、目次との間に罫を引く（Issue #186・2026-12-01 taea 判）。
      # 本文に目次を書いている号（title_mark.gif の行。preRubyKaigi2017〜2019）も、目次の行の組みのまま二段に流す
      wrap_prose(body) if special
      body.to_html
    end

    private

    def wrap_prose(body)
      runs = [[]]
      body.children.to_a.each do |node|
        if node.element? && (node.name == "section" || node.matches?(".vol-toc"))
          runs << []
        else
          runs.last << node
        end
      end
      runs.each do |nodes|
        next unless nodes.any?(&:element?)

        wrap_greeting(body, nodes, "vol-prose")
      end
    end

    def wrap_greeting(body, nodes, klass)
      section = Nokogiri::XML::Node.new("section", body.document)
      section["class"] = klass
      nodes.first.add_previous_sibling(section)
      nodes.each { |n| section.add_child(n) }
    end
  end
end

Liquid::Template.register_filter(Rubima::VolumeContent)
