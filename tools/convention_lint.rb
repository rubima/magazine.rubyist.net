#!/usr/bin/env ruby
# 書き方の掟（AGENTS.md「コメントと文書の掟」）のうち、機械で見分けられるものを落とす。ビルドは要らない。
#
#   ruby tools/convention_lint.rb
#
# 違反が一件でもあれば終了コード 1。check_renewal.rb も同じ規則で落とす（ConventionLint.scan）

require "ripper"

module ConventionLint
  ROOT = File.expand_path("..", __dir__)

  # コメントに書かないもの。経緯はコミットと PR に残る
  BANNED = {
    "Issue / PR の番号" => /\b(?:Issue|PR|refs|closes|fixes)\s*#\d+|[（(]#\d+[）)]/i,
    "日付"             => /\b20\d\d[-\/]\d{1,2}[-\/]\d{1,2}\b(?!-\w)/,
    "誰の判断か"        => /taea\s*判|さん判|と合意/,
  }.freeze

  # 日付の書き方を説明しているコメントは違反にしない（記事のファイル名の日付は BANNED の側で外している）
  DATE_EXAMPLE = /例|created_on|date:|YYYY/

  CODE = %w[_plugins _layouts _includes css/renewal.css js/renewal.js js/search.js tools search.html].freeze

  module_function

  def scan(root = ROOT)
    comment_findings(root) + doc_findings(root)
  end

  def tracked(root, *paths)
    IO.popen(["git", "-C", root, "ls-files", "-z", "--", *paths], &:read).split("\0")
  end

  # [行番号, コメントの字] の並び
  def comments(path, text)
    case File.extname(path)
    when ".rb"
      Ripper.lex(text).select { |_, type, _| %i[on_comment on_embdoc].include?(type) }.map { |(line, _), _, tok| [line, tok] }
    when ".css"
      spans(text, %r{/\*.*?\*/}m)
    when ".js", ".mjs", ".jsx"
      spans(text, %r{/\*.*?\*/}m) + spans(text, %r{(?<![:"'`\\])//.*$})
    when ".sh"
      spans(text, /(?:^|\s)#.*$/)
    when ".html", ".md"
      spans(text, /\{%-?\s*comment\s*-?%\}.*?\{%-?\s*endcomment\s*-?%\}/m) + spans(text, /\{%-?\s*#.*?-?%\}/m) + spans(text, /<!--.*?-->/m)
    else
      []
    end
  end

  def spans(text, pattern)
    text.to_enum(:scan, pattern).flat_map do
      match = Regexp.last_match
      first = text[0...match.begin(0)].count("\n") + 1
      match[0].lines.each_with_index.map { |line, i| [first + i, line] }
    end
  end

  def comment_findings(root)
    tracked(root, *CODE).flat_map do |path|
      text = File.read(File.join(root, path), encoding: "UTF-8")
      next [] unless text.valid_encoding?

      comments(path, text).flat_map do |line, comment|
        BANNED.filter_map do |label, pattern|
          next unless comment.match?(pattern)
          next if label == "日付" && comment.match?(DATE_EXAMPLE)

          "#{path}:#{line}: コメントに#{label}（経緯はコミットと PR に書く）: #{comment.strip[0, 80]}"
        end
      end
    end
  end

  # 手引きが指すパス。<名前> や NNNN のような穴あきは見ない
  PATH_IN_DOC = %r{`((?:_layouts|_includes|_plugins|_data|css|js|tools|proto|doc|script|\.github)/[^`\s]*)`}

  def doc_findings(root)
    findings = []
    agents = File.join(root, "AGENTS.md")
    claude = File.join(root, "CLAUDE.md")
    findings << "AGENTS.md: 実体のファイルにする（symlink にしない）" unless File.file?(agents) && !File.symlink?(agents)
    unless File.file?(claude) && !File.symlink?(claude) && File.readlines(claude, chomp: true).all? { |l| l.empty? || l.start_with?("@") }
      findings << "CLAUDE.md: 読み込み（@ の行）だけにする。手引きは AGENTS.md に書く"
    end

    %w[AGENTS.md DESIGN.md].each do |doc|
      path = File.join(root, doc)
      next unless File.file?(path)

      File.readlines(path, encoding: "UTF-8").each_with_index do |line, i|
        line.scan(PATH_IN_DOC).flatten.each do |ref|
          next if ref.match?(/[<>]|NNNN|YYYY/)

          findings << "#{doc}:#{i + 1}: 指しているパスが無い: #{ref}" if Dir.glob(File.join(root, ref.chomp("/"))).empty?
        end
      end
    end
    findings
  end
end

if $PROGRAM_NAME == __FILE__
  findings = ConventionLint.scan
  abort findings.join("\n") unless findings.empty?
  puts "OK: 書き方の掟"
end
