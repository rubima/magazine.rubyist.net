# frozen_string_literal: true

# 試作サイト（Cloudflare Workers）を検索エンジンに拾わせない。CF のビルド（環境変数 WORKERS_CI）の時だけ:
#   - 全ページに <meta name="robots" content="noindex">（renewal_head.html が site.staging を見る）
#   - _site/_headers で全レスポンスに X-Robots-Tag: noindex
#   - _site/robots.txt で検索エンジン以外のクローラを締め出す
#
# 検索エンジンは robots.txt で締め出さない（締め出すと noindex を読みに来られず、URL だけが索引に残ることがある）。
# 手元で試すときは RUBIMA_STAGING=1。
module RubimaStaging
  def self.enabled?
    !ENV["WORKERS_CI"].to_s.empty? || !ENV["RUBIMA_STAGING"].to_s.empty?
  end

  HEADERS = <<~TXT
    /*
      X-Robots-Tag: noindex, nofollow
  TXT

  ROBOTS = <<~TXT
    # るびまリニューアルの試作サイトです。本物は https://magazine.rubyist.net/
    # 検索エンジンには noindex を読ませるため巡回を許し、ほかのクローラは締め出す
    User-agent: Googlebot
    Allow: /

    User-agent: Bingbot
    Allow: /

    User-agent: *
    Disallow: /
  TXT
end

Jekyll::Hooks.register :site, :after_init do |site|
  site.config["staging"] = true if RubimaStaging.enabled?
end

Jekyll::Hooks.register :site, :post_write do |site|
  next unless RubimaStaging.enabled?

  File.write(File.join(site.dest, "_headers"), RubimaStaging::HEADERS)
  File.write(File.join(site.dest, "robots.txt"), RubimaStaging::ROBOTS)
end
