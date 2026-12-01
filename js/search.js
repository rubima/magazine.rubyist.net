// サイト内検索（Issue #129 / #163）。search.html だけが読む。
// 1) ?q= が号数（42・0042・42号・全角も可）で、その号があれば号の目次へ移る（location.replace。戻るで元のページへ帰れる）
// 2) それ以外はキーワード検索。空白区切りはすべて含む（AND）。大文字小文字と全角半角は区別しない（NFKC + 小文字）
//    目録（search.json）で題・書いた人を先に引いて出し、本文の束（search/body-N.json）を並べて取り、届くたびに当たりを足す
//    並びは 題に当たり > 書いた人に当たり > 本文の当たりの数、同点は新しい順（目録の順）
// 3) 索引（目録と本文の束）は検索の初めに一度だけ取り、ページにいる間は使い回す（検索し直しても取り直さない）。
//    点を付けるのは束が届いた時にその束の記事だけ。結果は 50 件ずつ組み、「さらに表示」は手元の当たりの続きを後ろに足すだけ
//    （通信も点の付け直しもしない）。何百件当たっても、画面に組むのは見せた分だけ
// 4) ページの中で検索し直した時は history に積む（戻るで前の検索へ）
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
  var headerInputs = document.querySelectorAll('.site-search input[name="q"]');

  var PAGE = 50;
  var NUM_RE = /^(?:第)?0*(\d{1,4})号?$/;
  var index = null;        // search.json の中身
  var indexPromise = null;
  var bodies = [];         // [記事の番号] → { raw: NFKC 済みの本文, low: その小文字 }
  var chunkPromises = {};

  // 今の検索。検索し直したら丸ごと差し替え、古い検索の描画は捨てる
  var cur = null;          // { terms, scores: [記事の番号] → 点（-1 = 当たらない）, hits, shown, done, total }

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

  // 束 i を取る（一度だけ）。解けた時には bodies に入っている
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
  function score(i, terms) {
    var p = index.p[i];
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

  // from 番から to 番の手前までの記事に点を付け直し、当たりの並びを作り直す
  function rescore(state, from, to) {
    for (var i = from; i < to; i++) state.scores[i] = score(i, state.terms);
    var hits = [];
    state.scores.forEach(function (s, i) { if (s >= 0) hits.push(i); });
    hits.sort(function (a, b) { return state.scores[b] - state.scores[a] || a - b; });
    state.hits = hits;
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

  function item(i, terms) {
    var p = index.p[i];
    var meta = [];
    if (p.v) meta.push(esc(p.v) + ' 号');
    if (p.d) meta.push(esc(String(p.d).slice(0, 7).replace('-', '.')));
    if (p.a) meta.push(mark(norm(p.a), terms));
    var sn = snippet(i, terms);
    return '<li class="search-hit"><a href="' + esc(url(p.u)) + '">' +
      '<span class="search-hit-title">' + mark(norm(p.t), terms) + '</span>' +
      '<span class="search-hit-meta">' + meta.join(' · ') + '</span>' +
      (sn ? '<span class="search-hit-snippet">' + sn + '</span>' : '') +
      '</a></li>';
  }

  function showStatus(state) {
    var msg = state.hits.length ? state.hits.length + ' 件の記事が見つかりました' : '見つかりませんでした';
    if (state.done < state.total) msg += '（本文を検索中… ' + state.done + ' / ' + state.total + '）';
    statusEl.textContent = msg;
    moreBtn.hidden = state.hits.length <= state.shown;
  }

  // 並びが変わった時（束が届いた時）: 見せている分だけ組み直す
  function render(state) {
    list.innerHTML = state.hits.slice(0, state.shown).map(function (i) { return item(i, state.terms); }).join('');
    showStatus(state);
  }

  // 「さらに表示」: 手元の当たりの続きを後ろに足すだけ
  moreBtn.addEventListener('click', function () {
    if (!cur) return;
    var from = cur.shown;
    cur.shown += PAGE;
    list.insertAdjacentHTML('beforeend', cur.hits.slice(from, cur.shown).map(function (i) { return item(i, cur.terms); }).join(''));
    showStatus(cur);
  });

  function search(q) {
    cur = null;
    q = (q || '').trim();
    input.value = q;
    Array.prototype.forEach.call(headerInputs, function (el) { el.value = q; });
    list.innerHTML = '';
    moreBtn.hidden = true;
    volumesEl.hidden = !!q;
    if (!q) { statusEl.textContent = ''; return; }

    var state = cur = { terms: low(q).split(/\s+/).filter(Boolean), scores: [], hits: [], shown: PAGE, done: 0, total: 0 };
    statusEl.textContent = '検索中…';
    loadIndex().then(function () {
      if (state !== cur) return;
      var m = norm(q).replace(/\s+/g, '').match(NUM_RE);
      if (m) {
        var n = parseInt(m[1], 10);
        var vol = index.v.filter(function (v) { return parseInt(v.n, 10) === n; })[0];
        if (vol) {
          statusEl.innerHTML = '<a href="' + esc(url(vol.u)) + '">' + esc(vol.n) + ' 号</a>へ移動します…';
          location.replace(url(vol.u));
          return;
        }
      }
      state.total = index.c.length;
      rescore(state, 0, index.p.length);   // 届いている本文の分も含めて一通り
      render(state);
      index.c.forEach(function (_, i) {
        var settle = function (ok) {
          if (state !== cur) return;
          state.done++;
          if (ok) rescore(state, i * index.k, Math.min((i + 1) * index.k, index.p.length));
          render(state);
        };
        loadChunk(i).then(function () { settle(true); }, function () { settle(false); });
      });
    }).catch(function () {
      if (state !== cur) return;
      statusEl.textContent = '検索の索引を読み込めませんでした。時間をおいて試すか、下の号数の一覧から引いてください。';
      volumesEl.hidden = false;
    });
  }

  function fromURL() {
    search(new URLSearchParams(location.search).get('q') || '');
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
