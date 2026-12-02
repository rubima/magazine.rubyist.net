// Cloudflare Access の印（JWT）を確かめて、誰が来たかを返す。
// Access を通った要求には Cf-Access-Jwt-Assertion が付く。署名・宛先（aud）・発行元・期限を見る。
// 設定（ACCESS_TEAM_DOMAIN / ACCESS_AUD）が無い時は誰も通さない（Access を掛ける前に中身が漏れないように）。

const b64urlToBytes = (s) => {
  const b = atob(s.replace(/-/g, "+").replace(/_/g, "/").padEnd(Math.ceil(s.length / 4) * 4, "="));
  return Uint8Array.from(b, (c) => c.charCodeAt(0));
};
const b64urlToJson = (s) => JSON.parse(new TextDecoder().decode(b64urlToBytes(s)));

let keyCache = { at: 0, team: "", keys: new Map() };   // kid -> CryptoKey（1 時間おきに取り直す）

async function accessKeys(team, force = false) {
  if (!force && keyCache.team === team && Date.now() - keyCache.at < 3600_000 && keyCache.keys.size) return keyCache.keys;
  const res = await fetch(`https://${team}.cloudflareaccess.com/cdn-cgi/access/certs`);
  if (!res.ok) throw new Error(`Access の鍵を取れない（HTTP ${res.status}）`);
  const { keys } = await res.json();
  const map = new Map();
  for (const jwk of keys || []) {
    map.set(jwk.kid, await crypto.subtle.importKey("jwk", jwk, { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" }, false, ["verify"]));
  }
  keyCache = { at: Date.now(), team, keys: map };
  return map;
}

// 返り値: { email } / 通せない時は { error, status }
export async function whoIs(request, env) {
  const url = new URL(request.url);
  // 手元（wrangler dev）だけの裏口。.dev.vars の DEV_USER_EMAIL。本番の名前では効かない
  if (env.DEV_USER_EMAIL && ["localhost", "127.0.0.1"].includes(url.hostname)) {
    return { email: (request.headers.get("x-dev-user") || env.DEV_USER_EMAIL).toLowerCase() };
  }
  const team = env.ACCESS_TEAM_DOMAIN;
  const aud = env.ACCESS_AUD;
  if (!team || !aud) return { error: "Cloudflare Access がまだ設定されていません（ACCESS_TEAM_DOMAIN / ACCESS_AUD）", status: 503 };

  const token = request.headers.get("Cf-Access-Jwt-Assertion");
  if (!token) return { error: "ログインが要ります（Cloudflare Access を通っていません）", status: 401 };
  const parts = token.split(".");
  if (parts.length !== 3) return { error: "ログインの印が壊れています", status: 401 };
  try {
    const header = b64urlToJson(parts[0]);
    const payload = b64urlToJson(parts[1]);
    if (header.alg !== "RS256") return { error: "ログインの印の形式が違います", status: 401 };
    let keys = await accessKeys(team);
    if (!keys.has(header.kid)) keys = await accessKeys(team, true);   // 鍵が替わった直後
    const key = keys.get(header.kid);
    if (!key) return { error: "ログインの印の鍵が見つかりません", status: 401 };
    const ok = await crypto.subtle.verify("RSASSA-PKCS1-v1_5", key, b64urlToBytes(parts[2]), new TextEncoder().encode(`${parts[0]}.${parts[1]}`));
    if (!ok) return { error: "ログインの印が合いません", status: 401 };
    const auds = Array.isArray(payload.aud) ? payload.aud : [payload.aud];
    if (!auds.includes(aud)) return { error: "ログインの印の宛先が違います", status: 401 };
    if (payload.iss !== `https://${team}.cloudflareaccess.com`) return { error: "ログインの印の発行元が違います", status: 401 };
    if (!payload.exp || payload.exp * 1000 < Date.now()) return { error: "ログインの期限が切れました。開き直してください", status: 401 };
    if (!payload.email) return { error: "ログインの印にメールがありません", status: 401 };
    return { email: String(payload.email).toLowerCase() };
  } catch (e) {
    return { error: `ログインを確かめられません（${e.message}）`, status: 401 };
  }
}
