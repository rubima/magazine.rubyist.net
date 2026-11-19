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
      body.to_html
    end
  end
end

Liquid::Template.register_filter(Rubima::VolumeContent)
