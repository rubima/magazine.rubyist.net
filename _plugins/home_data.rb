# トップ・号のページ・一覧ページのデータ供給。既存の frontmatter・ファイル配置・本文だけから引く（編集部の手間を増やさない）。
#
# 記事（post.data）に足すもの:
#   first_image  … 本文冒頭の画像（/images/ からの相対パス。実在するものだけ）
#   volume_num   … 所属号 "0065"（articles/NNNN/ 配下の記事だけ）
#   volume_url   … その号の目次の URL
#   volume_label … 特集号（号数の無い号）の記事にだけ。号の題
#   toc_child    … 号の目次に載っていない子ページ（連載の 2 ページ目・添削のソース等）。シリーズの一覧とおすすめに出さない
#   author_list / credit_list / guest_list … 書いた人・役割つきの人・登場する人。frontmatter の authors: / guests: から。
#                  authors: の無い記事は post_author を _data/authors.yml で引く
#   headline     … 巻頭言の題（本文の頭の見出し）。地の文から始まる巻頭言は frontmatter の headline: で与える
#
# 号 index（post.data）に足すもの:
#   volume     … その号の概要（site.data.home.volumes の 1 件と同じ形。WIP 号にも配る）
#   volume_toc … 目次原稿の順のまま役どころで分けた目次: forewords / features・middle・rest（上ほど大きく組む）/ extras / afterwords / missing
#
# site.data.home に足すもの:
#   posts        … 全記事の新しい順。並べ替えは Liquid でやらずここから取る（Liquid の sort は 1 キーで同日の順が保証されない）
#   series_posts … シリーズの tag → 記事（toc_child は除く）
#   latest / recent / hotlinks / regional … トップの各節
#   latest_foreword … 最新号の巻頭言（volume_toc の forewords の 1 件と同じ形。目次原稿に巻頭言の無い号は nil）
#   volumes      … Ship 済みの号（新しい順）。shelf / shelf_pop / volume_years / issue_count も WIP 号を数えない
#
# 任意の frontmatter:
#   号 index: hero_image, hero_caption, special_title
#   記事:     thumbnail_image, thumbnail_position（object-position の値）, thumbnail_text, pickup, headline（巻頭言）

require "cgi"
require "digest"

module Rubima
  class HomeData < Jekyll::Generator
    safe true
    priority :low

    IMAGE_RE = %r{/images/([^\s)"'#?]+\.(?:jpe?g|png|gif|webp))}i
    IMAGE_NAME_RE = %r{([^\s/()"'#?]+\.(?:jpe?g|png|gif|webp))}i
    VOLUME_DIR_RE = %r{\Aarticles/([^/]+)/_posts/}
    NUMBERED_TITLE_RE = /\ARubyist Magazine (\d{4}) 号\z/
    # 毎号入る定型枠。トップの一覧からは外す
    BOILERPLATE_TAGS = %w[index ForeWord EditorsNote].freeze
    FOUNDED = [2004, 9].freeze

    def generate(site)
      @site = site
      site.posts.docs.each { |p| decorate(p) }
      # ファイル名の日付は地域会議レポートだと開催日に寄せてあり、公開順とずれるので公開日で数える。
      # パスまで見ると、同じ日の連載は本編が先頭に決まる
      posts = @posts = site.posts.docs.sort_by { |p| [p.data["published_on"], p.date, p.relative_path] }.reverse

      by_dir = posts.group_by { |p| p.relative_path[VOLUME_DIR_RE, 1] }
      indexes = posts.select { |p| tags_of(p).include?("index") }
                     .sort_by { |idx| idx.date }.reverse
      volumes = indexes.map { |idx| build_volume(idx, by_dir) }
      # 号の目次の URL は号で違う（0063 号までは NNNN-index.html、0064 号からは index.html）
      index_url = indexes.to_h { |idx| [idx.relative_path[VOLUME_DIR_RE, 1], idx.url] }
      site.posts.docs.each { |p| p.data["volume_url"] = index_url[p.relative_path[VOLUME_DIR_RE, 1]] }
      index_label = indexes.to_h { |idx| [idx.relative_path[VOLUME_DIR_RE, 1], idx.data["special_title"] || idx.data["title"]] }
      site.posts.docs.each do |p|
        dir = p.relative_path[VOLUME_DIR_RE, 1]
        next if dir.nil? || dir.match?(/\A\d{4}\z/) || tags_of(p).include?("index")

        p.data["volume_label"] = index_label[dir]
      end
      mark_toc_children(indexes, by_dir)
      @by_id = posts.to_h { |p| [p.id, p] }
      indexes.zip(volumes).each do |idx, vol|
        idx.data["volume"] = vol
        idx.data["volume_toc"] = toc_of(idx, by_dir)
      end
      link_neighbors(volumes)

      published = volumes.reject { |v| v["wip"] }
      latest_index = indexes.zip(volumes).find { |_, v| v.equal?(published.first) }&.first
      articles = posts.reject { |p| (tags_of(p) & BOILERPLATE_TAGS).any? }

      site.data["home"] = {
        "posts" => posts,
        "image_positions" => image_positions(posts),
        "series_posts" => series_posts(site, posts),
        "latest" => published.first,
        "latest_foreword" => latest_index && latest_index.data["volume_toc"]["forewords"].first,
        "recent" => articles.first(8),
        "hotlinks" => articles.select { |p| tags_of(p).include?("Hotlinks") }.first(5),
        "regional" => articles.select { |p| tags_of(p).include?("regionalRubyKaigi") }.first(5),
        "volumes" => published,
        "shelf" => with_year_marks(published),
        "shelf_pop" => published.to_h { |v| [v["key"], pop_of(v)] },
        "issue_count" => published.count { |v| v["num"] },
        "volume_years" => published.map { |v| v["year"] }.uniq,
        "years_since" => ((site.time.year * 12 + site.time.month) - (FOUNDED[0] * 12 + FOUNDED[1])) / 12,
      }
    end

    private

    def series_posts(site, posts)
      Array(site.data["series"]).to_h do |series|
        [series["tag"], posts.select { |p| tags_of(p).include?(series["tag"]) && !p.data["toc_child"] }]
      end
    end

    # 目次に載っていない同じ号の記事は、本編からリンクされる子ページ。目次の無い号（WIP 号）は判定しない
    def mark_toc_children(indexes, by_dir)
      indexes.each do |idx|
        curated = Array(idx.data["articles_in_volume"]).filter_map { |x| x["id"] if x.is_a?(Hash) }
        next if curated.empty?

        Array(by_dir[idx.relative_path[VOLUME_DIR_RE, 1]]).each do |p|
          next if tags_of(p).include?("index") || curated.include?(p.id)

          p.data["toc_child"] = true
        end
      end
    end

    # 写真はどこに出ても同じ位置で切る
    POSITION_RE = /\A[0-9a-z%. -]{1,40}\z/
    def image_positions(posts)
      posts.each_with_object({}) do |p, h|
        pos = p.data["thumbnail_position"].to_s.strip
        next if pos.empty? || p.data["first_image"].nil?
        unless pos.match?(POSITION_RE)
          Jekyll.logger.warn "Thumbnail:", "thumbnail_position が読めません: #{pos.inspect}（#{p.relative_path}）"
          next
        end
        h[p.data["first_image"]] = pos
      end
    end

    def tags_of(post)
      Array(post.data["tags"])
    end

    def decorate(post)
      post.data["first_image"] = thumbnail_image(post) || first_image(post)
      post.data["published_on"] ||= published_on(post)
      dir = post.relative_path[VOLUME_DIR_RE, 1]
      if dir =~ /\A\d{4}\z/
        post.data["volume_num"] = dir
        # 囲まない `tags: 0067` は YAML が 8 進数の整数に読み、Jekyll が捨てて tags が空になる。表示は壊れないので警告する
        unless tags_of(post).include?(dir)
          Jekyll.logger.warn "Tags:", "号数タグ \"#{dir}\" がありません（#{post.relative_path}）。tags: \"#{dir} 種別\" のように \" で囲んでください"
        end
      end
      if post.data["authors"].is_a?(Array)
        people = post.data["authors"].select { |x| x.is_a?(Hash) }.map { |x| person(x, post) }.compact
        post.data["author_list"] = people.reject { |p| p["role"] }
        post.data["credit_list"] = people.select { |p| p["role"] }
      else
        post.data["author_list"] = author_list(post.data["post_author"], post)
        post.data["credit_list"] = []
      end
      post.data["guest_list"] = Array(post.data["guests"]).select { |x| x.is_a?(Hash) }.map { |x| person(x, post) }.compact
      post.data["headline"] ||= headline_of(post) if tags_of(post).include?("ForeWord")
    end

    def person(x, post)
      name = x["name"].to_s.tr("　", " ").strip
      if name.empty?
        Jekyll.logger.warn "Authors:", "authors: に name の無い人がいます（#{post.relative_path}）"
        return nil
      end
      github = x["github"].to_s.strip
      github = nil if github.empty?
      xid = x["x"].to_s.strip.sub(/\A@/, "")
      xid = nil if xid.empty?
      {
        "key" => github || xid || name,
        "name" => name,
        "display" => name,
        "handle" => github || xid,
        "profile_url" => github ? "https://github.com/#{github}" : (xid && "https://x.com/#{xid}"),
        "initial" => name[0],
        "icon" => local_face(github),
        "github" => github,
        "x" => xid,
        "profile" => x["profile"],
        "role" => x["role"].to_s.strip.then { |r| r.empty? ? nil : r },
      }
    end

    def published_on(post)
      (Rubima::PublishedOn.parse_created_on(post.data["created_on"]) || post.date).strftime("%Y-%m-%d")
    end

    # 本文の一枚目がカードに向かない記事のために、frontmatter の thumbnail_image: で差し替えられる
    def thumbnail_image(post)
      path = post.data["thumbnail_image"].to_s.strip.sub(%r{\A/?images/}, "")
      return nil if path.empty?
      return path if File.exist?(File.join(@site.source, "images", path))
      Jekyll.logger.warn "Thumbnail:", "thumbnail_image の #{path} がありません（#{post.relative_path}）"
      nil
    end

    # リンク切れを掴まないよう実在を確かめる
    def first_image(post)
      post.content.to_s.scan(IMAGE_RE) do |(path)|
        next if path.include?("title_mark")
        return path if File.exist?(File.join(@site.source, "images", path))
      end
      # 古い記事は本文が外部 URL（消えた Dropbox 等）を指したまま、実物は images/<記事名>/ に居ることがある
      slug = post.data["slug"].to_s
      post.content.to_s.scan(IMAGE_NAME_RE) do |(name)|
        return "#{slug}/#{name}" if File.exist?(File.join(@site.source, "images", slug, name))
      end
      nil
    end

    def author_list(raw, post = nil)
      return [] if raw.to_s.strip.empty?
      ledger = @site.data["authors"] || {}
      raw.to_s.split(/\s*[,、]\s*/).reject(&:empty?).map do |key|
        info = ledger[key]
        unless info
          # 台帳に無い著者は名前だけで出す。書き手が台帳に自分を足し忘れた合図なので警告する
          Jekyll.logger.warn "Authors:", "_data/authors.yml に \"#{key}\" がありません（#{post ? post.relative_path : raw}）"
          info = {}
        end
        name = (info["name"] || key).tr("　", " ")   # 全角スペースは誌面で間延びするので半角に
        fullname = info["fullname"]&.tr("　", " ")
        {
          "key" => key,
          "name" => name,
          "fullname" => fullname,
          "display" => fullname || name,
          "handle" => info["github"] || info["x"],
          "profile_url" => profile_url(info),
          "initial" => (fullname || name)[0],
          "icon" => info["icon"] || local_face(info["github"]),
          "github" => info["github"],
          "x" => info["x"],
          "bio" => info["bio"],
          "url" => info["url"],
        }
      end
    end

    def profile_url(info)
      return "https://github.com/#{info["github"]}" if info["github"]
      return "https://x.com/#{info["x"]}" if info["x"]
      nil
    end

    # tools/fetch_avatars.rb が焼いた顔（手で置いた png / jpg も）。無ければ nil で、author_face.html が GitHub 直リンク → 頭文字の丸へ倒す
    FACE_EXTS = %w[webp png jpg jpeg].freeze
    def local_face(stem, present = stem)
      return nil if present.to_s.empty?
      FACE_EXTS.each do |ext|
        rel = "/images/authors/#{stem}.#{ext}"
        return rel if File.exist?(File.join(@site.source, rel))
      end
      nil
    end

    # 前の号・次の号。並びは号数の順（号 index の日付ではない）。行き先は Ship 済みの号だけ。特集号には配らない
    def link_neighbors(volumes)
      numbered = volumes.select { |v| v["num"] }.sort_by { |v| v["num"].to_i }
      shipped = numbered.reject { |v| v["wip"] }
      numbered.each do |v|
        n = v["num"].to_i
        prev = shipped.reverse.find { |o| o["num"].to_i < n }
        nxt = shipped.find { |o| o["num"].to_i > n }
        v["prev"] = prev && { "num" => prev["num"], "url" => prev["url"] }
        v["next"] = nxt && { "num" => nxt["num"], "url" => nxt["url"] }
      end
    end

    def build_volume(idx, by_dir)
      dir = idx.relative_path[VOLUME_DIR_RE, 1]
      num = idx.data["title"].to_s[NUMBERED_TITLE_RE, 1]
      # articles_in_volume がある号はそこに載っている記事（特集号は記事が別ディレクトリに居るので id で辿る）。
      # 無い WIP 号は同じディレクトリの記事
      curated = Array(idx.data["articles_in_volume"]).map { |x| x["id"] }.compact
      members = curated.empty? ? (by_dir[dir] || []) : @posts.select { |p| curated.include?(p.id) }
      members = members.reject do |p|
        (tags_of(p) & BOILERPLATE_TAGS).any? || p.relative_path.start_with?("articles/first_step_ruby/")
      end
      # pickup: true の記事は号内の先頭へ。写真は pickup と切り離して新しい順のまま選ぶ（映えるのはイベントレポートの写真なので）
      photo_order = members
      members = members.partition { |p| p.data["pickup"] == true }.flatten

      photo_post = photo_order.find { |p| p.data["first_image"] }
      n = num.to_i
      {
        "key" => dir,
        "num" => num,
        "title" => idx.data["title"],
        "spine_label" => num || idx.data["special_title"] || idx.data["title"],
        "url" => idx.url,
        "wip" => idx.data["wip"] == true,
        "year" => idx.date.year,
        "date_label" => "#{idx.date.year} 年 #{idx.date.month} 月発行",
        "posts" => members,
        "photo" => idx.data["hero_image"] || (photo_post && photo_post.data["first_image"]),
        "photo_credit" => if idx.data["hero_image"] then idx.data["hero_caption"]
                          elsif photo_post then "#{photo_post.data["title"]} より"
                          end,
        "slides" => (cover_photos = slides_of(idx, photo_order, COVER_PHOTO_MAX)).first(SLIDE_MAX),
        "cover_photos" => cover_photos,
        "lead" => (lead_of(idx) if num),
        # 地色 = 号数 % 3、節目（創刊号 + 10 号毎）は赤、判型 = 号数 % 4
        "bind" => if num.nil? then "wide"
                  elsif n == 1 || (n % 10).zero? then "red"
                  else %w[a b c][n % 3]
                  end,
        "height" => num ? (n % 4) + 1 : 2,
      }
    end

    # 号の写真（トップのスライドショー・号のページの頭の帯・バックナンバーの見開き）。hero_image があれば 1 枚目に固定。
    # hero_image は記事に紐づかないので url 無し
    SLIDE_MAX = 5
    # トップのヒーローの写真の升（3 列 × 2 段）。slides と同じ選び方で数だけ多く取る（頭の SLIDE_MAX 枚は slides と同じ）
    COVER_PHOTO_MAX = 6
    # 目次原稿の誌の紹介の後ろ、最初の見出しの前にある段落。
    # 本文と同じ Markdown の変換を通すので、post.html は同じ HTML を本文から remove できる
    VOL_COPY_RE = /\A『るびま』は、/
    def lead_of(idx)
      lines = idx.content.to_s.lines
      start = lines.index { |l| l.strip.match?(VOL_COPY_RE) } or return nil
      body = lines[(start + 1)..].take_while { |l| !l.match?(/\A\s*(?:#|\{%)/) }.join.strip
      return nil if body.empty?

      @site.find_converter_instance(Jekyll::Converters::Markdown).convert(body).strip
    end

    def slides_of(idx, members, max = SLIDE_MAX)
      slides = []
      seen = {} # 中身が同じファイルは一度だけ（別の記事の画像ディレクトリに同じ表紙が置かれていることがある）
      if (cover = idx.data["hero_image"])
        slides << { "image" => cover, "caption" => idx.data["hero_caption"] }
      end
      add = lambda do |p, img|
        return if img.nil? || slides.any? { |s| s["image"] == img }
        file = File.join(@site.source, "images", img)
        key = File.exist?(file) ? Digest::MD5.file(file).hexdigest : img
        return if seen[key]
        seen[key] = true
        slides << { "image" => img, "caption" => "#{p.data["title"]} より", "url" => p.url }
      end
      members.each { |p| add.(p, p.data["first_image"]) }
      # 足りなければ、記事を順に回って本文の写真を一枚ずつ足す。
      # 二枚目より後は画面写し・図が混じりやすいので、写真らしい jpg だけ拾う
      pools = members.map { |p| [p, photos_of(p) - [p.data["first_image"]]] }
      while slides.size < max && pools.any? { |(_, pool)| pool.any? }
        pools.each do |(p, pool)|
          add.(p, pool.shift)
          break if slides.size >= max
        end
      end
      slides.first(max)
    end

    # 長い辺が PHOTO_MIN に満たない絵（顔アイコン等）は拾わない。
    # 300 にすると昔の記事の 320×240 の写真まで落ちる
    PHOTO_MIN = 200
    def photos_of(post)
      post.content.to_s.scan(IMAGE_RE).map(&:first).uniq.select do |path|
        file = File.join(@site.source, "images", path)
        next false unless path.match?(/\.jpe?g\z/i) && !path.include?("title_mark") && File.exist?(file)
        w, h = jpeg_size(file)
        w.nil? || [w, h].max >= PHOTO_MIN
      end
    end

    # gem を足さずに JPEG の寸法を SOF から読む。読めなければ nil（＝拾う側に倒す）
    def jpeg_size(file)
      File.open(file, "rb") do |f|
        return nil unless f.read(2) == "\xFF\xD8".b
        loop do
          marker = f.read(2) or return nil
          return nil unless marker.getbyte(0) == 0xFF
          code = marker.getbyte(1)
          len = f.read(2)&.unpack1("n") or return nil
          if (0xC0..0xCF).cover?(code) && ![0xC4, 0xC8, 0xCC].include?(code)
            h, w = f.read(5).unpack("Cnn").drop(1)
            return [w, h]
          end
          f.seek(len - 2, IO::SEEK_CUR)
        end
      end
    rescue StandardError
      nil
    end

    # 目次原稿（articles_in_volume）の順は編集部の意図なので並べ替えない。役どころで分けるだけ。
    # 本文に目次を書いている号（0064 号まで）は空のまま（本文の目次がそのまま出る）
    DIFFICULTY_NOTE_RE = /[（(]\s*難易度\s*[：:].*?[)）]/m
    # 紹介文は Liquid を通らないので、中の post_url をここで解く。
    # base はページごとに違うので印を置き、テンプレートが置き換える
    TOC_BASE = "__RUBIMA_TOC_BASE__"
    TOC_POST_URL_RE = /\{\{\s*base\s*\}\}\{%\s*post_url\s+(\S+?)\s*%\}/
    TOC_COMMENT_LINK_RE = %r{\[([^\]]+)\]\(((?:https?://|#{TOC_BASE}/)[^\s()]+)\)}i

    def toc_of(idx, by_dir)
      dir = idx.relative_path[VOLUME_DIR_RE, 1]
      curated = idx.data["articles_in_volume"]
      entries =
        if curated.is_a?(Array)
          curated.select { |x| x.is_a?(Hash) }.map { |x| curated_entry(x) }
        elsif idx.data["wip"] == true
          (by_dir[dir] || []).reject { |p| tags_of(p).include?("index") }
                             .map { |p| { "kind" => kind_of(p), "post" => p, "title" => p.data["title"] } }
        else
          []
        end

      articles = entries.select { |e| e["kind"] == "article" }
      features, middle, rest = tiers(articles)
      {
        "forewords" => entries.select { |e| e["kind"] == "foreword" }.each { |e| e["headline"] = e["post"].data["headline"] },
        "features" => features,
        "middle" => middle,
        "rest" => rest,
        "extras" => entries.select { |e| e["kind"] == "extra" },
        "afterwords" => entries.select { |e| e["kind"] == "afterword" },
        "missing" => entries.select { |e| e["kind"] == "missing" },
        "count" => articles.size,
      }
    end

    def curated_entry(x)
      comment = x["comment"].to_s.gsub(DIFFICULTY_NOTE_RE, "").strip
      comment = comment.gsub(TOC_POST_URL_RE) do
        path = Regexp.last_match(1)
        target = @site.posts.docs.find { |p| p.relative_path.sub("/_posts/", "/").sub(/\.md\z/, "") == path }
        Jekyll.logger.warn "TOC:", "目次の紹介文の post_url が見つかりません: #{path}" unless target
        target ? TOC_BASE + target.url : Regexp.last_match(0)
      end
      summary_html = unless comment.empty?
        CGI.escapeHTML(comment).gsub(TOC_COMMENT_LINK_RE) { %(<a href="#{Regexp.last_match(2)}">#{Regexp.last_match(1)}</a>) }
      end
      authors = x["authors"].to_s.strip
      common = { "summary_html" => summary_html, "authors_text" => (authors.empty? ? nil : authors), "no_authors" => x["authors"] == "" }
      if x["id"]
        post = @by_id[x["id"].to_s]
        return { "kind" => "missing", "id" => x["id"].to_s } unless post

        common.merge("kind" => kind_of(post), "post" => post, "title" => x["title"] || post.data["title"])
      elsif x["url"]
        common.merge("kind" => "extra", "url" => x["url"], "title" => x["title"], "external" => true)
      else
        # id も url も無い行は、行き先の無いお知らせ（RubyNews の休載など）
        common.merge("kind" => "extra", "title" => x["title"], "nolink" => true)
      end
    end

    def kind_of(post)
      tags = tags_of(post)
      return "foreword" if tags.include?("ForeWord")
      return "afterword" if tags.include?("EditorsNote")
      return "extra" if post.relative_path.start_with?("articles/first_step_ruby/")

      "article"
    end

    # 半端な段を作らないよう本数から割り振る（大 2 列 / 中 3 列 / 小 4 列）。
    # 5 本からは頭の 2 本を大きく、残り r 本を「3 の倍数 + 4 の倍数」に割る（3k ≡ r (mod 4) を解くと k = 3r mod 4）
    def tiers(articles)
      n = articles.size
      return [articles, [], []] if [1, 2, 4].include?(n)
      return [[], articles, []] if n == 3

      r = n - 2
      m = 3 * ((3 * r) % 4)
      m = [r, 3].min if m > r
      [articles.first(2), articles[2, m] || [], articles[(2 + m)..] || []]
    end

    # 頭の行が見出しの時だけ拾う。地の文から始まる号は題なし
    def headline_of(post)
      post.content.to_s.each_line do |line|
        text = line.strip
        next if text.empty? || text.start_with?("{%")

        m = text.match(/\A\#{1,3}\s+(.+?)\s*\#*\z/) or return nil
        return m[1].gsub(/\[([^\]]*)\]\([^)]*\)/, '\1')
      end
      nil
    end

    # 5 年境界をまたぐ手前に年の目盛りを挟む
    def with_year_marks(volumes)
      prev_year = nil
      volumes.map do |v|
        mark = prev_year && (prev_year / 5 > v["year"] / 5) ? (prev_year / 5) * 5 : nil
        prev_year = v["year"]
        v.merge("year_mark" => mark)
      end
    end

    POP_ITEMS = 3

    # 番号のある号は num を、特集号は name を js/renewal.js が題字に組む
    def pop_of(volume)
      posts = volume["posts"]
      {
        "num" => volume["num"],
        "name" => volume["num"] ? nil : volume["title"].delete_prefix("Rubyist Magazine "),
        "date" => volume["date_label"],
        "photo" => volume["photo"],
        "items" => posts.first(POP_ITEMS).map { |p| p.data["title"] },
        "rest" => [posts.size - POP_ITEMS, 0].max,
      }
    end
  end
end
