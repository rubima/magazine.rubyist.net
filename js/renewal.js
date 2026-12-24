// るびま リニューアルの JS。記事の md は書き換えず、ここで本文の DOM を後始末する
document.addEventListener('DOMContentLoaded', function () {
  var body = document.getElementById('post-body');

  // 文字を伴う見出しの画像だけを話者アイコンにする。画像だけの見出しはスライドや画面写真なのでサイズを保つ
  if (body) {
    body.querySelectorAll('h2, h3, h4').forEach(function (h) {
      if (!h.textContent.trim()) return;
      h.querySelectorAll('img').forEach(function (img) { img.classList.add('heading-icon'); });
    });
  }

  // 写真だけの段落（書影を続けた {% isbn_image_right %} 等）は横に並べる（.img-row）。
  // CSS の :has() では地の文の有無を見分けられないので JS で印を付ける
  if (body) {
    var floated = function (n) {
      var img = n.nodeType === 1 && n.tagName === 'A' && n.children.length === 1 ? n.firstElementChild : n;
      return img && img.nodeType === 1 && img.tagName === 'IMG' && /\b(right|left)\b/.test(img.className);
    };
    // 空行で別々の段落に分かれた書影は、前の書影だけの段落へ寄せて一つにする
    var bare = function (p) {
      return p && p.tagName === 'P' && !p.textContent.trim() && p.children.length > 0 &&
        Array.prototype.every.call(p.children, floated);
    };
    Array.prototype.slice.call(body.querySelectorAll('p')).forEach(function (p) {
      var prev = p.previousElementSibling;
      if (!bare(p) || !bare(prev)) return;
      while (p.firstChild) prev.appendChild(p.firstChild);
      p.parentNode.removeChild(p);
    });
    Array.prototype.forEach.call(body.querySelectorAll('p'), function (p) {
      var kids = Array.prototype.slice.call(p.children);
      if (kids.length < 2 || p.textContent.trim()) return;
      var only = kids.every(function (k) { return k.tagName === 'IMG' || (k.tagName === 'A' && k.children.length === 1 && k.firstElementChild.tagName === 'IMG'); });
      // 書影は回り込みの印（img.right / img.left）か class 属性が空の img（{% isbn_image %}）。
      // md の写真（class 属性の無い img）だけの段落は .photo-row
      if (!only) return;
      p.classList.add('img-row');
      if (!p.querySelector('img.right, img.left, img[class=""]')) p.classList.add('photo-row');
    });
    // 文の混じる段落や対談の発言（dd）でも、書影が二つ以上続く所はその塊だけを span.img-row にくるむ
    Array.prototype.forEach.call(body.querySelectorAll('p:not(.img-row), dd'), function (p) {
      var run = [];
      var flush = function () {
        if (run.length >= 2) {
          var row = document.createElement('span');
          row.className = 'img-row';
          p.insertBefore(row, run[0]);
          run.forEach(function (n) { row.appendChild(n); });
        }
        run = [];
      };
      Array.prototype.slice.call(p.childNodes).forEach(function (n) {
        if (floated(n)) run.push(n);
        else if (!(n.nodeType === 3 && !n.textContent.trim())) flush();
      });
      flush();
    });
  }

  function removeTocElement(el) {
    if (!el.id) {
      el.remove();
      return;
    }
    var anchor = document.createElement('span');
    anchor.id = el.id;
    anchor.className = 'toc-anchor';
    el.replaceWith(anchor);
  }

  // md 自前の目次「- Table of content」は、次の行の {:toc} が字下げされていて kramdown に効かず、箇条書きの一行として出る（約 200 記事）。
  // その一行と直前の「目次」見出しを本文から外す
  if (body) {
    Array.prototype.forEach.call(body.querySelectorAll('ul'), function (ul) {
      if (ul.children.length !== 1 || !/^table of contents?$/i.test(ul.textContent.trim())) return;
      var prev = ul.previousElementSibling;
      if (prev && /^H[2-4]$/.test(prev.tagName) && prev.textContent.trim() === '目次') removeTocElement(prev);
      removeTocElement(ul);
    });
  }

  // md の目次が効いている記事（#markdown-toc）も、サイドバーの目次と二度出しになるので本文から外す。
  // そのぶんサイドバーの目次を md の目次と同じ深さ（h4 以下も）まで拾う
  var deepToc = false;
  if (body) {
    var mdToc = body.querySelector('#markdown-toc');
    if (mdToc) {
      deepToc = true;
      var mdTocHead = mdToc.previousElementSibling;
      if (mdTocHead && /^H[1-6]$/.test(mdTocHead.tagName) && /^(この(ページ|記事)の)?目次$/.test(mdTocHead.textContent.trim())) removeTocElement(mdTocHead);
      removeTocElement(mdToc);
    }
  }

  // 寄せられたコメント集（frontmatter に message_list: true）: 「コメント」「メッセージ」「〜より」の h2 の下の
  // 「### 名前」＋本文を、Hotlinks の対話と同じ dl に組み替える
  if (body && body.hasAttribute('data-message-list')) {
    var inMessages = false, msgList = null;
    Array.prototype.slice.call(body.children).forEach(function (el) {
      if (el.tagName === 'H2') { inMessages = /コメント|メッセージ|より/.test(el.textContent); msgList = null; return; }
      if (!inMessages || el.tagName !== 'H3' || !el.parentNode) return;
      var dt = document.createElement('dt');
      dt.innerHTML = el.innerHTML;
      if (el.id) dt.id = el.id;
      var dd = document.createElement('dd');
      var n = el.nextElementSibling;
      while (n && !/^(H2|H3|HR)$/.test(n.tagName) && !n.classList.contains('footnotes')) {
        var next = n.nextElementSibling;
        dd.appendChild(n);
        n = next;
      }
      if (!msgList || msgList.nextElementSibling !== el) {
        msgList = document.createElement('dl');
        msgList.className = 'message-list';
        el.before(msgList);
      }
      msgList.append(dt, dd);
      el.remove();
    });
  }

  // 原稿のフェンス直後・直前の空行は <pre> が 1 行ぶんの空白として見せてしまうので削る
  if (body) {
    Array.prototype.forEach.call(body.querySelectorAll('pre > code'), function (code) {
      var first = code.firstChild, last = code.lastChild;
      if (first && first.nodeType === 3) first.nodeValue = first.nodeValue.replace(/^(?:[ \t]*\n)+/, '');
      if (last && last.nodeType === 3) last.nodeValue = last.nodeValue.replace(/\n(?:[ \t]*\n)+$/, '\n');
    });
  }

  // インタビューの収録メモを色箱に。md では対話と同じ素の定義リストなので「最初の dt が『聞き手』」を目印にする
  if (body) {
    Array.prototype.forEach.call(body.querySelectorAll('dl'), function (dl) {
      var dt = dl.querySelector('dt');
      if (dt && dl.firstElementChild === dt && dt.textContent.trim().indexOf('聞き手') === 0) dl.classList.add('rec-note');
    });
  }

  var tocs = [document.getElementById('toc'), document.getElementById('side-toc'), document.getElementById('toc-bar-toc')].filter(Boolean);
  if (body && tocs.length) {
    var hs = body.querySelectorAll(deepToc ? 'h2, h3, h4, h5, h6' : 'h2, h3');
    if (hs.length >= 2) {
      hs.forEach(function (h, i) { if (!h.id) h.id = 'sec-' + i; });
      tocs.forEach(function (toc) {
        var ul = document.createElement('ul');
        hs.forEach(function (h) {
          var li = document.createElement('li');
          li.className = h.tagName.toLowerCase();
          var a = document.createElement('a');
          a.href = '#' + h.id;
          a.textContent = h.textContent;
          li.appendChild(a);
          ul.appendChild(li);
        });
        toc.appendChild(ul);
        toc.hidden = false;
      });
      var tocBox = document.getElementById('toc-box');
      if (tocBox) tocBox.hidden = false;
      var onCurrent = tocBox ? stickTocBar(tocBox, hs) : null;
      watchCurrent(hs, tocs, onCurrent);
    }
  }

  // 貼り付く目次: 狭幅の目次の枠（#toc-box）がウィンドウの上へ去ってから、本文の末尾がウィンドウの上へ去るまで出す。
  // サイドバーを畳まない幅では CSS が消すので、枠はウィンドウの下にも上にも出ず、ここは働かない。
  // 戻り値は watchCurrent が「いま」の見出しを配る口
  function stickTocBar(tocBox, hs) {
    var bar = document.getElementById('toc-bar');
    var head = bar && bar.querySelector('.toc-bar-head');
    var drawer = document.getElementById('toc-bar-drawer');
    var label = document.getElementById('toc-bar-current');
    if (!bar || !head || !drawer || !label || !('IntersectionObserver' in window)) return null;
    bar.hidden = false;
    var boxGone = false, bodyLeft = false;
    function setOpen(open) {
      bar.classList.toggle('is-open', open);
      head.setAttribute('aria-expanded', open ? 'true' : 'false');
      drawer.inert = !open;
      if (!open) return;
      var cur = drawer.querySelector('li.is-current');
      var nav = drawer.firstElementChild;
      if (cur && nav) nav.scrollTop = cur.offsetTop - nav.offsetTop - 40;
    }
    function sync() {
      var shown = boxGone && !bodyLeft;
      bar.classList.toggle('is-shown', shown);
      if (!shown) setOpen(false);
    }
    var io = new IntersectionObserver(function (entries) {
      entries.forEach(function (e) {
        var above = !e.isIntersecting && e.boundingClientRect.bottom <= 0;
        if (e.target === tocBox) boxGone = above; else bodyLeft = above;
      });
      sync();
    });
    io.observe(tocBox);
    io.observe(body);
    head.addEventListener('click', function () { setOpen(!bar.classList.contains('is-open')); });
    drawer.addEventListener('click', function (e) { if (e.target.closest('a')) setOpen(false); });
    document.addEventListener('click', function (e) { if (!bar.contains(e.target)) setOpen(false); });
    document.addEventListener('keydown', function (e) {
      if (e.key === 'Escape' && bar.classList.contains('is-open')) { setOpen(false); head.focus(); }
    });
    return function (idx) {
      label.textContent = idx >= 0 ? hs[idx].textContent.trim() : '';
    };
  }

  // 画面の上から 120px の線より上に頭が来た最後の見出しを「いま」とする。
  // サイドバーの目次が枠の中で転がる時は、いまの項目が枠の外に出ないよう枠だけ転がす（ウィンドウは動かさない）
  function watchCurrent(hs, tocs, onCurrent) {
    var LINE = 120;
    var items = tocs.map(function (toc) { return toc.querySelectorAll('li'); });
    var current = -1;
    var ticking = false;
    function update() {
      ticking = false;
      var idx = -1;
      for (var i = 0; i < hs.length; i++) {
        if (hs[i].getBoundingClientRect().top <= LINE) idx = i; else break;
      }
      if (idx === current) return;
      current = idx;
      if (onCurrent) onCurrent(idx);
      items.forEach(function (lis, t) {
        lis.forEach(function (li, i) { li.classList.toggle('is-current', i === idx); });
        var li = lis[idx];
        var box = tocs[t];
        if (li && box.scrollHeight > box.clientHeight) {
          var top = li.offsetTop - box.offsetTop;
          if (top < box.scrollTop) box.scrollTop = top - 20;
          else if (top + li.offsetHeight > box.scrollTop + box.clientHeight) box.scrollTop = top + li.offsetHeight - box.clientHeight + 20;
        }
      });
    }
    window.addEventListener('scroll', function () {
      if (!ticking) { ticking = true; requestAnimationFrame(update); }
    }, { passive: true });
    window.addEventListener('resize', update);
    update();
  }

  var bar = document.getElementById('share-bar');
  if (bar) {
    var lastY = window.scrollY;
    var ticking = false;
    window.addEventListener('scroll', function () {
      if (ticking) return;
      ticking = true;
      requestAnimationFrame(function () {
        var y = window.scrollY;
        var dy = y - lastY;
        if (Math.abs(dy) > 6) {           // 指のブレ程度では切り替えない
          bar.classList.toggle('is-hidden', dy > 0 && y > 120);   // ページ先頭付近では常に出す
          lastY = y;
        }
        ticking = false;
      });
    }, { passive: true });
  }
});

// データは Liquid が焼いた #shelf-data
(function () {
  var scroller = document.querySelector('.shelf-scroller');
  if (!scroller) return;
  var shelf = scroller.querySelector('.shelf');
  var prev = document.querySelector('.shelf-btn-prev');
  var next = document.querySelector('.shelf-btn-next');
  var imagesBase = scroller.getAttribute('data-images') || '';
  var issues = {};
  try { issues = JSON.parse(document.getElementById('shelf-data').textContent); } catch (e) {}

  function update() {
    var max = scroller.scrollWidth - scroller.clientWidth;
    var x = scroller.scrollLeft;
    scroller.classList.toggle('is-short', max <= 4);
    scroller.classList.toggle('is-scrolled', x > 4);
    scroller.classList.toggle('is-at-end', x >= max - 4);
    prev.disabled = x <= 4;
    next.disabled = x >= max - 4;
  }
  scroller.addEventListener('scroll', update, { passive: true });
  window.addEventListener('resize', update);
  update();

  function step() { return Math.max(scroller.clientWidth * 0.7, 300); }
  prev.addEventListener('click', function () { scroller.scrollBy({ left: -step(), behavior: 'smooth' }); });
  next.addEventListener('click', function () { scroller.scrollBy({ left: step(), behavior: 'smooth' }); });

  var pop = document.createElement('div');
  pop.className = 'shelf-pop vol-chip';
  pop.setAttribute('aria-hidden', 'true');
  // 中身は背ごとに body の方だけ作り直す。覗くるびまくんはチップに据え置き（作り直すと動きが頭から始まってちらつく）
  var popBody = el('div', 'shelf-pop-body');
  pop.appendChild(popBody);
  var kun = document.getElementById('shelf-kun');
  var kunSvg = null, kunBody = null;
  if (kun) {
    var peek = el('span', 'shelf-pop-peek');
    peek.appendChild(kun.content.cloneNode(true));
    pop.appendChild(peek);
    kunSvg = peek.querySelector('.rubimakun');
    kunBody = kunSvg.querySelector('.rk-body');
  }
  document.body.appendChild(pop);
  var hideTimer, peekTimer, poyoTimer, poyoFrame;

  // 輪郭はヘッダと同じ作り（rkBody・RK_DIRS は下のるびまくんの節）: 見ている向きの角をバネでゆるめ、膨らむほど角丸もゆるむ。
  // ぽよっのバネはヘッダのぷるぷるより柔らかく（固さ 200・減衰 8）、横に少し多めに膨らませる。目の移りは CSS の --look-x が受け持つ
  var KYORO = [[0.6, 0], [1.3, 1], [2.0, -1], [2.7, 0]];   // 見回し一巡の中の [秒, 向き]。一巡 6 秒
  function kunReset() {
    cancelAnimationFrame(poyoFrame);
    if (!kunSvg) return;
    kunSvg.style.removeProperty('scale');
    kunSvg.style.removeProperty('--look-x');
    kunBody.setAttribute('d', rkBody(RK_BASE));
  }
  function poyo() {
    if (!kunSvg || !window.requestAnimationFrame) return;
    if (window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches) return;
    var x = 0, v = 1.6, t = 0, last = 0, lookX = 0;
    var bias = [0, 0, 0, 0, 0], vel = [0, 0, 0, 0, 0];
    cancelAnimationFrame(poyoFrame);
    var step = function (now) {
      poyoFrame = requestAnimationFrame(step);
      var dt = last ? Math.min(now - last, 50) / 1000 : 0;
      last = now;
      t += dt;
      v += (-200 * x - 8 * v) * dt;
      x += v * dt;
      if (Math.abs(x) < 0.001 && Math.abs(v) < 0.02) x = v = 0;
      var c = t % 6, look = 0;
      KYORO.forEach(function (k) { if (c >= k[0]) look = k[1]; });
      if (t < 1) look = 0;   // ぽよっが収まるまでは正面
      if (look !== lookX) { lookX = look; kunSvg.style.setProperty('--look-x', look); }
      var r = RK_BASE.map(function (b, i) {
        var target = Math.max(0, lookX * RK_DIRS[i][0]) * RK_LOOSEN;
        vel[i] += (520 * (target - bias[i]) - 16 * vel[i]) * dt;
        bias[i] += vel[i] * dt;
        return Math.max(2, b + Math.max(-8, bias[i]) + x * 90);
      });
      if (x) kunSvg.style.scale = (1 + x).toFixed(4) + ' ' + (1 + x * 0.6).toFixed(4);
      else kunSvg.style.removeProperty('scale');
      kunBody.setAttribute('d', rkBody(r));
    };
    poyoFrame = requestAnimationFrame(step);
  }

  // チップが開いたままの間に一度だけ顔を出させる。閉じたら引っ込めて、次に開いた時はまた待つ
  function close() {
    pop.classList.remove('is-open', 'is-peek');
    clearTimeout(peekTimer);
    clearTimeout(poyoTimer);
    peekTimer = null;
    kunReset();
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

  function show(spine) {
    var d = issues[spine.getAttribute('data-key')];
    if (!d) return;
    clearTimeout(hideTimer);
    popBody.textContent = '';
    if (d.photo) {
      var photo = el('span', 'pop-photo');
      // 写真はポップを開いた瞬間に src を差す（棚ぜんぶの写真を先読みしない）
      var img = document.createElement('img');
      img.alt = '';
      img.src = imagesBase + d.photo;
      photo.appendChild(img);
      popBody.appendChild(photo);
    }
    var body = el('span', 'pop-body');
    body.appendChild(el('span', 'pop-mast-name', 'Rubyist Magazine'));
    body.appendChild(d.num ? volNum(d.num) : el('span', 'pop-name pop-name-special', d.name));
    body.appendChild(el('span', 'pop-date', d.date));
    if (d.items && d.items.length) {
      body.appendChild(el('span', 'pop-articles', d.items.concat(d.rest ? ['ほか…'] : []).join(' / ')));
    }
    popBody.appendChild(body);
    pop.classList.add('is-open');
    if (!peekTimer) peekTimer = setTimeout(function () {
      pop.classList.add('is-peek');
      poyoTimer = setTimeout(poyo, 420);   // 這い出し（CSS の 0.55s）がほぼ着いたところ
    }, 500);
    var r = spine.getBoundingClientRect();
    var w = pop.offsetWidth;
    var h = pop.offsetHeight;
    var left = Math.min(Math.max(r.left + r.width / 2 - w / 2, 16), window.innerWidth - w - 16);
    var top = r.top - h - 14;
    if (top < 8) top = r.bottom + 14;
    pop.style.left = left + 'px';
    pop.style.top = top + 'px';
    // 弾む起点は背表紙の真上（下に出た時は真下）。端に寄せて置いた時も背の方から湧いて見える
    pop.style.setProperty('--pop-origin', (r.left + r.width / 2 - left) + 'px ' + (top < r.top ? '100%' : '0'));
  }
  function hide() { hideTimer = setTimeout(close, 120); }

  ['mouseover', 'focusin'].forEach(function (ev) {
    shelf.addEventListener(ev, function (e) {
      var spine = e.target.closest('.spine');
      if (spine) show(spine);
    });
  });
  ['mouseout', 'focusout'].forEach(function (ev) {
    shelf.addEventListener(ev, function (e) { if (e.target.closest('.spine')) hide(); });
  });
  var pinned = false;   // 検分用の裏口でポップを開いたままにする時だけ true
  scroller.addEventListener('scroll', function () { if (!pinned) close(); }, { passive: true });

  // 検分用の裏口: ?scroll=800 で棚を送った状態に / ?pop=0053 でその号のポップを開いたまま
  var ms = location.search.match(/scroll=(\d+)/);
  if (ms) scroller.scrollLeft = +ms[1];
  var mp = location.search.match(/pop=([\w-]+)/);
  if (mp) {
    var target = shelf.querySelector('.spine[data-key="' + mp[1] + '"]');
    if (target) { pinned = true; show(target); clearTimeout(hideTimer); }
  }
})();

// ウィンドウの下にあるカードだけを伏せ（.is-reveal）、ウィンドウに入ったら .is-revealed で出す（動きは CSS）。
// 最初からウィンドウの中にあるものは伏せない。読み込んだ瞬間にちらつかせず、上の方は待たせずに読ませる。
(function () {
  if (!('IntersectionObserver' in window) || window.matchMedia('(prefers-reduced-motion: reduce)').matches) return;
  var items = document.querySelectorAll('.card, .bn-spread, .section-head, .shelf-head, .home-about');
  if (!items.length) return;
  var io = new IntersectionObserver(function (entries) {
    var n = 0;
    entries.forEach(function (e) {
      if (!e.isIntersecting) return;
      // 一度に入った並び（カードの一列など）は左から順に少しずつ遅らせる。長く待たせないよう 4 枚目で頭打ち
      e.target.style.setProperty('--rv-delay', Math.min(n++, 4) * 0.06 + 's');
      e.target.classList.add('is-revealed');
      io.unobserve(e.target);
    });
  }, { rootMargin: '0px 0px -6% 0px' });
  var fold = window.innerHeight;
  Array.prototype.forEach.call(items, function (el) {
    if (el.getBoundingClientRect().top < fold) return;
    el.classList.add('is-reveal');
    io.observe(el);
  });
})();

// 掛けるのは表示幅 240px 以上の画像だけ（本文の img は段落の中でも一枚ずつ塊で出る）。
// 本文の後始末（.heading-icon / .img-row の印付け）が済んでから選ぶので、先に登録された DOMContentLoaded の後に走らせる
document.addEventListener('DOMContentLoaded', function () {
  var body = document.getElementById('post-body');
  if (!body || !('IntersectionObserver' in window) || window.matchMedia('(prefers-reduced-motion: reduce)').matches) return;
  var MIN_W = 240;

  function eligible(img) {
    return !img.closest('table, h1, h2, h3, h4, h5, h6, .img-row') && !/\b(right|left)\b/.test(img.className);
  }
  // サイズは読み込むまで分からないので、伏せておいてウィンドウに入った時に決める。読めなかった画像は代わりの字を見せる
  function settle(img) {
    if (!img.complete) {
      img.addEventListener('load', function () { settle(img); }, { once: true });
      img.addEventListener('error', function () { settle(img); }, { once: true });
      return;
    }
    if (!img.naturalWidth || img.getBoundingClientRect().width < MIN_W) img.classList.remove('is-reveal-img');
    else img.classList.add('is-revealed');
  }

  var io = new IntersectionObserver(function (entries) {
    entries.forEach(function (e) {
      if (!e.isIntersecting) return;
      io.unobserve(e.target);
      settle(e.target);
    });
  }, { rootMargin: '0px 0px -6% 0px' });
  var fold = window.innerHeight;
  Array.prototype.forEach.call(body.querySelectorAll('img'), function (img) {
    if (!eligible(img) || img.getBoundingClientRect().top < fold) return;
    img.classList.add('is-reveal-img');
    io.observe(img);
  });
});

// 状態の正は <html data-theme>（'light' / 'dark'、無し = OS に合わせる）。
// 初回の当て込みは renewal_head.html のインラインスクリプト（描画前）
(function () {
  var KEY = 'rubima-theme';
  var root = document.documentElement;
  var radios = Array.prototype.slice.call(document.querySelectorAll('.theme-seg [role="radio"]'));
  if (!radios.length) return;
  var ORDER = ['light', 'system', 'dark'];
  var pill = springPill(radios[0].parentNode, radios);

  function current() {
    var t = root.getAttribute('data-theme');
    return t === 'light' || t === 'dark' ? t : 'system';
  }
  function sync() {
    var mode = current();
    radios.forEach(function (r) {
      var on = r.getAttribute('data-theme-set') === mode;
      r.setAttribute('aria-checked', on ? 'true' : 'false');
      r.tabIndex = on ? 0 : -1;
    });
    if (pill) pill.to(ORDER.indexOf(mode));
  }
  function set(mode, focus) {
    if (mode === 'system') root.removeAttribute('data-theme');
    else root.setAttribute('data-theme', mode);
    try {
      if (mode === 'system') localStorage.removeItem(KEY);
      else localStorage.setItem(KEY, mode);
    } catch (e) { /* 保存できない環境でもこのページの中では効く */ }
    sync();
    if (focus) radios[ORDER.indexOf(mode)].focus();
  }

  radios.forEach(function (r) {
    r.addEventListener('click', function () { set(r.getAttribute('data-theme-set')); });
    r.addEventListener('keydown', function (e) {
      var d = { ArrowLeft: -1, ArrowUp: -1, ArrowRight: 1, ArrowDown: 1 }[e.key];
      var i = ORDER.indexOf(current());
      if (d) i = Math.max(0, Math.min(ORDER.length - 1, i + d));
      else if (e.key === 'Home') i = 0;
      else if (e.key === 'End') i = ORDER.length - 1;
      else return;
      e.preventDefault();
      set(ORDER[i], true);
    });
  });
  window.addEventListener('storage', function (e) {
    if (e.key !== KEY) return;
    if (e.newValue === 'light' || e.newValue === 'dark') root.setAttribute('data-theme', e.newValue);
    else root.removeAttribute('data-theme');
    sync();
  });
  sync();
})();


// 配色スイッチの座布団をゴムのように伸ばして運ぶ。
// 左右の端が別々のバネで、進む側は硬く、残る側は緩い。その差で伸び、止まる時に一度弾む。
// バネの値（stiffness damping）は designbookmark.com の Rubber dock（tokens.css の --dock-*）に揃えてある
function springPill(seg, buttons) {
  if (!window.requestAnimationFrame || window.matchMedia('(prefers-reduced-motion: reduce)').matches) return null;
  var LEAD = [640, 38], TRAIL = [150, 16], POP = [520, 16];
  function S(x, kc) { return { x: x, v: 0, t: x, k: kc[0], c: kc[1] }; }
  function tune(s, kc) { s.k = kc[0]; s.c = kc[1]; }
  function step(s, dt) { s.v += (-s.k * (s.x - s.t) - s.c * s.v) * dt; s.x += s.v * dt; }
  function still(s, eps) { return Math.abs(s.x - s.t) < eps && Math.abs(s.v) < eps * 20; }
  function clamp(v, a, b) { return Math.max(a, Math.min(b, v)); }

  var L = S(0, LEAD), R = S(0, LEAD);
  var pops = buttons.map(function () { return S(1, POP); });
  var at = -1, size = 0, raf = 0, last = 0;

  // CSS の座布団と同じ原点（一つ目のボタンの左上）から数える。止めて CSS に返す時に継ぎ目が出ない
  function left(i) { return buttons[i].offsetLeft - buttons[0].offsetLeft; }

  function render() {
    var l = Math.min(L.x, R.x), w = Math.max(Math.abs(R.x - L.x), size * 0.4);
    // 伸びた分だけ細る（面積をおおよそ保つ）
    var h = size * clamp(1 / Math.sqrt(w / size), 0.66, 1.1);
    seg.style.setProperty('--pill-x', l + 'px');
    seg.style.setProperty('--pill-y', (size - h) / 2 + 'px');
    seg.style.setProperty('--pill-w', w + 'px');
    seg.style.setProperty('--pill-h', h + 'px');
    pops.forEach(function (p, i) { buttons[i].firstChild.style.transform = 'scale(' + p.x + ')'; });
  }
  // 止まったら CSS の位置へ返す。ブレークポイント（900px）や狭幅のメニュー開閉を JS で追わずに済む
  function rest() {
    raf = 0;
    seg.classList.remove('is-springy');
    buttons.forEach(function (b) { b.firstChild.style.transform = ''; });
  }
  function frame(now) {
    var dt = Math.min((now - last) / 1000, 1 / 30); last = now;
    for (var k = 0; k < 4; k++) [L, R].concat(pops).forEach(function (s) { step(s, dt / 4); });
    if (still(L, 0.05) && still(R, 0.05) && pops.every(function (p) { return still(p, 0.002); })) { rest(); return; }
    render();
    raf = requestAnimationFrame(frame);
  }

  return {
    to: function (i) {
      var from = at;
      at = i;
      if (from < 0 || from === i) return;
      size = buttons[0].offsetWidth;
      if (!size) return;   // 畳まれたメニューの中では見えないので動かさない
      if (!raf) {
        L.x = left(from); R.x = L.x + size;
        L.v = R.v = 0;
      }
      L.t = left(i); R.t = L.t + size;
      tune(L, i > from ? TRAIL : LEAD);
      tune(R, i > from ? LEAD : TRAIL);
      pops[i].v -= 3.2;
      render();
      seg.classList.add('is-springy');
      if (!raf) { last = performance.now(); raf = requestAnimationFrame(frame); }
    }
  };
}

// 広い画面は CSS だけ（hover / focus-within）。狭幅（≤900px）は親リンクのタップで .is-open を付け外し、
// この時は親リンクで一覧へ飛ばない（パネル底の「一覧へ」が出口）
(function () {
  var drops = Array.prototype.slice.call(document.querySelectorAll('.nav-drop'));
  if (!drops.length) return;
  var mq = window.matchMedia('(max-width: 900px)');
  function parent(d) { return d.firstElementChild; }

  function closeAll() {
    drops.forEach(function (d) {
      d.classList.remove('is-open');
      if (mq.matches) parent(d).setAttribute('aria-expanded', 'false');
      else parent(d).removeAttribute('aria-expanded');   // 広い画面は hover 任せなので開閉状態を名乗らない
    });
  }

  drops.forEach(function (d) {
    parent(d).addEventListener('click', function (e) {
      if (!mq.matches) return;
      e.preventDefault();
      var willOpen = !d.classList.contains('is-open');
      closeAll();
      if (willOpen) {
        d.classList.add('is-open');
        parent(d).setAttribute('aria-expanded', 'true');
      }
    });
  });
  document.addEventListener('click', function (e) {
    if (!e.target.closest('.nav-drop')) closeAll();
  });
  document.addEventListener('keydown', function (e) {
    if (e.key === 'Escape') closeAll();
  });
  if (mq.addEventListener) mq.addEventListener('change', closeAll);
  else if (mq.addListener) mq.addListener(closeAll);   // Safari 13 以前
  closeAll();
})();

// ≤900px はナビをヘッダ下のパネルに畳む。Esc で閉じた時はボタンへ焦点を戻す
(function () {
  var header = document.querySelector('.site-header');
  var btn = header && header.querySelector('.nav-toggle');
  if (!btn) return;
  var mq = window.matchMedia('(max-width: 900px)');

  function setOpen(open) {
    header.classList.toggle('is-menu-open', open);
    btn.setAttribute('aria-expanded', open ? 'true' : 'false');
    btn.setAttribute('aria-label', open ? 'メニューを閉じる' : 'メニューを開く');
  }
  btn.addEventListener('click', function () {
    setOpen(!header.classList.contains('is-menu-open'));
  });
  document.addEventListener('click', function (e) {
    if (header.classList.contains('is-menu-open') && !header.contains(e.target)) setOpen(false);
  });
  document.addEventListener('keydown', function (e) {
    if (e.key === 'Escape' && header.classList.contains('is-menu-open')) {
      setOpen(false);
      btn.focus();
    }
  });
  function onChange() { if (!mq.matches) setOpen(false); }
  if (mq.addEventListener) mq.addEventListener('change', onChange);
  else if (mq.addListener) mq.addListener(onChange);   // Safari 13 以前
})();

(function () {
  document.querySelectorAll('.site-search input[name="q"]').forEach(function (inp) {
    inp.addEventListener('keydown', function (e) {
      if (e.key === 'Escape' && !inp.value) inp.blur();
    });
  });
})();

// 本文の列（#article-main）の頭がサイドバーの sticky の線（40px）より上へ去ったら .is-stuck を付け、タイトルを出す
(function () {
  var rail = document.querySelector('.article-rail');
  var main = document.getElementById('article-main');
  var link = rail && rail.querySelector('.rail-title > a');
  if (!rail || !main || !link || !('IntersectionObserver' in window)) return;
  var sentinel = document.createElement('div');
  sentinel.setAttribute('aria-hidden', 'true');
  sentinel.style.cssText = 'position:absolute;top:0;left:0;width:1px;height:1px;pointer-events:none';
  main.prepend(sentinel);
  new IntersectionObserver(function (entries) {
    var e = entries[0];
    var stuck = !e.isIntersecting && e.boundingClientRect.top < 40;
    rail.classList.toggle('is-stuck', stuck);
    link.tabIndex = stuck ? 0 : -1;   // 畳んでいる間は Tab で止まらない
  }, { rootMargin: '-40px 0px 0px 0px' }).observe(sentinel);
  link.addEventListener('click', function (e) {
    e.preventDefault();
    var reduce = window.matchMedia('(prefers-reduced-motion: reduce)').matches;
    window.scrollTo({ top: 0, behavior: reduce ? 'auto' : 'smooth' });
  });
})();

// 升 i は (i + shift) 枚目を出す。shift を一つ進めるたびに、升を一つずつ少し遅らせて送るので、写真が升を順繰りに渡っていく
// （写真が 6 枚あれば、同じ写真が二つの升に同時に出ることは無い）。
// 5 秒を超えて勝手に動くものには止める手段が要る（WCAG 2.2.2）ので一時停止ボタンを付け、
// マウスを乗せている間・タブが裏にある間も止める。「視差効果を減らす」の人には最初から止めて出す
(function () {
  var box = document.querySelector('.hero-photos');
  if (!box) return;
  var tiles = box.querySelectorAll('.hero-tile');
  var toggle = box.querySelector('.hero-toggle');
  if (!toggle || !tiles.length) return;
  var n = tiles[0].querySelectorAll('img').length;
  if (n < 2) return;
  var INTERVAL = 5000;
  var STAGGER = 160;
  var reduce = window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches;
  var shift = 0, timer = null, userPaused = reduce, hovering = false;

  function step() {
    shift++;
    Array.prototype.forEach.call(tiles, function (tile, i) {
      setTimeout(function () {
        var imgs = tile.querySelectorAll('img');
        var cur = tile.querySelector('img.is-active');
        if (cur) cur.classList.remove('is-active');
        imgs[(i + shift) % n].classList.add('is-active');
      }, i * STAGGER);
    });
  }

  function sync() {
    clearInterval(timer);
    timer = null;
    if (!userPaused && !hovering && !document.hidden) timer = setInterval(step, INTERVAL);
    box.classList.toggle('is-paused', userPaused);
    toggle.setAttribute('aria-label', userPaused ? '写真の入れ替えを再生' : '写真の入れ替えを一時停止');
  }

  toggle.addEventListener('click', function () { userPaused = !userPaused; sync(); });
  box.addEventListener('mouseenter', function () { hovering = true; sync(); });
  box.addEventListener('mouseleave', function () { hovering = false; sync(); });
  document.addEventListener('visibilitychange', sync);

  toggle.hidden = false;
  sync();
})();

// 数え方は記事のサイドバーの目次（watchCurrent）と同じ。一番上ではどの段も線を越えないので、最初の年を灯しておく
(function () {
  var nav = document.querySelector('.bn-years');
  if (!nav) return;
  var LINE = 120;
  var heads = Array.prototype.slice.call(document.querySelectorAll('.bn-year-label'));
  var lis = nav.querySelectorAll('li');
  if (!heads.length || heads.length !== lis.length) return;
  var current = -1;
  var ticking = false;
  function update() {
    ticking = false;
    var idx = 0;
    for (var i = 0; i < heads.length; i++) {
      if (heads[i].getBoundingClientRect().top <= LINE) idx = i; else break;
    }
    // 段が短くて線まで上がり切らない年を取りこぼさないよう、一番下まで来たら最後の年
    if (window.innerHeight + window.scrollY >= document.documentElement.scrollHeight - 2) idx = heads.length - 1;
    if (idx === current) return;
    current = idx;
    lis.forEach(function (li, i) { li.classList.toggle('is-current', i === idx); });
    var li = lis[idx];
    if (nav.scrollHeight > nav.clientHeight) {
      var top = li.offsetTop;
      if (top < nav.scrollTop) nav.scrollTop = top - 20;
      else if (top + li.offsetHeight > nav.scrollTop + nav.clientHeight) nav.scrollTop = top + li.offsetHeight - nav.clientHeight + 20;
    }
  }
  window.addEventListener('scroll', function () {
    if (!ticking) { ticking = true; requestAnimationFrame(update); }
  }, { passive: true });
  window.addEventListener('resize', update);
  update();
})();

(function () {
  var reel = document.querySelector('.vol-reel:not(.vol-reel-still)');
  var toggle = reel && reel.querySelector('.vol-reel-toggle');
  if (!toggle) return;
  var motion = window.matchMedia('(prefers-reduced-motion: reduce)');

  function setPlaying(playing) {
    reel.classList.toggle('is-playing', playing);
    var label = playing ? '写真の動きを一時停止' : '写真の動きを再生';
    toggle.setAttribute('aria-label', label);
    toggle.setAttribute('title', label);
  }

  toggle.addEventListener('click', function () {
    setPlaying(!reel.classList.contains('is-playing'));
  });
  function stopOnReduce(e) {
    if (e.matches) setPlaying(false);
  }
  if (motion.addEventListener) motion.addEventListener('change', stopOnReduce);
  else if (motion.addListener) motion.addListener(stopOnReduce);

  // 写真の列は「半分」を二つ並べて半分ずつ送るので、半分がウィンドウより狭いとループの終わりに右端が空く。
  // 半分の幅を測り、ウィンドウに届くまで中身を繰り返して足す
  var track = reel.querySelector('.vol-reel-track');
  var unitN = parseInt(getComputedStyle(reel).getPropertyValue('--reel-n'), 10) || 0;
  var unit = Array.prototype.slice.call(track.children, 0, unitN);
  var reps = 1;
  function fill() {
    var half = 0;   // 写真が全部読めてから測る（読めていない写真は幅 0 で、足しすぎる）
    for (var i = 0; i < unitN * reps; i++) {
      var im = track.children[i];
      half += im.getBoundingClientRect().width + (parseFloat(getComputedStyle(im).marginRight) || 0);
    }
    if (!half || half >= reel.clientWidth) return;
    var need = Math.ceil(reel.clientWidth / (half / reps));
    var frag = document.createDocumentFragment();
    for (var k = 0; k < need * 2; k++) unit.forEach(function (im) { frag.appendChild(im.cloneNode(false)); });
    track.replaceChildren(frag);
    reps = need;
    reel.style.setProperty('--reel-n', unitN * reps);
  }
  function whenLoaded() {
    if (unit.every(function (im) { return im.complete; })) fill();
  }
  if (unitN) {
    unit.forEach(function (im) { if (!im.complete) { im.addEventListener('load', whenLoaded); im.addEventListener('error', whenLoaded); } });
    window.addEventListener('resize', whenLoaded);
    whenLoaded();
  }

  setPlaying(!motion.matches);
  toggle.hidden = false;
})();

// 載った側を data-pager に書くだけで、隠す・出すは CSS
(function () {
  var band = document.querySelector('.vol-hero-band.is-paged');
  if (!band) return;
  // 矢印をマウスで押して移ってきた直後は、その側の矢印を最初から出しておく（ページを開くたびにちらつくので）
  var KEY = 'rubima-vol-pager';
  var from = null;
  try { from = sessionStorage.getItem(KEY); sessionStorage.removeItem(KEY); } catch (e) {}
  if (from === 'prev' || from === 'next') {
    band.classList.add('is-instant');
    band.setAttribute('data-pager', from);
    requestAnimationFrame(function () {
      requestAnimationFrame(function () { band.classList.remove('is-instant'); });
    });
  }
  Array.prototype.forEach.call(band.querySelectorAll('.vol-pager'), function (a) {
    a.addEventListener('click', function (e) {
      if (!e.detail) return;   // キーボードで押した時（detail 0）は覚えない
      try { sessionStorage.setItem(KEY, a.classList.contains('vol-pager-prev') ? 'prev' : 'next'); } catch (err) {}
    });
  });
  band.addEventListener('mousemove', function (e) {
    var r = band.getBoundingClientRect();
    var side = e.clientX < r.left + r.width / 2 ? 'prev' : 'next';
    if (band.getAttribute('data-pager') !== side) band.setAttribute('data-pager', side);
  });
  band.addEventListener('mouseleave', function () { band.removeAttribute('data-pager'); });
})();

// 記事末尾のおすすめ欄で、最新号の代わりにランダムな号を見せる（#gacha-data から引く）。JS 無しでは最新号のまま。
// ウィンドウに入った時（読み込んだ時に見えていればその場で）一度だけ引く: カードを数字の大きさの窓に切って号数の下二桁だけをリールで回し（.is-spinning）、
// 止めて一拍置き（.is-decided）、カードが広がりながら号数が見出しの位置に入れ替わり、写真と字が出（.is-landed。広がる間だけ .is-opening。動きは CSS）、最後にるびまくんが右上の角から覗いて引っ込む（.is-peek）。
// タイトルは引き直しのボタン（#gacha-bar）にしてカードの足元に重ね、回す間は伏せる。押すとカードを窓まで縮めて（.is-closing）引き直す。
// 引き終えた後は、カードに乗せている間もるびまくんが覗く
(function () {
  var el = document.getElementById('rubima-gacha');
  var src = document.getElementById('gacha-data');
  var barTpl = document.getElementById('gacha-bar');
  var kunTpl = document.getElementById('gacha-kun');
  if (!el || !src || !barTpl) return;
  var volumes;
  try { volumes = JSON.parse(src.textContent); } catch (e) { return; }
  var current = el.getAttribute('data-current') || '';
  var base = el.getAttribute('data-base') || '';
  var pool = volumes.filter(function (v) { return v.n !== current; });
  if (!pool.length) return;
  var bar = barTpl.content.cloneNode(true).querySelector('.reco-gacha-bar');
  var again = bar.querySelector('.reco-gacha-again');
  var status = bar.querySelector('[role="status"]');

  function build(v) {
    var a = document.createElement('a');
    a.className = 'reco-gacha';
    a.href = base + v.u;

    var img = null;
    if (v.p) {
      var wrap = document.createElement('div');
      wrap.className = 'reco-gacha-img';
      img = document.createElement('img');
      img.src = base + '/images/' + v.p;
      if (v.s) img.style.objectPosition = v.s;
      img.alt = '';
      img.loading = 'lazy';
      wrap.appendChild(img);
      a.appendChild(wrap);
    }

    // 号数は _includes/volume_num.html と同じ組み
    var hd = document.createElement('p');
    hd.className = 'reco-gacha-header';
    var vn = document.createElement('span');
    vn.className = 'vol-num';
    var digits = document.createElement('span');
    digits.className = 'vol-num-digits';
    var setNum = function (n) {
      var lead = n.match(/^0*/)[0];
      if (lead.length === n.length) lead = lead.slice(1);
      digits.textContent = '';
      if (lead) {
        var zero = document.createElement('span');
        zero.className = 'vol-num-zero';
        zero.textContent = lead;
        digits.appendChild(zero);
      }
      digits.appendChild(document.createTextNode(n.slice(lead.length)));
    };
    setNum(v.n);
    var go = document.createElement('span');
    go.className = 'vol-num-go';
    go.textContent = '号';
    vn.appendChild(digits);
    vn.appendChild(go);
    var date = document.createElement('span');
    date.className = 'reco-gacha-date';
    date.textContent = v.d;
    hd.appendChild(vn);
    hd.appendChild(date);
    a.appendChild(hd);

    if (v.t) {
      var desc = document.createElement('p');
      desc.className = 'reco-gacha-desc';
      desc.textContent = v.t;
      a.appendChild(desc);
    }
    return { v: v, a: a, img: img, hd: hd, vn: vn, digits: digits, setNum: setNum };
  }

  // ---- 引く演出 ----
  // リール: 一コマ CELL ms の速さで CRUISE コマ回し、続く BRAKE コマで止める
  var CELL = 45, CRUISE = 8, BRAKE = 3;
  // 止まり際に行き過ぎて戻る強さ（easeOutBack の係数）。回る速さと継ぎ目なく繋がるよう、止まるまでの時間は出だしの傾き（BACK + 3）から決める
  var BACK = 0.8;
  var BRAKE_MS = (BACK + 3) * BRAKE * CELL;
  // 回し終えるころに当たりの写真が届いていなければ、HOLD コマまで余分に回して粘る（空の枠を開けない）
  var HOLD = 50;
  // 着いてからるびまくんが覗くまで（.is-opening もここで外す。CSS の広がる時間 --dur-pop * 1.3 より長くする）と、覗いてからの [ms, 目の向き]。
  // 引き終えた時は最後の行で引っ込む。乗せている間に覗いた時は、離すまで引っ込まない
  var KUN_AT = 1000;
  // 止まった数字を大きいまま見せておく間（ms）
  var DECIDE = 300;
  var KYORO = [[450, 1], [900, -1], [1350, 0], [1650, null]];
  // 引き直す時に、カードを窓まで縮める間（ms。CSS の .is-closing の --dur-quick と揃える）
  var CLOSE = 200;
  // 回し始める前の姿（.is-spinning）にして、spin() を待つ
  function reelOf(card, onland) {
    var v = card.v, a = card.a, img = card.img, hd = card.hd, vn = card.vn, digits = card.digits, setNum = card.setNum;
    var stopped = false;
    var nums = pool.filter(function (x) { return x !== v; }).map(function (x) { return x.n; });
    // 頭の桁は止めたまま、下二桁だけを一本のリールにする。幅は当たりの字（.reco-gacha-cell）で決め、見せる字は上に重ねる
    var column = document.createElement('span');
    column.className = 'reco-gacha-column';
    var cell = document.createElement('span');
    cell.className = 'reco-gacha-cell';
    cell.textContent = v.n.slice(-2);
    var now = document.createElement('span');
    var next = document.createElement('span');
    now.setAttribute('aria-hidden', 'true');
    next.setAttribute('aria-hidden', 'true');
    [cell, now, next].forEach(function (x) { column.appendChild(x); });
    var head = document.createElement('span');
    head.className = 'vol-num-zero';
    head.textContent = v.n.slice(0, -2);
    digits.textContent = '';
    digits.appendChild(head);
    digits.appendChild(column);
    // reel は回す順の号数（実在する号だけ）。cruise + BRAKE コマ送ったところが当たりで、その次は行き過ぎた時に覗く字
    function miss(prev) {
      var n;
      do { n = nums[Math.floor(Math.random() * nums.length)]; } while (n === prev);
      return n;
    }
    var cruise = CRUISE;
    var reel = [];
    while (reel.length < CRUISE + BRAKE) reel.push(miss(reel[reel.length - 1]));
    reel.push(v.n, miss());
    // pos は送ったコマの数（小数は途中）
    function draw(pos) {
      var i = Math.floor(pos);
      now.textContent = reel[i].slice(-2);
      next.textContent = reel[i + 1].slice(-2);
      column.style.transform = 'translateY(calc(var(--gacha-pitch) * ' + (pos - i).toFixed(3) + '))';
    }
    // 回す間の号数は、見出しの位置から窓（カードの上端から --gacha-window の高さ、左右を --gacha-side ずつ切った幅）の真ん中へ大きく出しておく。CSS の .is-spinning が --gacha-slot を transform に使う。
    // 「号」は伏せるので、数字（digits）の真ん中を窓の真ん中に合わせる。拡大の起点は号数（vn）の真ん中（transform-origin: center）。
    // 縦の 0.56 は字面の真ん中（この書体の数字は、行の箱の真ん中より 0.06em 下に座る。実測）。
    // --gacha-pitch は一コマの送り。拡大の中で効くので、--gacha-window を倍率で割って渡す。
    // Safari（WebKit）では defer スクリプトが外部 CSS 適用前に走ることがあり、その時点で測ると未適用時の高さから過大な倍率が掛かる。
    // CSS・Web フォントの適用や見出しの折り返し変化に追従するよう、ResizeObserver・load・fonts.ready と spin 直前に測り直す
    function aim() {
      if (!a.classList.contains('is-spinning')) return;
      a.style.removeProperty('--gacha-slot');
      var r = vn.getBoundingClientRect(), d = digits.getBoundingClientRect(), c = a.getBoundingClientRect();
      if (!(d.height > 0 && c.width > 0)) return;
      var k = 80 / d.height;
      var h = d.height * k * 1.35;
      // 数字の両脇は 24px ずつ空ける（字面の上下の空きとほぼ揃う）
      var side = Math.max(0, (c.width - d.width * k) / 2 - 24);
      var cx = r.left + r.width / 2, cy = r.top + r.height / 2;
      var dx = c.left + c.width / 2 - cx - k * (d.left + d.width / 2 - cx);
      var dy = c.top + h / 2 - cy - k * (d.top + d.height * 0.56 - cy);
      a.style.setProperty('--gacha-slot', 'translate(' + dx.toFixed(1) + 'px, ' + dy.toFixed(1) + 'px) scale(' + k.toFixed(3) + ')');
      a.style.setProperty('--gacha-window', h.toFixed(1) + 'px');
      a.style.setProperty('--gacha-side', side.toFixed(1) + 'px');
      a.style.setProperty('--gacha-pitch', (h / k).toFixed(2) + 'px');
    }
    draw(0);
    a.classList.add('is-spinning');
    aim();
    window.addEventListener('resize', aim);
    window.addEventListener('load', aim);
    var ro = null;
    if ('ResizeObserver' in window) {
      ro = new ResizeObserver(aim);
      ro.observe(a);
      ro.observe(digits);
      ro.observe(hd);
    }
    if (document.fonts && document.fonts.ready) document.fonts.ready.then(aim);

    // 当たりの写真は近づいた時に先に読む
    function preload() {
      if (img) img.loading = 'eager';
    }
    function spin() {
      aim();
      preload();
      var start = null, held = 0;
      requestAnimationFrame(function frame(time) {
        if (start === null) start = time;
        var t = time - start;
        // 足すコマは、もう見えている字（cruise 番目まで）の後ろに挟む
        if (img && !img.complete && held < HOLD && t > (cruise - 1) * CELL) {
          held++;
          reel.splice(cruise + 1, 0, miss(reel[cruise]));
          cruise++;
        }
        var u = (t - cruise * CELL) / BRAKE_MS;
        if (u < 1) {
          draw(u < 0 ? t / CELL : cruise + BRAKE * (1 + (BACK + 1) * Math.pow(u - 1, 3) + BACK * Math.pow(u - 1, 2)));
          requestAnimationFrame(frame);
          return;
        }
        setNum(v.n);
        a.classList.add('is-decided');
        setTimeout(land, DECIDE);
      });
    }
    function unwatch() {
      window.removeEventListener('resize', aim);
      window.removeEventListener('load', aim);
      if (ro) ro.disconnect();
    }
    function land() {
      unwatch();
      a.classList.remove('is-spinning', 'is-decided');
      a.classList.add('is-landed', 'is-opening');
      if (onland) onland();
      setTimeout(function () {
        if (stopped) return;
        a.classList.remove('is-opening');
        peek(a.matches(':hover, :focus'));
      }, KUN_AT);
    }
    var kun = null, kyoro = [];
    function peek(stay) {
      if (!kunTpl) return;
      if (!kun) {
        var win = document.createElement('span');
        win.className = 'reco-gacha-peek';
        win.setAttribute('aria-hidden', 'true');
        win.appendChild(kunTpl.content.cloneNode(true));
        a.appendChild(win);
        kun = win.querySelector('.rubimakun');
        void win.offsetWidth;   // 置いた直後に .is-peek を付けると、出る transition が走らない
      }
      kyoro.forEach(clearTimeout);
      a.classList.add('is-peek');
      kyoro = KYORO.map(function (k) {
        return setTimeout(function () {
          if (k[1] !== null) kun.style.setProperty('--look-x', k[1]);
          else if (!stay) a.classList.remove('is-peek');
        }, k[0]);
      });
    }
    function unpeek() {
      kyoro.forEach(clearTimeout);
      a.classList.remove('is-peek');
      if (kun) kun.style.setProperty('--look-x', 0);
    }
    ['mouseenter', 'focus'].forEach(function (ev) {
      a.addEventListener(ev, function () { if (a.classList.contains('is-landed') && !a.classList.contains('is-opening')) peek(true); });
    });
    ['mouseleave', 'blur'].forEach(function (ev) { a.addEventListener(ev, unpeek); });
    return {
      preload: preload,
      spin: spin,
      stop: function () {
        stopped = true;
        unwatch();
        unpeek();
      }
    };
  }

  var card = null, round = null, closing = false;
  function moves() {
    return 'IntersectionObserver' in window && pool.length > 2 && !window.matchMedia('(prefers-reduced-motion: reduce)').matches;
  }
  function deal(onland) {
    var rest = pool.filter(function (x) { return !card || x !== card.v; });
    if (card) card.a.remove();
    card = build(rest[Math.floor(Math.random() * rest.length)]);
    frame.insertBefore(card.a, bar);
    round = moves() ? reelOf(card, onland) : null;
  }
  // el は隣の列や minHeight でカードより高くなるので、ボタンはカードの丈ちょうどの枠の足元に置く
  var frame = document.createElement('div');
  frame.className = 'reco-gacha-frame';
  frame.appendChild(bar);
  el.textContent = '';
  el.appendChild(frame);
  deal();

  function redeal() {
    closing = false;
    // 説明文の行数は号ごとに違う。前より低い号でも下のフッタを引き上げない
    el.style.minHeight = el.offsetHeight + 'px';
    var tell = function () { status.textContent = card.v.n + ' 号、' + card.v.d; };
    deal(tell);
    if (round) round.spin();
    else tell();
  }
  window.addEventListener('resize', function () { el.style.minHeight = ''; });
  if (pool.length < 2) again.hidden = true;
  again.addEventListener('click', function () {
    // 回す間は伏せてあるだけで、キーボードからは押せる
    if (closing || card.a.classList.contains('is-spinning')) return;
    status.textContent = '';
    if (round) round.stop();
    if (!round || !moves()) return redeal();
    closing = true;
    card.a.classList.remove('is-landed', 'is-opening');
    card.a.classList.add('is-closing');
    setTimeout(redeal, CLOSE);
  });

  if (!round) return;
  var near = new IntersectionObserver(function (entries) {
    if (!entries[0].isIntersecting) return;
    near.disconnect();
    round.preload();
  }, { rootMargin: '0px 0px 400px 0px' });
  var seen = new IntersectionObserver(function (entries) {
    if (!entries[0].isIntersecting) return;
    seen.disconnect();
    round.spin();
  }, { threshold: 0.6 });
  // 見張るのは切り抜かれない外枠の方（広がった後の高さで数える）
  near.observe(el);
  seen.observe(el);
})();

(function () {
  var home = ['magazine.rubyist.net', location.host];
  document.querySelectorAll('.post-body a[href], .article-body a[href]').forEach(function (a) {
    if (a.hasAttribute('target')) return;
    if (!/^https?:$/.test(a.protocol)) return;
    if (home.indexOf(a.host) !== -1) return;
    a.target = '_blank';
    var rel = (a.getAttribute('rel') || '').split(/\s+/).filter(Boolean);
    ['noopener', 'noreferrer'].forEach(function (r) { if (rel.indexOf(r) === -1) rel.push(r); });
    a.setAttribute('rel', rel.join(' '));
  });
})();

// ---------- ヘッダ・ヒーローの角のるびまくん（_includes/rubimakun.svg） ----------
// 輪郭の d は rAF で毎フレーム作り直す: ゆっくり巡る角丸の揺らぎに、見ている向きの角をゆるめる分と、
// ぷるぷる（輪郭だけの潰れと角丸の震え。目は据え置き）をバネで足す
// （SMIL では足し込みができず、CSS の d: path() は Safari が動かない）。
var RK_BASE = [19, 28, 33, 28, 19];
// 各角の、顔の真ん中（0, 120）から見た向き。目線との内積が正の角ほど、最大 RK_LOOSEN ゆるめる
var RK_DIRS = [[91, -120], [182, -29], [0, 183], [-182, -29], [-91, -120]].map(function (v) {
  var l = Math.hypot(v[0], v[1]);
  return [v[0] / l, v[1] / l];
});
var RK_LOOSEN = 26;
// 角ごとに別の向きへ膨らませて戻す巡り。左右で揃えないのが生き物らしさ。ヘッダとフッタで同じ巡りを使う
var RK_SHAPES = [RK_BASE, [38, 18, 50, 42, 11], [11, 44, 24, 16, 36], [30, 36, 58, 38, 30], RK_BASE];
// 巡りの p（0〜1）での角の長さ。区切りの間は smoothstep で補う
function rkCycle(p) {
  var q = (p % 1) * 4, k = Math.floor(q), e = q - k;
  e = e * e * (3 - 2 * e);
  return RK_SHAPES[k].map(function (v, i) { return v + (RK_SHAPES[k + 1][i] - v) * e; });
}
function rkBody(t) {
  // 左右対称の五角形（上辺の右・右の角・下の尖り・左の角・上辺の左）の角を丸める。t は角から丸め始める長さ
  var V = [[91, 0], [182, 91], [0, 303], [-182, 91], [-91, 0]];
  var f = function (n) { return Math.sign(n) * Math.round(Math.abs(n) * 10) / 10; };
  var at = function (v, w, len) {
    var dx = w[0] - v[0], dy = w[1] - v[1], l = Math.hypot(dx, dy);
    return [v[0] + dx / l * len, v[1] + dy / l * len];
  };
  var d = 'M0 0';
  V.forEach(function (v, i) {
    var a = at(v, V[(i + 4) % 5], t[i]), b = at(v, V[(i + 1) % 5], t[i]);
    d += 'L' + f(a[0]) + ' ' + f(a[1]) +
      'C' + f(a[0] + (v[0] - a[0]) * 0.55) + ' ' + f(a[1] + (v[1] - a[1]) * 0.55) + ' ' +
      f(b[0] + (v[0] - b[0]) * 0.55) + ' ' + f(b[1] + (v[1] - b[1]) * 0.55) + ' ' + f(b[0]) + ' ' + f(b[1]);
  });
  return d + 'Z';
}
// ヘッダとトップのヒーローの角（.hero-curl）のるびまくんが同じ暮らしをする。poke に乗ると、ぷるっとする
function rkLife(svg, poke) {
  if (!svg || !window.matchMedia || !window.requestAnimationFrame) return;
  var reduce = window.matchMedia('(prefers-reduced-motion: reduce)');
  var body = svg.querySelector('.rk-body');
  var timers = {}, seen = true, running = false, frame = 0;
  var following = 0;   // ポインタを追っている間は、最後に動いた時刻。気まぐれの目線はその間お休み

  var CYCLE = 9000;
  var dirs = RK_DIRS, LOOSEN = RK_LOOSEN;
  var look = [0, 0];
  var bias = [0, 0, 0, 0, 0], vel = [0, 0, 0, 0, 0];
  // ぷるぷるは揺れの大きさ 1 本をバネで減衰させ、輪郭の縦横の潰れと角丸に振り分ける。弾ませる時は速度だけ与える
  // バネの固さと減衰は弾ませる時に選ぶ。普段は 520 6 で四、五回むにむに、表出時の挨拶は FUYO でゆっくりふよ〜ん
  var jig = 0, jigVel = 0, jigK = 520, jigC = 6;
  var JIG_SIGN = [1, -1, 1, -1, 1];
  var PURU = [1.7, 520, 6], FUYO = [0.3, 60, 2.5];
  var puru = function (s) { s = s || PURU; jigVel = s[0]; jigK = s[1]; jigC = s[2]; };

  var lookAt = function (x, y) {
    look = [x, y];
    svg.style.setProperty('--look-x', x.toFixed(2));
    svg.style.setProperty('--look-y', y.toFixed(2));
  };

  // 止めていた間は時計も止める（再開した時に形が跳ばない）
  var clock = 0, last = 0;
  var tick = function (now) {
    frame = requestAnimationFrame(tick);
    var dt = last ? Math.min(now - last, 50) / 1000 : 0;
    last = now;
    clock += dt * 1000;
    var r = rkCycle(clock / CYCLE).map(function (v, i) {
      // 角のゆるみはバネで追わせる（520 16 = --ease-pop と同じ弾み）。着地で一度ぷるんと越える
      var target = Math.max(0, look[0] * dirs[i][0] + look[1] * dirs[i][1]) * LOOSEN;
      vel[i] += (520 * (target - bias[i]) - 16 * vel[i]) * dt;
      bias[i] += vel[i] * dt;
      return Math.max(2, v + Math.max(-8, bias[i]) + jig * 110 * JIG_SIGN[i]);
    });
    jigVel += (-jigK * jig - jigC * jigVel) * dt;
    jig += jigVel * dt;
    if (Math.abs(jig) < 0.0005 && Math.abs(jigVel) < 0.01) jig = jigVel = 0;
    body.setAttribute('d', rkBody(r));
    // 顔の真ん中の高さ（y=150）を軸に、横に広がる時は縦に縮む
    if (jig) body.setAttribute('transform', 'translate(0 150) scale(' + (1 + jig).toFixed(4) + ' ' + (1 - jig).toFixed(4) + ') translate(0 -150)');
    else body.removeAttribute('transform');
  };

  // 動いている最中に重ねて付けない（付け直して頭から再生させると、強制レイアウトが要る）
  var once = function (cls) { svg.classList.add(cls); };
  svg.addEventListener('animationend', function (e) {
    if (e.animationName === 'rk-blink') svg.classList.remove('is-blinking');
  });
  var rand = function (lo, hi) { return lo + Math.random() * (hi - lo); };
  var acts = {
    blink: [2500, 6500, function () {
      once('is-blinking');
      if (Math.random() < 0.25) setTimeout(function () { once('is-blinking'); }, 260);
    }],
    look: [2800, 6000, function () {
      if (following && Date.now() - following < 2500) return;
      following = 0;
      var front = Math.random() < 0.35;
      lookAt(front ? 0 : (Math.random() < 0.5 ? -1 : 1) * rand(0.6, 1),
        front ? 0 : (Math.random() < 0.5 ? -1 : 1) * rand(0.6, 1));
    }],
    puru: [9000, 18000, puru]
  };
  var loop = function (k) {
    timers[k] = setTimeout(function () { acts[k][2](); loop(k); }, rand(acts[k][0], acts[k][1]));
  };
  // 初めてウィンドウに入った時だけ、ふよふよしながらぱちぱちっと二度瞬いて「動く」と気づかせる。
  // 途中で止められたら、次に見えた時にやり直す
  var GREET = [700, 260];
  var greeted = false;
  var greet = function (i) {
    if (i === GREET.length) { greeted = true; loop('blink'); return; }
    timers.blink = setTimeout(function () {
      if (i === 0) puru(FUYO);
      once('is-blinking');
      greet(i + 1);
    }, GREET[i]);
  };

  var start = function () {
    if (running) return;
    running = true;
    Object.keys(acts).forEach(function (k) { if (k === 'blink' && !greeted) greet(0); else loop(k); });
    last = 0;
    frame = requestAnimationFrame(tick);
  };
  var stop = function () {
    if (!running) return;
    running = false;
    Object.keys(timers).forEach(function (k) { clearTimeout(timers[k]); });
    cancelAnimationFrame(frame);
  };
  var sync = function () {
    if (reduce.matches) {
      stop();
      body.setAttribute('d', rkBody(RK_BASE));
      body.removeAttribute('transform');
      look = [0, 0];
      jig = jigVel = 0;
      ['--look-x', '--look-y'].forEach(function (k) { svg.style.removeProperty(k); });
      return;
    }
    if (seen && !document.hidden) start(); else stop();
  };

  if (poke) poke.addEventListener('mouseenter', function () {
    if (running) puru();
  });
  // ポインタが中心から 180px 以内に来た時だけ、その方角へ向く（60px 先で振り切る）。rAF 一回ぶんに間引く。
  // 離れたら追うのをやめ、気まぐれの目線が次の番で引き取る
  if (window.matchMedia('(hover: hover) and (pointer: fine)').matches) {
    var px = 0, py = 0, queued = false;
    var follow = function () {
      queued = false;
      if (!running) return;
      var r = svg.getBoundingClientRect();
      var dx = px - (r.left + r.width / 2), dy = py - (r.top + r.height / 2);
      var dist = Math.hypot(dx, dy);
      if (dist > 180) { following = 0; return; }
      following = Date.now();
      var k = dist ? Math.min(1, dist / 60) / dist : 0;
      lookAt(dx * k, dy * k);
    };
    document.addEventListener('pointermove', function (e) {
      if (!running) return;
      px = e.clientX; py = e.clientY;
      if (!queued) { queued = true; requestAnimationFrame(follow); }
    }, { passive: true });
  }
  document.addEventListener('visibilitychange', sync);
  if (reduce.addEventListener) reduce.addEventListener('change', sync);
  if ('IntersectionObserver' in window) {
    new IntersectionObserver(function (entries) {
      seen = entries[entries.length - 1].isIntersecting;
      sync();
    }).observe(svg);
  }
  sync();
}
rkLife(document.querySelector('.site-header .rubimakun'), document.querySelector('.site-header .brand'));
rkLife(document.querySelector('.hero-curl .rubimakun'), document.querySelector('.hero-curl'));

// ---------- フッタの波とるびまくん（_includes/renewal_footer.html の .footer-sea） ----------
// 水面は 8px ごとの柱を波動方程式で解く。左端の板を一定の周期で揺らして規則正しい波を送り、右の壁で返す。
// 動いていない間は何も描かず rAF も回さない。終わってから COOL ミリ秒は鳴らない。
// 視差効果を減らす設定では一度も動かさない（CSS も海ごと消す）
(function () {
  var footer = document.querySelector('.site-footer');
  var sea = footer && footer.querySelector('.footer-sea');
  if (!sea || !window.matchMedia || !window.requestAnimationFrame) return;
  var reduce = window.matchMedia('(prefers-reduced-motion: reduce)');
  var wave = sea.querySelector('.footer-wave');
  var surface = sea.querySelector('.footer-wave-surface');
  var splashG = sea.querySelector('.footer-splash');
  var air = sea.querySelector('.footer-air');
  var jumper = sea.querySelector('.footer-jumper');
  var kun = jumper.querySelector('.rubimakun');
  var kunBody = kun.querySelector('.rk-body');
  var SEA_UP = 120, SEA_DOWN = 52;   // css/renewal.css の .footer-sea と揃える。水面の平らな線は y = SEA_UP
  var COOL = 3000;
  var NS = 'http://www.w3.org/2000/svg';
  // 水: 柱の間隔 GAP、波の速さ C（px/秒）、平らに戻ろうとする力 RESTORE（波に少し分散が出て水らしくなる）。
  // 一歩 STEP 秒の半陰的オイラーで、C·STEP/GAP が 1 を十分下回る所に置く
  var GAP = 8, C = 1400, K = (C / GAP) * (C / GAP), RESTORE = 8, STEP = 1 / 240;
  var PERIOD = 0.3;   // 板の一往復。波長は約 C × PERIOD
  var G = 1500;       // るびまくんにも雫にも同じ重力
  var FLOAT = 1.1;    // ぷかぷか浮いている長さ（秒）
  var MUNI = 2.4;     // 角丸の巡り（RK_SHAPES）の一巡（秒）
  var PEEK = -0.15;   // 顔を出した時の下端の、平らな線からの高さ（体の高さに対する比）。波に乗って体の半分強が水の上に出る
  var JIG_SIGN = [1, -1, 1, -1, 1];
  var drops = [];
  for (var n = 0; n < 18; n++) {
    var el = document.createElementNS(NS, 'path');
    splashG.appendChild(el);
    drops.push({ el: el, live: false });
  }
  kun.addEventListener('animationend', function (e) {
    if (e.animationName === 'rk-blink') kun.classList.remove('is-blinking');
  });
  var running = false, coolUntil = 0, frame = 0;
  var W, A, N, muni, h, v, f, x0, ix0, kunW, kunH, t, last, acc, damp, jig, jigVel, k, prevH, quietAt;

  var smooth = function (e) { e = Math.min(1, Math.max(0, e)); return e * e * (3 - 2 * e); };
  var col = function (x) { return Math.max(0, Math.min(N - 1, Math.round(x / GAP))); };
  // 柱の間をならした、x での水面の高さ（上が正）
  var heightAt = function (x) {
    var p = Math.max(0, Math.min(N - 1, x / GAP)), i = Math.floor(p), e = p - i;
    return i >= N - 1 ? h[N - 1] : h[i] + (h[i + 1] - h[i]) * e;
  };
  // x を中心に幅 w の釣鐘で arr（力か速さ）へ amount を足す。足したぶんを全体から均して引き、水の量を保つ
  // （保たないと押し上げた水が残って、狭い画面ほど水位ごとずれる）
  var push = function (arr, x, w, amount) {
    var c = x / GAP, r = Math.ceil(w * 2.5 / GAP), sum = 0;
    for (var i = Math.max(1, Math.floor(c - r)); i <= Math.min(N - 1, Math.ceil(c + r)); i++) {
      var g = (i - c) * GAP / w, add = amount * Math.exp(-g * g);
      arr[i] += add;
      sum += add;
    }
    for (i = 1; i < N; i++) arr[i] -= sum / (N - 1);
  };

  var spawn = function (x, y, vx, vy) {
    for (var i = 0; i < drops.length; i++) {
      var d = drops[i];
      if (d.live) continue;
      d.live = true;
      d.x = x; d.y = y; d.vx = vx; d.vy = vy;
      d.r = 1.3 + Math.random() * 1.6;
      return;
    }
  };
  var rand = function (lo, hi) { return lo + Math.random() * (hi - lo); };

  var simulate = function (dt) {
    // 左端は板。立ち上がりは半周期、二周期ほど送ってから静かに止める
    var paddle = A * smooth(t / (PERIOD / 2)) * (1 - smooth((t - PERIOD * 1.6) / (PERIOD * 0.8)));
    h[0] = paddle * Math.sin(2 * Math.PI * t / PERIOD);
    for (var i = 1; i < N; i++) {
      var right = i < N - 1 ? h[i + 1] : h[i - 1];   // 右の壁は鏡（波がそのまま返る）
      v[i] += (K * (h[i - 1] + right - 2 * h[i]) - RESTORE * h[i] - damp * v[i] + f[i]) * dt;
    }
    for (i = 1; i < N; i++) h[i] += v[i] * dt;
  };

  // るびまくんは k = { x, y（下端の高さ、上が正）, vy, phase }。phase: wait → boil → rise → float → hop → dive → sink → gone
  var moveKun = function (dt) {
    var hx = heightAt(k.x);
    if (k.phase === 'wait') {
      // 波の先頭が着いて、頭上の水が上がり始めたら
      if (t > x0 / C && ((h[ix0] > prevH && h[ix0] > A * 0.2) || t > x0 / C + 0.5)) { k.phase = 'boil'; k.boilAt = t; }
      prevH = h[ix0];
    }
    if (k.phase === 'boil') {
      // 一瞬だけ下から押して、波頭をもう一段盛り上げる（押す長さは決め打ち。水位を見て押すと自分で押し続ける）
      if (t - k.boilAt < 0.1) push(f, x0, kunW * 0.45, 1600 * A);
      else {
        k.phase = 'rise';
        k.vy = Math.sqrt(2 * G * (PEEK * kunH - k.y));
        k.riseAt = t;
      }
      return;
    }
    if (k.phase === 'gone' || k.phase === 'wait') return;
    if (k.phase === 'rise') {
      k.vy -= G * dt;
      k.y += k.vy * dt;
      hx = heightAt(k.x);
      // 出る一瞬、体が水を連れて上がる
      if (t - k.riseAt < 0.06) push(f, k.x, kunW * 0.4, 7000);
      if (!k.surfaced && k.y + kunH > hx) {
        k.surfaced = true;
        for (var s = 0; s < 4; s++) spawn(k.x + (s % 2 ? 1 : -1) * rand(0.25, 0.5) * kunW, SEA_UP - hx, (s % 2 ? 1 : -1) * rand(30, 110), -rand(160, 260));
      }
      if (k.vy <= 0) { k.phase = 'float'; k.floatAt = t; k.floatY = k.y - hx; jigVel = 1.5; }
    } else if (k.phase === 'float') {
      // 水面と一緒に揺れ、浮力でゆっくり上下する。ちらっと左上を見て正面に戻り、一度瞬き
      k.y = heightAt(k.x) + k.floatY + 1.6 * Math.sin((t - k.floatAt) * 7);
      if (!k.blinked && t - k.floatAt > 0.78) { k.blinked = true; kun.classList.add('is-blinking'); }
      if (t - k.floatAt > FLOAT) {
        k.phase = 'hop';
        k.vy = Math.sqrt(2 * G * kunH * 0.5);
        jigVel = -1.1;
        hx = heightAt(k.x);
        for (var q = 0; q < 2; q++) spawn(k.x + (q ? 1 : -1) * rand(0.3, 0.45) * kunW, SEA_UP - hx, (q ? 1 : -1) * rand(20, 70), -rand(120, 180));
      }
    } else {
      if (k.phase === 'sink') {
        var drag = Math.exp(-10 * dt);
        k.vy = k.vy * drag - G * 0.2 * dt;
      } else {
        k.vy -= G * dt;
      }
      if (k.phase === 'hop' && k.vy < 0) { k.phase = 'dive'; k.vy -= 260; }
      k.y += k.vy * dt;
      hx = heightAt(k.x);
      if (k.phase === 'dive' && k.y + kunH < hx) {
        k.phase = 'sink';
        k.sinkAt = t;
        push(v, k.x, kunW * 0.5, -170);
        for (var m = 0; m < 7; m++) spawn(k.x + (m % 2 ? 1 : -1) * rand(0.2, 0.55) * kunW, SEA_UP - hx, (m % 2 ? 1 : -1) * rand(40, 170), -rand(200, 340));
      }
      // 頭が沈みきったら消す。それより深く追うと、海の下端（SEA_DOWN）を抜けて footer の上に透ける
      if (k.phase === 'sink' && (k.y + kunH < hx - 4 || t - k.sinkAt > 0.2)) {
        k.phase = 'gone';
        jumper.style.visibility = '';
        quietAt = t;
        return;
      }
    }
    // 見せるのは置き場所を決めるのと同じ所で（出た一歩が描画の直前だと、置く前の左上に一瞬出る）
    jumper.style.visibility = 'visible';
    jumper.style.transform = 'translate3d(' + (k.x - kunW / 2).toFixed(1) + 'px,' + (SEA_UP - k.y - kunH).toFixed(1) + 'px,0)';
    var glance = k.phase === 'float' && t - k.floatAt > 0.15 && t - k.floatAt < 0.6;
    kun.style.setProperty('--look-x', glance ? '-0.85' : '0');
    kun.style.setProperty('--look-y', glance || k.phase === 'rise' || k.phase === 'hop' ? '-0.7' : k.phase === 'float' ? '0' : '0.8');
  };

  var moveDrops = function (dt) {
    drops.forEach(function (d) {
      if (!d.live) return;
      d.vy += G * dt;
      d.x += d.vx * dt;
      d.y += d.vy * dt;
      if (d.vy > 0 && d.y > SEA_UP - heightAt(d.x)) {
        d.live = false;
        d.el.removeAttribute('d');
        if (d.x > 0 && d.x < W) v[col(d.x)] -= 18;   // 落ちた所に小さな波紋
        return;
      }
      // 頭を進む向きに、尾を後ろへ。速いほど尾が伸びる
      var r = d.r, speed = Math.hypot(d.vx, d.vy), L = Math.min(r * 4.5, r + speed * 0.022);
      var a = Math.atan2(d.vy, d.vx) * 180 / Math.PI;
      d.el.setAttribute('d', 'M' + (-L).toFixed(1) + ' 0Q' + (-r * 0.4).toFixed(1) + ' ' + (-r).toFixed(1) + ' 0 ' + (-r).toFixed(1) +
        'A' + r.toFixed(1) + ' ' + r.toFixed(1) + ' 0 0 1 0 ' + r.toFixed(1) + 'Q' + (-r * 0.4).toFixed(1) + ' ' + r.toFixed(1) + ' ' + (-L).toFixed(1) + ' 0Z');
      d.el.setAttribute('transform', 'translate(' + d.x.toFixed(1) + ' ' + d.y.toFixed(1) + ') rotate(' + a.toFixed(0) + ')');
    });
  };

  var draw = function () {
    var bottom = SEA_UP + SEA_DOWN, r1 = function (n) { return Math.round(n * 10) / 10; };
    var y = function (i) { return r1(SEA_UP - h[i]); };
    var d = 'M0 ' + bottom + 'L0 ' + y(0);
    for (var i = 1; i < N - 1; i++) d += 'Q' + i * GAP + ' ' + y(i) + ' ' + (i + 0.5) * GAP + ' ' + r1(SEA_UP - (h[i] + h[i + 1]) / 2);
    surface.setAttribute('d', d + 'L' + W + ' ' + y(N - 1) + 'L' + W + ' ' + bottom + 'Z');
  };

  var tick = function (now) {
    var dt = last ? Math.min(now - last, 50) / 1000 : 0;
    last = now;
    acc += dt;
    while (acc >= STEP) {
      acc -= STEP;
      t += STEP;
      for (var i = 0; i < N; i++) f[i] = 0;
      moveKun(STEP);
      simulate(STEP);
      moveDrops(STEP);
      jigVel += (-520 * jig - 6 * jigVel) * STEP;
      jig += jigVel * STEP;
    }
    // るびまくんが潜って少ししたら減衰を強めて凪がせる。出入りで押し上げたぶんの水位のずれは、
    // 減衰だけだとゆっくりしか戻らないので、高さそのものも少しずつ平らへ寄せる
    if (quietAt) {
      damp = Math.min(4, damp + dt * 10);
      var relax = Math.exp(-4 * dt);
      for (var j = 0; j < N; j++) h[j] *= relax;
    }
    // ヘッダと同じ角丸の巡りで、見えている間ずっとむにむにさせる。見えるのは一瞬なので巡りは速め
    kunBody.setAttribute('d', rkBody(rkCycle(muni + t / MUNI).map(function (v0, i) { return Math.max(2, v0 + jig * 110 * JIG_SIGN[i]); })));
    if (Math.abs(jig) > 0.0005) kunBody.setAttribute('transform', 'translate(0 150) scale(' + (1 + jig).toFixed(4) + ' ' + (1 - jig).toFixed(4) + ') translate(0 -150)');
    else kunBody.removeAttribute('transform');
    draw();
    var still = quietAt && t - quietAt > 0.3 && !drops.some(function (d) { return d.live; }) &&
      h.every(function (x, i) { return Math.abs(x) < 0.3 && Math.abs(v[i]) < 6; });
    if (still || t > 8) finish(); else frame = requestAnimationFrame(tick);
  };

  var finish = function () {
    running = false;
    cancelAnimationFrame(frame);
    surface.removeAttribute('d');
    air.style.visibility = '';
    drops.forEach(function (d) { d.live = false; d.el.removeAttribute('d'); });
    jumper.style.visibility = '';
    jumper.style.transform = '';
    kun.style.removeProperty('--look-x');
    kun.style.removeProperty('--look-y');
    kun.classList.remove('is-blinking');
    kunBody.setAttribute('d', rkBody(RK_BASE));
    kunBody.removeAttribute('transform');
    coolUntil = Date.now() + COOL;
  };

  var play = function () {
    if (running || reduce.matches || document.hidden || Date.now() < coolUntil) return;
    running = true;
    W = footer.clientWidth;
    wave.setAttribute('viewBox', '0 0 ' + W + ' ' + (SEA_UP + SEA_DOWN));
    A = W < 480 ? 2.5 : 3.5;
    N = Math.ceil(W / GAP) + 1;
    h = new Float32Array(N); v = new Float32Array(N); f = new Float32Array(N);
    kunH = kun.getBoundingClientRect().height || 44;
    kunW = kunH * 348 / 294;
    // 右端から測る。ウィンドウが狭すぎて左へはみ出す時は、左の端に体ひとつぶん残す
    x0 = Math.max(kunW, W - (parseFloat(getComputedStyle(sea).getPropertyValue('--jumper-right')) || 0) - kunW / 2);
    ix0 = col(x0);
    k = { x: x0, y: -kunH * 0.95, vy: 0, phase: 'wait' };
    muni = Math.random();
    t = 0; last = 0; acc = 0; damp = 0.6; jig = 0; jigVel = 0; prevH = 0; quietAt = 0;
    air.style.visibility = 'visible';
    frame = requestAnimationFrame(tick);
  };
  if (reduce.addEventListener) reduce.addEventListener('change', function () { if (reduce.matches && running) finish(); });

  // ウィンドウの下から 120px 入ったら。出きったら次に入る時まで待つ
  if ('IntersectionObserver' in window) {
    var armed = true;
    new IntersectionObserver(function (entries) {
      var e = entries[entries.length - 1];
      if (e.isIntersecting && armed) { armed = false; play(); }
      if (!e.isIntersecting && e.boundingClientRect.top > 0) armed = true;
    }, { rootMargin: '0px 0px -120px 0px' }).observe(footer);
  }

  // 上端の線から上下 18px（タッチは 36px）。ポインタの動きは rAF 一回ぶんに間引く
  var nearEdge = function (y, reach) { return Math.abs(y - footer.getBoundingClientRect().top) <= reach; };
  var py = 0, queued = false;
  document.addEventListener('pointermove', function (e) {
    if (e.pointerType !== 'mouse' || running) return;
    py = e.clientY;
    if (!queued) {
      queued = true;
      requestAnimationFrame(function () { queued = false; if (nearEdge(py, 18)) play(); });
    }
  }, { passive: true });
  document.addEventListener('pointerdown', function (e) {
    if (e.pointerType !== 'mouse' && nearEdge(e.clientY, 36)) play();
  }, { passive: true });
})();
