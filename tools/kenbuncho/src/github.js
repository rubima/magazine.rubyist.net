// GitHub App として Issue を立てる・直す・閉じる。webhook の署名を確かめる。
// 秘密: GITHUB_APP_ID / GITHUB_APP_INSTALLATION_ID / GITHUB_APP_PRIVATE_KEY（GitHub がくれる .pem そのまま）/ GITHUB_WEBHOOK_SECRET

const enc = new TextEncoder();
const b64url = (bytes) => btoa(String.fromCharCode(...bytes)).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
const b64urlStr = (s) => b64url(enc.encode(s));

export const githubReady = (env) => Boolean(env.GITHUB_APP_ID && env.GITHUB_APP_INSTALLATION_ID && env.GITHUB_APP_PRIVATE_KEY);

// DER の長さ
function derLen(n) {
  if (n < 0x80) return [n];
  if (n < 0x100) return [0x81, n];
  return [0x82, n >> 8, n & 0xff];
}
// GitHub の .pem は PKCS#1（BEGIN RSA PRIVATE KEY）。WebCrypto は PKCS#8 しか読まないので包む
export function pemToPkcs8(pem) {
  const pkcs1 = /BEGIN RSA PRIVATE KEY/.test(pem);
  const body = Uint8Array.from(atob(pem.replace(/-----[^-]+-----/g, "").replace(/\s+/g, "")), (c) => c.charCodeAt(0));
  if (!pkcs1) return body;   // BEGIN PRIVATE KEY（PKCS#8）ならそのまま
  const algo = [0x30, 0x0d, 0x06, 0x09, 0x2a, 0x86, 0x48, 0x86, 0xf7, 0x0d, 0x01, 0x01, 0x01, 0x05, 0x00];   // rsaEncryption
  const octet = [0x04, ...derLen(body.length), ...body];
  const inner = [0x02, 0x01, 0x00, ...algo, ...octet];
  return Uint8Array.from([0x30, ...derLen(inner.length), ...inner]);
}

let signKey = null;
let tokenCache = { token: "", exp: 0 };

async function appJwt(env) {
  signKey ||= await crypto.subtle.importKey("pkcs8", pemToPkcs8(env.GITHUB_APP_PRIVATE_KEY), { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" }, false, ["sign"]);
  const now = Math.floor(Date.now() / 1000);
  const head = b64urlStr(JSON.stringify({ alg: "RS256", typ: "JWT" }));
  const body = b64urlStr(JSON.stringify({ iat: now - 60, exp: now + 540, iss: String(env.GITHUB_APP_ID) }));
  const sig = await crypto.subtle.sign("RSASSA-PKCS1-v1_5", signKey, enc.encode(`${head}.${body}`));
  return `${head}.${body}.${b64url(new Uint8Array(sig))}`;
}

const apiBase = (env) => env.GITHUB_API || "https://api.github.com";
const baseHeaders = { Accept: "application/vnd.github+json", "X-GitHub-Api-Version": "2022-11-28", "User-Agent": "rubima-kenbuncho" };

async function installationToken(env) {
  if (tokenCache.token && tokenCache.exp - Date.now() > 120_000) return tokenCache.token;
  const res = await fetch(`${apiBase(env)}/app/installations/${env.GITHUB_APP_INSTALLATION_ID}/access_tokens`, {
    method: "POST", headers: { ...baseHeaders, Authorization: `Bearer ${await appJwt(env)}` },
  });
  if (!res.ok) throw new Error(`GitHub App の鍵札を取れない（HTTP ${res.status} ${(await res.text()).slice(0, 200)}）`);
  const j = await res.json();
  tokenCache = { token: j.token, exp: Date.parse(j.expires_at) };
  return j.token;
}

async function gh(env, method, path, body) {
  const res = await fetch(`${apiBase(env)}${path}`, {
    method,
    headers: { ...baseHeaders, Authorization: `Bearer ${await installationToken(env)}`, ...(body ? { "Content-Type": "application/json" } : {}) },
    body: body ? JSON.stringify(body) : undefined,
  });
  if (!res.ok) throw new Error(`GitHub ${method} ${path} → HTTP ${res.status} ${(await res.text()).slice(0, 200)}`);
  return res.status === 204 ? null : res.json();
}

const repoPath = (env) => `/repos/${env.GITHUB_REPO}`;

export const createIssue = (env, { title, body }) =>
  gh(env, "POST", `${repoPath(env)}/issues`, { title, body, labels: [env.ISSUE_LABEL] });

// patch: { title?, body?, state?: "open"|"closed", state_reason?: "completed"|"not_planned"|"reopened" }
export const updateIssue = (env, number, patch) => gh(env, "PATCH", `${repoPath(env)}/issues/${number}`, patch);

export const getIssue = (env, number) => gh(env, "GET", `${repoPath(env)}/issues/${number}`);

// 検分帳のラベルの Issue を、最近動いた順に（突き合わせ用）
export const listLabeledIssues = (env, page = 1) =>
  gh(env, "GET", `${repoPath(env)}/issues?labels=${encodeURIComponent(env.ISSUE_LABEL)}&state=all&sort=updated&direction=desc&per_page=100&page=${page}`);

// Issue を閉じた PR の番号（マージされたもの）。分からなければ null
export async function closingPr(env, number) {
  try {
    const [owner, name] = env.GITHUB_REPO.split("/");
    const q = `query($owner:String!,$name:String!,$number:Int!){repository(owner:$owner,name:$name){issue(number:$number){closedByPullRequestsReferences(first:5,includeClosedPrs:true){nodes{number merged}}}}}`;
    const j = await gh(env, "POST", "/graphql", { query: q, variables: { owner, name, number } });
    const nodes = j?.data?.repository?.issue?.closedByPullRequestsReferences?.nodes || [];
    return (nodes.find((n) => n.merged) || null)?.number ?? null;
  } catch {
    return null;
  }
}

// webhook の署名（X-Hub-Signature-256: sha256=<hex>）
export async function verifyWebhook(env, request, rawBody) {
  const secret = env.GITHUB_WEBHOOK_SECRET;
  const given = request.headers.get("X-Hub-Signature-256") || "";
  if (!secret || !given.startsWith("sha256=")) return false;
  const key = await crypto.subtle.importKey("raw", enc.encode(secret), { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
  const mac = new Uint8Array(await crypto.subtle.sign("HMAC", key, enc.encode(rawBody)));
  const hex = [...mac].map((b) => b.toString(16).padStart(2, "0")).join("");
  const a = enc.encode(hex);
  const b = enc.encode(given.slice(7));
  if (a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) diff |= a[i] ^ b[i];
  return diff === 0;
}
