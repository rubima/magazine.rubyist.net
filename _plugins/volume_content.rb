# frozen_string_literal: true

require "nokogiri"
require "uri"

# 号のページでは「目次」の見出しを外し、その下の記事名を一段上げる。
# 原稿の「## 目次」は tools/people_flow.rb が移行の目印に使うため、表示時に加工する。
module Rubima
  module VolumeContent
    def volume_content(html)
      body = Nokogiri::HTML.fragment(html)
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
      # 直書きの案内を「見出し | 本文」に。原稿と既存の見出し id、本文の順序はそのまま引き継ぐ。
      body.children.to_a.each do |heading|
        next unless heading.name.match?(/\Ah[2-3]\z/) && %w[次号予告 おねがい].include?(heading.text.strip)

        level = heading.name.delete_prefix("h").to_i
        section = Nokogiri::XML::Node.new("section", body.document)
        section["class"] = "vol-notice"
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
      body.to_html
    end
  end
end

Liquid::Template.register_filter(Rubima::VolumeContent)
