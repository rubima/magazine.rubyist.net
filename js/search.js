// サイト内検索。search.html だけが読む。
// 明示的な号数（0042・42号・第42号）はその号の目次へ移り、素の数字は号への案内とキーワード検索を並べて出す。
// キーワードは空白区切りの AND。大文字小文字と全角半角は区別しない（NFKC + 小文字）。
// 並びは 題に当たり > 書いた人に当たり > 本文の当たりの数、同点は新しい順
(function () {
  var page = document.getElementById('search-page');
  if (!page) return;

  var base = page.getAttribute('data-base') || '.';
  var input = document.getElementById('search-q');
  var form = page.querySelector('.search-form');
  var statusEl = document.getElementById('search-status');
  var announceEl = document.getElementById('search-announce');
  var volBannerEl = document.getElementById('search-vol-banner');
  var list = document.getElementById('search-results');
  var moreBtn = document.getElementById('search-more');
  var volumesEl = document.getElementById('search-volumes');
  var headerForms = document.querySelectorAll('.site-search');
  var headerInputs = document.querySelectorAll('.site-search input[name="q"]');
  var baseTitle = document.title;

  var PAGE = 50;
  // _includes/icon_chevron.html の右向きと同じ形
  var CHEVRON = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M10 6 8.59 7.41 13.17 12l-4.58 4.59L10 18l6-6z"/></svg>';
  var CONCURRENCY = 4;
  // NFKC 前の生文字で判定する（① や ² が数字へ化けて誤リダイレクトするのを防ぐ）
  var RAW_NUM_RE = /^(第)?([0-9０-９]+)(号)?$/;

  var index = null;        // search.json の中身
  var indexPromise = null;
  var bodies = [];         // [記事の番号] → { raw: NFKC 済みの本文, low: その小文字 }
  var chunkPromises = {};
  var chunkState = [];     // 0: 未取得, 1: 読込中, 2: 取得済

  // 今の検索。検索し直したら丸ごと差し替え、古い検索の描画・取得は止める
  var cur = null;

  function norm(s) {
    s = s == null ? '' : String(s);
    return s.normalize ? s.normalize('NFKC') : s;
  }
  function low(s) { return norm(s).toLowerCase(); }
  function safeUrl(u) {
    if (typeof u !== 'string' || u.charAt(0) !== '/' || u.charAt(1) === '/') return '#';
    return base + u;
  }
  function announce(msg) {
    if (announceEl) announceEl.textContent = msg || '';
  }

  function uniqueTerms(q) {
    var seen = Object.create(null);
    return low(q).split(/\s+/).filter(function (t) {
      if (!t || seen[t]) return false;
      seen[t] = true;
      return true;
    });
  }

  function parseVolumeQuery(q) {
    var compact = String(q || '').replace(/[\s\u3000]+/g, '');
    var m = compact.match(RAW_NUM_RE);
    if (!m) return null;
    var digits = m[2].replace(/[０-９]/g, function (c) {
      return String.fromCharCode(c.charCodeAt(0) - 0xfee0);
    });
    var stripped = digits.replace(/^0+/, '');
    if (!stripped || stripped.length > 4) return null;
    var n = parseInt(stripped, 10);
    // 「号」付き、または 0 始まりの 4 桁は明示的な号数
    var explicit = Boolean(m[3]) || /^0\d{3}$/.test(digits);
    return { n: n, explicit: explicit };
  }

  function loadIndex() {
    if (!indexPromise) {
      indexPromise = fetch(safeUrl('/search.json')).then(function (r) {
        if (!r.ok) throw new Error(r.status);
        return r.json();
      }).then(function (d) {
        d.p.forEach(function (p) {
          p.tn = norm(p.t);
          p.an = norm(p.a);
          p.tl = p.tn.toLowerCase();
          p.al = low((p.a || '') + (p.ak ? ' ' + p.ak : ''));
        });
        index = d;
        return d;
      }).catch(function (err) {
        indexPromise = null;
        throw err;
      });
    }
    return indexPromise;
  }

    // 失敗時はキャッシュを消して次回リトライできるようにする
  function loadChunk(i) {
    if (chunkState[i] === 2) return Promise.resolve();
    if (!chunkPromises[i]) {
      chunkState[i] = 1;
      chunkPromises[i] = fetch(safeUrl(index.c[i])).then(function (r) {
        if (!r.ok) throw new Error(r.status);
        return r.json();
      }).then(function (arr) {
        var off = i * index.k;
        arr.forEach(function (b, j) {
          var raw = typeof b === 'string' ? b : '';
          bodies[off + j] = { raw: raw, low: raw.toLowerCase() };
        });
        chunkState[i] = 2;
      }).catch(function (err) {
        delete chunkPromises[i];
        chunkState[i] = 0;
        throw err;
      });
    }
    return chunkPromises[i];
  }

  function countOf(hay, term, cap) {
    var n = 0, at = hay.indexOf(term);
    while (at !== -1 && n < cap) { n++; at = hay.indexOf(term, at + term.length); }
    return n;
  }

  // どれか一語でもどこにも無ければ -1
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

  function rescore(state, from, to) {
    for (var i = from; i < to; i++) state.scores[i] = score(i, state.terms);
    var hits = [];
    for (var j = 0; j < state.scores.length; j++) {
      if (state.scores[j] >= 0) hits.push(j);
    }
    hits.sort(function (a, b) { return state.scores[b] - state.scores[a] || a - b; });
    state.hits = hits;
  }

  // 重複・包含するスパンはマージする
  function appendMarked(parent, text, terms) {
    if (!text) return;
    var lowText = text.toLowerCase();
    var spans = [];
    for (var k = 0; k < terms.length; k++) {
      var t = terms[k];
      var at = lowText.indexOf(t);
      while (at !== -1) {
        spans.push([at, at + t.length]);
        at = lowText.indexOf(t, at + t.length);
      }
    }
    if (!spans.length) {
      parent.appendChild(document.createTextNode(text));
      return;
    }
    spans.sort(function (a, b) { return a[0] - b[0] || b[1] - a[1]; });
    var merged = [];
    for (var i = 0; i < spans.length; i++) {
      var sp = spans[i];
      var last = merged[merged.length - 1];
      if (last && sp[0] <= last[1]) {
        if (sp[1] > last[1]) last[1] = sp[1];
      } else {
        merged.push([sp[0], sp[1]]);
      }
    }
    var pos = 0;
    for (var j = 0; j < merged.length; j++) {
      var m = merged[j];
      if (m[0] > pos) parent.appendChild(document.createTextNode(text.slice(pos, m[0])));
      var el = document.createElement('mark');
      el.textContent = text.slice(m[0], m[1]);
      parent.appendChild(el);
      pos = m[1];
    }
    if (pos < text.length) parent.appendChild(document.createTextNode(text.slice(pos)));
  }

  // 最初に当たった語の前後。UTF-16 サロゲートペアを途中で切らないよう境界を補正する
  function snippetParts(i, terms) {
    var body = bodies[i];
    if (!body) return null;
    var at = -1;
    for (var k = 0; k < terms.length; k++) {
      var x = body.low.indexOf(terms[k]);
      if (x !== -1 && (at === -1 || x < at)) at = x;
    }
    var from = Math.max(0, at === -1 ? 0 : at - 40);
    var to = Math.min(body.raw.length, from + 120);
    if (from > 0 && (body.raw.charCodeAt(from) & 0xfc00) === 0xdc00) from--;
    if (to < body.raw.length && (body.raw.charCodeAt(to - 1) & 0xfc00) === 0xd800) to++;
    return {
      prefix: from > 0 ? '…' : '',
      text: body.raw.slice(from, to),
      suffix: to < body.raw.length ? '…' : ''
    };
  }

  function buildItem(i, terms) {
    var p = index.p[i];
    var li = document.createElement('li');
    li.className = 'search-hit';

    var a = document.createElement('a');
    a.href = safeUrl(p.u);

    var titleEl = document.createElement('span');
    titleEl.className = 'search-hit-title';
    appendMarked(titleEl, p.tn, terms);
    a.appendChild(titleEl);

    var metaEl = document.createElement('span');
    metaEl.className = 'search-hit-meta';
    var hasMeta = false;
    function sep() {
      if (hasMeta) metaEl.appendChild(document.createTextNode(' · '));
      hasMeta = true;
    }
    if (p.v) {
      sep();
      metaEl.appendChild(document.createTextNode(p.v + ' 号'));
    } else if (p.vl) {
      sep();
      metaEl.appendChild(document.createTextNode(p.vl));
    }
    if (p.d) {
      sep();
      metaEl.appendChild(document.createTextNode(String(p.d).slice(0, 7).replace('-', '.')));
    }
    if (p.an) {
      sep();
      appendMarked(metaEl, p.an, terms);
    }
    if (hasMeta) a.appendChild(metaEl);

    var sn = snippetParts(i, terms);
    if (sn) {
      var snEl = document.createElement('span');
      snEl.className = 'search-hit-snippet';
      if (sn.prefix) snEl.appendChild(document.createTextNode(sn.prefix));
      appendMarked(snEl, sn.text, terms);
      if (sn.suffix) snEl.appendChild(document.createTextNode(sn.suffix));
      a.appendChild(snEl);
    }

    li.appendChild(a);
    return li;
  }

  function el(tag, cls, text) {
    var n = document.createElement(tag);
    n.className = cls;
    if (text) n.textContent = text;
    return n;
  }

  // _includes/volume_num.html と同じ組み（頭の 0 を薄く）
  function volNum(num) {
    var n = String(parseInt(num, 10));
    var digits = el('span', 'vol-num-digits');
    var zero = num.slice(0, num.length - n.length);
    if (zero) digits.appendChild(el('span', 'vol-num-zero', zero));
    digits.appendChild(document.createTextNode(n));
    var v = el('span', 'vol-num');
    v.appendChild(digits);
    v.appendChild(el('span', 'vol-num-go', '号'));
    var name = el('span', 'pop-name');
    name.appendChild(v);
    return name;
  }

  // 中身は本棚の号概要ポップ（js/renewal.js）と同じ札。並びだけ CSS で横に開く
  function showVolBanner(vol) {
    volBannerEl.textContent = '';
    if (!vol) {
      volBannerEl.hidden = true;
      return;
    }
    var a = el('a', 'search-vol-banner-link vol-chip');
    a.href = safeUrl(vol.u);
    a.setAttribute('aria-label', vol.n + ' 号の目次を開く' + (vol.d ? '（' + vol.d + '）' : ''));

    var photo = el('span', 'pop-photo' + (vol.ph ? '' : ' pop-tile'), vol.ph ? '' : vol.n);
    if (vol.ph) {
      var img = document.createElement('img');
      img.alt = '';
      img.src = safeUrl('/images/' + vol.ph);
      photo.appendChild(img);
    }
    a.appendChild(photo);

    var body = el('span', 'pop-body');
    body.appendChild(el('span', 'pop-mast-name', 'Rubyist Magazine'));
    body.appendChild(volNum(vol.n));
    if (vol.d) body.appendChild(el('span', 'pop-date', vol.d));
    a.appendChild(body);

    var side = el('span', 'search-vol-side');
    if (vol.i && vol.i.length) {
      side.appendChild(el('span', 'pop-articles', vol.i.concat(vol.r ? ['ほか…'] : []).join(' / ')));
    }
    // 札全体が一つのリンクなので、入れ子の a にせず飾りの span で「見る」を添える
    var more = el('span', 'section-more search-vol-more', vol.n + ' 号を見る');
    more.insertAdjacentHTML('beforeend', CHEVRON);
    side.appendChild(more);
    a.appendChild(side);

    volBannerEl.appendChild(a);
    volBannerEl.hidden = false;
  }

  function signatureOf(state) {
    var slice = state.hits.slice(0, state.shown);
    var parts = new Array(slice.length);
    for (var k = 0; k < slice.length; k++) {
      var idx = slice[k];
      parts[k] = idx + ':' + (bodies[idx] ? 1 : 0);
    }
    return parts.join(',');
  }

  function statusMessage(state) {
    var msg = state.hits.length ? state.hits.length + ' 件の記事が見つかりました' : '見つかりませんでした';
    if (state.done < state.total) {
      msg += '（本文を検索中… ' + state.done + ' / ' + state.total + '）';
    } else if (state.failed > 0) {
      msg += '（一部の本文を読み込めませんでした: ' + state.failed + ' / ' + state.total + ' 失敗）';
    }
    return msg;
  }

  function showStatus(state) {
    var msg = statusMessage(state);
    statusEl.textContent = msg;
    var remain = state.hits.length - state.shown;
    moreBtn.hidden = remain <= 0;
    if (remain > 0) moreBtn.textContent = 'さらに表示（残り ' + remain + ' 件）';
    if (state.done >= state.total && !state.announcedDone) {
      state.announcedDone = true;
      announce(msg);
    }
  }

  function render(state) {
    state.raf = 0;
    if (state !== cur) return;
    var sig = signatureOf(state);
    if (sig !== state.lastSig) {
      var frag = document.createDocumentFragment();
      var slice = state.hits.slice(0, state.shown);
      for (var k = 0; k < slice.length; k++) {
        frag.appendChild(buildItem(slice[k], state.terms));
      }
      list.textContent = '';
      list.appendChild(frag);
      state.lastSig = sig;
    }
    showStatus(state);
  }

  function scheduleRender(state) {
    if (state.raf) return;
    if (typeof requestAnimationFrame === 'function') {
      state.raf = requestAnimationFrame(function () { render(state); });
    } else {
      render(state);
    }
  }

  moreBtn.addEventListener('click', function () {
    if (!cur) return;
    var from = cur.shown;
    cur.shown += PAGE;
    var slice = cur.hits.slice(from, cur.shown);
    var frag = document.createDocumentFragment();
    for (var k = 0; k < slice.length; k++) {
      frag.appendChild(buildItem(slice[k], cur.terms));
    }
    list.appendChild(frag);
    cur.lastSig = signatureOf(cur);
    showStatus(cur);
  });

  function runChunkQueue(state, pending) {
    var cursor = 0;
    function settle(i, ok) {
      if (state !== cur) return;
      state.done++;
      if (ok) rescore(state, i * index.k, Math.min((i + 1) * index.k, index.p.length));
      else state.failed++;
      scheduleRender(state);
    }
    function worker() {
      if (state !== cur || cursor >= pending.length) return;
      var i = pending[cursor++];
      loadChunk(i).then(
        function () { settle(i, true); worker(); },
        function () { settle(i, false); worker(); }
      );
    }
    var n = Math.min(CONCURRENCY, pending.length);
    for (var w = 0; w < n; w++) worker();
  }

  function search(q) {
    if (cur && cur.raf && typeof cancelAnimationFrame === 'function') cancelAnimationFrame(cur.raf);
    cur = null;
    q = String(q || '').trim();
    input.value = q;
    Array.prototype.forEach.call(headerInputs, function (el) { el.value = q; });
    list.textContent = '';
    moreBtn.hidden = true;
    showVolBanner(null);
    volumesEl.hidden = !!q;
    document.title = q ? '「' + q + '」の検索結果 - ' + baseTitle : baseTitle;
    if (!q) {
      statusEl.textContent = '';
      announce('');
      return;
    }

    var terms = uniqueTerms(q);
    var state = cur = {
      terms: terms,
      scores: [],
      hits: [],
      shown: PAGE,
      done: 0,
      failed: 0,
      total: 0,
      lastSig: null,
      raf: 0,
      announcedDone: false
    };
    statusEl.textContent = '検索中…';
    if (!index) announce('検索中…');

    loadIndex().then(function () {
      if (state !== cur) return;
      var volQ = parseVolumeQuery(q);
      var vol = null;
      if (volQ) {
        vol = index.v.filter(function (v) { return parseInt(v.n, 10) === volQ.n; })[0] || null;
      }
      if (vol && volQ.explicit) {
        var target = safeUrl(vol.u);
        if (target !== '#') {
          statusEl.textContent = '';
          var link = document.createElement('a');
          link.href = target;
          link.textContent = vol.n + ' 号';
          statusEl.appendChild(link);
          statusEl.appendChild(document.createTextNode('へ移動します…'));
          announce(vol.n + ' 号へ移動します');
          location.replace(target);
          return;
        }
      }
      showVolBanner(vol);

      state.total = index.c.length;
      var pending = [];
      for (var i = 0; i < index.c.length; i++) {
        if (chunkState[i] === 2) state.done++;
        else pending.push(i);
      }
      rescore(state, 0, index.p.length);   // すでに届いている本文の分も含めて一通り
      render(state);
      if (pending.length) runChunkQueue(state, pending);
    }).catch(function () {
      if (state !== cur) return;
      var msg = '検索の索引を読み込めませんでした。時間をおいて試すか、下の号数の一覧から引いてください。';
      statusEl.textContent = msg;
      announce(msg);
      volumesEl.hidden = false;
    });
  }

  function submitQuery(q) {
    q = String(q || '').trim();
    var nextUrl = q ? '?q=' + encodeURIComponent(q) : location.pathname;
    var currentUrl = location.search ? location.search : location.pathname;
    if (nextUrl !== currentUrl) history.pushState(null, '', nextUrl);
    search(q);
  }

  function fromURL() {
    search(new URLSearchParams(location.search).get('q') || '');
  }

  form.addEventListener('submit', function (e) {
    e.preventDefault();
    submitQuery(input.value);
  });

  // search.html にいる間はヘッダの検索窓からもリロードせずに引き直す（メモリの索引を保つ）
  Array.prototype.forEach.call(headerForms, function (hf) {
    hf.addEventListener('submit', function (e) {
      e.preventDefault();
      var inp = hf.querySelector('input[name="q"]');
      var header = document.querySelector('.site-header');
      if (header && header.classList.contains('is-menu-open')) {
        header.classList.remove('is-menu-open');
        var toggle = header.querySelector('.nav-toggle');
        if (toggle) {
          toggle.setAttribute('aria-expanded', 'false');
          toggle.setAttribute('aria-label', 'メニューを開く');
        }
      }
      if (inp) inp.blur();
      submitQuery(inp ? inp.value : '');
    });
  });

  window.addEventListener('popstate', fromURL);
  fromURL();
})();
