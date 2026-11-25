// るびまくんを Illustrator に組む（Issue #27）。build.sh から呼ぶ（単体では動かさない）。
// 先に build.sh が RUBIMAKUN_CFG = { dir, ai, png, poses } を置いてくれる。
// 形の正本は poses.js。ここは「path にして台紙に置く」だけ。
// 一つの姿 = 一枚のアートボード = 一枚のレイヤー。path には部品の名前が付く。

(function () {
  var cfg = RUBIMAKUN_CFG;

  // 日本語を含む js を UTF-8 で読む（$.evalFile は文字コードを当て推量するので使わない）
  function readUtf8(p) {
    var f = new File(p);
    f.encoding = 'UTF-8';
    f.open('r');
    var src = f.read();
    f.close();
    return src;
  }
  eval(readUtf8(cfg.dir + '/' + (cfg.poses || 'poses.js')));
  var R = RUBIMAKUN;
  var poses = R.POSES;

  function rgb(hex) {
    var c = new RGBColor();
    c.red = parseInt(hex.substr(1, 2), 16);
    c.green = parseInt(hex.substr(3, 2), 16);
    c.blue = parseInt(hex.substr(5, 2), 16);
    return c;
  }

  // 同じ .ai がもう開いていたら、先に閉じる（開いたまま上書き保存すると書類が二重になる）。
  // ただし手で直した跡（未保存の変更）がある時は、消さないよう何もせずに止まる
  var target = new File(cfg.ai).fsName;
  for (var d = app.documents.length - 1; d >= 0; d--) {
    var open = app.documents[d], where = '';
    try { where = open.fullName.fsName; } catch (e) { where = ''; } // 一度も保存していない書類は場所を持たない
    if (where !== target) { continue; }
    if (!open.saved) { throw new Error('UNSAVED: ' + open.name + ' has unsaved changes. Save or close it by hand, then run again.'); }
    open.close(SaveOptions.DONOTSAVECHANGES);
  }

  var preset = new DocumentPreset();
  preset.title = 'rubimakun';
  preset.width = R.SIZE;
  preset.height = R.SIZE;
  preset.units = RulerUnits.Pixels;
  preset.colorMode = DocumentColorSpace.RGB;
  preset.numArtboards = poses.length;
  preset.artboardLayout = DocumentArtboardLayout.GridByRow;
  preset.artboardRowsOrCols = 4;
  preset.artboardSpacing = 40;
  var doc = app.documents.addDocument('Web', preset);

  // レイヤーは後から足したものが上に来る。パネルで 01 が一番上になるよう、後ろの姿から作る
  var first = true;
  for (var n = poses.length - 1; n >= 0; n--) {
    var pose = poses[n];
    var board = doc.artboards[n];
    board.name = pose.name;
    var rect = board.artboardRect; // [左, 上, 右, 下]。Illustrator は上が正
    var layer = first ? doc.layers[0] : doc.layers.add();
    first = false;
    layer.name = pose.name;

    for (var m = 0; m < pose.shapes.length; m++) {
      var sh = pose.shapes[m];
      var item = layer.pathItems.add(); // 足すたびに手前へ積まれる = poses.js の並び順（奥 → 手前）のまま
      item.name = sh.name;
      for (var k = 0; k < sh.nodes.length; k++) {
        var nd = sh.nodes[k];
        var a = [rect[0] + nd.a[0], rect[1] - nd.a[1]];
        var pp = item.pathPoints.add();
        pp.anchor = a;
        pp.leftDirection = nd.i ? [rect[0] + nd.i[0], rect[1] - nd.i[1]] : a;
        pp.rightDirection = nd.o ? [rect[0] + nd.o[0], rect[1] - nd.o[1]] : a;
        pp.pointType = (nd.i && nd.o) ? PointType.SMOOTH : PointType.CORNER;
      }
      item.closed = sh.closed;
      item.filled = !!sh.fill;
      if (sh.fill) { item.fillColor = rgb(sh.fill); }
      item.stroked = !!sh.stroke;
      if (sh.stroke) {
        item.strokeColor = rgb(sh.stroke);
        item.strokeWidth = sh.sw;
        item.strokeCap = StrokeCap.ROUNDENDCAP;
        item.strokeJoin = StrokeJoin.ROUNDENDJOIN;
      }
    }
  }

  // 保存や書き出しの途中で Illustrator が何か聞こうとすると、裏にいる間は「前に出してくれ」と
  // 待ちぼうけになって台本ごと固まる（2026-11-18 に踏んだ）。その間だけ問いかけを止める
  var asked = app.userInteractionLevel;
  app.userInteractionLevel = UserInteractionLevel.DONTDISPLAYALERTS;
  try {
    // 検分用に、アートボードごとの PNG も出す（Illustrator が実際に描いた姿）。
    // 書き出しは書類を「未保存」に戻すので、保存より先に済ませる
    if (cfg.png) {
      var png = new ExportOptionsPNG24();
      png.artBoardClipping = true;
      png.transparency = false;
      png.antiAliasing = true;
      for (var b = 0; b < poses.length; b++) {
        doc.artboards.setActiveArtboardIndex(b);
        doc.exportFile(new File(cfg.png + '/ai-' + poses[b].id + '.png'), ExportType.PNG24, png);
      }
    }
    doc.artboards.setActiveArtboardIndex(0);

    var save = new IllustratorSaveOptions();
    save.pdfCompatible = true;
    save.compressed = true;
    doc.saveAs(new File(cfg.ai), save);
  } finally {
    app.userInteractionLevel = asked;
  }

  return poses.length + ' boards, ' + doc.pathItems.length + ' paths, saved=' + doc.saved + ' -> ' + cfg.ai;
})();
