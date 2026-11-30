// サイト内検索（Issue #129 / #163）。search.html だけが読む。
// 1) ?q= が号数（42・0042・42号・全角も可）で、その号があれば号の目次へ移る（location.replace。戻るで元のページへ帰れる）
// 2) それ以外はキーワード検索。空白区切りはすべて含む（AND）。大文字小文字と全角半角は区別しない（NFKC + 小文字）
//    目録（search.json）で題・書いた人を先に引いて出し、本文の束（search/body-N.json）を並べて取り、届くたびに当たりを足す
//    並びは 題に当たり > 書いた人に当たり > 本文の当たりの数、同点は新しい順（目録の順）
// 3) ページの中で検索し直した時は history に積む（戻るで前の検索へ）
(function () {
  var page = document.getElementById('search-page');
  if (!page) return;

  var base = page.getAttribute('data-base') || '.';
  var input = document.getElementById('search-q');
  var form = page.querySelector('.search-form');
  var statusEl = document.getElementById('search-status');
  var list = document.getElementById('search-results');
  var moreBtn = document.getElementById('search-more');
  var volumesEl = document.getElementById('search-volumes');
  var headerInput = document.querySelector('.site-search input[name="q"]');

  var PAGE = 50;
  var NUM_RE = /^(?:第)?0*(\d{1,4})号?$/;
  var index = null;        // search.json の中身（Promise を解いたもの）
  var indexPromise = null;
  var bodies = [];         // [記事の番号] → { raw: NFKC 済みの本文, low: その小文字 }
  var chunkPromises = {};
  var run = 0;             // 検索し直したら古い検索の描画を捨てる
  var shown = PAGE;

  function norm(s) { return (s || '').normalize ? s.normalize('NFKC') : (s || ''); }
  function low(s) { return norm(s).toLowerCase(); }
  function esc(s) {
    return s.replace(/[&<>"]/g, function (c) { return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]; });
  }
  function url(u) { return base + u; }

  function loadIndex() {
    if (!indexPromise) {
      indexPromise = fetch(url('/search.json')).then(function (r) {
        if (!r.ok) throw new Error(r.status);
        return r.json();
      }).then(function (d) {
        d.p.forEach(function (p) { p.tl = low(p.t); p.al = low(p.a); });
        index = d;
        return d;
      });
    }
    return indexPromise;
  }

  function loadChunk(i) {
    if (!chunkPromises[i]) {
      chunkPromises[i] = fetch(url(index.c[i])).then(function (r) {
        if (!r.ok) throw new Error(r.status);
        return r.json();
      }).then(function (arr) {
        var off = i * index.k;
        arr.forEach(function (b, j) {
          var raw = norm(b);
          bodies[off + j] = { raw: raw, low: raw.toLowerCase() };
        });
      });
    }
    return chunkPromises[i];
  }

  function countOf(hay, term, cap) {
    var n = 0, at = hay.indexOf(term);
    while (at !== -1 && n < cap) { n++; at = hay.indexOf(term, at + term.length); }
    return n;
  }

  // 記事一本の点。どれか一語でも題・書いた人・本文（届いていれば）のどこにも無ければ -1
  function score(p, i, terms) {
    var body = bodies[i];
    var s = 0;
    for (var k = 0; k < terms.length; k++) {
      var t = terms[k];
      var inT = p.tl.indexOf(t) !== -1;
      var inA = p.al.indexOf(t) !== -1;
      var nB = body ? countOf(body.low, t, 30) : 0;
      if (!inT && !inA && !nB) return -1;
      s += (inT ? 1000 : 0) + (inA ? 300 : 0) + nB;
    }
    return s;
  }

  function mark(text, terms) {
    var lowText = text.toLowerCase();
    var spans = [];
    terms.forEach(function (t) {
      var at = lowText.indexOf(t);
      while (at !== -1) { spans.push([at, at + t.length]); at = lowText.indexOf(t, at + t.length); }
    });
    if (!spans.length) return esc(text);
    spans.sort(function (a, b) { return a[0] - b[0]; });
    var out = '', pos = 0;
    spans.forEach(function (sp) {
      if (sp[0] < pos) return;
      out += esc(text.slice(pos, sp[0])) + '<mark>' + esc(text.slice(sp[0], sp[1])) + '</mark>';
      pos = sp[1];
    });
    return out + esc(text.slice(pos));
  }

  // 本文の抜き書き: 最初に当たった語の前後。本文に当たりが無ければ書き出し
  function snippet(i, terms) {
    var body = bodies[i];
    if (!body) return '';
    var at = -1;
    terms.forEach(function (t) {
      var x = body.low.indexOf(t);
      if (x !== -1 && (at === -1 || x < at)) at = x;
    });
    var from = Math.max(0, at === -1 ? 0 : at - 40);
    var to = Math.min(body.raw.length, from + 120);
    var text = body.raw.slice(from, to);
    return (from > 0 ? '…' : '') + mark(text, terms) + (to < body.raw.length ? '…' : '');
  }

  function render(terms, done, total) {
    var hits = [];
    index.p.forEach(function (p, i) {
      var s = score(p, i, terms);
      if (s >= 0) hits.push({ p: p, i: i, s: s });
    });
    hits.sort(function (a, b) { return b.s - a.s || a.i - b.i; });

    var html = '';
    hits.slice(0, shown).forEach(function (h) {
      var p = h.p;
      var meta = [];
      if (p.v) meta.push(esc(p.v) + ' 号');
      if (p.d) meta.push(esc(String(p.d).slice(0, 7).replace('-', '.')));
      if (p.a) meta.push(mark(norm(p.a), terms));
      var sn = snippet(h.i, terms);
      html += '<li class="search-hit"><a href="' + esc(url(p.u)) + '">' +
        '<span class="search-hit-title">' + mark(norm(p.t), terms) + '</span>' +
        '<span class="search-hit-meta">' + meta.join(' · ') + '</span>' +
        (sn ? '<span class="search-hit-snippet">' + sn + '</span>' : '') +
        '</a></li>';
    });
    list.innerHTML = html;
    moreBtn.hidden = hits.length <= shown;

    var msg = hits.length ? hits.length + ' 件の記事が見つかりました' : '見つかりませんでした';
    if (done < total) msg += '（本文を検索中… ' + done + ' / ' + total + '）';
    statusEl.textContent = msg;
  }

  function search(q) {
    var my = ++run;
    shown = PAGE;
    q = (q || '').trim();
    input.value = q;
    if (headerInput) headerInput.value = q;
    list.innerHTML = '';
    moreBtn.hidden = true;
    volumesEl.hidden = !!q;
    if (!q) { statusEl.textContent = ''; return; }

    statusEl.textContent = '検索中…';
    loadIndex().then(function () {
      if (my !== run) return;
      var nq = norm(q).replace(/\s+/g, '');
      var m = nq.match(NUM_RE);
      if (m) {
        var n = parseInt(m[1], 10);
        var vol = index.v.filter(function (v) { return parseInt(v.n, 10) === n; })[0];
        if (vol) {
          statusEl.innerHTML = '<a href="' + esc(url(vol.u)) + '">' + esc(vol.n) + ' 号</a>へ移動します…';
          location.replace(url(vol.u));
          return;
        }
      }
      var terms = low(q).split(/\s+/).filter(Boolean);
      var total = index.c.length;
      var done = 0;
      var again = function () { if (my === run) render(terms, done, total); };
      moreBtn.onclick = function () { shown += PAGE; again(); };
      again();
      index.c.forEach(function (_, i) {
        loadChunk(i).then(function () { done++; again(); }, function () { done++; again(); });
      });
    }).catch(function () {
      if (my !== run) return;
      statusEl.textContent = '検索の索引を読み込めませんでした。時間をおいて試すか、下の号数の一覧から引いてください。';
      volumesEl.hidden = false;
    });
  }

  function fromURL() {
    var q = new URLSearchParams(location.search).get('q');
    search(q || '');
  }

  form.addEventListener('submit', function (e) {
    e.preventDefault();
    var q = input.value.trim();
    history.pushState(null, '', '?q=' + encodeURIComponent(q));
    search(q);
  });
  window.addEventListener('popstate', fromURL);
  fromURL();
})();
