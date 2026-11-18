#!/bin/bash
# るびまくんを Illustrator に組んで .ai に保存する（Issue #27）。macOS + Adobe Illustrator が要る。
#   tools/rubimakun/build.sh <保存する .ai> [検分用 PNG の出力先ディレクトリ] [形の台本。tools/rubimakun の中の名前（既定 poses.js）]
# 形を直す時は poses.js を直して、これを流し直す（新しい書類として開き、同じ .ai へ上書き保存する）。
# 手で仕上げた .ai を上書きしないよう、保存先は毎回よく見ること。
# Illustrator を前に出してから流す（裏のままだと、保存の途中で Illustrator が待ちぼうけて固まることがある）。
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
ai="${1:?保存する .ai のパスを渡してくれ}"
png="${2:-}"
poses="${3:-poses.js}"
mkdir -p "$(dirname "$ai")"
ai="$(cd "$(dirname "$ai")" && pwd)/$(basename "$ai")"
if [ -n "$png" ]; then mkdir -p "$png"; png="$(cd "$png" && pwd)"; fi

# 起動の一行は ASCII だけにして、日本語を含む本体は Illustrator の側で UTF-8 として読ませる
boot="var RUBIMAKUN_CFG={dir:'$here',ai:'$ai',png:'$png',poses:'$poses'};var f=new File('$here/build.jsx');f.encoding='UTF-8';f.open('r');var s=f.read();f.close();eval(s);"
osascript -e 'tell application "Adobe Illustrator" to activate' \
  -e "tell application \"Adobe Illustrator\" to do javascript \"$boot\""
