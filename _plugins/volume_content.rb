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
      wrap_footer_sections(body)
      body.to_html
    end

    private

    # 末尾の案内を、目次の編集後記と同じ「見出し・本文」の行に組む
    def wrap_footer_sections(body)
      body.element_children.to_a.each do |heading|
        next unless heading.parent == body && heading.name.match?(/\Ah[2-3]\z/)
        next unless %w[次号予告 おねがい].include?(heading.text.strip)

        level = heading.name.delete_prefix("h").to_i
        row = Nokogiri::XML::Node.new("section", body.document)
        row["class"] = "vol-footer-row"
        content = Nokogiri::XML::Node.new("div", body.document)
        content["class"] = "vol-extra-body vol-footer-body"
        heading.add_previous_sibling(row)
        following = heading.next_sibling
        row.add_child(heading)
        row.add_child(content)
        while following
          next_level = following.name[/\Ah([1-6])\z/, 1]&.to_i
          break if next_level && next_level <= level

          next_node = following.next_sibling
          following.name = "h#{next_level - level + 2}" if next_level
          content.add_child(following)
          following = next_node
        end
        heading.name = "h2"
        heading.add_class("vol-extra-title")
      end
    end
  end
end

Liquid::Template.register_filter(Rubima::VolumeContent)
