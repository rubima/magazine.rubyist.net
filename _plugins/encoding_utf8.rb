# ロケール未設定（LANG=C）の CI で日本語ファイル名を扱えるようにする。消すと CF のビルドが落ちる。
#
# ロケールが無いと Dir が返すファイル名が ASCII-8BIT になり、Jekyll::URL.unescape_path の
# path.encode("utf-8") が Encoding::UndefinedConversionError で落ちる。
# default_external の設定だけでは足りない: Ruby はファイルシステムのエンコーディングを最初にファイルを
# 触った時点で確定するが、Jekyll は _config.yml を読んでからプラグインを読むので、ここに来た頃には手遅れ。
# macOS では再現しない（APFS が常に UTF-8 で返す）。

Encoding.default_external = Encoding::UTF_8

module Jekyll
  class URL
    class << self
      alias_method :unescape_path_without_utf8_coercion, :unescape_path

      # 中身が UTF-8 として不正なパスは読み直さず元の実装に流す（本物の壊れたファイル名を隠さない）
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
