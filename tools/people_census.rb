# 人の名寄せ（Issue #101 の段取り 1〜2）: 記事・号の目次・台帳に散らばった「人の名前」を全部拾い、
# 同じ人を機械で束ねられるところまで束ねる。md は読むだけで書き換えない。
#
#   bundle exec ruby tools/people_census.rb [出力先ディレクトリ]   # 既定は tmp/people/（git にも Jekyll にも入らない）
#
# 拾う場所（Issue #101 の ①〜⑥）:
#   ① 記事 frontmatter の post_author          role=author
#   ⓪ 流し込み済みの記事の authors: / guests:    role=author / interviewer / editor / guest（people_flow.rb が書いたもの）
#   ② _data/authors.yml の台帳                  （束ねる時の錨）
#   ③ 本文の「著者について」等の節               role=author（Hotlinks・号の目次は除く）
#   ④ 号の目次の「書いた人：」/ articles_in_volume の authors   role=author
#   ⑤ Hotlinks の題・「聞き手 / 語り手」・「〇〇さんのプロフィール」  role=guest / interviewer / onlooker
#   ⑥ 編集後記の定義リストの名前                 role=editor_note
#   ⑦ 本文の頭の「書いた人: hsbt」の署名          role=author（アクセスランキング等、これしか手がかりの無い記事がある）
#
# 出力:
#   mentions.tsv … 名前が一回出てくるごとに一行（出どころ・記事・役割・生の表記・ハンドル・束の番号）
#   people.tsv   … 束（＝たぶん同じ人）ごとに一行。台帳キー・表記の揺れ・役割・号の範囲・確度
#   summary.txt  … 数え

require "yaml"
require "date"
require "fileutils"
require "json"
require "set"

module PeopleCensus
  ROOT = File.expand_path("..", __dir__)
  OUT = File.expand_path(ARGV[0] || "tmp/people", ROOT)

  # author_note.rb と同じ見出しの定型に「プロフィール」を足したもの
  NOTE_TITLES = %w[著者について 著者紹介 筆者について 筆者紹介 著者 執筆者 執筆者紹介 著者プロフィール 書いた人 書いた人たち プロフィール].freeze
  NOTE_TITLE_RE = /\A(?:#{NOTE_TITLES.join("|")})(?:\z|[\s　（(:：]|というか)/
  HEADING_RE = /\A(\#{1,6})\s*(.*?)\s*#*\s*\z/
  POST_URL_RE = %r{post_url\s+articles/([^/\s]+)/(\S+)\s*%\}}
  HANDLE_RES = [
    [:x, %r{(?:twitter|x)\.com/(?:#!/)?@?([A-Za-z0-9_]{1,30})}i],
    [:github, %r{github\.com/([A-Za-z0-9](?:[A-Za-z0-9-]{0,38}))}i],
    [:at, /(?<![A-Za-z0-9_.\/])@([A-Za-z0-9_][A-Za-z0-9_-]{0,38})/],
  ].freeze
  # 台帳の頭の字で名義を表す人（集団・編集部）。共起で個人と結ばない
  COLLECTIVE_KEYS = %w[rubima].freeze
  HONORIFIC_RE = /(?:さん|氏|様|君|くん|ちゃん)\z/

  Mention = Struct.new(:source, :path, :volume, :role, :raw, :name, :handles, :note, :links, :cluster, keyword_init: true)

  module_function

  def run
    @ledger = YAML.safe_load(File.read(File.join(ROOT, "_data/authors.yml"))) || {}
    @merges = (YAML.safe_load(File.read(File.join(ROOT, "tools/people_merges.yml"))) rescue []) || []
    # 夫妻・兄弟などの連名を一人ずつに開く（expands: [名前, 名前]。2026-11-17 taea 判: 二人とも紹介欄に出す）
    @expand = @merges.select { |g| g["expands"] }.flat_map { |g| Array(g["names"]).map { |n| [normalize(clean_name(n)), Array(g["expands"])] } }.to_h
    # その記事の中だけの名前（only_in: 記事のファイル名の一部）。名字だけの名前が別の記事の同姓の人と束にならないように
    @scoped = @merges.select { |g| g["only_in"] }.flat_map { |g| Array(g["names"]).map { |n| [normalize(clean_name(n)), g["only_in"].to_s] } }
    @mentions = []
    @posts = Dir.glob("articles/**/_posts/*.md", base: ROOT).sort.map { |path| load_post(path) }.compact
    @by_slug = @posts.to_h { |p| [p[:path].sub(%r{\Aarticles/([^/]+)/_posts/(.+)\.md\z}, '\1/\2'), p] }
    @by_id = @posts.to_h { |p| [p[:id], p] }
    @by_path = @posts.to_h { |p| [p[:path], p] }

    @posts.each do |post|
      if post[:tags].include?("index")
        from_index(post)
      else
        from_post_author(post)
        from_fm_people(post)
        from_hotlinks(post) if post[:tags].include?("Hotlinks")
        from_editors_note(post) if post[:tags].include?("EditorsNote")
        from_note_section(post) unless post[:tags].include?("Hotlinks")
        from_credit(post)
      end
    end
    # ⑦ は他に書いた人の手がかりが無い記事だけ（全記事で拾うと、もう名寄せした束が揺れる）
    authored = @mentions.select { |m| m.role == "author" }.map(&:path).to_set
    @posts.each { |post| from_body_byline(post) unless post[:tags].include?("index") || authored.include?(post[:path]) }

    cluster!
    write
  end

  # ---- 読む ----

  def load_post(path)
    text = File.read(File.join(ROOT, path), encoding: "utf-8")
    m = text.match(/\A---\s*\n(.*?)\n---\s*\n(.*)\z/m) or return
    fm = YAML.safe_load(m[1], permitted_classes: [Date, Time]) rescue {}
    fm = {} unless fm.is_a?(Hash)
    tags = fm["tags"].is_a?(Array) ? fm["tags"].map(&:to_s) : fm["tags"].to_s.split
    slug = File.basename(path, ".md").sub(/\A\d{4}-\d{2}-\d{2}-/, "")
    dir = path[%r{\Aarticles/([^/]+)/}, 1]
    { path: path, fm: fm, body: m[2], tags: tags, volume: dir, id: "/articles/#{dir}/#{slug}", title: fm["title"].to_s,
      url: "/articles/#{dir.downcase}/#{slug}.html" }   # Jekyll は URL のディレクトリ（カテゴリ）を小文字にする
  end

  # 人名でない見出し・語（著者節の小見出しに混ざる）
  NOT_A_NAME_RE = /[、。]|\A(?:写真提供|Special Thanx|謝辞|参考|関連|連絡先|Rubyist|プロフィール|略歴|経歴|尊敬する人物?|好きな言葉|編集|記述|ほか|@+|インタビューイントロ)\z|インタビューイントロ|さんの奥/i
  # 団体名義（人ではない。台帳には「名義」として載せるか、記事ごとに予備の authors で書く）
  COLLECTIVE_RE = /実行委員|レポート班|レポートスタッフ|チーム|スタッフ|参加者|一同|有志|メンバー|方々|夫妻|兄弟|株式会社|担当者|編集部\z|\Aるびま/

  # 「編集: babie」「和訳・編集: 立石 孝彰」「Chad Fowler  編集・訳した人：babie」= 訳・編集の役割
  # 担当編集の署名も同じ欄（記事の頭の「編集: ささだ」）。taea 判 2026-11-16: 「訳・編集」の欄を一本立てる
  CREDIT_RE = /\A(.*?)\s*(?:和訳・編集|訳・編|編集・訳した人|翻訳|編訳|編集|訳)\s*[:：]\s*(.+)\z/

  def add(post, source, role, raw, note: nil, path: nil, links: [])
    raw = raw.to_s.gsub(%r{<br\s*/?>}i, "").strip
    return if raw.empty?
    if (c = raw.match(CREDIT_RE)) && !c[2].match?(/\A[\s　]*\z/)
      add(post, source, role, c[1], note: note, path: path, links: links) unless c[1].strip.empty?
      split_names(c[2]).each { |n| add(post, source, "editor", n, note: note, path: path) }
      return
    end
    return if clean_name(raw).match?(NOT_A_NAME_RE)

    handles = extract_handles(raw)
    name = clean_name(raw)
    return if name.empty? && handles.empty?

    if (members = @expand[normalize(name)])
      members.each { |n| add(post, source, role, n, note: note, path: path) }
      return
    end

    @mentions << Mention.new(source: source, path: path || post[:path], volume: post[:volume],
                             role: role, raw: raw, name: name, handles: handles, note: note, links: links)
  end

  def extract_handles(text)
    HANDLE_RES.flat_map { |kind, re| text.scan(re).flatten.map { |h| [kind == :at ? :any : kind, h.downcase] } }.uniq
  end

  # 表示用の名前だけを残す: リンク・括弧のハンドル・敬称・肩書きの飾りを剥がす
  def clean_name(raw)
    s = raw.dup
    s = s.gsub(/\[([^\]]*)\]\([^)]*\)/, '\1')           # [text](url) → text
    s = s.gsub(%r{https?://\S+}, "")
    s = s.gsub(/\[\^[^\]]*\]/, "")                        # 脚注 [^1]
    s = s.gsub(/[(（][^)）]*[)）]/, "")                    # (…) （…）
    s = s.gsub(/(?<![A-Za-z0-9_])@[A-Za-z0-9_-]+/, "")
    s = s.gsub(/\\_/, "_").gsub(/__|\*\*|[*`]/, "")
    s = s.sub(/\A\s*[-+]\s+/, "")                          # 箇条書きの印
    s = s.sub(/\A.*?(?:監修|文|写真|絵|イラスト|構成|司会)\s*[:：]\s*/, "")   # 役割の前置き（「和訳・編集: 」「Chad Fowler 編集・訳した人：」）
    s = s.sub(/\A日本 ?Ruby ?の会\s+/, "")
    s = s.gsub(/[()（）\[\]]/, "")                           # 閉じ損ねた括弧の残り
    s = s.sub(/\s*(?:さん)?(?:他|ほか)\z/, "").sub(/先生\z/, "")
    s = s.sub(/\s+は\z/, "")
    s = s.sub(/\s+[:：].*\z/, "")                          # 「五十嵐邦明  : 株式会社万葉」の後ろ
    s = s.strip.sub(/[:：]\z/, "").strip
    s = s.sub(HONORIFIC_RE, "").strip
    s
  end

  def normalize(name)
    name.unicode_normalize(:nfkc).downcase.gsub(/[\s・.]/, "").sub(HONORIFIC_RE, "")
  end

  def split_names(text)
    text.split(/\s*(?:、|，|,|＆|&|\band\b|\s\/\s)\s*/).map(&:strip).reject(&:empty?)
  end

  # ---- ① post_author ----

  def from_post_author(post)
    split_names(post[:fm]["post_author"].to_s).each { |n| add(post, "post_author", "author", n) }
  end

  # ---- ⓪ 流し込み済みの authors: / guests: ----
  # 流し込むと post_author と著者節が消えるので、ここを読まないと名乗りと ID が名寄せから落ちる

  FM_ROLES = { "聞き手" => "interviewer", "訳・編集" => "editor" }.freeze

  def from_fm_people(post)
    [["authors", "author"], ["guests", "guest"]].each do |field, base_role|
      Array(post[:fm][field]).each do |e|
        next unless e.is_a?(Hash) && e["name"]

        raw = e["name"].to_s
        raw += " (https://github.com/#{e['github']})" if e["github"]
        raw += " (https://x.com/#{e['x']})" if e["x"]
        role = FM_ROLES[e["role"].to_s] || base_role
        @mentions << Mention.new(source: "fm_#{field}", path: post[:path], volume: post[:volume], role: role, raw: raw,
                                 name: clean_name(raw), handles: extract_handles(raw), note: (e["role"] ? "role: #{e["role"]}" : nil), links: [])
      end
    end
  end

  # ---- ④ 号の目次 ----

  def from_index(index)
    current = nil
    index[:body].each_line do |line|
      if line =~ /\A\#{2,4}\s/
        m = line.match(POST_URL_RE)
        current = m && @by_slug["#{m[1]}/#{m[2]}"]
        next
      end
      next unless current && line =~ /\A\s*書いた人\s*[:：]\s*(.+)/

      split_names(Regexp.last_match(1)).each do |n|
        add(index, "index_body", "author", n, path: current[:path])
      end
    end

    Array(index[:fm]["articles_in_volume"]).each do |entry|
      next unless entry.is_a?(Hash) && entry["id"]

      post = @by_id[entry["id"].to_s] or next
      split_names(entry["authors"].to_s).each { |n| add(index, "index_aiv", "author", n, path: post[:path]) }
    end
  end

  # ---- ⑤ Hotlinks ----

  HOTLINKS_ROLES = { "聞き手" => "interviewer", "語り手" => "guest", "野次馬" => "onlooker", "ゲスト" => "guest" }.freeze

  def from_hotlinks(post)
    if (m = post[:title].match(/】\s*(.+)\z/))
      guest = m[1].sub(/\s*(?:前編|中編|後編|その\s*\d+|\(\d+\)|（\d+）|第\s*\d+\s*回)\s*\z/, "")
      split_names(guest).each { |n| add(post, "hotlinks_title", "guest", n) }
    end
    lines = post[:body].lines.map(&:chomp)
    lines.each_with_index do |line, i|
      if (h = line.match(HEADING_RE)) && (pm = h[2].match(/\A(.+?)(?:さん|氏)?の?プロフィール\z/))
        finish = ((i + 1)...lines.size).find { |j| (x = lines[j].match(HEADING_RE)) && x[1].size <= h[1].size } || lines.size
        add(post, "hotlinks_profile", "guest", pm[1], links: links_in(lines[(i + 1)...finish]))
      end
      role = HOTLINKS_ROLES[line.strip.gsub(/[\s　]/, "")]
      next unless role && lines[i + 1].to_s.start_with?(":")

      split_names(lines[i + 1].sub(/\A:\s*/, "")).each do |n|
        next if n =~ /参加者|など|有志/

        add(post, "hotlinks_dl", role, n)
      end
    end
  end

  # 本文の冒頭の「編集: babie」のような署名（訳・編集の役割）
  def from_credit(post)
    post[:body].lines.first(15).each do |line|
      s = line.strip
      next unless s.match?(/\A(?:和訳・編集|訳・編|編集・訳した人|翻訳|編訳|編集|訳)\s*[:：]/)

      add(post, "body_credit", "editor", s)
    end
  end

  # ---- ⑦ 本文の頭の署名「書いた人: hsbt」 ----

  def from_body_byline(post)
    post[:body].lines.first(15).each do |line|
      next unless (m = line.strip.match(/\A書いた人\s*[:：]\s*(.+)\z/))

      names = m[1].gsub(/&lt;.*?(?:&gt;|\z)|<[^>]*>/, "")   # 「名前 &lt;メール&gt;」のメールを剥がす
      split_names(names).each { |n| add(post, "body_byline", "author", n) }
      break
    end
  end

  URL_RE = %r{https?://[^\s)<>"'\]]+}
  def links_in(lines)
    lines.join("\n").scan(URL_RE).map { |u| u.sub(/[.,。、]+\z/, "") }
         .reject { |u| u.match?(%r{rubyist\.net|\.(?:png|jpe?g|gif)\z|amazon\.|\{\{}i) }.uniq
  end

  # ---- ⑥ 編集後記 ----

  def from_editors_note(post)
    lines = post[:body].lines.map(&:chomp)
    lines.each_with_index do |line, i|
      term = line.strip
      next if term.empty? || term.start_with?("#", ":", "!", "{", "[", "-", "*", "|") || term.size > 30
      next unless lines[i + 1].to_s =~ /\A:\s+\S/

      add(post, "editors_note", "editor_note", term)
    end
  end

  # ---- ③ 本文の著者節 ----

  def from_note_section(post)
    lines = post[:body].lines.map(&:chomp)
    lines.each_with_index do |line, i|
      h = line.match(HEADING_RE) or next
      next unless h[2].match?(NOTE_TITLE_RE)

      level = h[1].size
      finish = ((i + 1)...lines.size).find do |j|
        (x = lines[j].match(HEADING_RE)) && x[1].size <= level || lines[j] =~ /\A(?:-{4,}|\*{3,}|\[\^[^\]]+\]:)/
      end || lines.size
      section = lines[(i + 1)...finish]
      found = names_in_section(section)
      found.each_with_index do |(raw, note, at), n|
        # その人の分の行: 自分の行から次の人の行まで（一人なら節ぜんぶ）
        seg = found.size == 1 ? section : section[(at || 0)...(found[n + 1]&.last || section.size)]
        add(post, "note_section", "author", raw, note: note, links: links_in(seg))
      end
    end
  end

  # 節の中の人名らしきもの: 小見出し / 定義リストの語 / 冒頭の短い行（「前鼻毅 (@sandinist)」）/ 太字
  def names_in_section(section)
    found = []
    section.each_with_index do |line, k|
      s = line.strip
      next if s.empty?

      if (h = s.match(HEADING_RE)) && h[1].size >= 2
        found << [h[2], "subheading", k]
      elsif section[k + 1].to_s =~ /\A:\s+\S/ && s.size <= 40 && !s.start_with?(":")
        found << [s, "dl_term", k]
      elsif s =~ /\A\*\*([^*]{1,40})\*\*/ && !s.match?(/。/)
        found << [Regexp.last_match(1), "bold", k]
      end
    end
    if found.empty?
      first = section.map(&:strip).reject(&:empty?).first.to_s
      if first.size <= 60 && !first.match?(/[。、]$|。/) && !first.start_with?("!", "{")
        found << [first, "first_line"]
      else
        # 名前は取れない。ハンドルだけでも拾っておく（束ねる時に post_author と結ぶ）
        handles = section.join("\n").scan(HANDLE_RES[0][1]).flatten.first(1) + section.join("\n").scan(HANDLE_RES[1][1]).flatten.first(1)
        found << [handles.map { |h| "@#{h}" }.join(" "), "prose_handles"] unless handles.empty?
        found << ["", "prose"] if handles.empty?
      end
    end
    found
  end

  # ---- 束ねる ----

  def ledger_index
    @ledger_index ||= begin
      idx = {}
      @ledger.each do |key, v|
        v ||= {}
        [key, v["name"], v["fullname"]].compact.each { |label| idx[[:name, normalize(clean_name(label.to_s))]] ||= key }
        [key, v["github"], v["x"]].compact.each { |h| idx[[:handle, h.to_s.downcase]] ||= key }
      end
      idx
    end
  end

  def cluster!
    parent = {}
    find = ->(x) { parent[x] = parent[x] == x ? x : find.(parent[x] || x) }
    union = ->(a, b) { ra, rb = find.(a), find.(b); parent[ra] = rb unless ra == rb }

    nodes = ->(m) do
      ns = []
      # 名字だけ（漢字 2 字以下など）の表記はぶつかりやすい（前田修吾さんと前田智範さん）。ハンドルがあればハンドルだけで結ぶ
      short = normalize(m.name).size <= 2 && !m.handles.empty?
      nm = normalize(m.name)
      nm = "#{nm}@#{m.path}" if @scoped.any? { |n, art| n == nm && m.path.include?(art) }   # その記事の中だけの名前
      ns << [:name, nm] unless m.name.empty? || short
      # 団体名義に添えられたハンドルは書いた個人のもの。団体と個人を束ねない
      m.handles.each { |_, h| ns << [:handle, h] } unless m.name.match?(COLLECTIVE_RE)
      ns
    end

    @mentions.each do |m|
      ns = nodes.(m)
      ns.each { |n| parent[n] ||= n }
      ns.each_cons(2) { |a, b| union.(a, b) }
      ns.each { |n| (key = ledger_index[n]) && union.(n, [:ledger, key].tap { |l| parent[l] ||= l }) }
    end
    @ledger.each_key { |k| parent[[:ledger, k]] ||= [:ledger, k] }

    # 英数の名前（muryoimpl）と同じ綴りのハンドルは同じ人
    parent.keys.select { |kind, v| kind == :name && v.match?(/\A[a-z0-9_-]+\z/) && parent.key?([:handle, v]) }
          .each { |n| union.(n, [:handle, n[1]]) }

    # 共起: 同じ記事で post_author が一人・別の出どころの名前も一人なら同じ人（編集部名義は除く）
    @mentions.group_by(&:path).each_value do |ms|
      pa = ms.select { |m| m.source == "post_author" }
      next unless pa.size == 1 && !COLLECTIVE_KEYS.include?(pa.first.name)

      %w[index_body index_aiv note_section].each do |src|
        others = ms.select { |m| m.source == src }
        next unless others.size == 1

        a = nodes.(pa.first).first
        b = nodes.(others.first).first
        union.(a, b) if a && b
      end
    end

    # 人の目で（または推測で）束ねた組: tools/people_merges.yml
    @merge_sure = {}
    @merge_why = {}
    merges = YAML.safe_load(File.read(File.join(ROOT, "tools/people_merges.yml"))) rescue []
    Array(merges).each do |g|
      next if g["sure"] == false || %w[no split].include?(g["sure"].to_s)   # YAML は素の no を false と読む

      next if g["expands"]
      names_n = Array(g["names"]).map { |n| normalize(clean_name(n.to_s)) }
      ns = if g["only_in"]
             names_n.flat_map { |n| parent.keys.select { |k, v| k == :name && v.start_with?("#{n}@") && v.include?(g["only_in"].to_s) } }
           else
             Array(g["names"]).flat_map { |n| [[:name, normalize(clean_name(n.to_s))], [:handle, n.to_s.downcase.sub(/\A@/, "")]] }.select { |n| parent.key?(n) }
           end   # 英数の名前はハンドルだけの束（ゆっき = yucky_sun）とも結ぶ
      # 台帳キー（key:）で、別の束（台帳の人・同じハンドルの人）とも結ぶ
      if (key = g["key"].to_s.downcase).length.positive?
        ns += [[:ledger, @ledger.keys.find { |k| k.downcase == key }], [:handle, key], [:name, key]].select { |n| n[1] && parent.key?(n) }
      end
      ns.each_cons(2) { |a, b| union.(a, b) }
      ns.each { |n| (@merge_sure[n] ||= []) << g["sure"].to_s }
      ns.each { |n| (@skip_of ||= {})[n] = g["skip"].to_s } if g["skip"]
      ns.each { |n| (@fullname_of ||= {})[n] = g["fullname"].to_s } if g["fullname"]
      ns.each { |n| (@merge_why[n] ||= []) << "#{Array(g['names']).join(' = ')}（#{g['sure']}）: #{g['why']}" }
    end

    @mentions.each do |m|
      n = nodes.(m).first
      m.cluster = n ? find.(n) : nil
    end
    @sure_of_root = Hash.new { |h, k| h[k] = [] }
    @merge_sure.each { |n, sures| @sure_of_root[find.(n)].concat(sures) }
    @skip_of_root = (@skip_of || {}).to_h { |n, v| [find.(n), v] }
    @fullname_of_root = (@fullname_of || {}).to_h { |n, v| [find.(n), v] }
    @why_of_root = Hash.new { |h, k| h[k] = [] }
    @merge_why.each { |n, whys| @why_of_root[find.(n)].concat(whys) }
    @ledger_of_root = {}
    @ledger.each_key { |k| (@ledger_of_root[find.([:ledger, k])] ||= []) << k }
  end

  # ---- 書き出す ----

  def vol_sort(v)
    v =~ /\A\d{4}\z/ ? v : "9999#{v}"
  end

  def write
    FileUtils.mkdir_p(OUT)
    clusters = @mentions.select(&:cluster).group_by(&:cluster)
    ids = clusters.keys.each_with_index.to_h { |c, i| [c, format("P%04d", i + 1)] }

    File.open(File.join(OUT, "mentions.tsv"), "w") do |f|
      f.puts %w[person source role volume path raw name handles note].join("\t")
      @mentions.sort_by { |m| [vol_sort(m.volume.to_s), m.path, m.source] }.each do |m|
        f.puts [ids[m.cluster] || "-", m.source, m.role, m.volume, m.path, m.raw, m.name,
                m.handles.map { |k, h| "#{k}:#{h}" }.join(" "), m.note].map { |x| x.to_s.tr("\t\n", "  ") }.join("\t")
      end
    end

    rows = clusters.map do |root, ms|
      keys = @ledger_of_root[root] || []
      variants = ms.map(&:name).reject(&:empty?).tally.sort_by { |_, c| -c }
      handles = ms.flat_map(&:handles).map(&:last).uniq
      vols = ms.map(&:volume).select { |v| v =~ /\A\d{4}\z/ }.sort
      articles = ms.map(&:path).uniq
      sources = ms.map(&:source).uniq
      sures = @sure_of_root[root]
      top = variants.first&.first.to_s
      roles = ms.map(&:role).uniq
      confidence =
        if keys.empty? && @skip_of_root[root] then "skipped"   # 架空の人・RBC の書き手など、名寄せしないと決めた人（taea 判）
        elsif keys.empty? && (roles - %w[onlooker editor_note]).empty? then "out_of_scope"   # 野次馬・編集後記だけの人は名寄せしない（2026-11-16 taea 判）
        elsif keys.size > 1 then "conflict"       # 台帳の二人が一つに束なった。人の目で割る
        elsif keys.empty? && top.match?(COLLECTIVE_RE) then "collective"
        elsif sures.include?("ok") && !sures.include?("mid") || sures.include?("ok") && sures.count("ok") >= sures.count("mid") then "confirmed"
        elsif sures.include?("mid") then "merged_mid"
        elsif keys.empty? && sures.include?("high") then "merged_high"
        elsif keys.size == 1 then variants.size <= 2 ? "ledger" : "ledger+variants"
        elsif !handles.empty? then "handle"
        elsif variants.size == 1 then "name_only"
        else "variants"
        end
      slug = confidence == "collective" ? normalize(top) : (keys.first || handles.first || normalize(top))
      {
        id: ids[root], slug: slug, ledger: keys.join(","), confidence: confidence,
        variants: variants.map { |n, c| "#{n}(#{c})" }.join(" / "), handles: handles.join(" "),
        roles: ms.map(&:role).tally.map { |r, c| "#{r}:#{c}" }.join(" "),
        articles: articles.size, first: vols.first, last: vols.last, sources: sources.join(" "),
        json: {
          slug: slug, confidence: confidence, ledger: keys,
          variants: variants, handles: handles,
          # X の URL（twitter.com / x.com）から取れたハンドル。ID 集めで X の候補にする
          x_handles: ms.flat_map(&:handles).select { |k, _| k == :x }.map(&:last).uniq, roles: ms.map(&:role).tally, first: vols.first, last: vols.last,
          why: @why_of_root[root].uniq,
          fullname: @fullname_of_root[root],
          links: ms.flat_map { |m| Array(m.links) }.tally.sort_by { |_, c| -c }.map(&:first),
          articles: ms.group_by(&:path).map do |path, xs|
            post = @by_path[path]
            { vol: post && post[:volume], title: post && post[:title], url: post && post[:url],
              mentions: xs.map { |x| { role: x.role, source: x.source, raw: x.raw } } }
          end.sort_by { |a| a[:vol].to_s },
        },
      }
    end.sort_by { |r| -r[:articles] }

    File.open(File.join(OUT, "people.tsv"), "w") do |f|
      f.puts %w[id slug ledger confidence articles first last variants handles roles sources].join("\t")
      rows.each { |r| f.puts r.values_at(:id, :slug, :ledger, :confidence, :articles, :first, :last, :variants, :handles, :roles, :sources).join("\t") }
    end

    File.write(File.join(OUT, "people.json"), JSON.pretty_generate(rows.map { |r| r[:json] }))

    no_name = @mentions.reject(&:cluster)
    summary = []
    summary << "名前が出てきた回数（mentions）: #{@mentions.size}"
    @mentions.map(&:source).tally.sort_by { |_, c| -c }.each { |s, c| summary << "  #{s}: #{c}" }
    summary << "  うち名前もハンドルも取れなかった節: #{no_name.size}"
    summary << ""
    summary << "束（たぶん同じ人）: #{rows.size}"
    rows.map { |r| r[:confidence] }.tally.sort_by { |_, c| -c }.each { |k, c| summary << "  #{k}: #{c}" }
    summary << ""
    summary << "台帳 #{@ledger.size} 人のうち、どこかで名前が出てきた人: #{rows.count { |r| !r[:ledger].empty? }}"
    covered = @posts.reject { |p| p[:tags].include?("index") }.count { |p| @mentions.any? { |m| m.path == p[:path] && m.role == "author" && m.source != "post_author" } || !p[:fm]["post_author"].to_s.empty? }
    summary << "書いた人の手がかりがある記事: #{covered} / #{@posts.count { |p| !p[:tags].include?('index') }}"
    File.write(File.join(OUT, "summary.txt"), summary.join("\n") + "\n")
    puts summary
    puts "", "→ #{OUT}/{people,mentions}.tsv"
  end
end

PeopleCensus.run
