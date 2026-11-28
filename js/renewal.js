// るびま リニューアル試作 JS
// 1) 記事の最初の画像をヘッダ画像に昇格（本文冒頭付近にある場合のみ）
// 2) 見出しが3つ以上ある記事に目次を生成（kramdown の自動 id を利用）
//    サイドバー（#side-toc）と狭幅の畳み枠（#toc → 包む #toc-box）の両方へ
//    + 本文の後始末: md 自前目次を外す（効いている目次は外して柱の目次を深くする）/ コードの頭と尻の空行を削る / インタビューの収録メモに .rec-note / コメント集を dl に
// 3) 狭幅の SHARE バー: 下へ読み進めている間は沈めて隠し、上へ戻ると浮かべる
// 4) 配色スイッチ（ヘッダ右端・Issue #7）: ライト / 自動 / ダーク を <html data-theme> と localStorage へ
// 5) ヘッダのドロップダウン（Issue #3）: 狭幅だけタップで開閉（広い画面は CSS の hover / focus-within）
//    + 狭幅のメニュー（Issue #20）: ボタンでナビのパネルを開閉
// 6) トップのヒーローのスライドショー（Issue #29-1）: 冒頭写真を 6 秒ごとに入れ替え。一時停止・ドット付き
// 7) バックナンバー一覧の年の目次（Issue #37）: 読んでいる年を灯す
// 8) 号の写真帯（Issue #4）: 一時停止・途中から再生。動きを減らす設定では静止から始める
// 9) 本文の外部リンクを新しいタブで開く（Issue #133）
document.addEventListener('DOMContentLoaded', function () {
  var body = document.getElementById('post-body');
  var hero = document.getElementById('post-hero');

  // 文字を伴う見出しの画像だけを話者アイコンにする。画像だけの見出しはスライドや画面写真なので本文の寸法を保つ
  if (body) {
    body.querySelectorAll('h2, h3, h4').forEach(function (h) {
      if (!h.textContent.trim()) return;
      h.querySelectorAll('img').forEach(function (img) { img.classList.add('heading-icon'); });
    });
  }

  if (body && hero) {
    // 上げるのは本文の頭の写真だけ: 地の文を読む前（見出し・「書いた人：」の行・収録メモの dl・md の目次・罫線の間）にある写真。
    // 文の後ろの写真は文脈の中の一枚なので動かさない（2026-11-23 taea 判。それまでは全記事で頭から 8 塊の中の最初の写真を上げていた）。
    // Hotlinks（data-hotlinks）だけは今まで通り: 「はじめに」の文の後ろの顔写真を頭に上げる
    var anyLead = body.hasAttribute('data-hotlinks');
    var lead = /^(書いた人|著者|筆者|文|写真|編集|聞き手|written by)\s*[：:]/i;
    var blocks = Array.prototype.slice.call(body.children, 0, anyLead ? 8 : 12);
    for (var i = 0; i < blocks.length; i++) {
      var b = blocks[i];
      var img = b.querySelector && b.querySelector('img');
      if (!img) {
        if (anyLead) continue;
        var text = b.textContent.trim();
        var skip = /^(H[1-6]|HR|DL|SPAN|SCRIPT)$/.test(b.tagName) || b.id === 'markdown-toc' || !text ||
          (b.tagName === 'P' && lead.test(text)) ||
          (b.tagName === 'UL' && /^table of contents?$/i.test(text));
        if (skip) continue;
        break; // 地の文に当たった。これより後ろの写真は上げない
      }
      // 見出しの中のアイコンや、width 指定の小さい画像（アバター等）は冒頭写真にしない
      var small = img && parseInt(img.getAttribute('width'), 10) < 320;
      // isbn_image の書影（class right / left。元は本文の脇に回り込ませた小さな絵）も上げない（2026-11-23 taea 判）
      var aside = img && (img.classList.contains('right') || img.classList.contains('left'));
      if (img && (/^H[1-6]$/.test(b.tagName) || small || aside)) continue;
      if (!anyLead && b.textContent.trim()) break; // 写真が文と同じ段落にある＝地の文の中の写真
      if (!anyLead && b.querySelectorAll('img').length > 1) break; // 写真が並ぶ段落（組み写真）は一枚だけ抜くと崩れる
      if (img && img.src.indexOf('title_mark') === -1) {
        // 書影などのリンクを保つ。画像以外の内容を含むリンクは本文に残す
        var link = img.closest('a');
        if (link && (link.textContent.trim() || link.querySelectorAll('img').length !== 1)) continue;
        var moved = link || img;
        var home = { parent: moved.parentNode, next: moved.nextSibling, block: b, blockParent: b.parentNode, blockNext: b.nextSibling };
        hero.appendChild(moved);
        hero.classList.add('has-img');
        // alt を添え書きに（ファイル名めいた alt は出さない）
        var alt = (img.getAttribute('alt') || '').trim();
        var cap = null;
        if (alt && !/\.(jpe?g|png|gif|webp)$/i.test(alt)) {
          cap = document.createElement('figcaption');
          cap.textContent = alt;
          hero.appendChild(cap);
        }
        if (!b.textContent.trim() && b.children.length === 0) b.remove();
        // 元の幅が冒頭写真の枠の 8 割に満たない写真は引き伸ばされて粗く見えるので、本文の元の位置へ戻す。
        // Hotlinks だけは頭に残し、引き伸ばさず元の大きさで置く（.is-natural）。読めない絵はどの記事でも本文へ戻す
        // （2026-11-23 taea 判。寸法は読み込むまで分からないので、上げてから測る）
        var sendBack = function () {
          if (!home.block.parentNode) home.blockParent.insertBefore(home.block, home.blockNext);
          home.parent.insertBefore(moved, home.next && home.next.parentNode === home.parent ? home.next : null);
          if (cap) cap.remove();
          hero.classList.remove('has-img', 'is-natural');
        };
        var measure = function () {
          if (!img.naturalWidth) return sendBack();
          if (img.naturalWidth >= hero.clientWidth * 0.8) return;
          if (anyLead) hero.classList.add('is-natural'); else sendBack();
        };
        if (img.complete) measure();
        else {
          img.addEventListener('load', measure, { once: true });
          img.addEventListener('error', sendBack, { once: true });
        }
        break;
      }
    }
  }

  // 写真だけの段落（書影を二つ三つ続けた {% isbn_image_right %} 等。昔は右に回り込んで横に並んでいた）は横に並べる（.img-row）。
  // 文の混じる段落は触らない。CSS の :has() では地の文の有無を見分けられないので JS で印を付ける（2026-11-23 taea 判）
  if (body) {
    var floated = function (n) {
      var img = n.nodeType === 1 && n.tagName === 'A' && n.children.length === 1 ? n.firstElementChild : n;
      return img && img.nodeType === 1 && img.tagName === 'IMG' && /\b(right|left)\b/.test(img.className);
    };
    // 空行で別々の段落に分かれた書影（<p><img class="left"></p> が続く。0053 Hotlinks の dRuby の二冊等・2026-11-26 taea 判）は
    // 前の書影だけの段落へ寄せて一つの段落にする。そのあと下の判定が .img-row を付ける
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
      // 書影は回り込みの印（img.right / img.left）か、{% isbn_image %} の印の無い書影（class 属性が空の img。md の写真には class 属性が付かない）。
      // 0009 Enquete の「256 本」九冊・0016 Book-Pickaxe2 の二冊（2026-11-26 taea 判）
      // md の写真（class 属性の無い img）だけの段落も横に並べる（.photo-row）。大きな写真は折り返して縦に積まれる
      // （0001 NaClReport の机とサーバ室・2026-11-28 taea 判）
      if (!only) return;
      p.classList.add('img-row');
      if (!p.querySelector('img.right, img.left, img[class=""]')) p.classList.add('photo-row');
    });
    // 文の混じる段落でも、書影（img.right / img.left）が二つ以上続く所は、その塊だけを span.img-row にくるんで横に並べる。
    // 文はそのまま段落に残る（0018 Legwork の「…以下のものを紹介します。」に続く二冊等・2026-11-24 taea 判）。
    // 対談の発言（dd）の中に直に書影が続く所も同じ（0013 Hotlinks の dRuby の二冊・0029 Hotlinks の四冊。2026-11-27 taea 判）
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

  // md 自前の目次の残骸を片付ける: 「- Table of content\n  {:toc}」は {:toc} が字下げされていて
  // kramdown に効かず、箇条書きの一行として出てしまう（約 200 記事）。目次はサイドに作るので、
  // その一行と直前の「目次」見出しを本文から外す（md は無改造のまま）
  if (body) {
    Array.prototype.forEach.call(body.querySelectorAll('ul'), function (ul) {
      if (ul.children.length !== 1 || !/^table of contents?$/i.test(ul.textContent.trim())) return;
      var prev = ul.previousElementSibling;
      if (prev && /^H[2-4]$/.test(prev.tagName) && prev.textContent.trim() === '目次') removeTocElement(prev);
      removeTocElement(ul);
    });
  }

  // md 自前の目次が効いている記事（{:toc} を kramdown が組んだ #markdown-toc。約 200 記事）: 柱の目次と二度出しで、
  // 本文の書き出しを押し下げるので本文から外す。そのぶん柱の目次を md の目次と同じ深さ（h4 以下も）まで拾う——
  // 細かい目次を付けたいという著者の意思は柱で生かす（2026-11-20 taea 判）。直前の「目次」見出しも外す（md は無改造のまま）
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

  // 寄せられたコメント集（frontmatter に message_list: true の記事。0048 10 周年のたより・0064 20 周年のたより・0065 Ruby 30 周年 等）:
  // 「コメント」「メッセージ」「〜より」（たより・応募より・編集者より）の見出し（h2）の下の「### 名前」＋本文を、Hotlinks の対話と同じ dl（名前＝dt・本文＝dd）に組み替える。
  // 名前は見出しでなくなるので柱の目次にも並ばない。md は無改造のまま（2026-11-21 taea 案）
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

  // コードブロックの頭と尻の空行を削る: 原稿のフェンス直後・直前に空行があると、<pre> がそのまま
  // 1 行ぶんの空白として見せてしまう（約 70 記事・400 ブロック超）。中身のコードには触らない
  if (body) {
    Array.prototype.forEach.call(body.querySelectorAll('pre > code'), function (code) {
      var first = code.firstChild, last = code.lastChild;
      if (first && first.nodeType === 3) first.nodeValue = first.nodeValue.replace(/^(?:[ \t]*\n)+/, '');
      if (last && last.nodeType === 3) last.nodeValue = last.nodeValue.replace(/\n(?:[ \t]*\n)+$/, '\n');
    });
  }

  // インタビューの収録メモ（聞き手 / 語り手 / 日にち…）を色箱に。md では対話と同じ素の定義リストなので、
  // 「最初の dt が『聞き手』」を目印にする（約 47 記事。md は無改造のまま）
  if (body) {
    Array.prototype.forEach.call(body.querySelectorAll('dl'), function (dl) {
      var dt = dl.querySelector('dt');
      if (dt && dl.firstElementChild === dt && dt.textContent.trim().indexOf('聞き手') === 0) dl.classList.add('rec-note');
    });
  }

  var tocs = [document.getElementById('toc'), document.getElementById('side-toc')].filter(Boolean);
  if (body && tocs.length) {
    var hs = body.querySelectorAll(deepToc ? 'h2, h3, h4, h5, h6' : 'h2, h3');
    // 見出しが二つあれば柱に目次を出す（0001 bbs の二つのスレッド・2026-11-28 taea 判。それまでは三つから）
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
      watchCurrent(hs, tocs);
    }
  }

  // いま読んでいる節を目次で示す（Issue #93）。画面の上から 120px の線より上に頭が来た最後の見出しを「いま」とし、
  // 両方の目次の li に .is-current を付け替える。目次の項目を押した時もスクロールで飛ぶので同じ道筋で付く。
  // 柱の目次が長くて枠の中で転がる時は、いまの項目が枠の外に出ないよう枠だけ転がす（窓は動かさない）
  function watchCurrent(hs, tocs) {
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

// 4) トップの本棚（proto/a/shelf.js の移植）
//    ① 横スクロール: ← → ボタン + 端フェードの出し入れ（自動流しはしない——静けさの掟）
//    ② 背表紙 hover / focus で号の概要ポップ。データは Liquid が焼いた #shelf-data（_plugins/home_data.rb 由来）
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
    scroller.classList.toggle('at-end', x >= max - 4);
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
  pop.className = 'shelf-pop';
  pop.setAttribute('aria-hidden', 'true');
  document.body.appendChild(pop);
  var hideTimer;

  function el(tag, cls, text) {
    var n = document.createElement(tag);
    n.className = cls;
    if (text) n.textContent = text;
    return n;
  }

  function show(spine) {
    var d = issues[spine.getAttribute('data-key')];
    if (!d) return;
    clearTimeout(hideTimer);
    pop.textContent = '';
    var photo = el('span', 'pop-photo' + (d.photo ? '' : ' pop-tile'), d.photo ? '' : d.tile);
    if (d.photo) {
      // 写真はポップを開いた瞬間に src を差す（棚ぜんぶの写真を先読みしない）
      var img = document.createElement('img');
      img.alt = '';
      img.src = imagesBase + d.photo;
      photo.appendChild(img);
    }
    var body = el('span', 'pop-body');
    body.appendChild(el('span', 'pop-date', d.date));
    body.appendChild(el('span', 'pop-title', d.title));
    if (d.articles) body.appendChild(el('span', 'pop-articles', d.articles));
    pop.appendChild(photo);
    pop.appendChild(body);
    pop.classList.add('show');
    var r = spine.getBoundingClientRect();
    var w = pop.offsetWidth;
    var h = pop.offsetHeight;
    var left = Math.min(Math.max(r.left + r.width / 2 - w / 2, 16), window.innerWidth - w - 16);
    var top = r.top - h - 14;
    if (top < 8) top = r.bottom + 14;   // 上に収まらない時は下へ
    pop.style.left = left + 'px';
    pop.style.top = top + 'px';
  }
  function hide() { hideTimer = setTimeout(function () { pop.classList.remove('show'); }, 120); }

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
  scroller.addEventListener('scroll', function () { if (!pinned) pop.classList.remove('show'); }, { passive: true });

  // 検分用の裏口（ヘッドレススクショ用）: ?scroll=800 で棚を送った状態に / ?pop=0053 でその号のポップを開いたまま
  var ms = location.search.match(/scroll=(\d+)/);
  if (ms) scroller.scrollLeft = +ms[1];
  var mp = location.search.match(/pop=([\w-]+)/);
  if (mp) {
    var target = shelf.querySelector('.spine[data-key="' + mp[1] + '"]');
    if (target) { pinned = true; show(target); clearTimeout(hideTimer); }
  }
})();

// ---------- 配色スイッチ（Issue #7） ----------
// 状態の正は <html data-theme>（'light' / 'dark'、無し = 自動 = OS に合わせる）。
// 初回の当て込みは renewal_head.html のインラインスクリプト（描画前）。ここは押した時の付け替えと
// radiogroup の作法（aria-checked・roving tabindex・矢印キー）だけを受け持つ
(function () {
  var KEY = 'rubima-theme';
  var root = document.documentElement;
  var radios = Array.prototype.slice.call(document.querySelectorAll('.theme-seg [role="radio"]'));
  if (!radios.length) return;
  var ORDER = ['light', 'system', 'dark'];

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
  // 別のタブで切り替えたら、こっちのタブも追いかける
  window.addEventListener('storage', function (e) {
    if (e.key !== KEY) return;
    if (e.newValue === 'light' || e.newValue === 'dark') root.setAttribute('data-theme', e.newValue);
    else root.removeAttribute('data-theme');
    sync();
  });
  sync();
})();

// ---------- ヘッダのドロップダウン（Issue #3） ----------
// 広い画面は CSS だけ（hover / focus-within）。狭幅（≤900px）は hover が無いので、親リンクのタップで
// .nav-drop に .is-open を付け外す。この時は親リンクで一覧へ飛ばない（パネル底の「一覧へ」が出口）。
// パネルの外をタップ / Esc / 広い画面へ戻ったら閉じる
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

// ---------- 狭幅のメニュー（Issue #20） ----------
// ≤900px はナビをヘッダ下のパネルに畳み、ボタンで .site-header に .is-menu-open を付け外す。
// パネルの外をタップ / Esc / 広い画面へ戻ったら閉じる。Esc で閉じた時はボタンへ焦点を戻す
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

// ---------- 柱の一番上の題（Issue #93） ----------
// 柱（.article-rail）は top: 40px で sticky。本文の列（#article-main）の頭が 40px の線より上へ去ったら
// 「貼り付いた」とみなして .is-stuck を付け、題を出す。題を押すとページの先頭へ（動きを減らす設定なら一瞬で）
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

// 6) トップのヒーローのスライドショー（Issue #29-1）
//    号内記事の冒頭写真（hero_image があれば表紙を 1 枚目）を 6 秒ごとにふわっと入れ替える。
//    5 秒を超えて勝手に動くものには止める手段が要る（WCAG 2.2.2）ので一時停止ボタンを付け、
//    マウスを乗せている間・キーボードで中に居る間・タブが裏にある間も止める。
//    OS の「視差効果を減らす」の人には最初から止めて出す（再生ボタンで回せる）
(function () {
  var show = document.querySelector('.hero-show');
  if (!show) return;
  var slides = show.querySelectorAll('.hero-slide');
  var controls = show.querySelector('.hero-controls');
  if (slides.length < 2 || !controls) return;
  var caps = show.querySelectorAll('.hero-cap > p');
  var dots = show.querySelectorAll('.hero-dot');
  var toggle = show.querySelector('.hero-toggle');
  var INTERVAL = 6000;
  var reduce = window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches;
  var cur = 0, timer = null, userPaused = reduce, hovering = false;

  function go(n) {
    [slides, caps, dots].forEach(function (list) {
      if (list[cur]) list[cur].classList.remove('is-active');
      if (list[n]) list[n].classList.add('is-active');
    });
    slides[cur].setAttribute('tabindex', '-1');
    slides[cur].setAttribute('aria-hidden', 'true');
    slides[n].removeAttribute('tabindex');
    slides[n].removeAttribute('aria-hidden');
    dots[cur].removeAttribute('aria-current');
    dots[n].setAttribute('aria-current', 'true');
    cur = n;
  }

  function sync() {
    clearInterval(timer);
    timer = null;
    if (!userPaused && !hovering && !document.hidden) {
      timer = setInterval(function () { go((cur + 1) % slides.length); }, INTERVAL);
    }
    show.classList.toggle('is-paused', userPaused);
    toggle.setAttribute('aria-label', userPaused ? '再生' : '一時停止');
  }

  toggle.addEventListener('click', function () { userPaused = !userPaused; sync(); });
  Array.prototype.forEach.call(dots, function (dot, n) {
    dot.addEventListener('click', function () { go(n); sync(); });   // 選んだ 1 枚から数え直す
  });
  var fig = show.querySelector('figure');
  fig.addEventListener('mouseenter', function () { hovering = true; sync(); });
  fig.addEventListener('mouseleave', function () { hovering = false; sync(); });
  // キーボードで写真のリンクに居る間だけ止める（再生ボタンを押した直後にフォーカスで止まらないように、操作部は除く）
  fig.addEventListener('focusin', function () { hovering = true; sync(); });
  fig.addEventListener('focusout', function () { hovering = false; sync(); });
  document.addEventListener('visibilitychange', sync);

  controls.hidden = false;
  sync();
})();

// 7) バックナンバー一覧の年の目次（Issue #37）
// 記事の柱の目次（2 の watchCurrent）と同じ数え方: 画面の上から 120px の線より上に頭が来た最後の年の段を「いま」とし、
// 柱の li に .is-current を付ける。一番上ではまだどの段も線を越えないので、最初の年を灯しておく。
// 狭幅では目次が頭の一列に畳まれ、灯しは CSS で消える（付け替え自体は害が無いので止めない）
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
    // 一番下まで来たら最後の年（段が短くて線まで上がり切らない年を取りこぼさない）
    if (window.innerHeight + window.scrollY >= document.documentElement.scrollHeight - 2) idx = heads.length - 1;
    if (idx === current) return;
    current = idx;
    lis.forEach(function (li, i) { li.classList.toggle('is-current', i === idx); });
    // 柱が枠の中で転がる時は、いまの年が枠の外に出ないよう枠だけ転がす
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

// 8) 号の写真帯の一時停止・再生。動くのは JS が操作を有効にした後から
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

  // 写真の列は「半分」を二つ並べて半分ずつ送るので、半分が窓より狭いとループの終わりに右端が空く
  // （縦長の写真の号・広い画面。0048 号・1920px で最大 約 214px。PR #111 のレビュー 4 件目）。
  // 写真が読めてから半分の幅を測り、窓に届くまで半分の中身を繰り返して足す。速さは写真一枚あたりで据え置く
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

// ---------- るびまガチャ（Issue #141） ----------
// 記事末尾のおすすめ欄で、最新号の代わりにランダムな号を見せる。
// Jekyll がビルド時に焼いた JSON（#gacha-data）から1本引いて差し替える。JS 無しでは最新号のまま
(function () {
  var el = document.getElementById('rubima-gacha');
  var src = document.getElementById('gacha-data');
  if (!el || !src) return;
  var volumes;
  try { volumes = JSON.parse(src.textContent); } catch (e) { return; }
  var current = el.getAttribute('data-current') || '';
  var base = el.getAttribute('data-base') || '';
  var pool = volumes.filter(function (v) { return v.n !== current; });
  if (!pool.length) return;
  var v = pool[Math.floor(Math.random() * pool.length)];

  var a = document.createElement('a');
  a.className = 'reco-gacha';
  a.href = base + v.u;

  if (v.p) {
    var wrap = document.createElement('div');
    wrap.className = 'reco-gacha-img';
    var img = document.createElement('img');
    img.src = base + '/images/' + v.p;
    if (v.s) img.style.objectPosition = v.s;
    img.alt = '';
    img.loading = 'lazy';
    wrap.appendChild(img);
    a.appendChild(wrap);
  }

  // 号数は _includes/volume_num.html と同じ組み（頭の 0 は薄墨・数字大・号小）
  var hd = document.createElement('p');
  hd.className = 'reco-gacha-header';
  var vn = document.createElement('span');
  vn.className = 'vol-num';
  var digits = document.createElement('span');
  digits.className = 'vol-num-digits';
  var lead = v.n.match(/^0*/)[0];
  if (lead.length === v.n.length) lead = lead.slice(1);
  if (lead) {
    var zero = document.createElement('span');
    zero.className = 'vol-num-zero';
    zero.textContent = lead;
    digits.appendChild(zero);
  }
  digits.appendChild(document.createTextNode(v.n.slice(lead.length)));
  var go = document.createElement('span');
  go.className = 'vol-num-go';
  go.textContent = '号';
  vn.appendChild(digits);
  vn.appendChild(go);
  var lb = document.createElement('span');
  lb.className = 'reco-gacha-label';
  lb.textContent = 'Rubima Random Pick';
  hd.appendChild(vn);
  hd.appendChild(lb);
  a.appendChild(hd);

  var date = document.createElement('p');
  date.className = 'reco-gacha-date';
  date.textContent = v.d;
  a.appendChild(date);

  if (v.t) {
    var desc = document.createElement('p');
    desc.className = 'reco-gacha-desc';
    desc.textContent = v.t;
    a.appendChild(desc);
  }

  el.textContent = '';
  el.appendChild(a);
})();

// ---------- 本文の外部リンクを新しいタブで（Issue #133） ----------
// 本文（.post-body。記事・号の目次原稿・FAQ 等。記事の著者枠の紹介文 .article-body も）の中で、るびまの外へ出るリンクだけに
// target="_blank" rel="noopener noreferrer" を付ける。サイト内（相対パス・同じホスト・本家の magazine.rubyist.net の絶対 URL）と
// mailto: 等は従来どおり。md は無改造のまま。原稿に target が書いてあればそれを尊重する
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
