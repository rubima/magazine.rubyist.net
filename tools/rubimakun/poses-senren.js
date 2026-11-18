// るびまくんの形・三筆目（洗練版。Issue #27）。
// 二筆目（poses.js = ゆるい版）を下敷きに、線と形を整えた別の正本。
// Illustrator（build.jsx）と node（preview.js）が同じものを読む。
// ExtendScript は ES3 相当なので、let / const / アロー関数 / map / forEach は使わない。
//
// 座標は「左上が原点・下が正」。一枚の台紙は SIZE × SIZE。
// 形は全部ベジェの path（node = アンカー a / 入りのハンドル i / 出のハンドル o）。
//
// 三筆目で変えたこと（二筆目の温かみは残して、品よく締める）:
//   - からだは宝石の比率に戻す: 平らな頂・張った肩・下へすっと絞る。左右の揺れは控えめに
//   - 手の先の黒丸は残す（照り・黒丸なしも試したが、taea の好みで照りなし・黒丸ありに）
//   - 足は豆（楕円）のまま、足首から爪先の側へずらして置く（向きで歩き・座りを語る）
//   - 脚はまっすぐ寄りの一曲がりに（二筆目の S 字のくねりをやめる）
//   - 線は 5 → 4.5px、目は少し大きく寄せる（白目 17・黒目 9.5、中心の間 46）
//   - 手足は少し短く、付け根を内へ。からだが主役に見える頭身へ

var RUBIMAKUN = (function () {
  var SIZE = 400;
  var RED = '#ae1a2f';    // --color-ruby
  var INK = '#1f1e1b';    // --color-text（墨）
  var PAPER = '#faf9f5';  // --color-bg（生成り）
  var GUIDE = '#c9c4b6';  // 腰かける縁などの当たり線
  var SW = 4.5;           // 手足の線の太さ
  var K = 0.5523;         // 円をベジェで描く時のハンドルの比

  // ---- 部品を作る道具 ----
  function node(a, i, o) { return { a: a, i: i || null, o: o || null }; }
  function fillOf(color) { return { fill: color, stroke: null, sw: 0 }; }
  function lineOf(color, sw) { return { fill: null, stroke: color, sw: sw }; }

  function shape(name, nodes, closed, style) {
    return { name: name, nodes: nodes, closed: closed, fill: style.fill, stroke: style.stroke, sw: style.sw };
  }

  // 点を通るなめらかな一筆（Catmull-Rom をベジェに直す）。手足・波・勢いの線はこれ
  function through(pts) {
    var nodes = [], last = pts.length - 1;
    for (var n = 0; n <= last; n++) {
      var prev = pts[n > 0 ? n - 1 : n], next = pts[n < last ? n + 1 : n];
      // 6 で割るのが教科書どおり。少し小さい数で割って、曲がり角をゆったり丸く回す
      var tx = (next[0] - prev[0]) / 4.6, ty = (next[1] - prev[1]) / 4.6;
      nodes.push(node(pts[n],
        n > 0 ? [pts[n][0] - tx, pts[n][1] - ty] : null,
        n < last ? [pts[n][0] + tx, pts[n][1] + ty] : null));
    }
    return nodes;
  }
  function pen(name, pts, sw, color) {
    return shape(name, through(pts), false, lineOf(color || INK, sw || SW));
  }

  // 角を丸めた多角形。pts は時計回り。radii は角ごとの丸み、bow は辺のふくらみ
  // 一つの角がアンカー 2 点になる（5 角形なら 10 点）
  function rounded(name, pts, radii, bow, style) {
    var n = pts.length, ins = [], outs = [], nodes = [], i;
    function toward(p, q, len) {
      var dx = q[0] - p[0], dy = q[1] - p[1], d = Math.sqrt(dx * dx + dy * dy);
      return [p[0] + dx / d * len, p[1] + dy / d * len];
    }
    // アンカー p から見て、ハンドル h の真向かいへ len だけ出た点
    function opposite(p, h, len) {
      var dx = p[0] - h[0], dy = p[1] - h[1], d = Math.sqrt(dx * dx + dy * dy);
      return [p[0] + dx / d * len, p[1] + dy / d * len];
    }
    for (i = 0; i < n; i++) {
      ins.push(toward(pts[i], pts[(i + n - 1) % n], radii[i]));
      outs.push(toward(pts[i], pts[(i + 1) % n], radii[i]));
    }
    // 辺 a → b の、a 側と b 側のハンドル（外へ bow だけふくらむ）
    function edge(a, b) {
      var dx = b[0] - a[0], dy = b[1] - a[1], d = Math.sqrt(dx * dx + dy * dy);
      var nx = dy / d * bow * 4 / 3, ny = -dx / d * bow * 4 / 3;
      return [[a[0] + dx / 3 + nx, a[1] + dy / 3 + ny], [b[0] - dx / 3 + nx, b[1] - dy / 3 + ny]];
    }
    for (i = 0; i < n; i++) {
      var before = edge(outs[(i + n - 1) % n], ins[i]);
      var after = edge(outs[i], ins[(i + 1) % n]);
      // 角の丸みのハンドルは、辺のハンドルの真向かいに出す（継ぎ目に折れを作らない）
      nodes.push(node(ins[i], before[1], opposite(ins[i], before[1], radii[i] * 0.6)));
      nodes.push(node(outs[i], opposite(outs[i], after[0], radii[i] * 0.6), after[0]));
    }
    return shape(name, nodes, true, style);
  }

  // 楕円（アンカー 4 点）。rot は度
  function ellipse(name, cx, cy, rx, ry, rot, style) {
    var raw = [
      node([0, -ry], [-rx * K, -ry], [rx * K, -ry]),
      node([rx, 0], [rx, -ry * K], [rx, ry * K]),
      node([0, ry], [rx * K, ry], [-rx * K, ry]),
      node([-rx, 0], [-rx, ry * K], [-rx, -ry * K])
    ];
    return move([shape(name, raw, true, style)], { x: cx, y: cy, rot: rot || 0, s: 1 })[0];
  }

  // 拡大 → 回転 → 移動。線の太さも一緒に拡大する
  function move(shapes, t) {
    var s = t.s === undefined ? 1 : t.s;
    var rad = (t.rot || 0) * Math.PI / 180;
    var cos = Math.cos(rad), sin = Math.sin(rad);
    function p(q) {
      if (!q) { return null; }
      var x = q[0] * s, y = q[1] * s;
      return [x * cos - y * sin + (t.x || 0), x * sin + y * cos + (t.y || 0)];
    }
    var out = [];
    for (var n = 0; n < shapes.length; n++) {
      var sh = shapes[n], nodes = [];
      for (var m = 0; m < sh.nodes.length; m++) {
        nodes.push(node(p(sh.nodes[m].a), p(sh.nodes[m].i), p(sh.nodes[m].o)));
      }
      out.push({ name: sh.name, nodes: nodes, closed: sh.closed, fill: sh.fill, stroke: sh.stroke, sw: sh.sw * s });
    }
    return out;
  }

  function join() {
    var out = [];
    for (var n = 0; n < arguments.length; n++) {
      for (var m = 0; m < arguments[n].length; m++) { out.push(arguments[n][m]); }
    }
    return out;
  }

  // ---- るびまくんの部品（からだの中心あたりが原点） ----
  // からだ: 宝石の影絵。平らな頂（テーブル）・張った肩（ガードル）・下へ絞る（パビリオン）。
  // 頂から肩までが全体の 1/3 ほど。左右の揺れは数 px にとどめる
  var BODY = [[-50, -64], [49, -66], [97, -19], [2, 94], [-96, -16]];
  var BODY_R = [10, 10, 15, 17, 15];
  // 手足は色面の少し内側から描き出す
  var SHOULDER_L = [-80, -6], SHOULDER_R = [80, -9];
  var HIP_L = [-24, 50], HIP_R = [27, 49];

  function body() { return [rounded('からだ', BODY, BODY_R, 1.5, fillOf(RED))]; }

  // 目は白目と黒目の同心円。ここだけは揺らさず、まんまるに描く
  var EYE_X = 23, EYE_Y = -12, EYE_R = 17, PUPIL_R = 9.5;
  function eyes(dy) {
    var y = EYE_Y + (dy || 0);
    return [
      ellipse('白目（左）', -EYE_X, y, EYE_R, EYE_R, 0, fillOf(PAPER)),
      ellipse('黒目（左）', -EYE_X, y, PUPIL_R, PUPIL_R, 0, fillOf(INK)),
      ellipse('白目（右）', EYE_X, y, EYE_R, EYE_R, 0, fillOf(PAPER)),
      ellipse('黒目（右）', EYE_X, y, PUPIL_R, PUPIL_R, 0, fillOf(INK))
    ];
  }

  // うで: 肩から先の通り道。手先に小さな丸
  function arm(side, pts) {
    var label = side < 0 ? '左' : '右';
    var hand = pts[pts.length - 1];
    return [
      pen('うで（' + label + '）', join([side < 0 ? SHOULDER_L : SHOULDER_R], pts)),
      ellipse('手（' + label + '）', hand[0], hand[1], 5, 5, 0, fillOf(INK))
    ];
  }

  // あし: 付け根（省けば腰）から足首までの通り道と、爪先の向き（度。0 = 右・90 = 下・180 = 左）。
  // 足は爪先の側へ少しずらした豆（楕円）。向きで立つ・歩く・座るを語る
  function leg(side, from, pts, toe) {
    var label = side < 0 ? '左' : '右';
    var ankle = pts[pts.length - 1];
    var r = toe * Math.PI / 180;
    return [
      pen('あし（' + label + '）', join([from || (side < 0 ? HIP_L : HIP_R)], pts)),
      ellipse('足（' + label + '）', ankle[0] + Math.cos(r) * 5, ankle[1] + Math.sin(r) * 5 + 2, 10.5, 6, toe, fillOf(INK))
    ];
  }

  // ---- 姿 ----
  function standing() {
    var kun = join(
      body(),
      leg(-1, null, [[-27, 88], [-29, 124]], 186),
      leg(1, null, [[30, 87], [32, 122]], -6),
      arm(-1, [[-100, 12], [-108, 44]]),
      arm(1, [[101, 8], [111, 40]]),
      eyes()
    );
    return move(kun, { x: 199, y: 168, rot: -2 });
  }

  function waving() {
    var kun = join(
      body(),
      leg(-1, null, [[-28, 88], [-32, 124]], 188),
      leg(1, null, [[32, 86], [36, 122]], -8),
      arm(-1, [[-99, 14], [-105, 46]]),
      arm(1, [[112, -32], [121, -76]]),
      eyes(),
      [
        pen('ふる手の動き（内）', [[103, -96], [97, -88], [96, -77]], 3.5),
        pen('ふる手の動き（外）', [[139, -95], [146, -86], [146, -73]], 3.5)
      ]
    );
    return move(kun, { x: 192, y: 176, rot: -6 });
  }

  function reading() {
    var paper = { fill: PAPER, stroke: INK, sw: 3.5 };
    var kun = join(
      [pen('腰かける縁（当たり線）', [[-170, 100], [170, 100]], 3, GUIDE)],
      body(),
      leg(-1, [-26, 92], [[-28, 120], [-29, 146]], 165),
      leg(1, [28, 92], [[30, 117], [31, 142]], 15),
      eyes(4),
      [
        rounded('雑誌（左）', [[-70, 36], [-1, 24], [0, 96], [-67, 106]], [4, 2, 2, 5], 1.5, paper),
        rounded('雑誌（右）', [[-1, 24], [69, 33], [70, 104], [0, 96]], [2, 5, 4, 2], 1.5, paper),
        pen('雑誌の題字', [[14, 41], [44, 45]], 4.5, RED),
        pen('雑誌の本文（一）', [[14, 58], [52, 62]], 2.5, GUIDE),
        pen('雑誌の本文（二）', [[14, 70], [48, 73]], 2.5, GUIDE)
      ],
      arm(-1, [[-93, 26], [-71, 60]]),
      arm(1, [[94, 22], [70, 58]])
    );
    return move(kun, { x: 200, y: 150 });
  }

  function walking() {
    var kun = join(
      body(),
      leg(-1, null, [[-36, 88], [-58, 112]], 22),
      leg(1, null, [[54, 80], [66, 118]], -8),
      arm(-1, [[-106, 0], [-120, 32]]),
      arm(1, [[104, 2], [122, -18]]),
      eyes()
    );
    var lines = [
      pen('いきおい（上）', [[26, 152], [44, 150], [62, 151]], 3.5),
      pen('いきおい（中）', [[12, 176], [30, 175], [47, 177]], 3.5),
      pen('いきおい（下）', [[30, 200], [43, 199], [56, 200]], 3.5)
    ];
    return join(lines, move(kun, { x: 212, y: 167, rot: 7 }));
  }

  function skating() {
    var kun = join(
      [
        ellipse('スケボー（車輪・左）', -58, 158, 6, 6, 0, fillOf(INK)),
        ellipse('スケボー（車輪・右）', 60, 158, 6, 6, 0, fillOf(INK)),
        pen('スケボー（板）', [[-117, 128], [-99, 144], [-40, 148], [40, 147], [99, 144], [117, 129]], 5)
      ],
      body(),
      leg(-1, null, [[-56, 86], [-50, 134]], 182),
      leg(1, null, [[60, 84], [54, 133]], -2),
      arm(-1, [[-104, -24], [-132, -18]]),
      arm(1, [[110, 3], [134, -20]]),
      eyes()
    );
    var lines = [
      pen('いきおい（上）', [[330, 262], [350, 260], [368, 262]], 3.5),
      pen('いきおい（下）', [[343, 286], [358, 285], [372, 287]], 3.5)
    ];
    return join(lines, move(kun, { x: 190, y: 150, rot: -5 }));
  }

  function surfing() {
    var crest = through([[0, 330], [58, 311], [128, 331], [202, 314], [270, 330], [336, 309], [400, 324]]);
    crest.push(node([400, 400]));
    crest.push(node([0, 400]));
    var kun = join(
      body(),
      leg(-1, null, [[-50, 84], [-70, 108]], 140),
      leg(1, null, [[32, 90], [14, 122]], 120),
      arm(-1, [[-108, -18], [-120, -66]]),
      arm(1, [[112, -12], [136, -42]]),
      eyes()
    );
    return join(
      [
        ellipse('しぶき（大）', 128, 278, 7, 13, 42, fillOf(RED)),
        ellipse('しぶき（中）', 160, 250, 5.5, 10, 38, fillOf(RED)),
        ellipse('しぶき（小）', 100, 262, 4.5, 8, 46, fillOf(RED))
      ],
      move(kun, { x: 256, y: 150, rot: 16, s: 0.78 }),
      [shape('波（フッタの赤い面）', crest, true, fillOf(RED))]
    );
  }

  // ノート PC は背中（天板）をこちらに向ける。天板のしるしは小さなるびまくんの影絵
  function computing() {
    var paper = { fill: PAPER, stroke: INK, sw: 3.5 };
    var mark = move([rounded('ノートPC（しるし）', BODY, BODY_R, 1.5, fillOf(RED))], { x: 0, y: 63, s: 0.11 });
    var kun = join(
      [pen('腰かける縁（当たり線）', [[-170, 100], [170, 100]], 3, GUIDE)],
      body(),
      leg(-1, [-26, 92], [[-28, 120], [-29, 146]], 165),
      leg(1, [28, 92], [[30, 117], [31, 142]], 15),
      eyes(2),
      arm(-1, [[-90, 36], [-54, 76]]),
      arm(1, [[92, 32], [55, 74]]),
      [rounded('ノートPC（天板）', [[-60, 30], [61, 28], [65, 97], [-64, 99]], [7, 7, 3, 3], 1, paper)],
      mark,
      [
        pen('ノートPC（本体）', [[-75, 101], [0, 100], [76, 99]], 5),
        pen('カタカタ（左・上）', [[-76, 79], [-88, 75]], 3.5),
        pen('カタカタ（左・下）', [[-78, 90], [-91, 90]], 3.5),
        pen('カタカタ（右・上）', [[77, 77], [89, 73]], 3.5),
        pen('カタカタ（右・下）', [[79, 88], [92, 88]], 3.5)
      ]
    );
    return move(kun, { x: 200, y: 150 });
  }

  // 湯のみを顔に寄せて一服。湯気は赤い面の上に生成りで立てる
  function sipping() {
    var cup = move([
      rounded('湯のみ', [[-22, -22], [22, -22], [17, 22], [-17, 22]], [2, 2, 9, 9], 1, { fill: PAPER, stroke: INK, sw: 3.5 }),
      pen('湯のみの帯', [[-14, 7], [14, 7]], 4, RED)
    ], { x: 58, y: 34, rot: -8 });
    var kun = join(
      [pen('腰かける縁（当たり線）', [[-170, 100], [170, 100]], 3, GUIDE)],
      body(),
      leg(-1, [-14, 76], [[-17, 110], [-18, 144]], 165),
      leg(1, [20, 74], [[23, 106], [24, 138]], 15),
      arm(-1, [[-104, 38], [-100, 86]]),
      eyes(),
      [
        pen('湯気（内）', [[54, 2], [50, -12], [57, -24], [53, -38]], 3.5, PAPER),
        pen('湯気（外）', [[68, 0], [64, -11], [69, -21]], 3.5, PAPER)
      ],
      cup,
      arm(1, [[106, 14], [84, 36]])
    );
    return move(kun, { x: 196, y: 150 });
  }

  var POSES = [
    { id: 'stand', name: '01 立つ', shapes: standing() },
    { id: 'wave', name: '02 手をふる', shapes: waving() },
    { id: 'read', name: '03 腰かけて読む', shapes: reading() },
    { id: 'walk', name: '04 歩く', shapes: walking() },
    { id: 'skate', name: '05 スケボー', shapes: skating() },
    { id: 'surf', name: '06 波から跳ぶ', shapes: surfing() },
    { id: 'pc', name: '07 パソコンをいじる', shapes: computing() },
    { id: 'tea', name: '08 お茶を飲む', shapes: sipping() }
  ];

  return { SIZE: SIZE, RED: RED, INK: INK, PAPER: PAPER, POSES: POSES };
})();

if (typeof module !== 'undefined') { module.exports = RUBIMAKUN; }
