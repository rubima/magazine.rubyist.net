# frozen_string_literal: true

# 記事の公開日を決める（Issue #47-6・2026-11-11）
#
# 0063 号（2023-05）から、記事は一本ずつ本家の master にマージした時点で公開されている。
# 公開日を created_on に人が書く運用だと、書き手は公開日を前もって知りようがなく、
# 編集者がマージ直前に書き換える手間も要る（書き手の組織のフォークには書き込めないこともある）。
# そこで 0067 号からは、記事が master に入った日を git から引いて公開日にする。書き手も編集者も何もしなくてよい。
#
#   0067 号以降の記事 … git のマージ日（HEAD の first-parent で、そのファイルが足されたコミットの日付。日本時間で切る）
#                        created_on が書いてあっても使わない（書き手の仮の日付に引きずられないため）
#   それより前の記事   … created_on（20 年ぶんの正本。git の日付は 2017-09 の Jekyll 移行で一括に入った日でしかない）
#   どちらも取れない   … ファイル名の日付（マージ前のプレビュー、履歴の浅い clone など）
#
# 記事（post.data）に足すもの:
#   published_on     … 公開日 "YYYY-MM-DD"。トップの新しい順・記事の「掲載」・地域 Ruby 会議の採番が全部これを見る
#   published_source … どこから取ったか（git / created_on / filename）。検分用
#
# ビルド環境の注意: git の履歴が要る。GitHub Actions は actions/checkout に fetch-depth: 0 を入れる。
# 履歴が浅い（shallow）と全記事が最後のコミットで足されたように見えるので、その時は git を使わずファイル名に倒す。
# staging（CF）のビルドでは _site/build-info.txt に履歴の有無を書き出す。

require "open3"
require "date"

module Rubima
  module PublishedOn
    GIT_SINCE_VOLUME = 67
    # 日付は日本時間で切る。git の %cs はコミッターのタイムゾーンのままで、GitHub のマージボタンは UTC で記録するため、
    # 日本時間 0〜9 時のマージが前日になってしまう（PR #84 で zunda さんの指摘）。時刻（%ct）を取って JST に直す
    JST = "+09:00"
    VOLUME_DIR_RE = %r{\Aarticles/(\d{4})/_posts/}

    class << self
      attr_reader :status

      def apply(site)
        dates = git_dates(site.source)
        site.posts.docs.each do |post|
          day, source = decide(post, dates)
          post.data["published_on"] = day
          post.data["published_source"] = source
        end
      end

      # created_on は 20 年ぶんの揺れがある（Date / "2013年2月24日" / "2013/02/24" / 無し）
      def parse_created_on(raw)
        return raw if raw.respond_to?(:strftime)

        ymd = raw.to_s.scan(/\d+/).first(3).map(&:to_i)
        ymd.size == 3 ? (Date.new(*ymd) rescue nil) : nil # 引数なしの Date.new は紀元前を返すので数を確かめる
      end

      private

      def decide(post, dates)
        vol = post.relative_path[VOLUME_DIR_RE, 1]
        if vol && vol.to_i >= GIT_SINCE_VOLUME
          day = dates && dates[post.relative_path]
          return [day, "git"] if day
        elsif (day = parse_created_on(post.data["created_on"]))
          return [day.strftime("%Y-%m-%d"), "created_on"]
        end
        [post.date.strftime("%Y-%m-%d"), "filename"]
      end

      # { "articles/0067/_posts/xxx.md" => "2026-12-01" }。git が使えなければ nil
      def git_dates(root)
        shallow, ok = git(root, "rev-parse", "--is-shallow-repository")
        unless ok
          @status = "git なし（ファイル名の日付に倒す）"
          return nil
        end
        if shallow.strip == "true"
          @status = "履歴が浅い（shallow）ので git を使わない。ファイル名の日付に倒す"
          Jekyll.logger.warn "PublishedOn:", @status
          return nil
        end

        out, ok = git(root, "log", "HEAD", "--first-parent", "--diff-filter=A", "--name-only",
                      "--format=@%ct", "--", "articles")
        return nil unless ok

        dates = {}
        day = nil
        # 新しい順に出るので、上書きしていけば一番古い（最初に足された）日が残る
        out.each_line do |line|
          line = line.strip
          next if line.empty?

          if line.start_with?("@")
            day = Time.at(line[1..].to_i).getlocal(JST).strftime("%Y-%m-%d")
          else
            dates[line] = day
          end
        end
        @status = "git の履歴あり（#{dates.size} ファイル）"
        dates
      end

      def git(root, *args)
        # 日本語のパスを "\346..." に化かさない。CI（LANG=C）でも UTF-8 として読む
        out, _err, st = Open3.capture3("git", "-C", root, "-c", "core.quotepath=false", *args)
        [out.force_encoding(Encoding::UTF_8), st.success?]
      rescue SystemCallError
        [nil, false]
      end
    end
  end
end

# 地域 Ruby 会議の採番（regional_ruby_kaigi_numbering.rb、post_read）より先に決める
Jekyll::Hooks.register :site, :post_read, priority: :high do |site|
  Rubima::PublishedOn.apply(site)
end

Jekyll::Hooks.register :site, :post_write do |site|
  next unless site.config["staging"]

  sources = site.posts.docs.group_by { |p| p.data["published_source"] }.transform_values(&:size)
  File.write(File.join(site.dest, "build-info.txt"), <<~TXT)
    published_on: #{Rubima::PublishedOn.status}
    sources: #{sources.sort.map { |k, v| "#{k}=#{v}" }.join(" ")}
  TXT
end
