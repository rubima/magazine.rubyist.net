#!/bin/zsh
# shot-compare.sh — before/after の _site を Chrome headless でスクショして画素比較する
#
# 「描画据え置き」工事（Tailwind utility 寄せ等、HTML が変わるリファクタ）の定番検収道具。
# ネットワーク遮断（--host-resolver-rules）+ scale 固定で決定論スクショにしてある。
# 初出: 2026-07-08 utility 寄せ工事の職人が発明、番頭が tools/ に収蔵。
#
# 使い方:
#   tools/shot-compare.sh <before の _site> <after の _site> [出力ディレクトリ]
# 例:
#   LANG=C bundle exec jekyll build && cp -r _site /tmp/before  # 着工前に退避
#   （施工…）
#   LANG=C bundle exec jekyll build
#   tools/shot-compare.sh /tmp/before _site /tmp/shots
#
# 判定: 全行 AE=0 なら画素一致。まれに画像デコード揺れで小さい AE が出る——
#        同じ before 同士で撮り直して同値なら揺れ、増えるなら本物の差分。
# 要: Google Chrome / ImageMagick（compare コマンド）

set -u
CHROME="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
BEFORE="${1:?usage: shot-compare.sh <before_site> <after_site> [out_dir]}"
AFTER="${2:?usage: shot-compare.sh <before_site> <after_site> [out_dir]}"
OUT="${3:-$(mktemp -d /tmp/shot-compare.XXXXXX)}"
BEFORE="${BEFORE:A}"; AFTER="${AFTER:A}"   # 絶対パス化（file:// 用）
mkdir -p "$OUT"
echo "📸 out: $OUT"

# ページ一覧: 代表7ページ（レイアウトの型を網羅）。工事に応じて足し引きしていい
pages=(
  "index.html"
  "articles/0065/index.html"
  "articles/0066/index.html"
  "articles/0065/0065-KaigiOnRails2024Report.html"
  "series/index.html"
  "series/regionalRubyKaigi/index.html"
  "backnumbers.html"
)

shot() { # $1=root $2=page $3=width $4=outfile
  "$CHROME" --headless=new --disable-gpu --hide-scrollbars \
    --force-device-scale-factor=1 \
    --host-resolver-rules="MAP * ~NOTFOUND" \
    --virtual-time-budget=8000 \
    --window-size=$3,12000 \
    --screenshot="$4" "file://$1/$2" >/dev/null 2>&1
}

cmp_page() { # $1=page $2=width
  local name=$(echo $1 | tr '/' '_')
  shot "$BEFORE" "$1" $2 "$OUT/before-$name-$2.png"
  shot "$AFTER"  "$1" $2 "$OUT/after-$name-$2.png"
  local ae=$(compare -metric AE "$OUT/before-$name-$2.png" "$OUT/after-$name-$2.png" "$OUT/diff-$name-$2.png" 2>&1)
  echo "$1 @${2}px : AE=$ae"
}

# 全ページ 1440px
for p in $pages; do cmp_page "$p" 1440; done

# 代表3枚はレスポンシブ幅（1000/375）も
for p in "index.html" "articles/0065/0065-KaigiOnRails2024Report.html" "articles/0066/index.html"; do
  for w in 1000 375; do cmp_page "$p" $w; done
done
