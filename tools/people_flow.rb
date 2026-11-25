# 名寄せの結果を一号ぶん md に流し込む（Issue #101 の段取り 4）。
#
#   bundle exec ruby tools/people_census.rb && bundle exec ruby tools/people_ids.rb   # 先に名寄せの結果を作る
#   bundle exec ruby tools/people_flow.rb 0044            # 号を指定して流し込む（md と _data/authors.yml を書き換える）
#   bundle exec ruby tools/people_flow.rb 0044 --dry-run  # 書き換えずに予定だけ出す
#
# やること（本文の中身は変えない。frontmatter に足すのと、著者節を frontmatter へ移すだけ）:
#   - 記事の frontmatter に authors:（書いた人。聞き手・訳・編集は role: 付き）と guests:（登場する人）を書き、post_author を外す。
#     一人ぶんは name（その記事での名乗り）・github・profile。X は名前の突き合わせにだけ使い、書き出さない（確かめていない ID を残さない・2026-11-20 taea 判）。顔は GitHub だけ（Issue #101 で台帳と X の顔をやめた）。
#     HP・ブログの url は持たない（リンク切れ・誤りが多く、書き手が何を書くか迷う。2026-11-17 taea 判。紹介文の中のリンクはそのまま）
#     団体名義（〇〇実行委員会 等）は name だけで authors に入れる（バックナンバー一覧などは記事から著者を引くため）
#     すでに post_author がある記事（巻頭言・編集後記・Hotlinks の編集部名義など）は、その人を _data/authors.yml から写す
#   - 本文の「著者について」節を、その人の profile: へ移し、本文から外す。
#     画像・Liquid・HTML もそのまま移す。誰の紹介か割り振れない節だけ本文に残す（_plugins/author_note.rb が今までどおり切り出す）
#   - 号の目次（本文の ### 見出しの並び）を frontmatter の articles_in_volume に移し、本文には {% include index_toc.md %} を置く。
#     authors は持たない（記事の authors: から引く）
# 野次馬・編集後記の一言・架空の人・RBC の書き手は流し込まない（Issue #101 の決め）。

require "json"
require "yaml"
require "date"

ROOT = File.expand_path("..", __dir__)
VOL = ARGV.find { |a| a.match?(/\A[\w-]+\z/) && !a.start_with?("-") } or abort "使い方: ruby tools/people_flow.rb <号> [--dry-run]"
DRY = ARGV.include?("--dry-run")

people = JSON.parse(File.read(File.join(ROOT, "tmp/people/people.json")))
ids = JSON.parse(File.read(File.join(ROOT, "tmp/people/ids.json"))).to_h { |r| [r["slug"], r] }
ledger_path = File.join(ROOT, "_data/authors.yml")
ledger = YAML.safe_load(File.read(ledger_path)) || {}
merges = YAML.safe_load(File.read(File.join(ROOT, "tools/people_merges.yml"))) || []

SKIP_CONF = %w[out_of_scope skipped].freeze

def key_of(p, ids)
  r = ids[p["slug"]] || {}
  p["ledger"].first || r["key"] || r.dig("github", "id") || Array(r["x"]).first || p["variants"].first&.first || p["slug"]
end

# 台帳の name: 本文で一番多い呼ばれ方を、それを含む一番長い呼ばれ方まで伸ばす（たなべ → たなべすなお、郡司 → 郡司啓）
def display_name(p)
  vs = p["variants"].reject { |n, _| n.match?(/\A[\x21-\x7e]+\z/) }   # 英数だけ（ハンドル）は後回し
  return p["variants"].first&.first if vs.empty?

  top = vs.max_by { |_, c| c }.first
  squash = ->(s) { s.gsub(/[\s　]/, "") }
  vs.map(&:first).select { |n| squash.(n).include?(squash.(top)) }.max_by { |n| [squash.(n).size, n.include?(" ") ? 1 : 0] }
end

# articles_in_volume を 0065 号と同じ素朴な書き方で書く（長い紹介文も一行のまま）
def yaml_scalar(v)
  s = v.to_s
  return "\"\"" if s.empty?
  s.match?(/\A[^\s\-?:,\[\]{}#&*!|>'"%@`]/) && !s.match?(/: |\s#|\A(?:yes|no|true|false|null|~)\z/i) ? s : s.to_json
end

# 記事 url → [[役割, 束], ...]
roles_by_url = Hash.new { |h, k| h[k] = [] }
people.each do |p|
  next if SKIP_CONF.include?(p["confidence"])

  p["articles"].each do |a|
    a["mentions"].each do |m|
      next if p["confidence"] == "collective" && (m["role"] != "author" || p["ledger"].any?)   # 団体名義は書いた人の欄にだけ（編集部は台帳の rubima で入る）

      roles_by_url[a["url"]] << [m["role"], p, m["source"]]
    end
  end
end

def split_fm(text)
  m = text.match(/\A---\s*\n(.*?\n)---\s*\n(.*)\z/m) or raise "frontmatter が無い"
  [m[1], m[2]]
end

def fm_line(key, values) = "#{key}: #{values.join(', ')}\n"

NOTE_TITLE_RE = /\A\#{2,4}\s*(?:記事本文の)?(?:著者について|著者紹介|筆者について|筆者紹介|書いた人|書いた人たち|執筆者紹介|著者プロフィール|著者・訳者について)\s*\z/
HEADING_RE = /\A(\#{1,6})\s/
TRANSLATION_ROLE_RE = /\s*[(（]\s*(訳・編集|翻訳|訳|編集|編)\s*[)）]\s*\z/
TRANSLATION_ROLES = { "翻訳" => "訳", "編" => "編集" }.freeze

# 著者節を見つけて、人ごとの紹介文に割る。割れなければ nil
def profiles_from(body, author_keys, names_of)
  lines = body.lines
  start = lines.index { |l| l.strip.match?(NOTE_TITLE_RE) } or return nil
  level = lines[start][/\A#+/].size
  plain = ->(t) { t.to_s.gsub(/\[([^\]]*)\]\([^)]*\)/, '\\1') }
  names_hit = ->(t) { names_of.any? { |_, ns| ns.any? { |n| plain.(t).include?(n) } } }
  # 「#### 著者について」の下に「### 名前」が来る書き方: 節の頭の見出しが人の名前なら、その深さまでを節に含める
  first = ((start + 1)...lines.size).find { |j| !lines[j].strip.empty? }
  if first && (h = lines[first][HEADING_RE, 1]) && h.size <= level && names_hit.(lines[first].sub(/\A#+\s*/, ""))
    level = h.size - 1
  end
  finish = ((start + 1)...lines.size).find do |j|
    (h = lines[j][HEADING_RE, 1]) && h.size <= level || lines[j].match?(/\A(?:-{4,}|\*{3,})\s*\z|\A\[\^[^\]]+\]:/)
  end || lines.size
  section = lines[(start + 1)...finish]
  text = section.join
  # 画像・Liquid・HTML も profile へ移す（author_note.rb が Liquid → Markdown の順で読む。2026-11-17 taea 判: 従来の書き方に近い形で出す）

  # 人ごとの塊: 小見出し（### 名前）か、名前で始まる短い行で区切る
  blocks = []
  section.each do |l|
    s = l.strip
    item = s[/\A[*-]\s+(.*)\z/, 1]
    # 箇条書きの一項目が人の名前で始まる書き方（「* 徳田農 (@snowcrush) -- 紹介」「* [@nagachika](…)」の下に段落）
    # 「* Twitter: https://…/kbaba1001」のような連絡先の行や、名前で始まる長い紹介の一行（区切りの -- が無い）は頭にしない
    head, text = item&.split(/\s+(?:--|–|—|―)\s+/, 2)
    person_item = item && !plain.(head).match?(/\A[^:：]{1,20}[:：]/) &&
                  names_hit.(plain.(head).gsub(%r{https?://\S+}, "")) && (text || (head.size <= 60 && !head.match?(/。/)))
    if person_item
      blocks << { head: head, lines: text ? ["#{text}\n"] : [] }
    elsif s.match?(/\A\#{3,6}\s/) || (s.size <= 60 && !s.match?(/。/) && names_of.any? { |_, ns| ns.any? { |n| s.start_with?(n) } } && blocks.none? { |b| b[:lines].empty? })
      blocks << { head: s.sub(/\A#+\s*/, ""), lines: [] }
    elsif blocks.empty?
      blocks << { head: nil, lines: [l] }
    else
      blocks.last[:lines] << l
    end
  end
  blocks.reject! { |b| b[:head].nil? && b[:lines].join.strip.empty? }
  return nil if blocks.empty?

  assigned = {}
  heads = {}
  kept = []   # 書き手でない小見出しの塊（「### Special Thanx」等）は本文に残す
  if blocks.size == 1 && author_keys.size == 1
    b = blocks.first
    # 地の文の頭が名前（ID）だけの短い一行なら見出し扱いに移す（「[@kurotaky](…)」の下に紹介が続く書き方）。
    # 画像行 ![...] やリンク付き単独行は落とさず後段の head_annotation で判定する
    if b[:head].nil?
      lead = b[:lines].index { |l| !l.strip.empty? }
      t = lead && b[:lines][lead].strip
      if t && !t.start_with?("![") && t.size <= 80 && !t.match?(/[。、]/) && names_hit.(t)
        b = b.merge(head: t, lines: b[:lines][(lead + 1)..])
        blocks[0] = b
      end
    end
    # 頭の行が名前なら見出しとして heads に渡し（書き添えは後段で profile の頭に残す）、名前でなければ紹介文の一行目
    if b[:head] && names_of[author_keys.first].any? { |n| plain.(b[:head]).include?(n) }
      body_text = b[:lines].join
      heads[author_keys.first] = b[:head]
    else
      body_text = (b[:head] ? "#{b[:head]}\n" : "") + b[:lines].join
    end
    assigned[author_keys.first] = body_text.strip
  else
    blocks.each do |b|
      k = author_keys.find { |key| names_of[key].any? { |n| plain.(b[:head]).include?(n) } }
      if k.nil?
        return nil if b[:head].nil? || assigned.empty?   # 頭の地の文や、先頭から割り振れない節はまるごと本文に残す
        kept << b
        next
      end
      return nil if assigned.key?(k) && [heads[k], b[:head]].compact.any? { |head| head.match?(TRANSLATION_ROLE_RE) }

      assigned[k] = b[:lines].join.strip
      heads[k] = b[:head]
    end
    return nil unless assigned.keys.sort == author_keys.sort
  end
  # 箇条書きの名前の下に字下げして続けた紹介（「- @yucky_sun(ゆっき)」の下の 4 字下げ）は、字下げを揃えて外す（そのままだとコードの箱になる）
  assigned.transform_values! do |t|
    ls = t.lines
    ind = ls.reject { |l| l.strip.empty? }.drop(1).map { |l| l[/\A */].size }.min.to_i
    ind.positive? ? ls.each_with_index.map { |l, i| i.zero? ? l : l.sub(/\A {0,#{ind}}/, "") }.join : t
  end
  # 「名前\n: 紹介」（定義リスト）の名前を塊の頭に取ったので、残った説明の頭の「: 」を外す（続く「: 」の行も同じ説明の続き）
  assigned.transform_values! do |t|
    next t unless t.start_with?(":")

    ls = t.lines
    run = ls.take_while { |l| l.start_with?(":") }.size
    ls.each_with_index.map { |l, i| i < run ? l.sub(/\A:\s*/, "") : l }.join
  end
  return nil if assigned.values.any?(&:empty?)

  # 役割つきの署名は、名前の完全一致で書き手を一人に絞れるときだけ移す
  roles = {}
  blocks.each do |b|
    match = b[:head]&.match(TRANSLATION_ROLE_RE)
    next unless match

    name = normalize_signature(clean(match.pre_match))
    owners = names_of.select { |_, names| names.any? { |n| normalize_signature(clean(n)) == name } }.keys
    return nil if name.empty? || owners.size != 1 || heads[owners.first] != b[:head]

    roles[owners.first] = TRANSLATION_ROLES.fetch(match[1], match[1])
  end

  # 本文から節を外す。後ろに罫線が来るなら空行を一つ残す（段落の直下の ---- は見出しになる・#108）
  keep = kept.map { |b| "#{'#' * [level + 1, 3].max} #{b[:head]}\n#{b[:lines].join.rstrip}\n\n" }
  rest = lines[0...start] + keep + lines[finish..]
  rest_body = rest.join.gsub(/\n{3,}(?=-{4,})/, "\n\n")
  [assigned, rest_body, heads, kept.map { |b| b[:head] }, roles]
end

posts = Dir[File.join(ROOT, "articles", VOL, "_posts", "*.md")].sort
abort "articles/#{VOL}/_posts が無い" if posts.empty?
report = []
new_people = {}

# この記事での名乗り: 記事本文（署名・著者節）の呼び名を優先し、本文に無い時だけ号の目次（index_body）を使う（2026-11-24 taea 判）。
# 同じ階層に複数ある場合は日本語の名前を先に最長を選ぶ。
def pick_byline_from(raws, p)
  names = raws.map { |r| clean(r) }.reject(&:empty?)
  ja = names.reject { |n| n.match?(/\A[\x21-\x7e]+\z/) }
  ja.max_by(&:size) || names.max_by(&:size) ||
    raws.filter_map { |r| r[/(?<![A-Za-z0-9_])@([A-Za-z0-9_-]+)/, 1] }.first
end

def byline_in(p, url)
  mentions = p["articles"].select { |a| a["url"] == url }.flat_map { |a| a["mentions"] }
  body_raws = mentions.reject { |m| m["source"] == "index_body" }.map { |m| m["raw"].to_s }
  all_raws = mentions.map { |m| m["raw"].to_s }
  pick_byline_from(body_raws, p) || pick_byline_from(all_raws, p) || display_name(p)
end

# 著者節の見出し・先頭行にあった「名前以外の書き添え」（X アカウント・リンク・所属・別名）を抽出して返す。
# 単純な名前だけ（frontmatter の name: と一致）や役割だけの括弧（(訳) 等）なら nil を返す（2026-11-24 taea 判）。
def head_annotation(head, author_name)
  return nil if head.nil?

  h = head.strip.sub(/\A#+\s*/, "").sub(/\A[*-]\s+/, "").strip
  h = h.sub(/\A(?:__|\*\*)(.+)(?:__|\*\*)\z/, '\1').strip
  h = h.sub(TRANSLATION_ROLE_RE, "").strip
  h = h.sub(/\s*<br\s*\/?>\s*\z/i, "").strip
  return nil if h.empty?

  # 役割表記以外の括弧やリンク・@handle・URL を一切含まず、clean 結果が name: と一致するなら重複なので省く
  has_extra = h.match?(/\[[^\]]+\]\([^)]+\)|https?:\/\/|@[A-Za-z0-9_]+|[(（][^)）]+[)）]/)
  return nil if !has_extra && normalize_signature(clean(h)) == normalize_signature(author_name.to_s)

  # 「名前 (書き添え)」で前段が name: と一致（かつ前段にリンク・@が無い）なら括弧の中身だけを取り出す
  if (m = h.match(/\A(.+?)\s*[(（]\s*(.+?)\s*[)）]\s*\z/))
    lead, inner = m[1].strip, m[2].strip
    if !lead.match?(/\[[^\]]+\]\([^)]+\)|https?:\/\/|@[A-Za-z0-9_]+/) &&
       normalize_signature(clean(lead)) == normalize_signature(author_name.to_s)
      return nil if inner.empty? || inner.match?(/\A(?:著|訳|翻訳|編集|編|訳・編集)\z/)
      return inner
    end
  end

  h
end

def clean(raw)
  # 括弧は名前の後ろの添え書き（「佐田 明弘 (@sada4)」）だけ外す。名前の途中の括弧（ヽ（´・肉・｀）ノ）は残す
  s = raw.gsub(/\[([^\]]*)\]\([^)]*\)/, '\\1').gsub(%r{https?://\S+}, "").gsub(/[(（][^)）]*[)）](?=[\s、,，]|\z)/, "")
  s = s.gsub(/(?<![A-Za-z0-9_])@[A-Za-z0-9_-]+/, "").gsub(/__|\*\*|[*`]/, "").sub(/\A.*?(?:和訳・編集|訳・編|編集・訳した人|翻訳|編訳|編集|訳)\s*[:：]\s*/, "")
  s = s.gsub(/[(（]\s*[)）]/, "")   # ID を外したあとに残る空の括弧（「湊（@id）」→「湊（）」）
  s.strip.sub(/(?:さん|氏)\z/, "").strip
end

def normalize_signature(name)
  name.downcase.gsub(/[\s　]/, "")
end

# 一人ぶんの authors: の項目
def entry_for(p, url, ids, role: nil)
  r = ids[p["slug"]] || {}
  e = { "name" => byline_in(p, url) }
  e["github"] = r.dig("github", "id") if r.dig("github", "sure") == "sure"
  e["x"] = r["x"].first if Array(r["x"]).any?
  e["role"] = role if role
  e
end

# 台帳（_data/authors.yml）にいる人の項目（巻頭言・編集後記・Hotlinks の編集部名義など、すでに post_author がある記事）
def entry_from_ledger(key, ledger, people, ids)
  info = ledger[key] || {}
  e = { "name" => (info["name"] || key).tr("　", " ") }
  # 台帳に無い・伏せてある GitHub / X は、名寄せの裏取り（判定を含む）から補う（ねこさんに教わった nishidayuya・MasaminNishi 等）
  p = people.find { |q| q["ledger"].include?(key) }
  r = (p && ids[p["slug"]]) || {}
  github = info["github"] || (r.dig("github", "id") if r.dig("github", "sure") == "sure")
  x = info["x"] || Array(r["x"]).first
  e["github"] = github if github
  e["x"] = x if x
  e
end

def yaml_value(v)
  s = v.to_s
  s.match?(/\A[^\s\-?:,\[\]{}#&*!|>'"%@`]/) && !s.match?(/: |\s#|\A(?:yes|no|true|false|null|~|on|off|\d[\d.]*)\z/i) ? s : s.to_json
end

def emit_people(field, list)
  return "" if list.empty?

  "#{field}:\n" + list.map do |e|
    lines = []
    %w[name github role].each { |k| lines << "#{k}: #{yaml_value(e[k])}" if e[k] }
    out = lines.each_with_index.map { |l, i| "#{i.zero? ? '  - ' : '    '}#{l}\n" }.join
    if e["profile"]
      out << "    profile: |\n" + e["profile"].lines.map { |l| l.strip.empty? ? "\n" : "      #{l.rstrip}\n" }.join
    end
    out
  end.join
end

# 目次の名乗り（Issue #114・2026-11-19 taea 判: 目次は「この号ではこう名乗る」と決めて書いた字なので、名乗りは目次を優先する）。
# 記事の slug → 目次に書かれた名前の並び。敬称（さん・氏）・リンク・ID の添え書きは外す。リンクと顔は名寄せから足す。
#   0065 号〜: articles_in_volume の authors（「nagachika さん, …」）
#   0002〜0064 号: 本文の目次の見出しの下の「書いた人：〜」の行 / 0001 号: 見出しの題の後ろに並べた名前
def toc_clean(raw)
  s = raw.gsub(/\[([^\]]*)\]\([^)]*\)/, '\\1').gsub(%r{https?://\S+}, "").gsub(/[(（][^)）]*[)）]/, "")
  s = s.gsub("\\_", "_").tr("　", " ").gsub(/\s+/, " ").strip.sub(/\A@/, "")
  s.sub(/\s*(?:さん|氏)\z/, "").strip
end

def toc_names_of(index_path)
  return {} unless index_path

  fm, body = split_fm(File.read(index_path))
  data = YAML.safe_load(fm, permitted_classes: [Date, Time]) || {}
  split = ->(t) { t.split(/\s*[、,，]\s*/).map { |n| toc_clean(n) }.reject(&:empty?) }
  out = {}
  if data["articles_in_volume"]
    data["articles_in_volume"].each do |e|
      next if e["id"].nil? || e["authors"].to_s.strip.empty?

      out[e["id"].split("/").last] = split.(e["authors"].to_s)
    end
    return out
  end
  cur = nil
  body.each_line(chomp: true) do |l|
    if l.start_with?("#") && (m = l.match(/\{%\s*post_url\s+articles\/\S+?\/\d{4}-\d{2}-\d{2}-(\S+?)\s*%\}\)(.*)\z/))
      cur = m[1]
      trail = m[2].strip   # 0001 号: 「[題](…) たむらけんいち」
      out[cur] = split.(trail) unless trail.empty? || trail.start_with?("(")
    elsif cur && (w = l.match(/\A\s*書いた人\s*[:：]\s*(.+)/))
      out[cur] = split.(w[1])
    elsif l.start_with?("#")
      # リンクの拾えない見出し（Wiki 時代の壊れたリンク等）でも、そこで前の記事は終わる。
      # 切らないと次の「書いた人：」が前の記事の名乗りにかぶる（0045 号: vagrant の記事が RubyConf の菅井さんに）
      cur = nil
    end
  end
  out
end

toc_names = toc_names_of(posts.find { |p| p.end_with?("-index.md") })

posts.each do |path|
  rel = path.sub("#{ROOT}/", "")
  text = File.read(path)
  fm, body = split_fm(text)
  data = YAML.safe_load(fm, permitted_classes: [Date, Time]) || {}
  next if Array(data["tags"].to_s.split).include?("index")
  next if data["authors"]   # もう移した記事

  slug = File.basename(path, ".md").sub(/\A\d{4}-\d{2}-\d{2}-/, "")
  url = "/articles/#{VOL.downcase}/#{slug}.html"
  rs = roles_by_url[url]
  pick = ->(role) { rs.select { |r, _, _| r == role }.map { |_, p, _| p }.uniq }

  existing = data["post_author"].to_s.split(/\s*,\s*/).reject(&:empty?)
  authors =
    if existing.any?
      existing.map { |k| entry_from_ledger(k, ledger, people, ids) }
    else
      people_, groups = pick.("author").partition { |p| p["confidence"] != "collective" }
      # 個人の書き手が分かる記事は個人だけ（顔の出る人を優先）。団体名義しか無い記事は名義を name だけで
      people_.any? ? people_.map { |p| entry_for(p, url, ids) } : groups.map { |p| { "name" => byline_in(p, url) } }
    end
  credits = pick.("interviewer").map { |p| entry_for(p, url, ids, role: "聞き手") } +
            pick.("editor").map { |p| entry_for(p, url, ids, role: "訳・編集") }
  guests = pick.("guest").map { |p| entry_for(p, url, ids) }
  next if authors.empty? && credits.empty? && guests.empty?

  # 著者節 → 一人ずつの profile（割り振れない節は本文に残す）
  moved = nil
  unless authors.empty? || existing.include?("rubima")
    keys = authors.map { |e| e["name"] }
    names_of = authors.to_h do |e|
      p = people.find { |q| q["articles"].any? { |a| a["url"] == url } && (q["variants"].map(&:first).include?(e["name"]) || (e["github"] && ids.dig(q["slug"], "github", "id") == e["github"])) }
      [e["name"], ((p ? p["variants"].map(&:first) : []) + [e["name"], e["github"], e["x"]].compact).uniq.select { |n| n.size >= 2 }]
    end
    moved = profiles_from(body, keys, names_of)
    # 紹介文に脚注の印（[^12]）があれば移さない。印だけ frontmatter へ行くと、本文の脚注の中身が参照を失って消える
    # （0050 号 nomitory: 脚注 12 が落ち、紹介文に「[^12]」が字のまま出た）。本文に残せば author_note.rb が切り出す
    if moved && moved[0].values.any? { |t| t.match?(/\[\^[^\]]+\](?!:)/) }
      report << "  ⚠ #{rel}: 著者節に脚注の印があるので本文に残した"
      moved = nil
    end
    if moved
      assigned, body, heads, kept, roles = moved
      authors.each do |e|
        key = e["name"]
        e["profile"] = assigned[key] if assigned[key]
        if (role = roles[key])
          e["role"] = role
          credits.reject! do |credit|
            credit["role"] == "訳・編集" &&
              (credit["name"] == key || (e["github"] && e["github"].casecmp?(credit["github"].to_s)))
          end
        end
        # 名乗りは記事中の署名を尊重: 著者節の小見出しに名前が書いてあればそれを使う（ID だけの頭は今の名乗りのまま）
        # 小見出し・箇条書きの頭が名前だけの短い行の時だけ。今の名乗りを縮めたり、空白の有無だけ違ったりする時は変えない
        signed = heads[key] && clean(heads[key])
        squash = ->(t) { t.gsub(/[\s　]/, "") }
        if signed && !signed.empty? && signed.size <= 20 && !signed.match?(/[、。,<>\t]|は$|は、/) &&
           (signed.match?(/[^\x00-\x7f]/) || signed.include?(" ") || signed.include?("/")) && !squash.(key).include?(squash.(signed))
          e["name"] = signed
        end
        # 見出し・先頭行にあった書き添え（X アカウント・リンク・所属・別名）を profile: の頭に 1 行で残す
        if e["profile"] && (ann = head_annotation(heads[key], e["name"]))
          unless e["profile"].include?(ann)
            e["profile"] = "#{ann}\n\n#{e["profile"]}"
          end
        end
      end
      renamed = authors.map { |e| e["name"] } - keys
      report << "  #{rel}: 著者節の署名で名乗りを変えた → #{renamed.join(', ')}" if renamed.any?
      report << "  #{rel}: 書き手でない塊を本文に残した → #{kept.join(', ')}" if kept.any?
    elsif body.each_line.any? { |line| line.match?(HEADING_RE) && line.match?(TRANSLATION_ROLE_RE) }
      report << "  ⚠ #{rel}: 訳・編集の役割を移せなかった。本文の署名を確認"
    end
  end

  # 本文に名乗りが無い記事だけ目次の名乗りで補う（本文の署名・著者節がある記事は目次の略称で上書きしない・2026-11-24 taea 判）
  has_body_byline = rs.any? { |r, _, src| r == "author" && src != "index_body" } || (moved && moved[2].any?)
  if !has_body_byline && (tn = toc_names[slug]) && tn.any? && !existing.include?("rubima")
    squash = ->(t) { t.to_s.gsub(/[\s　]/, "").downcase }
    aliases = lambda do |e|
      p = people.find { |q| q["articles"].any? { |a| a["url"] == url } && (q["variants"].map(&:first).include?(e["name"]) || (e["github"] && ids.dig(q["slug"], "github", "id") == e["github"])) }
      ((p ? p["variants"].map(&:first) : []) + [e["name"], e["github"], e["x"]]).compact.map { |n| squash.(clean(n.to_s).empty? ? n : clean(n)) }.reject(&:empty?)
    end
    al = authors.to_h { |e| [e.object_id, aliases.(e)] }
    free = authors.dup
    left = []
    before = authors.map { |e| e["name"] }
    tn.each do |n|
      e = free.find { |a| al[a.object_id].any? { |x| x == squash.(n) || (squash.(n).size >= 2 && (x.include?(squash.(n)) || squash.(n).include?(x))) } }
      if e then e["name"] = n; free.delete(e) else left << n end
    end
    left.zip(free).each { |n, e| e["name"] = n if e } if left.size == free.size
    changed = authors.map { |e| e["name"] } - before
    report << "  #{rel}: 目次の名乗りに揃えた → #{changed.join(', ')}" if changed.any?
  end

  # post_author は authors: に置き換える（Issue #101: 台帳をやめ、記事に全部持つ）
  fm = fm.lines.reject { |l| l.start_with?("post_author:") }.join
  extra = emit_people("authors", authors + credits) + emit_people("guests", guests)
  report << "#{rel}: authors=#{(authors + credits).map { |e| e['name'] + (e['role'] ? "(#{e['role']})" : '') }.join(',')}" +
            (guests.any? ? " guests=#{guests.map { |e| e['name'] }.join(',')}" : "") + (moved ? " profile=本文から移した" : "")
  File.write(path, "---\n#{fm}#{extra}---\n#{body}") unless DRY
end

# ---- 号の目次 → articles_in_volume ----
index_path = posts.find { |p| p.end_with?("-index.md") }
if index_path
  fm, body = split_fm(File.read(index_path))
  data = YAML.safe_load(fm, permitted_classes: [Date, Time]) || {}
  unless data["articles_in_volume"]
    lines = body.lines
    toc = lines.index { |l| l.strip == "## 目次" }
    # 0001〜0007 号は「## 目次」が無く、「## Rubyist Magazine NNNN 号」の見出しの下に目次が並ぶ（次号予告・おねがいも ### で並ぶ）。
    # 見出しと誌の紹介の一文・添え書きは残し、最初の ### の前に include を置く（0005 号〜。五束目まで 0008 号以降は「## 目次」）
    old_style = false
    unless toc
      toc = lines.index { |l| l.match?(/\A## Rubyist Magazine\s+\S+/) }
      old_style = !toc.nil?
    end
    if toc
      finish = if old_style
                 ((toc + 1)...lines.size).find { |j| lines[j].match?(/\A\#{2,3}\s+(?:次号予告|おねがい)/) || lines[j].match?(/\A## /) } || lines.size
               else
                 ((toc + 1)...lines.size).find { |j| lines[j].match?(/\A## /) } || lines.size
               end
      first_entry = old_style ? ((toc + 1)...finish).find { |j| lines[j].match?(/\A\#{3,4}\s/) } || finish : nil
      entries = []
      cur = nil
      lines[(toc + 1)...finish].each do |l|
        if (h = l.chomp.match(/\A\#{3,4}\s+(.*)\z/))
          head = h[1].sub(/\A!\[[^\]]*\]\([^)]*\)\s*/, "")
          cur = {}
          if (m = head.match(/\[(.*)\]\(\{\{base\}\}\{%\s*post_url\s+articles\/([^\/\s]+)\/\d{4}-\d{2}-\d{2}-(\S+)\s*%\}\)/))
            cur["id"] = "/articles/#{m[2]}/#{m[3]}"
            cur["title"] = m[1] unless m[1].include?("{%")
          elsif (m = head.match(/\[(.*)\]\((https?:[^)]+)\)/))
            cur["url"] = m[2]
            cur["title"] = m[1]
          else
            # 拾えない見出し（リンクの無い題・Wiki 時代の壊れたリンク）は黙って捨てずに知らせる。手で足すこと
            report << "  ⚠ 目次の見出しを拾えなかった: #{head.strip[0, 80]}"
            cur = nil
            next
          end
          entries << cur
        elsif cur && l.match?(/\A\s*(?:(?:書いた|訳した|翻訳した|編集した|和訳・編集した|編集・訳した|まとめた)人|取りまとめ)\s*[:：]/)
          # authors は持たない（団体名義も含めて記事の authors: から引く）。訳した人・編集した人・まとめた人の行も同じ
        elsif cur && !l.strip.empty?
          # 折り返した段落の行は、日本語どうしなら詰めてつなぐ（英数の境目だけ空白）
          prev = cur["comment"]
          cur["comment"] = if prev.nil? then l.strip
                           elsif prev.match?(/[\x21-\x7e]\z/) && l.strip.match?(/\A[\x21-\x7e]/) then "#{prev} #{l.strip}"
                           else "#{prev}#{l.strip}" end
        end
      end
      entries.each { |e| e["authors"] = "" if e["id"].to_s.include?("first_step_ruby") }
      aiv = "articles_in_volume:\n" + entries.map do |e|
        e.slice("id", "url", "title", "authors", "comment").each_with_index.map { |(k, v), i| "#{i.zero? ? '- ' : '  '}#{k}: #{yaml_scalar(v)}\n" }.join
      end.join
      new_body = (old_style ? lines[0...first_entry].join.rstrip + "\n" : lines[0..toc].join) + "\n{% include index_toc.md %}\n\n" + lines[finish..].join
      report << "#{index_path.sub("#{ROOT}/", '')}: 目次 #{entries.size} 本を articles_in_volume へ"
      File.write(index_path, "---\n#{fm}#{aiv}---\n#{new_body}") unless DRY
    end
  end
end

puts report
puts(DRY ? "（--dry-run: 何も書き換えていない）" : "書き換えた")
