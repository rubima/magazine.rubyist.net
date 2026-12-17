#!/usr/bin/env ruby
# frozen_string_literal: true

# 刊行(ship): 対象号の表紙（WIP 解除・発行日リネーム・articles_in_volume 生成）と
# 巻頭言・編集後記の雛形を用意する。再実行しても手書き済みの内容は壊さない。
#
#   ruby tools/ship.rb <号数> [発行日]
#   ruby tools/ship.rb 0066
#   ruby tools/ship.rb 0066 YYYY-MM-DD
#
# GitHub Actions（.github/workflows/ship.yml）からも呼ばれる。

require 'date'
require 'fileutils'
require 'open3'
require 'optparse'
require 'yaml'

module Rubima
  class Ship
    JST = '+09:00'
    GIT_SINCE_VOLUME = 67
    SUMMARY_LIMIT = 120
    SUMMARY_MIN_LEAD = 30

    FIRST_STEP_RUBY_ID = '/articles/first_step_ruby/FirstStepRuby'
    FIRST_STEP_RUBY_TITLE = 'First Step Ruby'
    FIRST_STEP_RUBY_COMMENT = 'Ruby をはじめるにあたって必要な情報をご紹介します。本稿は Rubyist Magazine 常設記事です。'

    RUBY_EVENT_CHECK_URL = 'https://cosen.se/ruby-no-kai/RubyEventCheck'
    RUBY_EVENT_CHECK_TITLE = 'RubyEventCheck'
    RUBY_EVENT_CHECK_COMMENT = 'Ruby 関連、または Rubyist が興味を持ちそうなイベントをご紹介します。本稿は [日本 Ruby の会 公式 Wiki](https://cosen.se/ruby-no-kai/) にて常時更新されている同名ページへのリンクとなります。'

    DEFAULT_ARTICLE_COMMENT = 'TODO: 一言書く'
    DEFAULT_EDITORS_NOTE_COMMENT = 'TODO: 編集後記の紹介文を書く'

    STANDARD_INDEX_KEYS = %w[layout title short_title tags wip articles_in_volume].freeze
    ENTRY_KEY_ORDER = %w[id url title authors comment].freeze

    Article = Struct.new(
      :path, :relative_path, :slug, :id, :file_date, :published_on,
      :meta, :body, :kind, keyword_init: true
    ) do
      def title
        meta['title'].to_s
      end

      def author_names
        Array(meta['authors']).filter_map do |entry|
          entry['name'].to_s.tr('　', ' ').strip if entry.is_a?(Hash)
        end.reject(&:empty?).join(', ')
      end
    end

    attr_reader :volume, :release_date, :root

    def initialize(volume, release_date = nil, root: File.expand_path('..', __dir__))
      @volume = validate_volume!(volume)
      @release_date = validate_date!(release_date)
      @root = File.expand_path(root)
      @posts_dir = File.join(@root, 'articles', @volume, '_posts')
      raise ArgumentError, "号のディレクトリが見つかりません: #{@posts_dir}" unless Dir.exist?(@posts_dir)
    end

    def run
      actions = []

      foreword_path = ensure_foreword(actions)
      editors_note_path = ensure_editors_note(actions)

      articles = load_articles
      foreword = articles.find { |a| a.kind == :foreword }
      editors_note = articles.find { |a| a.kind == :editors_note }
      normals = sort_normal_articles(articles.select { |a| a.kind == :article })

      existing_indexes = Dir.glob(File.join(@posts_dir, '*-index.md')).sort
      existing_index_path = existing_indexes.last
      existing_meta, existing_body =
        if existing_index_path
          parse_frontmatter(File.read(existing_index_path, encoding: 'UTF-8'))
        else
          [{}, nil]
        end

      entries = build_articles_in_volume(
        existing_meta['articles_in_volume'],
        foreword: foreword,
        normals: normals,
        editors_note: editors_note
      )

      titles_by_id = articles.to_h { |a| [a.id, a.title] }
      titles_by_id[FIRST_STEP_RUBY_ID] = FIRST_STEP_RUBY_TITLE

      index_body =
        if existing_index_path && existing_meta['wip'] != true && !existing_body.to_s.strip.empty?
          existing_body
        else
          default_index_body
        end

      new_index_path = File.join(@posts_dir, "#{@release_date}-index.md")
      index_content = render_index(existing_meta, entries, titles_by_id, index_body)

      existing_indexes.each do |old_path|
        next if old_path == new_index_path

        FileUtils.rm_f(old_path)
        actions << "削除: #{rel(old_path)}"
      end

      existed_same_path = File.exist?(new_index_path)
      previous_content = existed_same_path ? File.read(new_index_path, encoding: 'UTF-8') : nil
      if previous_content != index_content
        File.write(new_index_path, index_content)
        label = existed_same_path ? '更新' : '作成'
        actions << "#{label}: #{rel(new_index_path)}"
      else
        actions << "維持: #{rel(new_index_path)}"
      end

      {
        volume: @volume,
        release_date: @release_date,
        index_path: new_index_path,
        foreword_path: foreword_path,
        editors_note_path: editors_note_path,
        actions: actions,
      }
    end

    private

    def validate_volume!(vol)
      v = vol.to_s.strip
      raise ArgumentError, "号数は 4 桁の数字で指定してください（例: 0066）: #{vol.inspect}" unless v.match?(/\A\d{4}\z/)

      v
    end

    def validate_date!(date_str)
      raw = date_str.to_s.strip
      return Time.now.getlocal(JST).strftime('%Y-%m-%d') if raw.empty?

      unless raw.match?(/\A\d{4}-\d{2}-\d{2}\z/)
        raise ArgumentError, "発行日は YYYY-MM-DD の形式で指定してください: #{date_str.inspect}"
      end

      Date.iso8601(raw).strftime('%Y-%m-%d')
    rescue Date::Error
      raise ArgumentError, "存在しない発行日です: #{date_str.inspect}"
    end

    def release_month
      @release_date[0, 7]
    end

    def rel(path)
      path.delete_prefix("#{@root}/")
    end

    def ensure_foreword(actions)
      existing = find_special_post(:foreword)
      return sync_special_post_date(existing, actions, update_created_on: @volume.to_i < GIT_SINCE_VOLUME) if existing

      path = File.join(@posts_dir, "#{@release_date}-#{@volume}-ForeWord.md")
      # 0066 号までは script/checker.rb が created_on を求める（0067 号以降は git のマージ日を使うため不要）
      created_on_line = @volume.to_i < GIT_SINCE_VOLUME ? "created_on: #{@release_date}\n" : ''
      File.write(path, <<~MD)
        ---
        layout: post
        title: #{@volume} 号 巻頭言
        short_title: #{@volume} 号 巻頭言
        tags: "#{@volume} ForeWord"
        #{created_on_line}authors:
          - name: るびま編集長 高橋征義
            github: takahashim
        ---
        {% include base.html %}

        # TODO: 巻頭言のタイトル

        TODO: 巻頭言の本文を書く
      MD
      actions << "作成: #{rel(path)}"
      path
    end

    def ensure_editors_note(actions)
      existing = find_special_post(:editors_note)
      return sync_special_post_date(existing, actions, update_created_on: false) if existing

      path = File.join(@posts_dir, "#{@release_date}-#{@volume}-EditorsNote.md")
      File.write(path, <<~MD)
        ---
        layout: post
        title: #{@volume} 号 編集後記
        short_title: #{@volume} 号 編集後記
        tags: "#{@volume} EditorsNote"
        authors:
          - name: るびま編集部
            github: rubima
        ---
        {% include base.html %}

        Editor
        : Content
      MD
      actions << "作成: #{rel(path)}"
      path
    end

    # 発行日を変えて再実行した時、手書き本文を保ったまま巻頭言・編集後記の日付も表紙と揃える
    def sync_special_post_date(existing, actions, update_created_on:)
      basename = File.basename(existing)
      target_path =
        if basename.match?(/\A\d{4}-\d{2}-\d{2}-/)
          File.join(@posts_dir, basename.sub(/\A\d{4}-\d{2}-\d{2}-/, "#{@release_date}-"))
        else
          existing
        end

      raw = File.read(existing, encoding: 'UTF-8')
      updated = update_created_on ? rewrite_frontmatter_created_on(raw, @release_date) : raw

      if existing == target_path && updated == raw
        actions << "維持: #{rel(existing)}"
        return existing
      end

      File.write(target_path, updated)
      if existing != target_path
        FileUtils.rm_f(existing)
        actions << "移動: #{rel(existing)} -> #{rel(target_path)}"
      else
        actions << "更新: #{rel(target_path)}"
      end
      target_path
    end

    def rewrite_frontmatter_created_on(text, date)
      match = text.match(/\A(---\s*\r?\n)(.*?)(\r?\n---\s*(?:\r?\n|\z).*\z)/m)
      return text unless match

      frontmatter = match[2].sub(/^created_on:[ \t]*.*$/, "created_on: #{date}")
      "#{match[1]}#{frontmatter}#{match[3]}"
    end

    def find_special_post(kind)
      Dir.glob(File.join(@posts_dir, '*.md')).sort.find do |path|
        next if File.basename(path).end_with?('-index.md')

        meta, = parse_frontmatter(File.read(path, encoding: 'UTF-8'))
        classify_post(path, meta) == kind
      end
    end

    def load_articles
      git_dates = @volume.to_i >= GIT_SINCE_VOLUME ? load_git_dates : nil

      Dir.glob(File.join(@posts_dir, '*.md')).sort.filter_map do |path|
        next if File.basename(path).end_with?('-index.md')

        meta, body = parse_frontmatter(File.read(path, encoding: 'UTF-8'))
        basename = File.basename(path, '.md')
        file_date = basename[/\A(\d{4}-\d{2}-\d{2})-/, 1] || '0000-00-00'
        slug = basename.sub(/\A\d{4}-\d{2}-\d{2}-/, '')
        rel_path = rel(path)
        Article.new(
          path: path,
          relative_path: rel_path,
          slug: slug,
          id: "/articles/#{@volume}/#{slug}",
          file_date: file_date,
          published_on: published_on_for(rel_path, meta, file_date, git_dates),
          meta: meta,
          body: body,
          kind: classify_post(path, meta)
        )
      end
    end

    def classify_post(path, meta)
      tags = tags_of(meta)
      slug = File.basename(path, '.md').sub(/\A\d{4}-\d{2}-\d{2}-/, '')
      return :foreword if tags.include?('ForeWord') || slug.end_with?('ForeWord')
      return :editors_note if tags.include?('EditorsNote') || slug.end_with?('EditorsNote')

      :article
    end

    def tags_of(meta)
      raw = meta['tags']
      case raw
      when Array then raw.flat_map { |t| t.to_s.split }
      when String then raw.split
      else []
      end
    end

    # 初期値は公開日の新しい順。推したい記事は編集部が articles_in_volume の行を上へ動かす
    def sort_normal_articles(articles)
      articles.sort_by { |a| [a.published_on, a.file_date, a.relative_path] }.reverse
    end

    # _plugins/published_on.rb と同じ規則で公開日を引く
    def published_on_for(rel_path, meta, file_date, git_dates)
      if @volume.to_i >= GIT_SINCE_VOLUME
        return git_dates[rel_path] if git_dates && git_dates[rel_path]
      elsif (created = parse_created_on(meta['created_on']))
        return created.strftime('%Y-%m-%d')
      end
      file_date
    end

    def parse_created_on(raw)
      return raw if raw.respond_to?(:strftime)

      ymd = raw.to_s.scan(/\d+/).first(3).map(&:to_i)
      ymd.size == 3 ? (Date.new(*ymd) rescue nil) : nil
    end

    def load_git_dates
      shallow, ok = run_git('rev-parse', '--is-shallow-repository')
      return nil unless ok && shallow.strip != 'true'

      out, ok = run_git(
        'log', 'HEAD', '--first-parent', '--diff-filter=A', '--name-only',
        '--format=@%ct', '--', File.join('articles', @volume, '_posts')
      )
      return nil unless ok

      dates = {}
      day = nil
      out.each_line do |line|
        line = line.strip
        next if line.empty?

        if line.start_with?('@')
          day = Time.at(line[1..].to_i).getlocal(JST).strftime('%Y-%m-%d')
        else
          dates[line] = day
        end
      end
      dates
    end

    def run_git(*args)
      out, _err, st = Open3.capture3('git', '-C', @root, '-c', 'core.quotepath=false', *args)
      [out.force_encoding(Encoding::UTF_8), st.success?]
    rescue SystemCallError
      [nil, false]
    end

    def build_articles_in_volume(existing_raw, foreword:, normals:, editors_note:)
      existing = Array(existing_raw).select { |e| e.is_a?(Hash) }.map(&:dup)
      if existing.empty?
        entries = []
        entries << foreword_entry(foreword) if foreword
        entries << first_step_ruby_entry
        normals.each { |a| entries << article_entry(a) }
        entries << ruby_event_check_entry
        entries << editors_note_entry(editors_note) if editors_note
        return entries
      end

      existing_ids = existing.filter_map { |e| e['id'].to_s unless e['id'].nil? }

      if foreword && !existing_ids.include?(foreword.id)
        existing.unshift(foreword_entry(foreword))
        existing_ids << foreword.id
      end

      new_normals = normals.reject { |a| existing_ids.include?(a.id) }
      unless new_normals.empty?
        insert_at = existing.size
        insert_at -= 1 while insert_at.positive? && trailing_entry?(existing[insert_at - 1])
        existing.insert(insert_at, *new_normals.map { |a| article_entry(a) })
      end

      if editors_note && !existing_ids.include?(editors_note.id)
        existing << editors_note_entry(editors_note)
      end

      existing
    end

    # 再実行時に新しくマージされた通常記事を末尾枠（RubyEventCheck・編集後記）の直前に差し込むための判定
    def trailing_entry?(entry)
      id = entry['id'].to_s
      url = entry['url'].to_s
      title = entry['title'].to_s
      id.end_with?('EditorsNote') || url.include?('RubyEventCheck') || title == RUBY_EVENT_CHECK_TITLE
    end

    def foreword_entry(article)
      author = article.author_names
      comment = author.empty? ? "#{@volume} 号発行の挨拶です。" : "#{author}からの #{@volume} 号発行の挨拶です。"
      { 'id' => article.id, 'title' => '巻頭言', 'comment' => comment }
    end

    def first_step_ruby_entry
      { 'id' => FIRST_STEP_RUBY_ID, 'comment' => FIRST_STEP_RUBY_COMMENT }
    end

    def article_entry(article)
      { 'id' => article.id, 'comment' => initial_comment(article) }
    end

    def ruby_event_check_entry
      { 'url' => RUBY_EVENT_CHECK_URL, 'title' => RUBY_EVENT_CHECK_TITLE, 'comment' => RUBY_EVENT_CHECK_COMMENT }
    end

    def editors_note_entry(article)
      { 'id' => article.id, 'comment' => initial_comment(article, definitions: true, fallback: DEFAULT_EDITORS_NOTE_COMMENT) }
    end

    # _plugins/summary.rb 相当: 明示された summary: を優先し、無ければ本文冒頭の地の文を約 120 字に抜粋する
    def initial_comment(article, definitions: false, fallback: DEFAULT_ARTICLE_COMMENT)
      explicit = article.meta['summary'].to_s.strip
      return explicit unless explicit.empty?

      excerpt = clip_summary(extract_lead(article.body, definitions: definitions))
      excerpt.empty? ? fallback : excerpt
    end

    def extract_lead(content, definitions: false)
      paras = []
      cur = []
      fenced = false
      content.to_s.each_line do |line|
        if definitions && line.match?(/\A:[ \t]+/)
          paras << cur
          cur = []
          line = line.sub(/\A:[ \t]+/, '')
        end
        fence = line.match?(/\A\s*(```|~~~)/)
        fenced = !fenced if fence
        if fence || fenced || skip_summary_line?(line)
          paras << cur
          cur = []
        else
          cur << line
        end
      end
      paras << cur

      paras.each do |ls|
        para = ls.join.strip
        next if para.empty?
        next if para.start_with?('**') && para.end_with?('**')

        text = plain_text(para)
        return text if text.size >= SUMMARY_MIN_LEAD
      end
      nil
    end

    def skip_summary_line?(line)
      s = line.strip
      s.empty? ||
        s =~ /\A\#{1,6}\s/ ||
        s =~ /\A([-*+]|\d+\.)\s/ ||
        s =~ /\A[>|:]/ ||
        s =~ /\A(\{%|\{\{|\{:|!\[|<)/ ||
        s =~ /\A[^\s。、]{1,15}\s*[：:]/ ||
        s =~ /\A[-=*_]{3,}\z/
    end

    def plain_text(text)
      text.to_s
          .gsub(/!\[[^\]]*\]\([^)]*\)/, '')
          .gsub(/\[([^\]]*)\]\([^)]*\)/, '\1')
          .gsub(/\[\^[^\]]*\]/, '')
          .gsub(/\{%.*?%\}|\{\{.*?\}\}/m, '')
          .gsub(/<[^>]+>/, '')
          .gsub(/(\*\*|__|`)/, '')
          .gsub(/(.)[ \t]*\n\s*(.)/) do
            a = Regexp.last_match(1)
            b = Regexp.last_match(2)
            [a, b].any? { |c| c.match?(/\A[A-Za-z0-9]\z/) } ? "#{a} #{b}" : "#{a}#{b}"
          end
          .gsub(/[ \t　]+/, ' ')
          .strip
    end

    def clip_summary(text)
      text = text.to_s
      return text if text.size <= SUMMARY_LIMIT

      head = text[0, SUMMARY_LIMIT]
      cut = head.rindex('。')
      cut && cut >= SUMMARY_LIMIT / 2 ? head[0..cut] : "#{head}…"
    end

    def parse_frontmatter(text)
      match = text.match(/\A---\s*\r?\n(.*?)\r?\n---\s*(?:\r?\n|\z)(.*)\z/m)
      return [{}, text] unless match

      meta = YAML.safe_load(match[1], permitted_classes: [Date, Time]) || {}
      meta = {} unless meta.is_a?(Hash)
      [meta, match[2]]
    end

    def render_index(existing_meta, entries, titles_by_id, body)
      lines = ['---']
      lines << "layout: #{yaml_scalar(existing_meta['layout'] || 'post')}"
      lines << "title: #{yaml_scalar(existing_meta['title'] || "Rubyist Magazine #{@volume} 号")}"
      lines << "short_title: #{yaml_scalar("#{@volume}号(#{release_month})")}"
      lines << "tags: \"#{@volume} index\""

      existing_meta.each do |key, value|
        next if STANDARD_INDEX_KEYS.include?(key)

        lines << format_frontmatter_field(key, value)
      end

      lines << 'articles_in_volume:'
      entries.each do |entry|
        comment_title = entry_comment_title(entry, titles_by_id)
        lines << "# #{comment_title}" if comment_title && !comment_title.empty?

        ordered_keys = (ENTRY_KEY_ORDER & entry.keys) + (entry.keys - ENTRY_KEY_ORDER)
        ordered_keys.each_with_index do |key, idx|
          prefix = idx.zero? ? '- ' : '  '
          lines << "#{prefix}#{key}: #{yaml_scalar(entry[key])}"
        end
      end

      lines << '---'
      "#{lines.join("\n")}\n#{body}"
    end

    def entry_comment_title(entry, titles_by_id)
      title =
        if entry['id']
          titles_by_id[entry['id'].to_s] || entry['title']
        else
          entry['title']
        end
      title.to_s.gsub(/\s+/, ' ').strip
    end

    def format_frontmatter_field(key, value)
      case value
      when Array, Hash
        dumped = YAML.dump({ key => value }).sub(/\A---\s*\n/, '').chomp
        dumped
      else
        "#{key}: #{yaml_scalar(value)}"
      end
    end

    # 平文で安全に読める文字列はそのまま出し、コロンや先頭記号など YAML 構文に干渉する値だけ引用する
    def yaml_scalar(value)
      return '""' if value.nil?
      return value.to_s if value.is_a?(Integer) || value.is_a?(Float) || value == true || value == false
      return value.strftime('%Y-%m-%d') if value.respond_to?(:strftime)

      str = value.to_s
      return '""' if str.empty?
      return str.inspect if str.include?("\n") || str.include?("\r") || str.match?(/[\x00-\x08\x0b\x0c\x0e-\x1f]/)

      plain_unsafe =
        str.match?(/\A[-?:,\[\]{}#&*!|>'"%@`\s]/) ||
        str.match?(/\s\z/) ||
        str.include?(': ') ||
        str.end_with?(':') ||
        str.include?(' #') ||
        str.match?(/\A(?:true|false|yes|no|on|off|null|~)\z/i)

      if !plain_unsafe
        parsed = YAML.safe_load("k: #{str}", permitted_classes: [Date, Time])
        return str if parsed.is_a?(Hash) && parsed['k'] == str
      end

      str.inspect
    rescue Psych::Exception
      str.inspect
    end

    def default_index_body
      <<~MD
        {% include base.html %}

        『るびま』は、Ruby に関する技術記事はもちろんのこと、Rubyist へのインタビューやエッセイ、その他をお届けするウェブ雑誌です。

        ## 目次

        {% include index_toc.md %}

        ## 次号予告

        TODO: ここは書く

        ## おねがい

        記事へのご意見・ご感想・ご指摘や、「こんな記事が読みたい」、「あの人の記事が読みたい」、といったご希望などがありましたら、下記連絡先までお気軽にお寄せください。

        記事の投稿も随時受け付けております。

        * Ruby に関する技術記事・解説記事
        * Ruby 活用事例
        * Ruby がちょっとでも絡むエッセイ
        * Ruby に関するその他

        などを募集しております。何かネタがありましたらご連絡ください。
        また、編集に参加したいというお申し出も大歓迎です。

        連絡先：[るびま編集部](mailto:magazine@ruby-no-kai.org)、[るびまサポートリポジトリ](https://github.com/rubima/magazine.rubyist.net)
      MD
    end
  end
end

if $PROGRAM_NAME == __FILE__
  root = File.expand_path('..', __dir__)
  parser = OptionParser.new do |opts|
    opts.banner = '使い方: ruby tools/ship.rb <号数> [発行日(YYYY-MM-DD)]'
    opts.on('--root DIR', 'リポジトリのルートディレクトリ（既定: このスクリプトの親）') { |dir| root = dir }
    opts.on('-h', '--help', 'このヘルプを表示') do
      puts opts
      exit
    end
  end

  begin
    parser.parse!(ARGV)
    if ARGV.empty? || ARGV.size > 2
      warn parser.banner
      exit 1
    end

    result = Rubima::Ship.new(ARGV[0], ARGV[1], root: root).run
    puts "刊行準備: #{result[:volume]} 号（発行日: #{result[:release_date]}）"
    result[:actions].each { |a| puts "  #{a}" }
  rescue OptionParser::ParseError, ArgumentError => e
    warn "エラー: #{e.message}"
    exit 1
  end
end
