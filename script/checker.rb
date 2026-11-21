require 'yaml'
require 'date'

class Checker
  # 著者（authors: / 移行中は post_author）や created_on を求め始めた号
  NEW_HEADER_SINCE = 59
  # この号からは公開日を git のマージ日から引くので created_on を求めない（_plugins/published_on.rb）
  GIT_PUBLISHED_SINCE = 67

  # 号数なしのファイル名で公開済みの記事。名前を変えると URL が変わるので、この 3 本だけ見逃す
  LEGACY_FILENAMES = %w[
    articles/0064/_posts/2024-05-25-AddingSecurityToMicrocontrollerRubyJa.md
    articles/0064/_posts/2024-05-28-RubyKaigi2024Report.md
    articles/0066/_posts/2025-11-08-mrubyGirlsMatsue1stReport.md
  ].freeze

  AUTHORS_PATH = File.expand_path('../_data/authors.yml', __dir__)

  def self.authors
    @authors ||= YAML.safe_load(File.read(AUTHORS_PATH)) || {}
  end

  attr_reader :fname, :errors

  def initialize(fname)
    @fname = fname
    @errors = []
  end

  def check
    check_filename
    @header = read_header
    return unless @header

    check_tags
    check_new_header
  end

  private

  # ファイル名は YYYY-mm-dd-号数-記事名.md の形式を期待している。
  # 号外（articles/RubyKaigi2006/ など）は号数を持たないので、号数まで見るのは号のディレクトリの記事だけ（check_new_header）
  def check_filename
    if File.basename(fname) !~ /\A\d{4}-\d{2}-\d{2}-.+\.md\z/
      @errors << "#{fname}のファイル名が規則違反です。「YYYY-mm-dd-号数-記事名.md」の名前にしてください。"
    end
  end

  def read_header
    yaml = File.read(fname)[/\A---\s*\n(.*?)\n---\s*$/m, 1]
    unless yaml
      @errors << "#{fname}の先頭に「---」で囲んだヘッダがありません。"
      return nil
    end
    YAML.safe_load(yaml, permitted_classes: [Date]) || {}
  rescue Psych::Exception => e
    @errors << "#{fname}のヘッダが YAML として読めません（#{e.message}）。値に「: 」を含む時は \" で囲んでください。"
    nil
  end

  # articles/0067/_posts/... なら "0067"。号外のディレクトリは nil
  def volume
    fname[%r{articles/(\d{4})/_posts/}, 1]
  end

  def index_or_editors_note?
    File.basename(fname) =~ /(-index|EditorsNote)\.md\z/
  end

  # 号のディレクトリの記事は tags に号数が要る。
  # tags: 0067 と書くと YAML が 8 進数の数字として読み、Jekyll が tags を捨ててしまう
  def check_tags
    return unless volume

    tags = @header['tags']
    case tags
    when Integer, Float
      @errors << "#{fname}の「tags:」が数字として読まれています。tags: \"#{volume}\" のように \" で囲んでください。"
      return
    when String, Array
      words = Array(tags).flat_map { |t| t.to_s.split }
    else
      words = []
    end

    unless words.include?(volume)
      @errors << "#{fname}の「tags:」に号数「#{volume}」がありません。tags: \"#{volume} シリーズ名\" のように書いてください。"
    end
  end

  # 59 号以降の記事に著者（authors: / post_author）と created_on があるかを見る（目次と編集後記は除く。created_on は 0066 号まで）
  def check_new_header
    return unless volume && volume.to_i >= NEW_HEADER_SINCE
    return if index_or_editors_note?

    if !LEGACY_FILENAMES.include?(fname) && File.basename(fname) !~ /\A\d{4}-\d{2}-\d{2}-#{volume}-.+\.md\z/
      @errors << "#{fname}のファイル名に号数がありません。「YYYY-mm-dd-#{volume}-記事名.md」の名前にしてください。"
    end

    check_post_author
    check_created_on
  end

  # 著者は記事の「authors:」に書く（Issue #101）。post_author + 台帳は全号の流し込み（Issue #114）が済むまでの移行中の形
  def check_post_author
    authors = @header['authors']
    unless authors.nil?
      ok = authors.is_a?(Array) && !authors.empty? &&
           authors.all? { |a| a.is_a?(Hash) && !a['name'].to_s.strip.empty? }
      @errors << "#{fname}の「authors:」は「- name: 名前」の並びで書いてください（一人以上）。" unless ok
      return
    end

    raw = @header['post_author']
    if raw.nil? || raw.to_s.strip.empty?
      @errors << "#{fname}のヘッダに「authors:」が存在しません。「authors:\n  - name: 名前」の形で追加してください。"
      return
    end

    raw.to_s.split(/\s*[,、]\s*/).reject(&:empty?).each do |key|
      next if self.class.authors.key?(key)

      @errors << "#{fname}の「post_author:」の「#{key}」が _data/authors.yml にありません。台帳に行を足すか、台帳のキーに揃えてください。"
    end
  end

  def check_created_on
    return if volume.to_i >= GIT_PUBLISHED_SINCE

    raw = @header['created_on']
    if raw.nil?
      @errors << "#{fname}のヘッダに「created_on:」が存在しません。追加してください。"
      return
    end

    return if raw.is_a?(Date)

    @errors << "#{fname}の「created_on:」（#{raw}）は YYYY-MM-DD の形で書いてください（例: created_on: 2026-11-21）。"
  end
end

if $0 == __FILE__
  have_error = false

  Dir.glob("articles/**/_posts/*.md").sort.each do |fname|
    c = Checker.new(fname)
    c.check
    unless c.errors.empty?
      have_error = true

      c.errors.each do |error|
        puts error
      end
    end
  end

  if have_error
    exit(1)
  else
    exit(0)
  end
end
