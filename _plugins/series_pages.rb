# _data/series.yml の各エントリから /series/<tag>/ のページを自動生成する
# レイアウトは _layouts/series.html
module Rubima
  class SeriesPage < Jekyll::Page
    def initialize(site, base, series)
      @site = site
      @base = base
      @dir = File.join('series', series['tag'])
      @name = 'index.html'
      process(@name)
      self.data = {
        'layout' => 'series',
        'title' => series['title'],
        'series' => series,
        'hide_title' => true,
      }
    end
  end

  class SeriesPageGenerator < Jekyll::Generator
    safe true
    priority :low

    def generate(site)
      (site.data['series'] || []).each do |series|
        site.pages << SeriesPage.new(site, site.source, series)
      end
    end
  end
end
