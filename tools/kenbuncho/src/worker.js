// るびま検分帳（編集部と共有する版・Issue #128）の Worker。画面（public/）と API を一つで出す。
//
//   GET    /api/bootstrap          … 自分・ページの一覧・コメント・「見た」の印をまとめて
//   POST   /api/comments           … コメントを書く（Issue が一件立つ）
//   PATCH  /api/comments/:id       … 本文・画像を直す（本人か管理者）／ 未対応・対応済みを切り替える（誰でも）
//   DELETE /api/comments/:id       … 消す（本人か管理者。Issue は not planned で閉じる）
//   POST   /api/images             … 画像を上げる（本文が画像そのもの）
//   PUT / DELETE /api/checks/:page … 「見た」の印
//   PATCH  /api/me                 … 表示名と GitHub の ID
//   GET    /shots/<id>.jpg         … ページの画面写真（R2）
//   --- ここから下は Cloudflare Access の外（Access 側で Bypass を張る。README.md）---
//   GET    /img/<id>               … コメントに貼った画像（推測できない名前。Issue の本文から読めるように）
//   POST   /webhook/github         … Issue が閉じた・開き直された知らせ（GitHub の署名で確かめる）
//
// コメント一件 = Issue 一件。status（open / done）は Issue の open / closed の写しで、正本は GitHub。

import { whoIs } from "./access.js";
import { githubReady, createIssue, updateIssue, listLabeledIssues, closingPr, verifyWebhook } from "./github.js";

const json = (data, status = 200) => new Response(JSON.stringify(data), { status, headers: { "Content-Type": "application/json; charset=utf-8", "Cache-Control": "no-store" } });
const fail = (status, error) => json({ error }, status);
const now = () => new Date().toISOString();

const IMAGE_TYPES = { "image/png": "png", "image/jpeg": "jpg", "image/webp": "webp", "image/gif": "gif" };
const MAX_IMAGE = 10 * 1024 * 1024;
const MAX_BODY = 10_000;

const isAdmin = (env, email) => String(env.ADMIN_EMAILS || "").toLowerCase().split(",").map((s) => s.trim()).filter(Boolean).includes(email);

// ---- 編集者 ----

async function editorOf(env, request, email) {
  let row = await env.DB.prepare("SELECT email, name, github FROM editors WHERE email = ?").bind(email).first();
  if (row) return row;
  // 初めての人。Access が知っている名前があれば借りる（無ければメールの @ より前）
  let name = email.split("@")[0];
  let github = null;
  try {
    const token = request.headers.get("Cf-Access-Jwt-Assertion");
    if (token && env.ACCESS_TEAM_DOMAIN) {
      const res = await fetch(`https://${env.ACCESS_TEAM_DOMAIN}.cloudflareaccess.com/cdn-cgi/access/get-identity`, { headers: { Cookie: `CF_Authorization=${token}` } });
      if (res.ok) {
        const id = await res.json();
        if (typeof id.name === "string" && id.name.trim()) name = id.name.trim().slice(0, 60);
        const login = id.github_login || id.login || id.idp_login;
        if (typeof login === "string" && /^[A-Za-z0-9-]{1,39}$/.test(login)) github = login;
      }
    }
  } catch { /* 名前が借りられなくても困らない */ }
  await env.DB.prepare("INSERT OR IGNORE INTO editors (email, name, github, created_at) VALUES (?, ?, ?, ?)").bind(email, name, github, now()).run();
  return { email, name, github };
}

// ---- Issue との行き来 ----

const pageSlug = (page) => (page?.url || "").split("/").pop().replace(/\.html$/, "") || page?.id || "?";

function issueTitle(comment, page) {
  const first = comment.body.split("\n").map((l) => l.trim()).find(Boolean) || "";
  const head = [...first].slice(0, 40).join("") + ([...first].length > 40 ? "…" : "");
  return `[検分] ${pageSlug(page)}: ${head}`;
}

function issueBody(env, comment, page, editor, images) {
  const lines = [comment.body.trim(), ""];
  for (const img of images) lines.push(`![貼った画面写真](${env.PUBLIC_BASE}/img/${img.id})`, "");
  lines.push("---");
  if (page) {
    lines.push(`- ページ: **${page.title || page.id}**（${page.kind === "volume" ? "号のページ" : "記事"}）`);
    lines.push(`- [staging で開く](${env.STAGING_BASE}${page.url}) ／ [本家で開く](${env.LIVE_BASE}${page.url}) ／ [検分帳で開く](${env.PUBLIC_BASE}/#c${comment.id})`);
  } else {
    lines.push(`- ページ: ${comment.page_id}（一覧から外れたページ） ／ [検分帳で開く](${env.PUBLIC_BASE}/#c${comment.id})`);
  }
  lines.push(`- 書いた人: ${editor?.name || "?"}${editor?.github ? `（GitHub: ${editor.github}）` : ""}`);
  lines.push("", `<!-- kenbuncho comment ${comment.id} -->`);
  return lines.join("\n");
}

// コメントの今の姿を Issue に写す（立てる・書き換える・閉じる・開き直す）。失敗したら issue_dirty を立てて cron に任せる
async function pushToIssue(env, id) {
  const c = await env.DB.prepare("SELECT * FROM comments WHERE id = ?").bind(id).first();
  if (!c) return null;
  if (!githubReady(env)) {
    await env.DB.prepare("UPDATE comments SET issue_dirty = 1 WHERE id = ?").bind(id).run();
    return c;
  }
  try {
    if (c.deleted_at) {
      if (c.issue_number) await updateIssue(env, c.issue_number, { state: "closed", state_reason: "not_planned" });
    } else {
      const page = await env.DB.prepare("SELECT id, kind, url, title FROM pages WHERE id = ?").bind(c.page_id).first();
      const editor = await env.DB.prepare("SELECT name, github FROM editors WHERE email = ?").bind(c.author_email).first();
      const { results: images } = await env.DB.prepare("SELECT id FROM comment_images WHERE comment_id = ? ORDER BY created_at").bind(id).all();
      const title = issueTitle(c, page);
      const body = issueBody(env, c, page, editor, images);
      if (!c.issue_number) {
        const issue = await createIssue(env, { title, body });
        c.issue_number = issue.number;
        await env.DB.prepare("UPDATE comments SET issue_number = ? WHERE id = ?").bind(issue.number, id).run();
        if (c.status === "done") await updateIssue(env, issue.number, { state: "closed", state_reason: "completed" });
      } else {
        const patch = { title, body, state: c.status === "done" ? "closed" : "open" };
        if (c.status === "done") patch.state_reason = "completed";
        await updateIssue(env, c.issue_number, patch);
      }
    }
    await env.DB.prepare("UPDATE comments SET issue_dirty = 0 WHERE id = ?").bind(id).run();
    c.issue_dirty = 0;
  } catch (e) {
    console.error(`Issue に写せない（コメント ${id}）: ${e.message}`);
    await env.DB.prepare("UPDATE comments SET issue_dirty = 1 WHERE id = ?").bind(id).run();
    c.issue_dirty = 1;
  }
  return c;
}

// Issue の状態をコメントに写す（webhook と cron から）
async function pullFromIssue(env, issue) {
  const c = await env.DB.prepare("SELECT id, status, deleted_at, issue_dirty FROM comments WHERE issue_number = ?").bind(issue.number).first();
  if (!c || c.deleted_at || c.issue_dirty) return false;   // dirty は検分帳の側の変更が先（cron が押し出す）
  const want = issue.state === "closed" ? "done" : "open";
  if (c.status === want) return false;
  const pr = want === "done" ? await closingPr(env, issue.number) : null;
  await env.DB.prepare("UPDATE comments SET status = ?, resolved_pr = ?, updated_at = ? WHERE id = ?").bind(want, pr, now(), c.id).run();
  return true;
}

// ---- 画像 ----

async function attachImages(env, commentId, ids, me, admin) {
  const want = [...new Set((Array.isArray(ids) ? ids : []).filter((s) => typeof s === "string"))].slice(0, 12);
  const { results: current } = await env.DB.prepare("SELECT id FROM comment_images WHERE comment_id = ?").bind(commentId).all();
  const have = new Set(current.map((r) => r.id));
  for (const id of want) {
    if (have.has(id)) continue;
    // 自分が上げて、まだどこにも付いていない画像だけ結べる
    await env.DB.prepare("UPDATE comment_images SET comment_id = ? WHERE id = ? AND comment_id IS NULL AND (uploader = ? OR ?)").bind(commentId, id, me, admin ? 1 : 0).run();
  }
  for (const id of have) {
    if (want.includes(id)) continue;
    await env.DB.prepare("DELETE FROM comment_images WHERE id = ?").bind(id).run();
    await env.BUCKET.delete(`img/${id}`);
  }
}

// ---- API ----

async function bootstrap(env, me, editor) {
  const [pages, comments, images, editors, checks, meta] = await env.DB.batch([
    env.DB.prepare("SELECT id, vol, kind, url, title, authors, warnings, links, shot, shot_at FROM pages ORDER BY sort"),
    env.DB.prepare("SELECT id, page_id, author_email, body, status, issue_number, issue_dirty, resolved_pr, created_at, updated_at FROM comments WHERE deleted_at IS NULL ORDER BY id"),
    env.DB.prepare("SELECT id, comment_id FROM comment_images WHERE comment_id IS NOT NULL ORDER BY created_at"),
    env.DB.prepare("SELECT email, name, github FROM editors"),
    env.DB.prepare("SELECT page_id, email FROM checks"),
    env.DB.prepare("SELECT key, value FROM meta"),
  ]);
  const who = new Map(editors.results.map((e) => [e.email, e]));
  const imgs = new Map();
  for (const i of images.results) (imgs.get(i.comment_id) || imgs.set(i.comment_id, []).get(i.comment_id)).push(i.id);
  const parse = (s) => { try { return JSON.parse(s); } catch { return []; } };
  return {
    me: { name: editor.name, github: editor.github, admin: isAdmin(env, me) },
    config: { staging: env.STAGING_BASE, live: env.LIVE_BASE, repo: env.GITHUB_REPO, issues: githubReady(env) },
    meta: Object.fromEntries(meta.results.map((m) => [m.key, m.value])),
    pages: pages.results.map((p) => ({ ...p, authors: parse(p.authors), warnings: parse(p.warnings), links: parse(p.links) })),
    // メールは画面に出さない（名前と GitHub の ID だけ）
    comments: comments.results.map((c) => ({
      id: c.id, page: c.page_id, body: c.body, status: c.status, issue: c.issue_number, pending: Boolean(c.issue_dirty) || !c.issue_number,
      pr: c.resolved_pr, at: c.created_at, edited: c.updated_at !== c.created_at ? c.updated_at : null,
      by: who.get(c.author_email)?.name || "?", github: who.get(c.author_email)?.github || null, mine: c.author_email === me,
      images: imgs.get(c.id) || [],
    })),
    checks: checks.results.map((k) => ({ page: k.page_id, by: who.get(k.email)?.name || "?", mine: k.email === me })),
  };
}

async function commentOut(env, id, me) {
  const c = await env.DB.prepare("SELECT c.*, e.name, e.github FROM comments c LEFT JOIN editors e ON e.email = c.author_email WHERE c.id = ?").bind(id).first();
  if (!c) return null;
  const { results: images } = await env.DB.prepare("SELECT id FROM comment_images WHERE comment_id = ? ORDER BY created_at").bind(id).all();
  return {
    id: c.id, page: c.page_id, body: c.body, status: c.status, issue: c.issue_number, pending: Boolean(c.issue_dirty) || !c.issue_number,
    pr: c.resolved_pr, at: c.created_at, edited: c.updated_at !== c.created_at ? c.updated_at : null,
    by: c.name || "?", github: c.github || null, mine: c.author_email === me, images: images.map((i) => i.id),
  };
}

async function api(request, env, url, me) {
  const path = url.pathname;
  const method = request.method;
  const admin = isAdmin(env, me);
  const editor = await editorOf(env, request, me);

  if (path === "/api/bootstrap" && method === "GET") return json(await bootstrap(env, me, editor));

  if (path === "/api/me" && method === "PATCH") {
    const b = await request.json().catch(() => ({}));
    const name = String(b.name ?? editor.name).trim().slice(0, 60);
    const github = String(b.github ?? "").trim().replace(/^@/, "");
    if (!name) return fail(400, "表示名を入れてください");
    if (github && !/^[A-Za-z0-9-]{1,39}$/.test(github)) return fail(400, "GitHub の ID の形が違います");
    await env.DB.prepare("UPDATE editors SET name = ?, github = ? WHERE email = ?").bind(name, github || null, me).run();
    return json({ name, github: github || null, admin });
  }

  if (path === "/api/images" && method === "POST") {
    const type = (request.headers.get("Content-Type") || "").split(";")[0].trim().toLowerCase();
    const ext = IMAGE_TYPES[type];
    if (!ext) return fail(415, "貼れるのは PNG・JPEG・WebP・GIF です");
    const buf = await request.arrayBuffer();
    if (!buf.byteLength) return fail(400, "画像が空です");
    if (buf.byteLength > MAX_IMAGE) return fail(413, "画像が大きすぎます（10 MB まで）");
    const rand = [...crypto.getRandomValues(new Uint8Array(20))].map((b) => b.toString(16).padStart(2, "0")).join("");
    const id = `${rand}.${ext}`;
    await env.BUCKET.put(`img/${id}`, buf, { httpMetadata: { contentType: type } });
    await env.DB.prepare("INSERT INTO comment_images (id, comment_id, uploader, content_type, created_at) VALUES (?, NULL, ?, ?, ?)").bind(id, me, type, now()).run();
    return json({ id }, 201);
  }

  if (path === "/api/comments" && method === "POST") {
    const b = await request.json().catch(() => ({}));
    const body = String(b.body || "").trim();
    if (!body) return fail(400, "コメントを書いてください");
    if (body.length > MAX_BODY) return fail(400, "コメントが長すぎます");
    const page = await env.DB.prepare("SELECT id FROM pages WHERE id = ?").bind(String(b.page || "")).first();
    if (!page) return fail(404, "そのページは一覧にありません");
    const t = now();
    const res = await env.DB.prepare("INSERT INTO comments (page_id, author_email, body, status, issue_dirty, created_at, updated_at) VALUES (?, ?, ?, 'open', 1, ?, ?)").bind(page.id, me, body, t, t).run();
    const id = res.meta.last_row_id;
    await attachImages(env, id, b.images, me, admin);
    await pushToIssue(env, id);
    return json(await commentOut(env, id, me), 201);
  }

  const m = path.match(/^\/api\/comments\/(\d+)$/);
  if (m) {
    const id = Number(m[1]);
    const c = await env.DB.prepare("SELECT * FROM comments WHERE id = ? AND deleted_at IS NULL").bind(id).first();
    if (!c) return fail(404, "そのコメントはもうありません");
    const own = c.author_email === me || admin;

    if (method === "PATCH") {
      const b = await request.json().catch(() => ({}));
      const sets = [];
      const binds = [];
      if (b.body !== undefined || b.images !== undefined) {
        if (!own) return fail(403, "直せるのは書いた本人だけです");
        if (b.body !== undefined) {
          const body = String(b.body).trim();
          if (!body) return fail(400, "コメントを書いてください");
          if (body.length > MAX_BODY) return fail(400, "コメントが長すぎます");
          sets.push("body = ?"); binds.push(body);
        }
        if (b.images !== undefined) await attachImages(env, id, b.images, me, admin);
      }
      if (b.status !== undefined) {
        if (!["open", "done"].includes(b.status)) return fail(400, "状態は open か done です");
        sets.push("status = ?"); binds.push(b.status);
        if (b.status === "open") sets.push("resolved_pr = NULL");
      }
      sets.push("updated_at = ?", "issue_dirty = 1"); binds.push(now());
      await env.DB.prepare(`UPDATE comments SET ${sets.join(", ")} WHERE id = ?`).bind(...binds, id).run();
      await pushToIssue(env, id);
      return json(await commentOut(env, id, me));
    }

    if (method === "DELETE") {
      if (!own) return fail(403, "消せるのは書いた本人だけです");
      await env.DB.prepare("UPDATE comments SET deleted_at = ?, issue_dirty = 1 WHERE id = ?").bind(now(), id).run();
      await attachImages(env, id, [], me, admin);   // 貼った画像も片づける
      await pushToIssue(env, id);
      return json({ ok: true });
    }
  }

  const k = path.match(/^\/api\/checks\/([A-Za-z0-9_.~+-]+)$/);
  if (k && (method === "PUT" || method === "DELETE")) {
    if (method === "PUT") await env.DB.prepare("INSERT OR REPLACE INTO checks (page_id, email, checked_at) VALUES (?, ?, ?)").bind(k[1], me, now()).run();
    else await env.DB.prepare("DELETE FROM checks WHERE page_id = ? AND email = ?").bind(k[1], me).run();
    return json({ ok: true });
  }

  return fail(404, "そんな口はありません");
}

// ---- Access の外の口 ----

async function publicImage(env, id) {
  if (!/^[0-9a-f]{40}\.(png|jpg|webp|gif)$/.test(id)) return new Response("not found", { status: 404 });
  const obj = await env.BUCKET.get(`img/${id}`);
  if (!obj) return new Response("not found", { status: 404 });
  return new Response(obj.body, { headers: {
    "Content-Type": obj.httpMetadata?.contentType || "application/octet-stream",
    "Cache-Control": "public, max-age=31536000, immutable",
    "X-Content-Type-Options": "nosniff",
    "Content-Security-Policy": "default-src 'none'",
    "X-Robots-Tag": "noindex",
  } });
}

async function webhook(request, env) {
  const raw = await request.text();
  if (!(await verifyWebhook(env, request, raw))) return new Response("bad signature", { status: 401 });
  if (request.headers.get("X-GitHub-Event") !== "issues") return new Response("ignored");
  const payload = JSON.parse(raw);
  if (!["closed", "reopened"].includes(payload.action) || !payload.issue) return new Response("ignored");
  if (payload.repository?.full_name !== env.GITHUB_REPO) return new Response("ignored");
  const changed = await pullFromIssue(env, payload.issue);
  return new Response(changed ? "updated" : "no change");
}

// ---- cron: 押し出し損ねたコメントを Issue へ、Issue の状態をコメントへ ----

async function reconcile(env) {
  if (!githubReady(env)) return;
  const { results: dirty } = await env.DB.prepare("SELECT id FROM comments WHERE issue_dirty = 1 AND (deleted_at IS NULL OR issue_number IS NOT NULL) ORDER BY id LIMIT 12").all();
  for (const c of dirty) await pushToIssue(env, c.id);
  // 削除済みで Issue も立っていないものは、もう写すものが無い
  await env.DB.prepare("UPDATE comments SET issue_dirty = 0 WHERE issue_dirty = 1 AND deleted_at IS NOT NULL AND issue_number IS NULL").run();
  // 最近動いた Issue 100 件の状態を写す（無料枠は一回の起動で外への要求が 50 回までなので、欲張らない）
  const issues = await listLabeledIssues(env, 1);
  let pulls = 0;
  for (const issue of issues) {
    if (issue.pull_request) continue;
    if (await pullFromIssue(env, issue)) pulls += 1;
    if (pulls >= 15) break;   // closingPr を引くぶんの要求が要る。残りは次の回
  }
}

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    const path = url.pathname;
    try {
      if (path.startsWith("/img/") && request.method === "GET") return publicImage(env, path.slice(5));
      if (path === "/webhook/github" && request.method === "POST") return webhook(request, env);

      const who = await whoIs(request, env);
      if (who.error) {
        return path.startsWith("/api/") ? fail(who.status, who.error)
          : new Response(`るびま検分帳: ${who.error}`, { status: who.status, headers: { "Content-Type": "text/plain; charset=utf-8" } });
      }
      // 書き込みは自分の画面からだけ（よそのサイトに置いたフォームからは受けない）
      if (request.method !== "GET" && request.method !== "HEAD") {
        const origin = request.headers.get("Origin");
        if (origin && origin !== url.origin) return fail(403, "この画面の外からは書けません");
      }
      if (path.startsWith("/api/")) return await api(request, env, url, who.email);
      if (path.startsWith("/shots/")) {
        const name = path.slice(7);
        if (!/^[A-Za-z0-9_.~+-]+\.jpg$/.test(name)) return new Response("not found", { status: 404 });
        const obj = await env.BUCKET.get(`shots/${name}`);
        if (!obj) return new Response("not found", { status: 404 });
        return new Response(obj.body, { headers: { "Content-Type": "image/jpeg", "Cache-Control": "private, max-age=3600", ETag: obj.httpEtag } });
      }
      const res = await env.ASSETS.fetch(request);
      const out = new Response(res.body, res);
      out.headers.set("X-Robots-Tag", "noindex");
      out.headers.set("Cache-Control", "no-cache");
      return out;
    } catch (e) {
      console.error(e.stack || e.message);
      return path.startsWith("/api/") ? fail(500, `うまくいきませんでした（${e.message}）`) : new Response("error", { status: 500 });
    }
  },

  async scheduled(_event, env, ctx) {
    ctx.waitUntil(reconcile(env).catch((e) => console.error(`突き合わせに失敗: ${e.message}`)));
  },
};
