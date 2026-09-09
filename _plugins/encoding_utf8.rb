# ロケール未設定（LANG=C 相当）の環境で日本語ファイル名を扱えるようにする
#
# 20年分の記事には日本語ファイル名が混ざっている。ロケールの無い CI では
# Ruby の default_external が US-ASCII になり、Dir が返すファイル名が
# ASCII-8BIT（バイト列）として扱われる。すると Jekyll の
#
#   Jekyll::URL.unescape_path → path.encode("utf-8")
#
# が Encoding::UndefinedConversionError で落ちる
# （Cloudflare Workers Builds で実際に発生。2026-09-09 再発）。
#
# ■ なぜ default_external だけでは足りないか
#   Ruby はファイルシステムのエンコーディングを最初にファイルを触った時点で
#   確定してキャッシュする。Jekyll は「_config.yml を読む → プラグインを読む」
#   の順で動くので、プラグインが動く頃にはもう手遅れになっている。
#   環境変数（LANG=C.UTF-8）で外から与えるのが本筋だが、それはビルド環境の
#   設定に依存する＝プロジェクトを作り直すと失われる。実際に失われた。
#   よってリポジトリ側でも二重に手当てしておく。
#
# ■ 手当ての中身
#   1. default_external を UTF-8 に（これから読むものへの予防）
#   2. unescape_path に入ってくるバイト列を UTF-8 とみなし直す（実際の傷口を塞ぐ）

Encoding.default_external = Encoding::UTF_8

module Jekyll
  class URL
    class << self
      alias_method :unescape_path_without_utf8_coercion, :unescape_path

      # ASCII-8BIT で渡ってきたパスを、中身が正しい UTF-8 なら
      # UTF-8 として読み直してから元の実装に渡す。
      # 中身が UTF-8 として不正な場合は握りつぶさず元の実装に流し、
      # 従来どおり例外を出させる（本物の壊れたファイル名を隠さないため）。
      def unescape_path(path)
        if path.is_a?(String) && path.encoding == Encoding::ASCII_8BIT
          coerced = path.dup.force_encoding(Encoding::UTF_8)
          path = coerced if coerced.valid_encoding?
        end
        unescape_path_without_utf8_coercion(path)
      end
    end
  end
end
