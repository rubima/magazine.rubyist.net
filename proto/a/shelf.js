// 本棚の振る舞い（段取り2）
// ① 横スクロール: ← → ボタン + 端フェードの出し入れ（自動流しはしない——静けさの掟）
// ② 背表紙 hover で号の概要ポップオーバー（proto: 数号ぶんは本データ、他は機械フォールバック）
(function () {
  const scroller = document.querySelector('.shelf-scroller');
  if (!scroller) return;
  const shelf = scroller.querySelector('.shelf');
  const prev = document.querySelector('.shelf-btn-prev');
  const next = document.querySelector('.shelf-btn-next');

  // --- スクロール状態に応じて端フェードとボタンを出し入れ ---
  function update() {
    const max = scroller.scrollWidth - scroller.clientWidth;
    const x = scroller.scrollLeft;
    scroller.classList.toggle('is-scrolled', x > 4);
    scroller.classList.toggle('at-end', x >= max - 4);
    prev.disabled = x <= 4;
    next.disabled = x >= max - 4;
  }
  scroller.addEventListener('scroll', update, { passive: true });
  window.addEventListener('resize', update);
  update();

  const step = () => Math.max(scroller.clientWidth * 0.7, 300);
  prev.addEventListener('click', () => scroller.scrollBy({ left: -step(), behavior: 'smooth' }));
  next.addEventListener('click', () => scroller.scrollBy({ left: step(), behavior: 'smooth' }));

  // --- 刊行年（年ゲージと同じ近似。本実装では号 index の日付から機械算出） ---
  const YEARS = {};
  [[1,3,2004],[4,12,2005],[13,17,2006],[18,21,2007],[22,24,2008],[25,28,2009],
   [29,32,2010],[33,36,2011],[37,40,2012],[41,44,2013],[45,48,2014],[49,52,2015],
   [53,55,2016],[56,57,2017],[58,58,2018],[59,60,2019],[61,61,2020],[62,62,2021],
   [63,63,2022],[64,64,2024],[65,65,2025]].forEach(([a,b,y]) => { for (let n = a; n <= b; n++) YEARS[n] = y; });

  // proto 用の見本データ（本実装では号 index の frontmatter から機械生成）
  const ISSUES = {
    '0065': { date: '2025 年 12 月発行', photo: '../../images/0065-MatsueRubyKaigi11Report/01_all.jpg',
      articles: 'Ruby リリース 30 周年に寄せて / あなたもできる「超絶技巧 Ruby 意味不明コーディング」ことはじめ / Rails Girls Nagasaki 2nd 開催レポート / ほか…' },
    '0064': { date: '2024 年 5 月発行', photo: '../../images/0064-Hotlinks/0064_hotlinks_1.jpg',
      articles: 'Rubyist Hotlinks【第 39 回】古橋貞之さん / ほか…' },
    '0061': { date: '2020 年 2 月発行', photo: '../../images/0061-Hotlinks/kokubun.jpg',
      articles: 'Rubyist Hotlinks【第 38 回】国分崇志さん / ほか…' },
    '0058': { date: '2018 年 8 月発行', photo: '../../images/0058-Hotlinks/001.JPG',
      articles: 'Rubyist Hotlinks【第 37 回】村田賢太さん / ほか…' },
    '0053': { date: '2016 年 4 月発行', photo: '../../images/0053-Hotlinks/24508921394_4b0c9389b0.jpg',
      articles: 'Rubyist Hotlinks【第 36 回】須藤功平さん / ほか…' },
    '0052': { date: '2015 年 12 月発行', photo: '../../images/0052-Hotlinks/profile.png',
      articles: 'Rubyist Hotlinks【第 35 回】島田浩二さん / ほか…' },
    'sp': { date: '2020 年 11 月発行', photo: null, title: 'RubyKaigi Takeout 2020 特集号',
      articles: 'RubyKaigi Takeout 2020 講演レポート特集' },
  };

  const pop = document.createElement('div');
  pop.className = 'shelf-pop';
  document.body.appendChild(pop);
  let hideTimer;

  function show(spine) {
    clearTimeout(hideTimer);
    const isWide = spine.classList.contains('sp-wide');
    const num = isWide ? 'sp' : spine.textContent.trim();
    const d = ISSUES[num] || {};
    const title = d.title || `Rubyist Magazine ${num} 号`;
    const date = d.date || `${YEARS[parseInt(num, 10)] || ''} 年刊行`;
    const photo = d.photo
      ? `<span class="pop-photo"><img src="${d.photo}" alt=""></span>`
      : `<span class="pop-photo pop-tile">${isWide ? '特集' : num}</span>`;
    const articles = d.articles ? `<span class="pop-articles">${d.articles}</span>` : '';
    pop.innerHTML = `${photo}<span class="pop-body"><span class="pop-date">${date}</span><span class="pop-title">${title}</span>${articles}</span>`;
    pop.classList.add('show');
    const r = spine.getBoundingClientRect();
    const w = pop.offsetWidth;
    const h = pop.offsetHeight;
    const left = Math.min(Math.max(r.left + r.width / 2 - w / 2, 16), window.innerWidth - w - 16);
    pop.style.left = left + 'px';
    pop.style.top = (r.top - h - 14) + 'px';
  }
  function hide() { hideTimer = setTimeout(() => pop.classList.remove('show'), 120); }

  shelf.addEventListener('mouseover', (e) => {
    const spine = e.target.closest('.spine');
    if (spine) show(spine);
  });
  shelf.addEventListener('mouseout', (e) => {
    if (e.target.closest('.spine')) hide();
  });
  scroller.addEventListener('scroll', () => pop.classList.remove('show'), { passive: true });

  // 検分用の裏口（ヘッドレススクショ用）: ?scroll=800 で棚を送った状態に
  const ms = location.search.match(/scroll=(\d+)/);
  if (ms) scroller.scrollLeft = +ms[1];

  // 検分用の裏口: ?lift=0053 でその号を hover 状態（浮き）に固定
  const ml = location.search.match(/lift=(\w+)/);
  if (ml) {
    const t = [...shelf.querySelectorAll('.spine')].find((s) => s.textContent.trim() === ml[1]);
    if (t) t.style.transform = 'translateY(-8px)';
  }

  // 検分用の裏口: ?pop=0053 でその号のポップを開いたまま描画
  const m = location.search.match(/pop=(\w+)/);
  if (m) {
    const target = [...shelf.querySelectorAll('.spine')].find((s) => s.textContent.trim() === m[1]);
    if (target) { show(target); clearTimeout(hideTimer); }
  }
})();
