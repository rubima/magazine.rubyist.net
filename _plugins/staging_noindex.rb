# frozen_string_literal: true

# 試作サイト（Cloudflare Workers の *.workers.dev）を検索エンジンに拾わせない（2026-11-03）。
#
# レビュー依頼で staging の URL を Discord / ruby-jp に流すと、本家 magazine.rubyist.net の
# 写しとして索引に載りかねない。そこで CF のビルドの時だけ:
#   - 全ページの <head> に <meta name="robots" content="noindex">（renewal_head.html が site.staging を見る）
#   - _site/_headers で全レスポンスに X-Robots-Tag: noindex（画像・RSS も含む。CF が読み、配信はしない）
#   - _site/robots.txt で検索エンジン以外のクローラ（AI の学習用など）を締め出す
#
# 検索エンジン（Google / Bing）だけは robots.txt で締め出さない。締め出すと noindex を読みに来られず、
# 外からリンクされた URL だけが「説明なし」で索引に残ることがあるため（Google の公式な注意書き）。
#
# 判定は Workers Builds が必ず入れる環境変数 WORKERS_CI。本家（GitHub Pages）やローカルのビルドでは
# 何も起きないので、本家へ提案する差分に混ざっても無害。手元で試すときは RUBIMA_STAGING=1。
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
