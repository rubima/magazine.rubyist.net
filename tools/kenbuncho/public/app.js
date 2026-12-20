// るびま検分帳（編集部と共有する版）の画面。素の JS 一本・ビルド無し。
// 左の号の一覧から一号を選ぶと、その号のページのカードが並ぶ。カードの右がコメント欄。
// 行き先は # で持つ: #v0042（号）・#c123（コメント。Issue の本文からここへ来る）
(() => {
  const $ = (s, el = document) => el.querySelector(s);
  const h = (tag, attrs = {}, ...kids) => {
    const el = document.createElement(tag);
    for (const [k, v] of Object.entries(attrs)) {
      if (v == null || v === false) continue;
      if (k === "class") el.className = v;
      else if (k.startsWith("on")) el.addEventListener(k.slice(2), v);
      else el.setAttribute(k, v === true ? "" : v);
    }
    for (const kid of kids.flat(Infinity)) if (kid != null && kid !== false) el.append(kid.nodeType ? kid : document.createTextNode(String(kid)));
    return el;
  };
  const volLabel = (v) => (/^\d+$/.test(v) ? `${v} 号` : v);
  const when = (iso) => new Date(iso).toLocaleString("ja-JP", { month: "numeric", day: "numeric", hour: "2-digit", minute: "2-digit" });

  let me = null;
  let config = {};
  let pages = [];
  let byId = new Map();
  let comments = [];          // 消したものは入っていない
  let checks = [];            // {page, by, mine}
  let filter = "all";
  let vol = null;             // いま開いている号
  let target = null;          // #c123 で名指しされたコメント
  const drafts = new Map();   // ページの id → { text, images: [id] }（新しいコメントの書きかけ）

  async function call(method, path, body, raw) {
    const init = { method, headers: {} };
    if (raw) { init.body = raw; init.headers["Content-Type"] = raw.type; }
    else if (body !== undefined) { init.body = JSON.stringify(body); init.headers["Content-Type"] = "application/json"; }
    const res = await fetch(path, init);
    const data = await res.json().catch(() => ({}));
    if (!res.ok) throw new Error(data.error || (res.status === 401 ? "ログインが切れました。開き直してください" : `うまくいきませんでした（${res.status}）`));
    return data;
  }

  // ---- 数える ----
  const commentsOf = (id) => comments.filter((c) => c.page === id);
  const openOf = (id) => commentsOf(id).filter((c) => c.status === "open").length;
  const seenByMe = (id) => checks.some((k) => k.page === id && k.mine);
  const rotOf = (p) => ({
    dead: p.links.filter((l) => l.state === "dead" && l.kind !== "img").length,
    img: p.links.filter((l) => l.state === "dead" && l.kind === "img").length,
    unsure: p.links.filter((l) => l.state !== "dead").length,
  });
  const match = (p) => {
    if (filter === "open") return openOf(p.id) > 0;
    if (filter === "mine") return commentsOf(p.id).some((c) => c.mine);
    if (filter === "rot") { const r = rotOf(p); return r.dead + r.img > 0; }
    if (filter === "unseen") return !seenByMe(p.id);
    return true;
  };
  const shown = () => pages.filter(match);

  // ---- 頭と号の一覧 ----
  function drawTop() {
    const open = comments.filter((c) => c.status === "open").length;
    const done = comments.length - open;
    const seen = pages.filter((p) => seenByMe(p.id)).length;
    $("#tally").replaceChildren(
      h("span", {}, "未対応 ", h("b", {}, open)), h("span", {}, "対応済み ", h("b", {}, done)),
      h("span", {}, "自分が見た ", h("b", {}, seen), ` / ${pages.length} ページ`));
    const btn = $("#me");
    btn.hidden = false;
    btn.textContent = `${me.name}${me.github ? `（${me.github}）` : ""} ✎`;
  }

  function drawIndex() {
    const list = shown();
    const vols = [...new Set(list.map((p) => p.vol))];
    if (!vols.includes(vol)) vol = vols[0] ?? null;
    $("#index").replaceChildren(...(vols.length ? vols.map((v) => {
      const all = pages.filter((p) => p.vol === v);
      const open = all.reduce((n, p) => n + openOf(p.id), 0);
      const seen = all.filter((p) => seenByMe(p.id)).length;
      return h("a", { href: `#v${v}`, "aria-current": v === vol ? "true" : null, class: seen === all.length ? "all-seen" : null,
        onclick: (e) => { e.preventDefault(); openVol(v, true); } },
        volLabel(v),
        h("span", { class: "n" }, open ? h("span", { class: "open", title: "未対応のコメント" }, open) : null, h("span", { class: "seen", title: "自分が見たページ" }, `${seen}/${all.length}`)));
    }) : [h("p", { class: "none" }, "当てはまる号がありません")]));
    // 開いている号が一覧の見える所に来るように（一覧だけを動かす。ページは動かさない）
    const cur = $('#index a[aria-current="true"]');
    const box = $("#index");
    if (cur && (cur.offsetTop < box.scrollTop || cur.offsetTop + cur.offsetHeight > box.scrollTop + box.clientHeight)) box.scrollTop = cur.offsetTop - box.clientHeight / 2;
  }

  function openVol(v, push) {
    vol = v;
    if (push) history.replaceState(null, "", `#v${v}`);
    drawIndex();
    drawList();
    window.scrollTo(0, 0);
  }

  // ---- カード ----
  function linkify(text) {
    const out = [];
    let last = 0;
    for (const m of text.matchAll(/https?:\/\/[^\s<>"'）」]+/g)) {
      out.push(text.slice(last, m.index), h("a", { href: m[0], target: "_blank", rel: "noopener noreferrer" }, m[0]));
      last = m.index + m[0].length;
    }
    out.push(text.slice(last));
    return out;
  }

  function people(p) {
    if (!p.authors.length) return null;
    return h("div", { class: "people" }, "書いた人: ", p.authors.map((a, i) => [i ? "・" : "", h("b", {}, a.name || "（名前なし）"), a.role ? h("span", { class: "role" }, a.role) : null]));
  }

  function rotBox(p) {
    const r = rotOf(p);
    if (!(r.dead + r.unsure + r.img)) return null;
    const rows = [
      ...p.links.filter((l) => l.state === "dead" && l.kind === "img").map((l) => linkRow(l, "読めない画像")),
      ...p.links.filter((l) => l.state === "dead" && l.kind !== "img").map((l) => linkRow(l, "切れている")),
      ...p.links.filter((l) => l.state !== "dead").map((l) => linkRow(l, l.kind === "img" ? "画像・要確認" : "要確認")),
    ];
    return h("details", { class: "rot", open: r.dead + r.img > 0 && r.dead + r.img <= 6 },
      h("summary", {},
        r.dead ? h("b", { class: "dead" }, `リンク切れ ${r.dead}`) : null,
        r.img ? h("b", { class: "dead" }, `読めない画像 ${r.img}`) : null,
        r.unsure ? h("span", { class: "unsure" }, `要確認 ${r.unsure}`) : null),
      h("ul", {}, rows));
  }
  function linkRow(l, label) {
    const isUrl = /^https?:\/\//.test(l.url);
    return h("li", {},
      h("span", { class: `tag ${l.state === "dead" ? "dead" : "unsure"}` }, label),
      h("span", { class: "what" }, isUrl ? h("a", { href: l.url, target: "_blank", rel: "noopener noreferrer" }, l.url) : l.url),
      h("span", { class: "why" }, [l.note, l.text && l.text !== l.url ? `「${l.text}」` : ""].filter(Boolean).join(" ／ ")));
  }

  function warnBox(p) {
    const ws = p.warnings.filter((w) => !/読めない画像/.test(w.msg));
    if (!ws.length) return null;
    return h("details", { class: "warns" },
      h("summary", {}, `機械の検査のメモ ${ws.length} 件`),
      h("ul", {}, ws.map((w) => h("li", { class: w.level }, h("span", { class: "from" }, w.from), w.msg))));
  }

  function pics(ids, onRemove) {
    return h("div", { class: "pics" }, ids.map((id) => h("div", { class: "pic" },
      h("button", { type: "button", class: "thumb", "aria-label": "貼った画面写真を大きく見る", onclick: () => lightbox(`/img/${id}`) }, h("img", { src: `/img/${id}`, alt: "", loading: "lazy" })),
      onRemove ? h("button", { type: "button", class: "del", "aria-label": "この画面写真を外す", onclick: () => onRemove(id) }, "×") : null)));
  }

  // 書く枠（新しいコメントと、コメントの編集で共用）。store = { text, images }
  function editor(store, { submitLabel, onSubmit, onCancel, placeholder }) {
    const state = h("p", { class: "state", "aria-live": "polite" });
    const say = (msg, error) => { state.textContent = msg; state.classList.toggle("is-error", Boolean(error)); };
    const area = h("textarea", { placeholder, "aria-label": "コメント" });
    area.value = store.text;
    area.addEventListener("input", () => { store.text = area.value; });
    const picsHost = h("div", {});
    const drawPics = () => picsHost.replaceChildren(pics(store.images, (id) => { store.images = store.images.filter((x) => x !== id); drawPics(); }));
    drawPics();
    const submit = h("button", { type: "submit", class: "primary" }, submitLabel);
    async function addFiles(files) {
      const imgs = [...files].filter((f) => /^image\/(png|jpeg|webp|gif)$/.test(f.type));
      if (!imgs.length) return false;
      submit.disabled = true;
      for (const f of imgs) {
        say("画像を上げています…");
        try {
          const r = await call("POST", "/api/images", undefined, f);
          store.images = [...store.images, r.id];
          drawPics();
          say("");
        } catch (e) { say(e.message, true); }
      }
      submit.disabled = false;
      return true;
    }
    const form = h("form", { class: "form", onsubmit: async (e) => {
      e.preventDefault();
      if (!area.value.trim()) { say("コメントを書いてください", true); return; }
      submit.disabled = true;
      say("保存しています…");
      try { await onSubmit({ body: area.value.trim(), images: store.images }); }
      catch (err) { say(err.message, true); submit.disabled = false; }
    } },
      area, picsHost,
      h("div", { class: "row" }, submit, onCancel ? h("button", { type: "button", onclick: onCancel }, "やめる") : null),
      h("p", { class: "hint" }, "画面写真は貼り付け（⌘V）か、この枠へドロップ"),
      state);
    area.addEventListener("paste", (e) => {
      const files = e.clipboardData?.files;
      if (files && [...files].some((f) => /^image\//.test(f.type))) { e.preventDefault(); addFiles(files); }
    });
    form.addEventListener("dragover", (e) => { if ([...(e.dataTransfer?.items || [])].some((i) => i.kind === "file")) { e.preventDefault(); form.classList.add("is-drop"); } });
    form.addEventListener("dragleave", (e) => { if (!form.contains(e.relatedTarget)) form.classList.remove("is-drop"); });
    form.addEventListener("drop", (e) => { form.classList.remove("is-drop"); if (e.dataTransfer?.files?.length) { e.preventDefault(); addFiles(e.dataTransfer.files); } });
    return form;
  }

  function commentEl(c, p) {
    const el = h("div", { class: `comment is-${c.status}${target === c.id ? " is-target" : ""}`, id: `c${c.id}` });
    const state = h("p", { class: "state", "aria-live": "polite" });
    const fail = (e) => { state.textContent = e.message; state.classList.add("is-error"); };
    const replace = (next) => { comments = comments.map((x) => (x.id === c.id ? next : x)); refresh(p); };
    const draw = () => {
      el.replaceChildren(
        h("div", { class: "c-head" },
          h("b", {}, c.by), c.github ? h("span", {}, c.github) : null,
          h("span", {}, when(c.at), c.edited ? "（編集済み）" : ""),
          h("span", { class: `badge ${c.status}` }, c.status === "open" ? "未対応" : "対応済み")),
        h("div", { class: "c-body" }, linkify(c.body)),
        pics(c.images),
        h("div", { class: "c-meta" },
          c.issue ? h("a", { href: `https://github.com/${config.repo}/issues/${c.issue}`, target: "_blank", rel: "noopener" }, `Issue #${c.issue} ↗`)
            : h("span", {}, config.issues ? "Issue を立てています…（少し後に付きます）" : "Issue はまだ立ちません（GitHub とのつなぎが未設定）"),
          c.issue && c.pending ? h("span", {}, "Issue への反映待ち") : null,
          c.pr ? h("a", { href: `https://github.com/${config.repo}/pull/${c.pr}`, target: "_blank", rel: "noopener" }, `PR #${c.pr} で対応 ↗`) : null),
        h("div", { class: "c-actions" },
          h("button", { type: "button", onclick: async (e) => {
            e.currentTarget.disabled = true;
            try { replace(await call("PATCH", `/api/comments/${c.id}`, { status: c.status === "open" ? "done" : "open" })); } catch (err) { fail(err); e.currentTarget.disabled = false; }
          } }, c.status === "open" ? "対応済みにする" : "未対応に戻す"),
          c.mine || me.admin ? h("button", { type: "button", onclick: edit }, "編集") : null,
          c.mine || me.admin ? h("button", { type: "button", class: "danger", onclick: async (e) => {
            if (!confirm("このコメントを消しますか？（Issue は「対応しない」で閉じます）")) return;
            e.currentTarget.disabled = true;
            try { await call("DELETE", `/api/comments/${c.id}`); comments = comments.filter((x) => x.id !== c.id); refresh(p); } catch (err) { fail(err); e.currentTarget.disabled = false; }
          } }, "削除") : null),
        state);
    };
    const edit = () => {
      const store = { text: c.body, images: [...c.images] };
      el.replaceChildren(editor(store, { submitLabel: "直しを保存", onCancel: draw,
        onSubmit: async (b) => replace(await call("PATCH", `/api/comments/${c.id}`, b)) }));
      $("textarea", el).focus();
    };
    draw();
    return el;
  }

  function side(p) {
    const cs = commentsOf(p.id);
    const seen = seenByMe(p.id);
    const others = checks.filter((k) => k.page === p.id && !k.mine).map((k) => k.by);
    if (!drafts.has(p.id)) drafts.set(p.id, { text: "", images: [] });
    return h("div", { class: "side" },
      h("div", { class: "seen-row" },
        h("button", { type: "button", class: "seen-btn", "aria-pressed": String(seen), onclick: async (e) => {
          e.currentTarget.disabled = true;
          try {
            await call(seen ? "DELETE" : "PUT", `/api/checks/${encodeURIComponent(p.id)}`);
            checks = seen ? checks.filter((k) => !(k.page === p.id && k.mine)) : [...checks, { page: p.id, by: me.name, mine: true }];
          } catch (err) { alert(err.message); }
          refresh(p);
        } }, seen ? "✓ 見た" : "見た"),
        others.length ? h("span", {}, `ほかに見た人: ${others.join("・")}`) : null),
      cs.length ? h("div", { class: "comments" }, cs.map((c) => commentEl(c, p))) : null,
      editor(drafts.get(p.id), { submitLabel: "コメントする", placeholder: "気づいたこと（例: 2 段落目のリンクが切れている／書いた人の名前が違う）",
        onSubmit: async (b) => {
          const c = await call("POST", "/api/comments", { page: p.id, ...b });
          drafts.set(p.id, { text: "", images: [] });
          comments = [...comments, c];
          refresh(p);
        } }));
  }

  function card(p) {
    return h("article", { class: `card${openOf(p.id) ? " has-open" : ""}`, id: `p-${p.id}`, "data-id": p.id },
      h("div", { class: "main" },
        h("div", { class: "head" }, h("span", { class: `kind ${p.kind}` }, p.kind === "volume" ? "号のページ" : "記事"), h("h3", {}, p.title || p.id)),
        h("div", { class: "links" },
          h("a", { href: config.staging + p.url, target: "_blank", rel: "noopener" }, "リニューアル版（staging）で開く ↗"),
          h("a", { href: config.live + p.url, target: "_blank", rel: "noopener" }, "本家で開く ↗")),
        h("div", { class: "body" },
          p.shot ? h("button", { type: "button", class: "shot", "aria-label": "画面写真を大きく見る", onclick: () => lightbox(`/${p.shot}`) }, h("img", { src: `/${p.shot}`, alt: "", loading: "lazy" }))
            : h("div", { class: "shot none" }, "画面写真なし"),
          h("div", { class: "facts" }, people(p), rotBox(p), warnBox(p)))),
      side(p));
  }

  // 一枚のカードと数を描き直す（書きかけのほかのカードは触らない）
  function refresh(p) {
    drawTop();
    drawIndex();
    const old = document.getElementById(`p-${p.id}`);
    if (!old) return;
    old.replaceWith(card(p));   // 絞り込みから外れても、その場では消さない（押したカードが急に消えると迷う）
  }

  function drawList() {
    const list = shown().filter((p) => p.vol === vol);
    if (!list.length) { $("#list").replaceChildren(h("p", { class: "empty" }, pages.length ? "この絞り込みに当てはまるページはありません" : "ページの一覧がまだ入っていません")); return; }
    $("#list").replaceChildren(h("section", { class: "vol" }, h("h2", {}, volLabel(vol), h("small", {}, `${list.length} ページ`)), list.map(card)));
  }

  // ---- 大きく見る ----
  function lightbox(src) { $("#lb-img").src = src; $("#lightbox").hidden = false; $("#lb-close").focus(); }
  const closeLightbox = () => { $("#lightbox").hidden = true; $("#lb-img").removeAttribute("src"); };
  $("#lb-close").addEventListener("click", closeLightbox);
  $("#lightbox").addEventListener("click", (e) => { if (e.target.id === "lightbox") closeLightbox(); });
  document.addEventListener("keydown", (e) => { if (e.key === "Escape") closeLightbox(); });

  // ---- 絞り込み ----
  for (const b of document.querySelectorAll("[data-filter]")) {
    b.addEventListener("click", () => {
      filter = b.dataset.filter;
      for (const o of document.querySelectorAll("[data-filter]")) o.setAttribute("aria-pressed", String(o === b));
      drawIndex();
      drawList();
    });
  }

  // ---- 名前 ----
  const dialog = $("#profile");
  $("#me").addEventListener("click", () => {
    const f = $("#profile-form");
    f.elements.name.value = me.name;
    f.elements.github.value = me.github || "";
    $("#profile-state").textContent = "";
    dialog.showModal();
  });
  $("#profile-cancel").addEventListener("click", () => dialog.close());
  $("#profile-form").addEventListener("submit", async (e) => {
    e.preventDefault();
    const f = e.currentTarget;
    try {
      me = await call("PATCH", "/api/me", { name: f.elements.name.value, github: f.elements.github.value });
      dialog.close();
      location.reload();   // 自分のコメントに出ている名前も替わるので読み直す
    } catch (err) { $("#profile-state").textContent = err.message; }
  });

  // ---- # の行き先 ----
  function go() {
    const hash = decodeURIComponent(location.hash.slice(1));
    if (/^c\d+$/.test(hash)) {
      const c = comments.find((x) => x.id === Number(hash.slice(1)));
      const p = c && byId.get(c.page);
      if (p) {
        target = c.id;
        vol = p.vol;
        drawIndex();
        drawList();
        document.getElementById(hash)?.scrollIntoView({ block: "center" });
        return;
      }
    }
    if (hash.startsWith("v") && pages.some((p) => p.vol === hash.slice(1))) vol = hash.slice(1);
    drawIndex();
    drawList();
  }
  window.addEventListener("hashchange", go);

  // ---- はじめ ----
  call("GET", "/api/bootstrap").then((data) => {
    me = data.me;
    config = data.config;
    pages = data.pages;
    byId = new Map(pages.map((p) => [p.id, p]));
    comments = data.comments;
    checks = data.checks;
    const shotAt = data.meta.generated_at ? new Date(data.meta.generated_at).toLocaleDateString("ja-JP") : null;
    $("#batch").textContent = `${new Set(pages.map((p) => p.vol)).size} 号 ・ ${pages.length} ページ${shotAt ? ` ・ ${shotAt} 撮影` : ""}`;
    drawTop();
    go();
  }).catch((e) => {
    $("#batch").textContent = "";
    $("#note").textContent = e.message;
    $("#note").classList.add("is-error");
    $("#list").replaceChildren(h("p", { class: "empty" }, "読み込めませんでした。開き直してみてください"));
  });
})();
