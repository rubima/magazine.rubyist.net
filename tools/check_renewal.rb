#!/usr/bin/env ruby
# リニューアルの退行検査。実記事を一時ビルドして、アンカー・目次のリンク・RSS・日付・サムネイル・著者枠の紹介文・複数号の開巻を確かめる。
# 書き方のルール（convention_lint.rb）とデザインのルール（design_lint.rb の違反と、許可の一覧に無い例外）も一緒に見る
#   bundle exec ruby tools/check_renewal.rb
# 図版とアイコンのサイズ・画像リンクの移動はブラウザでも確認すること

require 'jekyll'
require 'json'
require 'nokogiri'
require 'tmpdir'
require 'fileutils'
require 'open3'
require 'set'
require 'time'
require 'uri'
require 'yaml'
require_relative 'profile_lint'
require_relative 'convention_lint'
require_relative 'design_lint'

ROOT = File.expand_path('..', __dir__)
Dir.chdir(ROOT)
Jekyll.logger.log_level = :error

failures = []
checks = 0
check = lambda do |ok, message|
  checks += 1
  failures << message unless ok
end

# レイアウト用の加工より前の HTML を確保して、元からあった id と全文を比較する
originals = {}
Jekyll::Hooks.register :posts, :post_convert, priority: :high do |post|
  originals[post.url] = post.content.dup
end

Dir.mktmpdir('rubima-renewal-check-') do |dest|
  site = Jekyll::Site.new(Jekyll.configuration('source' => ROOT, 'destination' => dest, 'quiet' => true))
  site.process

  %w[AGENTS.md CLAUDE.md DESIGN.md CODE_OF_CONDUCT.md CONTRIBUTING.md license.md doc proto/README.md proto/build.rb tools].each do |name|
    check.call(!File.exist?(File.join(dest, name)), "サイトに #{name} が出ている（_config.yml の exclude に足す）")
  end
  ['', *RubimaParts::SHOWCASES.map { |name| "#{name}/" }].each do |name|
    check.call(File.exist?(File.join(dest, 'proto', name, 'index.html')), "サイトに /proto/#{name} が出ていない（_plugins/proto_showcase.rb）")
  end

  document = lambda do |url|
    path = File.join(dest, URI::DEFAULT_PARSER.unescape(url))
    path = File.join(path, 'index.html') if url.end_with?('/')
    Nokogiri::HTML(File.read(path))
  end
  link_path = ->(url, href) { URI::DEFAULT_PARSER.unescape(URI.join("https://example.test#{url}", href).path) }
  posts_by_id = site.posts.docs.to_h { |post| [post.id, post] }
  markdown = site.find_converter_instance(Jekyll::Converters::Markdown)

  site.posts.docs.each do |post|
    next unless post.data['author_note'] || post.data['author_list'].any? { |author| author['note'] }

    original = Nokogiri::HTML.fragment(originals.fetch(post.url))
    page = document.call(post.url)
    ids = page.css('[id]').map { |node| node['id'] }
    original.css('[id]').map { |node| node['id'] }.uniq.each do |id|
      check.call(ids.include?(id), "#{post.url}: 元の id=#{id} が欠落")
    end
    moved_ids = Array(post.data['author_note_anchors']) + post.data['author_list'].flat_map { |a| Array(a['note_anchors']) }
    moved_ids.each do |id|
      check.call(page.css('#post-body [id]').none? { |node| node['id'] == id }, "#{post.url}: 紹介が本文にも残っている（#{id}）")
      check.call(ids.count(id) == 1, "#{post.url}: 移設した id=#{id} が重複")
    end
  end

  # frontmatter の紹介文（authors: / guests: の profile）に脚注の印を持ち込まない。
  # 印だけ本文の外へ出ると、本文の脚注の中身が参照を失って kramdown に捨てられる
  site.posts.docs.each do |post|
    (Array(post.data['authors']) + Array(post.data['guests'])).each do |person|
      next unless person.is_a?(Hash)

      check.call(!person['profile'].to_s.match?(/\[\^[^\]]+\](?!:)/), "#{post.url}: #{person['name']} の profile に脚注の印がある（本文の脚注が消える）")
    end
  end

  # 巻頭言のタイトルを記事の頭へ移しても、元の見出しに向けた URL が同じ id に着地する
  site.posts.docs.select { |post| post.data['headline'] }.each do |post|
    heading = Nokogiri::HTML.fragment(originals.fetch(post.url)).element_children.first
    next unless heading && %w[h1 h2 h3].include?(heading.name) && heading['id']

    id = heading['id']
    page = document.call(post.url)
    check.call(page.at_css('h1.article-title')['id'] == id, "#{post.url}: 巻頭言のタイトルに元の id=#{id} が引き継がれていない")
    check.call(page.css('[id]').count { |node| node['id'] == id } == 1, "#{post.url}: 巻頭言の id=#{id} が欠落または重複")
    check.call(page.css('#post-body [id]').none? { |node| node['id'] == id }, "#{post.url}: 移した見出しが本文にも残っている（#{id}）")
  end

  feed = Nokogiri::XML(File.read(File.join(dest, 'feed-articles.xml')))
  feed.xpath('//item').each do |item|
    url = URI::DEFAULT_PARSER.unescape(URI(item.at_xpath('link').text).path)
    next unless originals.key?(url)

    expected = Nokogiri::HTML.fragment(originals.fetch(url)).text
    actual = Nokogiri::HTML.fragment(item.at_xpath('description').text).text
    # 記事の頭（authors: の profile）へ移した紹介文は、RSS では本文の後ろに「書いた人」として足し直す。
    # 欠落を見る検査なので、元の本文が頭からそっくり入っていればよい
    check.call(actual.rstrip.start_with?(expected.rstrip), "#{url}: 全文 RSS に内容の欠落")
  end

  # Liquid 側の並びとは別に、公開日 → ファイル名の日付 → パスの正解を作って比べる
  newest = site.posts.docs.sort_by { |post| [post.data['published_on'], post.date, post.relative_path] }.reverse

  site.data['series'].each do |series|
    url = "/series/#{series['tag']}/"
    tiles = document.call(url).css('.cards > a.card')   # シリーズページの記事はトップと同じカード
    # 号の目次に載っていない子ページ（toc_child。home_data.rb が付ける）はシリーズに出さない
    posts = newest.select { |post| post.data['tags'].include?(series['tag']) && !post.data['toc_child'] }
    check.call(tiles.map { |tile| link_path.call(url, tile['href']) } == posts.map(&:url), "#{url}: 公開日順になっていない")
    tiles.zip(posts).each do |tile, post|
      check.call(tile.at_css('.card-date').text.split(' · ').first == post.data['published_on'], "#{url}: 公開日の誤表示（#{post.url}）")
    end

    # 記事末のレコメンドも一覧と同じ順で出す
    sample = posts.reject { |post| post.data['tags'].include?('index') }.first
    next unless sample

    column = document.call(sample.url).at_css('.reco-col')
    next unless column && column.at_css('h4').text == series['title']   # 複数シリーズに属す記事は別の列が出る

    shown = column.css('a').map { |a| link_path.call(sample.url, a['href']) }
    expected = posts.reject { |post| post == sample || post.data['tags'].include?('index') }.first(3).map(&:url)
    check.call(shown == expected, "#{sample.url}: レコメンドが一覧と同じ順になっていない")
  end

  # 最新記事一覧（/recent/）は定型枠と子ページを除いた公開日順の先頭 32 本。トップと記事末の最新記事リンクもここへ向ける
  expected_recent = newest.reject { |post| (Array(post.data['tags']) & %w[index ForeWord EditorsNote]).any? || post.data['toc_child'] }.first(32)
  recent_page = document.call('/recent/')
  recent_cards = recent_page.css('.vol-cards > .vol-card')
  check.call(recent_cards.map { |card| link_path.call('/recent/', card.at_css('.vol-card-link')['href']) } == expected_recent.map(&:url), '/recent/: 公開日順の先頭 32 本になっていない')
  recent_cards.zip(expected_recent).each do |card, post|
    check.call(card.at_css('.card-date time').text == post.data['published_on'], "/recent/: 公開日の誤表示（#{post.url}）")
  end
  home_doc = document.call('/')
  recent_section = home_doc.at_css('.home-recent')&.ancestors('section')&.first
  check.call(recent_section && link_path.call('/', recent_section.at_css('.section-title a')['href']) == '/recent/', '/: 最新記事の見出しリンクが /recent/ でない')
  check.call(recent_section && link_path.call('/', recent_section.at_css('.recent-more a')['href']) == '/recent/', '/: 最新記事の末尾リンクが /recent/ でない')
  sample_article = expected_recent.first
  if sample_article
    reco_recent = document.call(sample_article.url).css('.reco-col').find { |col| col.at_css('h4')&.text.to_s.include?('るびまの最新記事') }
    check.call(reco_recent && link_path.call(sample_article.url, reco_recent.at_css('h4 a')['href']) == '/recent/', "#{sample_article.url}: 記事末の最新記事見出しリンクが /recent/ でない")
    check.call(reco_recent && link_path.call(sample_article.url, reco_recent.at_css('.reco-more a')['href']) == '/recent/', "#{sample_article.url}: 記事末の最新記事末尾リンクが /recent/ でない")
  end

  items = feed.xpath('//item')
  expected_feed = newest.first(20).reject { |post| post.data['tags'].include?('index') }
  check.call(items.map { |item| URI::DEFAULT_PARSER.unescape(URI(item.at_xpath('link').text).path) } == expected_feed.map(&:url), 'RSS: 公開日の新しい順になっていない')
  items.zip(expected_feed).each do |item, post|
    check.call(Time.parse(item.at_xpath('pubDate').text).strftime('%F') == post.data['published_on'], "RSS: 公開日の誤表示（#{post.url}）")
  end

  # バックナンバーの号の記事は、号のページと同じ目次原稿（articles_in_volume）の順で出す
  spreads = document.call('/backnumbers.html').css('.bn-spread')
  check.call(!spreads.empty?, 'バックナンバー: 号の見開きが一つも無い')   # class が変わって空振りしていないかの番
  spreads.each do |spread|
    volume_url = link_path.call('/backnumbers.html', spread.at_css('.bn-name a')['href'])
    index = site.posts.docs.find { |post| post.url == volume_url }
    curated = Array(index&.data&.dig('articles_in_volume')).filter_map { |entry| entry['id'] if entry.is_a?(Hash) }
    next if curated.empty?

    expected = curated.filter_map { |id| posts_by_id[id.to_s] }
                      .reject { |post| (Array(post.data['tags']) & %w[index ForeWord EditorsNote]).any? || post.relative_path.start_with?('articles/first_step_ruby/') }
    shown = spread.css('.bn-list li:not(.bn-foreword) a').map { |a| link_path.call('/backnumbers.html', a['href']) }
    # 見開きに出すのは頭の 6 本、巻頭言を載せる号は 5 本（volume_spread.html の toc_max）
    limit = spread.at_css('.bn-foreword') ? 5 : 6
    check.call(shown == expected.first(limit).map(&:url), "バックナンバー: #{volume_url} の記事が目次原稿の順になっていない")
  end

  site.posts.docs.select { |post| post.data['wip'] }.each do |index|
    tiles = document.call(index.url).css('.vol-toc .vol-cards:not(.vol-extras) .vol-card')   # 公開日順の記事カード（常設記事と編集後記を除く）
    check.call(!tiles.empty?, "#{index.url}: 目次のカードが一枚も無い")   # class が変わって空振りしていないかの番
    by_url = site.posts.docs.to_h { |post| [post.url, post] }
    days = tiles.map do |tile|
      post = by_url.fetch(link_path.call(index.url, tile.at_css('.vol-card-link')['href']))
      day = post.data['published_on']
      check.call(tile.at_css('.card-date time').text == day, "#{index.url}: 公開日の誤表示（#{post.url}）")
      day
    end
    check.call(days == days.sort.reverse, "#{index.url}: 公開日順になっていない")
  end

  site.posts.docs.select { |post| post.data['tags'].include?('index') }.each do |index|
    page = document.call(index.url)
    controls = page.css('button.vol-reel-toggle')
    expected_controls = index.data['volume']['slides'].size >= 3 ? 1 : 0 # 3 枚に満たない号は帯を出さない（_includes/volume/hero.html）
    check.call(controls.size == expected_controls, "#{index.url}: 写真帯の操作ボタンの数が合わない")
    controls.each do |control|
      check.call(control['type'] == 'button' && control.key?('hidden'), "#{index.url}: 写真帯の操作が JS より前に出ている")
      check.call(control.ancestors.none? { |node| node['aria-hidden'] == 'true' }, "#{index.url}: 写真帯の操作が読み上げから隠れている")
    end
    body = page.at_css('.volume .post-body')
    check.call(body.css('h2, h3').none? { |h| ['目次', '公開済みの記事'].include?(h.text.strip) }, "#{index.url}: 不要な目次見出しが残っている")
    body.css('.vol-lead-label, .vol-card .card-heading').each do |heading|
      check.call(heading.name == 'h2', "#{index.url}: 目次の記事名が h2 になっていない")
    end
    Array(index.data['articles_in_volume']).grep(Hash).each do |entry|
      post = posts_by_id[entry['id']]
      next if post&.data&.fetch('tags', [])&.include?('ForeWord')

      # 難易度の括弧は日付の隣に字だけで出す（difficulty.rb が中のリンクを外す・0033 号の ktkr）。紹介文のリンクには数えない
      comment = Nokogiri::HTML.fragment(markdown.convert(entry['comment'].to_s.sub(/[（(]\s*難易度\s*[：:].*[)）]\s*\z/, '')))
      expected_links = comment.css('a[href]').map { |a| a['href'] }.grep(%r{\Ahttps?://}i)
      next if expected_links.empty?

      destination = post&.url || entry['url']
      card_link = body.css('.vol-card-link[href]').find do |link|
        post ? link_path.call(index.url, link['href']) == URI::DEFAULT_PARSER.unescape(destination) : link['href'] == destination
      end
      actual_links = card_link&.ancestors('.vol-card')&.first&.css('.card-summary a[href]')&.map { |a| a['href'] } || []
      missing_links = expected_links - actual_links
      check.call(missing_links.empty?, "#{index.url}: #{entry['id'] || destination} の紹介文のリンクが欠落（#{missing_links.join(', ')}）")
    end
    if (afterword = body.at_css('.vol-extras .vol-card:has(.vol-card-link[href$="0065-EditorsNote.html"])'))
      intro = afterword.at_css('.card-summary')&.text.to_s
      check.call(intro == '0065 号の刊行と Ruby リリース 30 周年の節目に、編集部から感謝と年末のご挨拶をお届けします。', "#{index.url}: 編集後記が目次の紹介文と一致しない（本文抜粋や省略記号が混ざっている）")
    end
    if (afterword = body.at_css('.vol-extras .vol-card:has(.vol-card-link[href$="0044-EditorsNote.html"])'))
      excerpt = afterword.at_css('.card-summary')&.text.to_s
      check.call(excerpt.start_with?('そういえば Windows 8 の次は'), "#{index.url}: 紹介文がない編集後記を本文から抜粋できていない")
      check.call(excerpt.end_with?('…') && !excerpt.end_with?('……') && !excerpt.include?('郡司'), "#{index.url}: 編集後記の本文抜粋に名前が混ざるか省略記号が欠落・重複")
    end

    # 目次見出しの削除・記事名の繰り上げで、既存の記事リンク先や節の id を失わない
    original = Nokogiri::HTML.fragment(originals.fetch(index.url))
    notice_headings = original.element_children.select { |node| %w[h2 h3].include?(node.name) && %w[次号予告 おねがい].include?(node.text.strip) }
    # 「レポーター紹介」（特集号・元は目次の下の h4）も案内の組みにするが、ここで数えるのは原稿の h2/h3 の次号予告・おねがいだけ
    notices = body.css('.vol-notice').select { |n| %w[次号予告 おねがい].include?(n.at_css('.vol-notice-title')&.text.to_s.strip) }
    check.call(notices.size == notice_headings.size, "#{index.url}: 直書きの案内の数が変わっている")
    notices.zip(notice_headings).each do |notice, heading|
      next unless heading

      following = heading.next_sibling
      expected = +''
      while following
        level = following.name[/\Ah([1-6])\z/, 1]&.to_i
        break if level && level <= heading.name.delete_prefix('h').to_i

        expected << following.text
        following = following.next_sibling
      end
      check.call(notice.at_css('.vol-notice-body').text.strip == expected.strip, "#{index.url}: #{heading.text.strip}の本文が欠落または別の節を含んでいる")
    end
    # 号ページでは kramdown 自動目次（#markdown-toc）を volume_content が空 span に置き換えて外すため、比較元からも揃えて除く
    original_for_compare = Nokogiri::HTML.fragment(originals.fetch(index.url))
    original_for_compare.css('#markdown-toc').each do |toc|
      anchor = Nokogiri::XML::Node.new('span', original_for_compare.document)
      anchor['id'] = toc['id']
      toc.replace(anchor)
    end
    removed_ids = original_for_compare.css('h2, h3').select { |h| ['目次', '公開済みの記事'].include?(h.text.strip) }.map { |h| h['id'] }
    original_anchors = original_for_compare.css('[id]').map { |node| node['id'] }.uniq
    original_ids = original_anchors - removed_ids
    ids = body.css('[id]').map { |node| node['id'] }
    check.call((original_ids - ids).empty?, "#{index.url}: 目次以外の id が欠落")
    links = ->(node) { node.css('a[href]').map { |a| URI::DEFAULT_PARSER.unescape(a['href']) } }
    check.call(links.call(body) == links.call(original_for_compare), "#{index.url}: 号の本文のリンクが変わっている")
    links.call(original_for_compare).select { |href| href.start_with?('#') && original_anchors.include?(href.delete_prefix('#')) }.each do |href|
      check.call(ids.include?(href.delete_prefix('#')), "#{index.url}: 号の本文のリンク先が欠落（#{href}）")
    end
  end

  Dir.glob([File.join(dest, '{articles,series,recent}', '**', '*.html'), File.join(dest, 'backnumbers.html')]).each do |path|
    Nokogiri::HTML(File.read(path)).css('.card-thumb img, .bn-photo img, .vol-reel img').each do |img|
      asset = URI::DEFAULT_PARSER.unescape(img['src'].split(/[?#]/).first)
      target = File.expand_path(asset, File.dirname(path))
      check.call(target.match?(/\.(jpe?g|png|gif|webp)\z/i) && File.file?(target), "#{path.delete_prefix(dest)}: 画像でない／存在しないサムネイル #{asset}")
    end
  end

  # og:image の画像が実在する。macOS は名前の大文字小文字を区別しないので、ディレクトリの中の名前と突き合わせる
  # （配信先の Linux では大文字小文字だけ違う名前は見つからない）
  ogp_dir = File.join(dest, 'images', 'ogp')
  ogp_names = File.directory?(ogp_dir) ? Dir.children(ogp_dir).to_set : Set.new
  Dir.glob(File.join(dest, '**', '*.html')).each do |path|
    # 昔のまま写しただけの HTML には UTF-8 でないものがあるので、バイト列のまま探す
    image = File.binread(path)[/<meta property="og:image" content="([^"]+)"/n, 1] or next
    image = image.force_encoding('UTF-8')
    name = URI::DEFAULT_PARSER.unescape(URI(image).path)
    check.call(name.start_with?('/images/ogp/') && ogp_names.include?(File.basename(name)),
               "#{path.delete_prefix(dest)}: og:image の画像が無い #{name}（bundle exec ruby tools/generate_ogp.rb）")
  end

  # 記事の頭の肩書き「NNNN 号 | シリーズ」のリンク先が実在する（号の目次の URL は号で違う: NNNN-index.html / index.html）
  Dir.glob(File.join(dest, 'articles', '**', '*.html')).each do |path|
    Nokogiri::HTML(File.read(path)).css('.article-kicker a').each do |a|
      target = File.expand_path(URI::DEFAULT_PARSER.unescape(a['href'].split(/[?#]/).first), File.dirname(path))
      target = File.join(target, 'index.html') if a['href'].end_with?('/')
      check.call(File.file?(target), "#{path.delete_prefix(dest)}: 肩書きのリンク先が無い #{a['href']}")
    end
  end

  # サイト内検索の索引（search.json と search/body-N.json）の妥当性
  search_index = JSON.parse(File.read(File.join(dest, 'search.json')))
  check.call(search_index['v'].is_a?(Array) && !search_index['v'].empty?, 'search.json: 号の一覧 v が空')
  check.call(search_index['p'].is_a?(Array) && !search_index['p'].empty?, 'search.json: 記事一覧 p が空')
  chunk_total = 0
  search_index['c'].each do |chunk_url|
    chunk_path = File.join(dest, chunk_url.delete_prefix('/'))
    check.call(File.file?(chunk_path), "search.json: 本文チャンク #{chunk_url} が無い")
    next unless File.file?(chunk_path)

    arr = JSON.parse(File.read(chunk_path))
    check.call(arr.is_a?(Array) && arr.all? { |s| s.is_a?(String) }, "#{chunk_url}: 文字列配列ではない")
    chunk_total += arr.size
  end
  check.call(chunk_total == search_index['p'].size, "search.json: 記事数（#{search_index['p'].size}）と本文チャンク総数（#{chunk_total}）が不一致")
  by_url = search_index['p'].to_h { |e| [e['u'], e] }
  site.posts.docs.select { |post| post.data['headline'] && !post.data['tags'].include?('index') }.each do |post|
    entry = by_url[post.url]
    check.call(entry && entry['t'].include?(post.data['headline']), "search.json: 巻頭言 #{post.url} の headline がタイトルに入っていない")
  end
  site.posts.docs.select { |post| !post.data['tags'].include?('index') && Array(post.data['author_list']).empty? && Array(post.data['credit_list']).any? }.each do |post|
    entry = by_url[post.url]
    check.call(entry && !entry['a'].to_s.empty?, "search.json: credit_list のみの記事 #{post.url} の著者欄が空")
  end

  # 著者枠の紹介文の崩れ。規則は tools/profile_lint.rb と同じで、落とすのは「崩れ」だけ（「見ておく」は profile_lint.rb で見る）
  profile_rows, profile_notes = ProfileLint.scan(dest)
  check.call(profile_notes >= 400, "著者枠: 紹介文が #{profile_notes} 件しか見つからない（class が変わって空振りしていないか）")
  profile_rows.select { |row| ProfileLint.broken?(row) }.each do |rule, url, _title, name, snip|
    check.call(false, "#{url}: 著者枠（#{name}）の紹介文が崩れている — #{ProfileLint::RULES[rule][1]}「#{snip}」")
  end
end

# 実リポジトリには原稿を追加せず、複数号の検出・生成・再実行と PR の枝名を検証する
Dir.mktmpdir('rubima-kaikan-check-') do |root|
  FileUtils.mkdir_p(File.join(root, 'tools'))
  script = File.join(root, 'tools', 'kaikan.rb')
  FileUtils.cp(File.join(ROOT, 'tools', 'kaikan.rb'), script)
  %w[0067 0068].each do |volume|
    posts = File.join(root, 'articles', volume, '_posts')
    FileUtils.mkdir_p(posts)
    File.write(File.join(posts, '2026-01-01-Report.md'), "---\ntitle: Report\n---\n本文\n")
  end
  missing, status = Open3.capture2('ruby', script, '--check')
  check.call(status.success? && missing.strip == '0067 0068', '開巻: 複数号を検出できない')
  workflow = YAML.load_file(File.join(ROOT, '.github', 'workflows', 'kaikan.yml'))
  pr = workflow.fetch('jobs').fetch('kaikan').fetch('steps').find { |step| step['uses'].to_s.start_with?('peter-evans/create-pull-request@') }
  %w[master renewal].each do |base|
    branch = pr.fetch('with').fetch('branch').gsub('${{ github.ref_name }}', base)
               .gsub('${{ steps.kaikan.outputs.missing }}', missing.strip)
    _, status = Open3.capture2e('git', 'check-ref-format', '--branch', branch)
    check.call(status.success?, "開巻: 無効な PR ブランチ #{branch}")
  end
  _, status = Open3.capture2('ruby', script)
  check.call(status.success? && Dir.glob(File.join(root, 'articles', '*', '_posts', '*-index.md')).size == 2, '開巻: 2号分の index を生成できない')
  missing, status = Open3.capture2('ruby', script, '--check')
  check.call(status.success? && missing.strip.empty?, '開巻: 生成済みの号を再検出している')
end

# 実リポジトリには原稿を追加せず、刊行（ship.rb）の初回生成・並び順・冪等性と ship.yml の設定を検証する
Dir.mktmpdir('rubima-ship-check-') do |root|
  posts = File.join(root, 'articles', '0067', '_posts')
  FileUtils.mkdir_p(posts)
  File.write(File.join(posts, '2026-07-01-index.md'), <<~MD)
    ---
    layout: post
    title: Rubyist Magazine 0067 号
    short_title: 0067号（編集中）
    tags: 0067 index
    wip: true
    ---
    {% include base.html %}

    ## 公開済みの記事

    {% include index_toc.md %}
  MD
  File.write(File.join(posts, '2026-07-02-0067-OldArticle.md'), <<~MD)
    ---
    layout: post
    title: 古い記事
    tags: "0067"
    authors:
      - name: 執筆者 A
    ---
    {% include base.html %}

    この記事は公開日が古いため、初期値では新しい記事より後ろに並ぶはずです。
  MD
  File.write(File.join(posts, '2026-07-10-0067-NewArticle.md'), <<~MD)
    ---
    layout: post
    title: 新しい記事
    tags: "0067"
    summary: 明示された紹介文です。
    authors:
      - name: 執筆者 B
    ---
    {% include base.html %}

    本文の冒頭テキストですが、summary が明示されているのでそちらが優先されます。
  MD

  ship_script = File.join(ROOT, 'tools', 'ship.rb')
  _, status = Open3.capture2e('ruby', ship_script, '--root', root, '0067', '2026-08-01')
  check.call(status.success?, '刊行: 初回実行が失敗した')
  check.call(!File.exist?(File.join(posts, '2026-07-01-index.md')), '刊行: 開巻時の WIP index が削除されていない')
  index_path = File.join(posts, '2026-08-01-index.md')
  foreword_path = File.join(posts, '2026-08-01-0067-ForeWord.md')
  editors_note_path = File.join(posts, '2026-08-01-0067-EditorsNote.md')
  check.call(File.exist?(index_path) && File.exist?(foreword_path) && File.exist?(editors_note_path), '刊行: 表紙・巻頭言・編集後記が生成されていない')

  raw_index = File.read(index_path)
  meta = YAML.safe_load(raw_index[/\A---\s*\n(.*?)\n---/m, 1], permitted_classes: [Date])
  check.call(!meta.key?('wip') && meta['short_title'] == '0067号(2026-08)', '刊行: wip の解除または short_title の更新に失敗')
  entries = meta['articles_in_volume']
  expected_order = [
    '/articles/0067/0067-ForeWord',
    '/articles/first_step_ruby/FirstStepRuby',
    '/articles/0067/0067-NewArticle',
    '/articles/0067/0067-OldArticle',
    'https://cosen.se/ruby-no-kai/RubyEventCheck',
    '/articles/0067/0067-EditorsNote',
  ]
  check.call(entries.map { |e| e['id'] || e['url'] } == expected_order, '刊行: articles_in_volume の初期順が仕様と一致しない')
  check.call(entries[3]['comment'].include?('公開日が古いため'), '刊行: 本文冒頭からの comment 抜粋が入っていない')
  check.call(entries[2]['comment'] == '明示された紹介文です。', '刊行: summary からの comment 引き継ぎができていない')
  check.call(raw_index.include?('# 古い記事') && raw_index.include?('# 新しい記事'), '刊行: 記事タイトルの YAML コメントが無い')

  check.call(!raw_index.include?('次号予告'), '刊行: 表紙の雛形に不要な次号予告が残っている')
  # 編集部が手書きした内容を保ったまま新記事追記・日付更新できるか（冪等性）
  File.write(foreword_path, File.read(foreword_path).sub('TODO: 巻頭言の本文を書く', '手書きの巻頭言'))
  File.write(editors_note_path, File.read(editors_note_path).sub(': Content', ': 手書きの編集後記'))
  edited = "#{raw_index.sub("tags: \"0067 index\"\n", "tags: \"0067 index\"\nhero_image:\n  - sample-a.jpg\n  - sample-b.jpg\n")
                       .sub('明示された紹介文です。', '手書きの紹介文です。')}\n手書きの表紙追記。\n"
  File.write(index_path, edited)
  File.write(File.join(posts, '2026-08-05-0067-AddedLater.md'), <<~MD)
    ---
    layout: post
    title: あとから追加された記事
    tags: "0067"
    authors:
      - name: 執筆者 C
    ---
    {% include base.html %}

    Draft PR 作成のあとに新しくマージされた記事の本文抜粋が自動で入ることを確認します。
  MD

  _, status = Open3.capture2e('ruby', ship_script, '--root', root, '0067', '2026-09-02')
  check.call(status.success?, '刊行: 再実行が失敗した')
  check.call(!File.exist?(index_path), '刊行: 日付変更時に古い index が残っている')
  check.call(!File.exist?(foreword_path), '刊行: 日付変更時に古い巻頭言が残っている')
  check.call(!File.exist?(editors_note_path), '刊行: 日付変更時に古い編集後記が残っている')
  renamed_index = File.join(posts, '2026-09-02-index.md')
  renamed_foreword = File.join(posts, '2026-09-02-0067-ForeWord.md')
  renamed_editors_note = File.join(posts, '2026-09-02-0067-EditorsNote.md')
  check.call(File.exist?(renamed_index), '刊行: 新しい日付の index が生成されていない')
  check.call(File.exist?(renamed_foreword) && File.read(renamed_foreword).include?('手書きの巻頭言'), '刊行: 巻頭言の日付追従または手書き内容の保持に失敗')
  check.call(File.exist?(renamed_editors_note) && File.read(renamed_editors_note).include?('手書きの編集後記'), '刊行: 編集後記の日付追従または手書き内容の保持に失敗')

  # 0066 号以前は巻頭言の created_on も新しい発行日に追従させる
  posts66 = File.join(root, 'articles', '0066', '_posts')
  FileUtils.mkdir_p(posts66)
  File.write(File.join(posts66, '2026-07-01-index.md'), "---\nlayout: post\ntitle: Rubyist Magazine 0066 号\nshort_title: 0066号（編集中）\ntags: 0066 index\nwip: true\n---\n")
  _, status = Open3.capture2e('ruby', ship_script, '--root', root, '0066', '2026-12-17')
  check.call(status.success?, '刊行: 0066 号の初回実行が失敗した')
  fw66_old = File.join(posts66, '2026-12-17-0066-ForeWord.md')
  File.write(fw66_old, File.read(fw66_old).sub('TODO: 巻頭言の本文を書く', '手書きの 0066 巻頭言'))
  _, status = Open3.capture2e('ruby', ship_script, '--root', root, '0066', '2027-01-10')
  fw66_new = File.join(posts66, '2027-01-10-0066-ForeWord.md')
  check.call(status.success? && !File.exist?(fw66_old) && File.exist?(fw66_new), '刊行: 0066 号の再実行で巻頭言が新しい日付へ移動されていない')
  fw66_body = File.exist?(fw66_new) ? File.read(fw66_new) : ''
  check.call(fw66_body.include?('created_on: 2027-01-10') && fw66_body.include?('手書きの 0066 巻頭言'), '刊行: 0066 号の巻頭言の created_on 更新または本文保持に失敗')

  raw_after = File.read(renamed_index)
  meta_after = YAML.safe_load(raw_after[/\A---\s*\n(.*?)\n---/m, 1], permitted_classes: [Date])
  check.call(meta_after['short_title'] == '0067号(2026-09)', '刊行: 再実行で short_title の月が更新されていない')
  check.call(meta_after['hero_image'] == %w[sample-a.jpg sample-b.jpg], '刊行: 既存の hero_image（配列）が失われた')

  # HomeData の hero_image 配列指定: 指定順に頭へ固定され、重複や記事側との被りは省かれる
  hd = Rubima::HomeData.new
  hd.instance_variable_set(:@site, Struct.new(:source).new(ROOT))
  real_a = '0066-MatsueRubyKaigi12Report/20_venue1.jpg'
  real_b = '0066-KaigiOnRails2025Report/kor2025.webp'
  real_c = '0066-RedDotRubyConference2024/venue.jpg'
  idx_stub = Struct.new(:data, :relative_path).new({ 'hero_image' => [real_a, "/images/#{real_b}", real_a, 'nonexistent-file.jpg'] }, 'articles/0066/_posts/index.md')
  covers = hd.send(:hero_images_of, idx_stub)
  check.call(covers == [real_a, real_b], '表紙写真: hero_image の配列正規化・実在確認・重複除去が仕様と一致しない')
  post_stub = Struct.new(:data, :url, :content)
  members = [
    post_stub.new({ 'first_image' => real_b }, '/b.html', ''),
    post_stub.new({ 'first_image' => real_c }, '/c.html', ''),
  ]
  slides = hd.send(:slides_of, covers, members, 5)
  check.call(slides.map { |s| s['image'] } == [real_a, real_b, real_c], '表紙写真: hero_image の複数指定が指定順に先頭固定・重複排除されていない')
  check.call(raw_after.include?('手書きの表紙追記。'), '刊行: 既存の表紙本文が上書きされた')
  after_order = meta_after['articles_in_volume'].map { |e| e['id'] || e['url'] }
  expected_after = [
    '/articles/0067/0067-ForeWord',
    '/articles/first_step_ruby/FirstStepRuby',
    '/articles/0067/0067-NewArticle',
    '/articles/0067/0067-OldArticle',
    '/articles/0067/0067-AddedLater',
    'https://cosen.se/ruby-no-kai/RubyEventCheck',
    '/articles/0067/0067-EditorsNote',
  ]
  check.call(after_order == expected_after, '刊行: 再実行時の新記事挿入位置が仕様と一致しない')
  check.call(meta_after['articles_in_volume'][2]['comment'] == '手書きの紹介文です。', '刊行: 手書きの comment が上書きされた')

  ship_wf = YAML.load_file(File.join(ROOT, '.github', 'workflows', 'ship.yml'))
  ship_pr = ship_wf.fetch('jobs').fetch('ship').fetch('steps').find { |step| step['uses'].to_s.start_with?('peter-evans/create-pull-request@') }
  check.call(ship_pr && ship_pr.fetch('with')['draft'] == true, '刊行: ship.yml が Draft PR を作る設定になっていない')
  ship_branch = ship_pr.fetch('with').fetch('branch').gsub('${{ steps.ship.outputs.volume }}', '0067')
  _, status = Open3.capture2e('git', 'check-ref-format', '--branch', ship_branch)
  check.call(status.success?, "刊行: 無効な PR ブランチ #{ship_branch}")

  ogp_wf = YAML.load_file(File.join(ROOT, '.github', 'workflows', 'ogp.yml'))
  ogp_paths = Array(ogp_wf.dig('on', 'push', 'paths') || ogp_wf.dig(true, 'push', 'paths'))
  check.call(ogp_paths.include?('!images/ogp/**'), 'OGP: ogp.yml の push paths から images/ogp/** が除外されていない')
  jekyll_wf = YAML.load_file(File.join(ROOT, '.github', 'workflows', 'jekyll.yml'))
  jekyll_wfr = Array(jekyll_wf.dig('on', 'workflow_run', 'workflows') || jekyll_wf.dig(true, 'workflow_run', 'workflows'))
  check.call(jekyll_wfr.include?(ogp_wf['name']), 'OGP: jekyll.yml の workflow_run に ogp.yml のワークフロー名が連動していない')
end

# 紹介文（summary）の優先順位: 同号目次の comment > 記事の summary: > 本文冒頭抜粋（常設記事は目次の comment で上書きしない）
mock_doc = Struct.new(:id, :relative_path, :data, :content, keyword_init: true)
mock_posts = Struct.new(:docs, keyword_init: true)
mock_site = Struct.new(:posts, keyword_init: true)
summary_index = mock_doc.new(
  id: '/articles/9999/index',
  relative_path: 'articles/9999/_posts/2026-08-01-index.md',
  data: {
    'tags' => %w[9999 index],
    'articles_in_volume' => [
      { 'id' => '/articles/9999/9999-Both', 'comment' => '表紙で整えた紹介文です。' },
      { 'id' => '/articles/9999/9999-OnlySummary', 'comment' => '' },
      { 'id' => '/articles/first_step_ruby/FirstStepRuby', 'comment' => '9999 号だけの常設記事紹介文です。' },
    ],
  },
  content: ''
)
summary_both = mock_doc.new(
  id: '/articles/9999/9999-Both',
  relative_path: 'articles/9999/_posts/2026-07-01-9999-Both.md',
  data: { 'tags' => ['9999'], 'summary' => '記事に書いた紹介文です。' },
  content: '本文の冒頭テキストですが、表紙の comment や記事の summary より優先度は低いはずです。'
)
summary_only = mock_doc.new(
  id: '/articles/9999/9999-OnlySummary',
  relative_path: 'articles/9999/_posts/2026-07-02-9999-OnlySummary.md',
  data: { 'tags' => ['9999'], 'summary' => '記事に書いた紹介文です。' },
  content: '本文の冒頭テキストですが、記事の summary が明示されているのでそちらが使われるはずです。'
)
summary_lead = mock_doc.new(
  id: '/articles/9999/9999-LeadOnly',
  relative_path: 'articles/9999/_posts/2026-07-03-9999-LeadOnly.md',
  data: { 'tags' => ['9999'] },
  content: '表紙の comment も記事の summary も無いので、この本文冒頭が自動で抜粋されるはずです。'
)
summary_permanent = mock_doc.new(
  id: '/articles/first_step_ruby/FirstStepRuby',
  relative_path: 'articles/first_step_ruby/_posts/2004-09-10-FirstStepRuby.md',
  data: { 'tags' => ['FirstStepRuby'], 'summary' => '常設記事そのものの紹介文です。' },
  content: 'Ruby をはじめるための常設記事の本文冒頭です。'
)
Rubima::Summary.new.generate(mock_site.new(posts: mock_posts.new(docs: [summary_index, summary_both, summary_only, summary_lead, summary_permanent])))
check.call(summary_both.data['summary'] == '表紙で整えた紹介文です。' && summary_both.data['summary_source'] == 'index', '紹介文: 表紙の comment が記事の summary: より優先されていない')
check.call(summary_only.data['summary'] == '記事に書いた紹介文です。' && summary_only.data['summary_source'].nil?, '紹介文: 表紙の comment が空のときに記事の summary: が維持されていない')
check.call(summary_lead.data['summary'].to_s.include?('この本文冒頭が自動で抜粋') && summary_lead.data['summary_source'] == 'lead', '紹介文: 本文冒頭からの自動抜粋が動いていない')
check.call(summary_permanent.data['summary'] == '常設記事そのものの紹介文です。' && summary_permanent.data['summary_source'].nil?, '紹介文: 常設記事が号の目次の comment で上書きされた')

# 書いた人（authors: / guests:）に x: を書かない（表示に使わない。X のハンドルは tools/people_merges.yml に置く）
x_in_frontmatter = Dir.glob(File.join(ROOT, 'articles', '**', '*.md')).select do |path|
  text = File.read(path)
  text.start_with?('---') && text.split(/^---\s*$/, 3)[1].to_s.match?(/^\s+x:\s/)
end
check.call(x_in_frontmatter.empty?, "書いた人: frontmatter に x: がある（people_merges.yml へ）: #{x_in_frontmatter.map { |p| p.delete_prefix("#{ROOT}/") }.join(', ')}")

conventions = ConventionLint.scan(ROOT)
check.call(conventions.empty?, conventions.join("\n"))

design = DesignLint.scan(ROOT)
check.call(design.empty?, design.join("\n"))

abort failures.join("\n") unless failures.empty?
puts "OK: #{checks} checks（アンカー・目次のリンク・RSS・公開日・サムネイル・著者枠の紹介文・複数号の開巻・刊行・書き方のルール・デザインのルール）"
