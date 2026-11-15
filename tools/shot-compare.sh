#!/bin/zsh
# shot-compare.sh — before/after の _site を Chrome headless でスクショして画素比較する
#
# 「描画据え置き」工事（class の付け替え等、HTML や CSS の書き方が変わるリファクタ）の定番検収道具。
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
# 環境変数（どれも省略可）:
#   SCHEMES="light dark"   撮る配色。headless は放っておくと OS のダークモードを拾うので必ず明示して撮る
#   PAGES="a.html b.html"  1440px で撮るページ（既定は下の代表ページ）
#   RESP_PAGES="a.html"    1000 / 375px でも撮るページ（既定は下の代表3枚。空文字なら撮らない）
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

# ページ一覧: 代表ページ（レイアウトの型を網羅）。工事に応じて PAGES で差し替えていい
pages=(${=PAGES-
  "index.html"
  "articles/0065/index.html"
  "articles/0066/index.html"
  "articles/0065/0065-KaigiOnRails2024Report.html"
  "series/index.html"
  "series/regionalRubyKaigi/index.html"
  "backnumbers.html"
})
resp_pages=(${=RESP_PAGES-
  "index.html"
  "articles/0065/0065-KaigiOnRails2024Report.html"
  "articles/0066/index.html"
})
schemes=(${=SCHEMES-light dark})

shot() { # $1=root $2=page $3=width $4=outfile $5=scheme
  local pcs=1; [[ $5 == dark ]] && pcs=0   # blink の PreferredColorScheme: 0=dark / 1=light
  local url="file://$1/$2" win=$3
  # headless の窓は 500px より狭くならない（--window-size=375 でも innerWidth は 500 のまま、
  # 撮れるのは 500px 画面の左 375px）。狭い幅はその幅の iframe に入れて撮る——iframe の中の
  # メディアクエリは iframe の幅で効く（2026-10-09 に判明。それまでの 375px 検分は 500px 相当だった）
  if (( $3 < 500 )); then
    local wrap="$OUT/.wrap-$3-${RANDOM}.html"
    print -r -- "<!doctype html><html><body style=\"margin:0\"><iframe src=\"$url\" style=\"border:0;display:block;width:$3px;height:12000px\"></iframe></body></html>" > "$wrap"
    url="file://$wrap"; win=500
  fi
  "$CHROME" --headless=new --disable-gpu --hide-scrollbars \
    --force-device-scale-factor=1 \
    --host-resolver-rules="MAP * ~NOTFOUND" \
    --blink-settings=preferredColorScheme=$pcs \
    --virtual-time-budget=8000 \
    --window-size=$win,12000 \
    --screenshot="$4" "$url" >/dev/null 2>&1
  (( $3 < 500 )) && magick "$4" -crop "$3x12000+0+0" +repage "$4"
}

cmp_page() { # $1=page $2=width $3=scheme
  local name=$(echo $1 | tr '/' '_')-$2-$3
  shot "$BEFORE" "$1" $2 "$OUT/before-$name.png" $3
  shot "$AFTER"  "$1" $2 "$OUT/after-$name.png" $3
  local ae=$(compare -metric AE "$OUT/before-$name.png" "$OUT/after-$name.png" "$OUT/diff-$name.png" 2>&1)
  echo "$1 @${2}px $3 : AE=$ae"
}

for s in $schemes; do
  # 全ページ 1440px
  for p in $pages; do cmp_page "$p" 1440 $s; done
  # 代表ページはレスポンシブ幅（1000/375）も
  for p in $resp_pages; do
    for w in 1000 375; do cmp_page "$p" $w $s; done
  done
done
