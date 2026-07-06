# CI などロケール未設定（LANG=C）の環境対策
#
# ロケールが無いと Ruby の default_external が US-ASCII になり、
# 日本語を含むファイル名やファイル内容が ASCII-8BIT として読まれて
# Jekyll::URL.unescape_path の String#encode で
# Encoding::UndefinedConversionError が出る（Cloudflare Workers Builds で実際に発生）。
# 手元でも `LANG=C bundle exec jekyll build` で再現する。
Encoding.default_external = Encoding::UTF_8
