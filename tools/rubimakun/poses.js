// るびまくんの形（Issue #27）。
// 形の正本はこの一枚。Illustrator（build.jsx）と node（preview.js）が同じものを読む。
// ExtendScript は ES3 相当なので、let / const / アロー関数 / map / forEach は使わない。
//
// 座標は「左上が原点・下が正」。一枚の台紙は SIZE × SIZE。
// 形は全部ベジェの path（node = アンカー a / 入りのハンドル i / 出のハンドル o）。
//
// 二筆目（ゆるい版）の芸風:
//   - からだは角を丸めた宝石。左右をわざと揃えず、辺も少しふくらませる（切り紙の感じ）
//   - 手足は細い線を、点を通るなめらかな一筆で。色面の上から無造作に描き出す
//   - 目は白目と黒目の同心円で、ここだけはまんまる（揺らさない）。口は無し
//   - 手・足の丸は少しいびつにする

var RUBIMAKUN = (function () {
  var SIZE = 400;
  var RED = '#ae1a2f';    // --color-ruby
  var INK = '#1f1e1b';    // --color-text（墨）
  var PAPER = '#faf9f5';  // --color-bg（生成り）
  var GUIDE = '#c9c4b6';  // 腰かける縁などの当たり線
  var SW = 5;             // 手足の線の太さ
  var K = 0.5523;         // 円をベジェで描く時のハンドルの比

  // ---- 部品を作る道具 ----
  function node(a, i, o) { return { a: a, i: i || null, o: o || null }; }
  function fillOf(color) { return { fill: color, stroke: null, sw: 0 }; }
  function lineOf(color, sw) { return { fill: null, stroke: color, sw: sw }; }

  function shape(name, nodes, closed, style) {
    return { name: name, nodes: nodes, closed: closed, fill: style.fill, stroke: style.stroke, sw: style.sw };
  }

  // 種つきの乱数（-0.5〜0.5）。手書きの揺れを、流すたびに同じ形で出す
  function rng(seed) {
    var s = seed;
    return function () { s = (s * 9301 + 49297) % 233280; return s / 233280 - 0.5; };
  }

  // 点を通るなめらかな一筆（Catmull-Rom をベジェに直す）。手足・波・勢いの線はこれ
  function through(pts) {
    var nodes = [], last = pts.length - 1;
    for (var n = 0; n <= last; n++) {
      var prev = pts[n > 0 ? n - 1 : n], next = pts[n < last ? n + 1 : n];
      // 6 で割るのが教科書どおり。少し小さい数で割って、曲がり角をゆったり丸く回す
      var tx = (next[0] - prev[0]) / 4.4, ty = (next[1] - prev[1]) / 4.4;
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

  // 楕円（アンカー 4 点）。rot は度。wobble を渡すとハンドルが少し揺れていびつになる
  function ellipse(name, cx, cy, rx, ry, rot, style, wobble) {
    var w = wobble || function () { return 0; };
    function k() { return K * (1 + w() * 0.5); }
    var raw = [
      node([0, -ry], [-rx * k(), -ry], [rx * k(), -ry]),
      node([rx, 0], [rx, -ry * k()], [rx, ry * k()]),
      node([0, ry], [rx * k(), ry], [-rx * k(), ry]),
      node([-rx, 0], [-rx, ry * k()], [-rx, -ry * k()])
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
  // からだ: 宝石の影絵。上が平ら、肩が張って、下へすぼまる。左右は揃えない
  var BODY = [[-48, -66], [52, -70], [99, -16], [4, 95], [-97, -10]];
  var BODY_R = [11, 14, 16, 17, 13];
  // 手足は色面の少し内側から描き出す
  var SHOULDER_L = [-80, -3], SHOULDER_R = [82, -8];
  var HIP_L = [-30, 44], HIP_R = [32, 42];

  function body() { return [rounded('からだ', BODY, BODY_R, 2, fillOf(RED))]; }

  // 目は白目と黒目の同心円。ここだけは揺らさず、まんまるに描く
  var EYE_X = 21, EYE_Y = -8, EYE_R = 16, PUPIL_R = 9;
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
  function arm(side, pts, w) {
    var label = side < 0 ? '左' : '右';
    var hand = pts[pts.length - 1];
    return [
      pen('うで（' + label + '）', join([side < 0 ? SHOULDER_L : SHOULDER_R], pts)),
      ellipse('手（' + label + '）', hand[0], hand[1], 4.6, 4.6, 0, fillOf(INK), w)
    ];
  }

  // あし: 付け根（省けば腰）から先の通り道と、足 [x, y, 傾き]
  function leg(side, from, pts, foot, w) {
    var label = side < 0 ? '左' : '右';
    return [
      pen('あし（' + label + '）', join([from || (side < 0 ? HIP_L : HIP_R)], pts)),
      ellipse('足（' + label + '）', foot[0], foot[1], 10, 5.8, foot[2] || 0, fillOf(INK), w)
    ];
  }

  // ---- 姿 ----
  function standing() {
    var w = rng(11);
    var kun = join(
      body(),
      leg(-1, null, [[-33, 90], [-30, 127]], [-37, 130, -8], w),
      leg(1, null, [[37, 88], [34, 125]], [42, 128, 6], w),
      arm(-1, [[-109, 16], [-117, 52]], w),
      arm(1, [[112, 10], [124, 46]], w),
      eyes()
    );
    return move(kun, { x: 198, y: 166, rot: -2 });
  }

  function waving() {
    var w = rng(23);
    var kun = join(
      body(),
      leg(-1, null, [[-36, 90], [-38, 127]], [-46, 130, -6], w),
      leg(1, null, [[40, 86], [42, 125]], [50, 128, 8], w),
      arm(-1, [[-108, 18], [-110, 54]], w),
      arm(1, [[118, -34], [131, -82]], w),
      eyes(),
      [
        pen('ふる手の動き（内）', [[110, -104], [103, -95], [102, -83]], 3.5),
        pen('ふる手の動き（外）', [[150, -102], [158, -92], [158, -78]], 3.5)
      ]
    );
    return move(kun, { x: 190, y: 174, rot: -6 });
  }

  function reading() {
    var w = rng(37);
    var paper = { fill: PAPER, stroke: INK, sw: 4 };
    var kun = join(
      [pen('腰かける縁（当たり線）', [[-170, 100], [170, 100]], 3, GUIDE)],
      body(),
      leg(-1, [-28, 92], [[-34, 122], [-29, 150]], [-37, 153, -6], w),
      leg(1, [30, 92], [[37, 117], [33, 143]], [41, 146, 8], w),
      eyes(4),
      [
        rounded('雑誌（左）', [[-73, 35], [-1, 22], [0, 96], [-70, 107]], [4, 2, 2, 5], 1.5, paper),
        rounded('雑誌（右）', [[-1, 22], [72, 31], [73, 105], [0, 96]], [2, 5, 4, 2], 1.5, paper),
        pen('雑誌の題字', [[15, 39], [47, 43]], 5, RED)
      ],
      arm(-1, [[-99, 36], [-73, 66]], w),
      arm(1, [[101, 32], [74, 64]], w)
    );
    return move(kun, { x: 200, y: 150 });
  }

  function walking() {
    var w = rng(41);
    var kun = join(
      body(),
      leg(-1, null, [[-38, 88], [-62, 113]], [-72, 108, 40], w),
      leg(1, null, [[58, 78], [70, 121]], [80, 124, -6], w),
      arm(-1, [[-110, -1], [-125, 36]], w),
      arm(1, [[108, 3], [128, -21]], w),
      eyes()
    );
    var lines = [
      pen('いきおい（上）', [[24, 152], [44, 150], [64, 151]], 3.5),
      pen('いきおい（中）', [[10, 177], [30, 176], [48, 178]], 3.5),
      pen('いきおい（下）', [[30, 203], [44, 202], [58, 203]], 3.5)
    ];
    return join(lines, move(kun, { x: 212, y: 165, rot: 7 }));
  }

  function skating() {
    var w = rng(53);
    var kun = join(
      [
        ellipse('スケボー（車輪・左）', -58, 158, 6.5, 6.5, 0, fillOf(INK), w),
        ellipse('スケボー（車輪・右）', 60, 158, 6.5, 6.5, 0, fillOf(INK), w),
        pen('スケボー（板）', [[-117, 128], [-99, 144], [-40, 148], [40, 147], [99, 144], [117, 129]], 5.5)
      ],
      body(),
      leg(-1, null, [[-62, 86], [-50, 136]], [-54, 139, -3], w),
      leg(1, null, [[64, 84], [52, 135]], [56, 138, 3], w),
      arm(-1, [[-108, -26], [-137, -19]], w),
      arm(1, [[114, 3], [139, -22]], w),
      eyes()
    );
    var lines = [
      pen('いきおい（上）', [[330, 262], [350, 260], [368, 262]], 3.5),
      pen('いきおい（下）', [[343, 286], [358, 285], [372, 287]], 3.5)
    ];
    return join(lines, move(kun, { x: 190, y: 150, rot: -5 }));
  }

  function surfing() {
    var w = rng(67);
    var crest = through([[0, 330], [58, 311], [128, 331], [202, 314], [270, 330], [336, 309], [400, 324]]);
    crest.push(node([400, 400]));
    crest.push(node([0, 400]));
    var kun = join(
      body(),
      leg(-1, null, [[-54, 84], [-74, 110]], [-83, 114, -40], w),
      leg(1, null, [[34, 90], [14, 124]], [5, 130, -55], w),
      arm(-1, [[-112, -18], [-126, -70]], w),
      arm(1, [[116, -12], [142, -45]], w),
      eyes()
    );
    return join(
      [
        ellipse('しぶき（大）', 128, 278, 8, 14, 42, fillOf(RED), w),
        ellipse('しぶき（中）', 160, 250, 6, 11, 38, fillOf(RED), w),
        ellipse('しぶき（小）', 100, 262, 5, 9, 46, fillOf(RED), w)
      ],
      move(kun, { x: 256, y: 150, rot: 16, s: 0.78 }),
      [shape('波（フッタの赤い面）', crest, true, fillOf(RED))]
    );
  }

  // ノート PC は背中（天板）をこちらに向ける。天板のしるしは小さなるびまくんの影絵
  function computing() {
    var w = rng(71);
    var paper = { fill: PAPER, stroke: INK, sw: 4 };
    var mark = move([rounded('ノートPC（しるし）', BODY, BODY_R, 2, fillOf(RED))], { x: 0, y: 63, s: 0.11 });
    var kun = join(
      [pen('腰かける縁（当たり線）', [[-170, 100], [170, 100]], 3, GUIDE)],
      body(),
      leg(-1, [-28, 92], [[-34, 122], [-29, 150]], [-37, 153, -6], w),
      leg(1, [30, 92], [[37, 117], [33, 143]], [41, 146, 8], w),
      eyes(2),
      arm(-1, [[-93, 44], [-54, 78]], w),
      arm(1, [[95, 40], [55, 76]], w),
      [rounded('ノートPC（天板）', [[-60, 30], [61, 28], [65, 97], [-64, 99]], [7, 7, 3, 3], 1, paper)],
      mark,
      [
        pen('ノートPC（本体）', [[-75, 101], [0, 100], [76, 99]], 5.5),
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
    var w = rng(83);
    var cup = move([
      rounded('湯のみ', [[-23, -23], [23, -23], [18, 23], [-18, 23]], [2, 2, 10, 10], 1, { fill: PAPER, stroke: INK, sw: 4 }),
      pen('湯のみの帯', [[-15, 7], [15, 7]], 4.5, RED)
    ], { x: 56, y: 34, rot: -8 });
    var kun = join(
      [pen('腰かける縁（当たり線）', [[-170, 100], [170, 100]], 3, GUIDE)],
      body(),
      leg(-1, [-14, 74], [[-22, 112], [-17, 146]], [-25, 149, -6], w),
      leg(1, [20, 72], [[27, 108], [23, 139]], [31, 142, 8], w),
      arm(-1, [[-108, 40], [-102, 92]], w),
      eyes(),
      [
        pen('湯気（内）', [[52, 2], [48, -12], [55, -24], [51, -38]], 3.5, PAPER),
        pen('湯気（外）', [[66, 0], [62, -11], [67, -21]], 3.5, PAPER)
      ],
      cup,
      arm(1, [[110, 14], [83, 36]], w)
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
