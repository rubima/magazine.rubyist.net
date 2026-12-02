# トップページ（案A）のデータ供給。編集部の手間ゼロが合格条件（proto/IMPLEMENT.md §1）。
# 既存の frontmatter・ファイル配置・本文だけから機械で引く。新しい台帳は作らない。
#
# 記事（post.data）に足すもの:
#   published_on … 公開日 "YYYY-MM-DD"（_plugins/published_on.rb が決める。0067 号から git のマージ日、それより前は created_on）
#   first_image  … 本文冒頭の画像（/images/ からの相対パス。実在確認済み。無ければ nil）
#   volume_num   … 所属号 "0065"（articles/NNNN/ 配下の記事だけ）
#   volume_url   … その号の目次の URL（記事の頭の「NNNN 号」のリンク先・文末のおすすめの「NNNN 号の記事」）
#   toc_child    … 号の目次（articles_in_volume）に載っていない記事（true）。本編からリンクされる子ページ
#                  （連載の 2 ページ目・添削のソース等）。シリーズの一覧とおすすめに出さない。目次の無い号（WIP・未移行）は判定しない
#   author_list  … post_author をカンマで割って authors.yml と突き合わせた配列（name / fullname / display / handle / profile_url / initial / icon / github / x / bio）
#   credit_list / guest_list … 役割つきの人（聞き手・訳・編集）と登場する人。author_list と同じ形（Issue #80 / #101）
#
# 著者は記事の frontmatter の authors:（と guests:）に持つ（Issue #101 で台帳をやめた）:
#   authors:
#     - name: 瀬尾 直利          # この記事での名乗り（必須）
#       github: sonots           # あれば GitHub の顔とリンク（任意。顔は GitHub だけ）
#       x: sonots                # 任意（リンクだけ）
#       url: https://…           # 任意（HP・ブログ）
#       profile: |               # この記事の時点の紹介（任意。_plugins/author_note.rb が著者枠に出す）
#         …
#       role: 聞き手             # 任意。書いた人でない役割（聞き手・訳・編集）。書けば名前の札だけ出す
#   guests:                      # Hotlinks などの登場する人（同じ形）
# authors: が無い記事（まだ移していない号・本家の書き方）は、従来どおり post_author を _data/authors.yml で引く
#                   icon は yml の icon: か、tools/fetch_avatars.rb が images/authors/ に焼いた顔の実在で決まる
#
# site.data.home に足すもの:
#   posts    … 全記事の新しい順。一覧・レコメンド・RSS の並びはここから取る
#                （Liquid の sort は1キーで同日の順が崩れるので、公開日 → ファイル名の日付 → パスの3段で一度だけ数える）
#   series_posts … シリーズ台帳の tag → そのシリーズの記事（posts と同じ順。toc_child は除く）
#   latest   … 最新号（wip でない一番新しい号 index）+ 号内記事 + 代表写真
#   recent   … 最新記事（号 index・巻頭言・編集後記を除く新しい順）
#   hotlinks / regional … タグで絞った新しい順
#   volumes  … Ship 済みの号（新しい順・WIP 号は除く）。バックナンバー一覧の見開き（Issue #37）
#   shelf    … 本棚の背表紙（新しい順。装丁は号数の剰余で機械決定・RULES 7）
#   shelf_pop … 背表紙 hover のポップ用データ（key → 概要）
#   years_since / issue_count … 「(NN 年前)」「通算 NN 号」
#   volume_years … Ship 済みの号のある年（新しい順・WIP 号だけの年は除く）。ヘッダのバックナンバー・ドロップダウン用（Issue #3）。
#                   全ページのヘッダで使うので、Liquid で毎回並べ替えずここで一度だけ数える
#
# 号 index（post.data）に足すもの（号のページ・Issue #4）:
#   volume     … その号の概要（下の volumes の 1 件と同じ形。WIP 号にも配る）。号のページの頭（_includes/volume/hero.html）が使う
#                prev / next … 前の号・次の号（{ "num", "url" }。号の横移動・Issue #181）。番号の付いた号だけ。端の号・行き先の無い側は nil
#                lead … 目次原稿の誌の紹介の一文と最初の見出しの間にある、その号だけの添え書き（HTML。0016 号の「いつの間にか二周年。」等）。
#                       題字の段の紹介の下に出し、本文からは外す（post.html）。番号の付いた号だけ
#   volume_toc … 号のページの目次（_includes/index_toc.md が使う）。目次原稿の順のまま、役どころで分けたもの:
#                  forewords（巻頭言）/ features・middle・rest（記事。上ほど大きく組む）/ extras（常設記事・外部リンク）/
#                  afterwords（編集後記。常設記事と同じ一行で出す）/ missing（id の合わない行）
#
# 記事（post.data）に足すもの（巻頭言だけ）:
#   headline   … 巻頭言の題（本文の頭の見出し）。記事の頭の題はこれだけ。<title>・og:title・RSS は「NNNN 号 巻頭言：題」
#
# 任意の frontmatter（無くても全部フォールバックが効く）:
#   号 index: hero_image（/images/ からの相対パス）, hero_caption（その写真の添え書き）, special_title（特集号の背表紙の題）
#   記事:     thumbnail_position（縦長の写真をタイルで切る位置。CSS の object-position の値。例 "50% 20%"＝顔が上にある写真）,
#             thumbnail_text（画像なしタイルの短語）, pickup（true で号内の先頭へ。トップの最新号の一覧に効く。写真の順には効かない）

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
    # 定型枠（毎号入る）。トップの一覧からは外す（RULES 2）
    BOILERPLATE_TAGS = %w[index ForeWord EditorsNote].freeze
    FOUNDED = [2004, 9].freeze

    def generate(site)
      @site = site
      site.posts.docs.each { |p| decorate(p) }
      # 「新しい順」は公開日（created_on）で数える。ファイル名の日付は地域会議レポートだと
      # 開催日に寄せてあることが多く、公開順とずれる（例: 0066 ながらRuby会議01 = 2025-09 / 公開 2026-05）
      # パスまで見ると、同じ日の連載は本編が先頭、続きはページ番号の大きい順に決まる
      posts = @posts = site.posts.docs.sort_by { |p| [p.data["published_on"], p.date, p.relative_path] }.reverse

      by_dir = posts.group_by { |p| p.relative_path[VOLUME_DIR_RE, 1] }
      indexes = posts.select { |p| tags_of(p).include?("index") }
                     .sort_by { |idx| idx.date }.reverse   # 号の順は号 index の日付（記事の公開日順とは別）
      volumes = indexes.map { |idx| build_volume(idx, by_dir) }
      # 記事の頭の「NNNN 号」が指す号の目次。URL は号で違う（0063 号までは NNNN-index.html、0064 号からは index.html）ので決め打ちしない
      index_url = indexes.to_h { |idx| [idx.relative_path[VOLUME_DIR_RE, 1], idx.url] }
      site.posts.docs.each { |p| p.data["volume_url"] = index_url[p.relative_path[VOLUME_DIR_RE, 1]] }
      # 特集号（articles/preRubyKaigi2010/ 等・号数の無い号）の記事は、記事の頭に号の題（「RubyKaigi2010直前特集号」）を出して目次へ結ぶ
      # （2026-11-29 taea 判）。号数のある号は volume_num が言う
      index_label = indexes.to_h { |idx| [idx.relative_path[VOLUME_DIR_RE, 1], idx.data["special_title"] || idx.data["title"]] }
      site.posts.docs.each do |p|
        dir = p.relative_path[VOLUME_DIR_RE, 1]
        next if dir.nil? || dir.match?(/\A\d{4}\z/) || tags_of(p).include?("index")

        p.data["volume_label"] = index_label[dir]
      end
      mark_toc_children(indexes, by_dir)
      # 号のページ（Issue #4）: 頭に出す概要と、役どころで分けた目次を号 index に配る
      @by_id = posts.to_h { |p| [p.id, p] }
      indexes.zip(volumes).each do |idx, vol|
        idx.data["volume"] = vol
        idx.data["volume_toc"] = toc_of(idx, by_dir)
      end
      link_neighbors(volumes)

      published = volumes.reject { |v| v["wip"] }
      articles = posts.reject { |p| (tags_of(p) & BOILERPLATE_TAGS).any? }

      site.data["home"] = {
        "posts" => posts,
        "image_positions" => image_positions(posts),   # 写真の道 → 切る位置。_includes/img_pos.html が引く
        "series_posts" => series_posts(site, posts),
        "latest" => published.first,
        "recent" => articles.first(8),
        "hotlinks" => articles.select { |p| tags_of(p).include?("Hotlinks") }.first(5),
        "regional" => articles.select { |p| tags_of(p).include?("regionalRubyKaigi") }.first(5),
        "volumes" => published,   # Ship 済みの号（新しい順）。backnumbers.md の見開きが使う。WIP 号は Ship されてから出す（taea 判）
        "shelf" => with_year_marks(published),
        "shelf_pop" => published.to_h { |v| [v["key"], pop_of(v)] },
        "issue_count" => published.count { |v| v["num"] },
        "volume_years" => published.map { |v| v["year"] }.uniq,   # backnumbers.md の年見出しと同じ数え方（WIP 号だけの年は出さない）
        "years_since" => ((site.time.year * 12 + site.time.month) - (FOUNDED[0] * 12 + FOUNDED[1])) / 12,
      }
    end

    private

    def series_posts(site, posts)
      Array(site.data["series"]).to_h do |series|
        [series["tag"], posts.select { |p| tags_of(p).include?(series["tag"]) && !p.data["toc_child"] }]
      end
    end

    # 号の目次（articles_in_volume）に載っていない同じ号の記事に toc_child を付ける。
    # 編集部が目次に載せたものが表の記事、載っていないものは本編からリンクされる子ページ（0015 CGI 入門の 1・2 ページ、
    # 添削のソース等）。frontmatter に印は書かせない。目次の無い号（WIP 号・まだ流し込んでいない号）は判定しない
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

    # thumbnail_position の書かれた記事の冒頭写真 → その位置。カード・スライドショー・号の写真帯など、どこに出ても同じ所で切る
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
      post.data["published_on"] ||= published_on(post) # 本体は _plugins/published_on.rb（post_read で決まる）
      dir = post.relative_path[VOLUME_DIR_RE, 1]
      if dir =~ /\A\d{4}\z/
        post.data["volume_num"] = dir
        # 号数タグの抜け・取り違えに気づく合図（Issue #47）。囲まない `tags: 0067` は YAML が 8 進数の
        # 整数に読み、Jekyll が捨てて tags が空になる。表示は壊れないので、警告しないと誰も気づかない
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
      # 巻頭言の題（本文の頭の見出し）。記事の頭・<title>・og:title・RSS・号の目次が読む。本文から外すのは _plugins/foreword_title.rb
      post.data["headline"] ||= headline_of(post) if tags_of(post).include?("ForeWord")
    end

    # frontmatter の authors: / guests: の一人ぶん → author_list の要素と同じ形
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
        "icon" => local_face(github),       # 焼いてあれば images/authors/<github>.webp、無ければ GitHub 直リンク → 頭文字の丸
        "github" => github,
        "x" => xid,
        "profile" => x["profile"],
        "role" => x["role"].to_s.strip.then { |r| r.empty? ? nil : r },
      }
    end

    # 保険（published_on.rb が先に決めているので普段は通らない）
    def published_on(post)
      (Rubima::PublishedOn.parse_created_on(post.data["created_on"]) || post.date).strftime("%Y-%m-%d")
    end

    # 任意 frontmatter の thumbnail_image:（/images/ からの相対パス）。本文の一枚目がカードに向かない記事
    # （真っ黒なゲーム画面など）で、タイル・号の写真に使う一枚を指す（2026-11-20 taea 案）。無ければ本文の一枚目
    def thumbnail_image(post)
      path = post.data["thumbnail_image"].to_s.strip.sub(%r{\A/?images/}, "")
      return nil if path.empty?
      return path if File.exist?(File.join(@site.source, "images", path))
      Jekyll.logger.warn "Thumbnail:", "thumbnail_image の #{path} がありません（#{post.relative_path}）"
      nil
    end

    # 本文の最初の画像。リンク切れを掴まないよう実在を確かめる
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
          # 台帳に無い著者は名前だけで出す（壊さない）。書き手が台帳に自分を足し忘れた合図なので警告する
          Jekyll.logger.warn "Authors:", "_data/authors.yml に \"#{key}\" がありません（#{post ? post.relative_path : raw}）"
          info = {}
        end
        name = (info["name"] || key).tr("　", " ")   # 全角スペースは誌面で間延びするので半角に
        fullname = info["fullname"]&.tr("　", " ")
        {
          "key" => key,
          "name" => name,                     # 一覧に出す名前
          "fullname" => fullname,             # 著者枠で併記する本名（本人が名乗った人だけ）
          "display" => fullname || name,      # 著者枠の主役
          "handle" => info["github"] || info["x"],
          "profile_url" => profile_url(info),
          "initial" => (fullname || name)[0],
          "icon" => info["icon"] || local_face(info["github"]),   # 顔は GitHub だけ（X の顔はやめた・Issue #101）
          "github" => info["github"],
          "x" => info["x"],
          "bio" => info["bio"],
          "url" => info["url"],               # HP・ブログ（個人のサイト。Issue #101）
        }
      end
    end

    def profile_url(info)
      return "https://github.com/#{info["github"]}" if info["github"]
      return "https://x.com/#{info["x"]}" if info["x"]
      nil
    end

    # tools/fetch_avatars.rb が焼いた顔（images/authors/<github>.webp / x-<handle>.webp）が実在すればそれを icon に昇格。
    # 手で置いた png / jpg も拾う。無ければ nil → author_face.html が GitHub 直リンク → 頭文字の丸へ倒す
    FACE_EXTS = %w[webp png jpg jpeg].freeze
    def local_face(stem, present = stem)
      return nil if present.to_s.empty?
      FACE_EXTS.each do |ext|
        rel = "/images/authors/#{stem}.#{ext}"
        return rel if File.exist?(File.join(@site.source, rel))
      end
      nil
    end

    # 号の横移動（Issue #181）: 番号の付いた号に前の号・次の号（{ "num", "url" }）を配る。号のページの頭（volume/hero.html）が使う。
    # 並びは号数の順（号 index の日付ではない）。行き先は Ship 済みの号だけ——最新号から編集中の号へは飛ばさない
    # （WIP 号は Ship されてから出す・taea 判）。編集中の号のページからは一つ前の号へ戻れる。
    # 特集号（番号の無い号）は号数の並びの外なので配らない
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
      # 編集部キュレーション（articles_in_volume）がある号はそこに載っている記事（特集号は記事が
      # 別ディレクトリに住んでいるので id で辿る）。無い WIP 号は同じディレクトリの記事を自動収集
      curated = Array(idx.data["articles_in_volume"]).map { |x| x["id"] }.compact
      members = curated.empty? ? (by_dir[dir] || []) : @posts.select { |p| curated.include?(p.id) }
      members = members.reject do |p|
        (tags_of(p) & BOILERPLATE_TAGS).any? || p.relative_path.start_with?("articles/first_step_ruby/")
      end
      # 編集部が推したい記事（frontmatter に pickup: true）は号内の先頭へ（RULES 2・2026-11-03 ねこさんと合意）。
      # レポートを後ろへ回す自動の並べ替えはしない——イベントレポートもるびまの大事な柱なので、推す時だけ手で上げる
      # 写真は pickup と切り離して新しい順のまま選ぶ（映えるのはイベントレポートの写真なので。2026-11-03 taea）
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
        "slides" => slides_of(idx, photo_order),
        "lead" => (lead_of(idx) if num),
        # 装丁（RULES 7）: 地色 = 号数 % 3、節目（創刊号 + 10号毎）は赤、判型 = 号数 % 4
        "bind" => if num.nil? then "wide"
                  elsif n == 1 || (n % 10).zero? then "red"
                  else %w[a b c][n % 3]
                  end,
        "height" => num ? (n % 4) + 1 : 2,
      }
    end

    # トップのヒーローのスライドショー（Issue #29-1・2026-11-03 ねこさんと合意）。号のページの頭の帯・バックナンバーの見開きも同じ顔ぶれ。
    # 号内記事の冒頭画像を最大 SLIDE_MAX 枚。足りなければ本文の写真を記事を順に回って足す。hero_image（＝この号の表紙）があれば 1 枚目に固定して、
    # 残りを後ろで回す。リンク先はどの写真も号（Magazine ページ）——記事へは号の目次から辿る（2026-11-03 taea）。
    # 静止 1 枚で出す場所（号の一覧など）は photo を使う。
    # url はその写真の記事（号のページの頭の写真はここへ飛ぶ・Issue #4）。hero_image は記事に紐づかないので url 無し
    SLIDE_MAX = 5
    # 目次原稿の頭の誌の紹介（『るびま』は、…）の後ろ、最初の見出し・include の前にある段落。無ければ nil。
    # 本文と同じ Markdown の変換を通すので、post.html は同じ HTML を本文から remove できる
    VOL_COPY_RE = /\A『るびま』は、/
    def lead_of(idx)
      lines = idx.content.to_s.lines
      start = lines.index { |l| l.strip.match?(VOL_COPY_RE) } or return nil
      body = lines[(start + 1)..].take_while { |l| !l.match?(/\A\s*(?:#|\{%)/) }.join.strip
      return nil if body.empty?

      @site.find_converter_instance(Jekyll::Converters::Markdown).convert(body).strip
    end

    def slides_of(idx, members)
      slides = []
      seen = {} # 同じ絵（中身が同じファイル）は一度だけ。別の記事の画像ディレクトリに同じ表紙が置かれていることがある（0049 号「Ruby のしくみ」）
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
      # 一巡目: 記事ごとの冒頭画像
      members.each { |p| add.(p, p.data["first_image"]) }
      # 足りなければ、記事を順に回って本文の写真を一枚ずつ足す（川崎①・RubyConf①・川崎②・RubyConf②…。2026-11-20 taea 判）。
      # 二枚目より後はスライドの画面写し・図・グラフが混じりやすいので、写真らしい jpg だけ拾う
      pools = members.map { |p| [p, photos_of(p) - [p.data["first_image"]]] }
      while slides.size < SLIDE_MAX && pools.any? { |(_, pool)| pool.any? }
        pools.each do |(p, pool)|
          add.(p, pool.shift)
          break if slides.size >= SLIDE_MAX
        end
      end
      slides.first(SLIDE_MAX)
    end

    # 本文の写真（jpg）を出てくる順に。実在するものだけ。
    # 長い辺が PHOTO_MIN に満たない絵（書いた人の顔アイコン・小さな切れ端）は写真帯に向かないので拾わない（2026-11-23 taea 判）。
    # 300 にすると昔の記事の 320×240 の写真まで落ちるので、アイコン（80〜128px 角）だけを落とす寸法にしてある
    PHOTO_MIN = 200
    def photos_of(post)
      post.content.to_s.scan(IMAGE_RE).map(&:first).uniq.select do |path|
        file = File.join(@site.source, "images", path)
        next false unless path.match?(/\.jpe?g\z/i) && !path.include?("title_mark") && File.exist?(file)
        w, h = jpeg_size(file)
        w.nil? || [w, h].max >= PHOTO_MIN
      end
    end

    # JPEG の寸法を SOF の段から読む（gem を足さない）。読めなければ nil（＝拾う側に倒す）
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

    # ---- 号のページの目次（Issue #4）----
    # 目次原稿（articles_in_volume）の順は編集部の意図なので並べ替えない。役どころで分けるだけ:
    #   巻頭言 → 記事（頭の 2 本は大きく、続きは中、残りは小さく）→ 常設記事・外部リンク → 編集後記
    # articles_in_volume の無い号（WIP 号）は同じディレクトリの記事を新しい順に。
    # 本文に目次を書いている号（0064 号まで）は articles_in_volume に移すまで空（本文の目次がそのまま出る）
    DIFFICULTY_NOTE_RE = /[（(]\s*難易度\s*[：:].*?[)）]/m
    # 目次の紹介文の中の「{{base}}{% post_url articles/NNNN/日付-名前 %}」（記事本文と同じ書き方）。紹介文は Liquid を通らないので、
    # ここで記事の URL に解く。base はページごとに違うので印 TOC_BASE を置き、テンプレートが base に置き換える（0036・0045 号。2026-11-23）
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
        # id も url も無い行は、行き先の無いお知らせ（RubyNews の休載など）。題と紹介文だけ出す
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

    # 記事の三段（大 2 列 / 中 3 列 / 小 4 列）。半端な段を作らないよう本数から割り振る:
    #   1・2・4 本は全部大きく、3 本は中に一段。5 本からは頭の 2 本を大きく、残り r 本を「3 の倍数 + 4 の倍数」に割る
    #   （3k ≡ r (mod 4) を解くと k = 3r mod 4）。割り切れない本数（7 本 = 残り 5）だけ最後の段が欠ける
    def tiers(articles)
      n = articles.size
      return [articles, [], []] if [1, 2, 4].include?(n)
      return [[], articles, []] if n == 3

      r = n - 2
      m = 3 * ((3 * r) % 4)
      m = [r, 3].min if m > r
      [articles.first(2), articles[2, m] || [], articles[(2 + m)..] || []]
    end

    # 巻頭言の題（本文の頭の見出し。例: 0065 号「地域 Ruby 会議の変遷」）。目次では「巻頭言」としか書かれないので本文から引く。
    # 頭の行が見出しの時だけ拾う（# / ## が大半。0023〜0025・0027 号は ### で題を書いている）。地の文から始まる号（0026・0044・0056）は題なし
    def headline_of(post)
      post.content.to_s.each_line do |line|
        text = line.strip
        next if text.empty? || text.start_with?("{%")

        m = text.match(/\A\#{1,3}\s+(.+?)\s*\#*\z/) or return nil
        return m[1].gsub(/\[([^\]]*)\]\([^)]*\)/, '\1')
      end
      nil
    end

    # 年ゲージ: 新しい順に並べ、5年境界をまたぐ手前に目盛りを挟む
    def with_year_marks(volumes)
      prev_year = nil
      volumes.map do |v|
        mark = prev_year && (prev_year / 5 > v["year"] / 5) ? (prev_year / 5) * 5 : nil
        prev_year = v["year"]
        v.merge("year_mark" => mark)
      end
    end

    def pop_of(volume)
      titles = volume["posts"].first(3).map { |p| p.data["title"] }
      titles << "ほか…" if volume["posts"].size > 3
      {
        "title" => volume["title"],
        "date" => volume["date_label"],
        "photo" => volume["photo"],
        "tile" => volume["num"] || "特集",
        "articles" => titles.join(" / "),
      }
    end
  end
end
