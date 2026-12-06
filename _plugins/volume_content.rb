# frozen_string_literal: true

require "nokogiri"
require "uri"

# 号のページ用に目次原稿の HTML を組み替える。
module Rubima
  module VolumeContent
    # special: 号数の無い特集号
    def volume_content(html, special = false)
      body = Nokogiri::HTML.fragment(html)
      # kramdown の自動目次（#markdown-toc）を外す。#markdown-toc へのアンカーは空の span に残す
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
      # 0001〜0004 号の頭の「## Rubyist Magazine 0002号」は題字の段と重なるので外す。
      # 創刊号は創刊のあいさつの節なので、目次の前までを section.vol-greeting にくるむ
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
          # 見出しの id は空の span に残す
          heading.name = "span"
          heading.content = ""
        end
      end
      # 特集号: 目次の前の地の文と、目次のすぐ後ろの地の文（次の見出しまで）も section.vol-greeting にくるむ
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
      # 直書きの案内を「見出し | 本文」に
      body.children.to_a.each do |heading|
        next unless heading.name.match?(/\Ah[2-3]\z/) && %w[次号予告 おねがい レポーター紹介].include?(heading.text.strip)

        level = heading.name.delete_prefix("h").to_i
        section = Nokogiri::XML::Node.new("section", body.document)
        # 見出しが 6 字以上の号は左の列を広げる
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
      # 特集号の残りの地の文を section.vol-prose にくるむ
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
