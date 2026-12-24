# frozen_string_literal: true

# 本文の <img> に loading="lazy" を足す Liquid フィルタ。原稿は触らず、表示の時に足す。
#
#   keep_first … 頭の 1 枚は足さない。記事はタイトルのすぐ下に写真が来ることがあり、
#                最初の画面に入る写真を遅らせると表示が遅れる（LCP）
# loading を書き手が置いた <img> はそのまま。
module Rubima
  module LazyImages
    IMG_RE = /<img\b[^>]*>/i

    def lazy_images(html, keep_first = false)
      seen = 0
      html.to_s.gsub(IMG_RE) do |tag|
        seen += 1
        next tag if keep_first && seen == 1
        next tag if tag.match?(/\sloading\s*=/i)

        tag.sub(/\A<img\b/i, '<img loading="lazy"')
      end
    end
  end
end

Liquid::Template.register_filter(Rubima::LazyImages)
