# るびま検分帳（編集部と共有する版）

リニューアル版の全ページを編集部で見て回り、気づいたことをコメントで残す帳面（Issue #128）。
https://rubima-kenbuncho.igiari.workers.dev/ （GitHub でログイン。rubima org のメンバーだけ）

- 左に号の一覧、右に一ページ一枚の札（画面写真・staging と本家へのリンク・リンク切れ・コメント欄）
- **コメント一件 = Issue 一件**。コメントを書くと rubima-renewal に `検分帳` ラベルの Issue が立つ
- Issue が閉じるとコメントが「対応済み」になる。PR に `closes #N` を書いて `renewal` にマージすれば勝手に切り替わる
- コメントには画面写真を貼れる（貼り付けかドロップ）。本人は編集・削除ができる（削除すると Issue は not planned で閉じる）
- 絞り込み: 未対応あり / 自分のコメント / リンク切れあり / まだ見ていない
- 「見た」の印（編集者ごと）で、どこまで見たかが号の一覧に出る

リニューアルが済んだら、このディレクトリごと撤去する（サイトのビルドには関わらない。`tools` は Jekyll の exclude）。

## 組み立て

| 部品 | 役割 |
|---|---|
| Worker `rubima-kenbuncho`（`src/`） | 画面（`public/`。素の HTML / CSS / JS・ビルド無し）と API。1 時間ごとの cron で Issue と突き合わせ |
| D1 `rubima-kenbuncho`（`schema.sql`） | ページの一覧・コメント・貼った画像の台帳・編集者の名簿・「見た」の印 |
| R2 `rubima-kenbuncho` | 画面写真（`shots/`）と、コメントに貼った画像（`img/`） |
| Cloudflare Access | ログイン（GitHub・rubima org）。Worker は Access の印（JWT）を自分でも確かめる |
| GitHub App `rubima-kenbuncho` | Issue を立てる・直す・閉じる。Issue が閉じた知らせ（webhook）を送ってくる |

Access の外に出している口は二つだけ:

- `/img/<乱数>` … コメントに貼った画像。Issue の本文に出すため（名前は 40 桁の乱数で、推測できない）
- `/webhook/github` … GitHub からの知らせ。GitHub の署名で確かめる

## 撮り直し（ページの一覧・画面写真・リンク切れを入れ替える）

`renewal` に大きな直しが入った時に。コメントと「見た」の印は消えない。

```bash
bundle exec jekyll build
bundle exec jekyll serve --port 4011 --skip-initial-build --no-watch &     # 別の窓でもよい
bundle exec ruby tools/review/pages.rb --all > tmp/review/pages.json       # 全号（RubyKaja 込み）
node tools/review/shoot.mjs tmp/review/pages.json tmp/review/kenbun --base http://localhost:4011 --thumb   # 90 分ほど
node tools/review/links.mjs tmp/review/pages.json tmp/review/links.json    # 外部のリンクを叩くので 1 時間ほど（二度目からは続きだけ）
ruby tools/kenbuncho/publish.rb                                            # D1 と R2 に送って Worker を出す
```

- 一部だけ撮り直す: `shoot.mjs … --thumb --only <id>,<id>`
- 外部のリンクを確かめ直す: `tmp/review/linkcache.json` を消してから `links.mjs`
- Worker だけ出し直す: `ruby tools/kenbuncho/publish.rb --deploy-only`

リンク切れの見方（`links.mjs`）: 本文の `<a href>` と `<img src>` を見る。サイト内は `_site` に実物があるかで確実に分かる。
外部は実際に取りに行き、404 / 410・ドメインが無い・つながらないものを「切れている」、
時間切れ・403・5xx・よそのサイトへの転送などを「要確認」とする（機械では決めきれないので人が見る）。

## 手元で動かす

```bash
cd tools/kenbuncho
printf 'DEV_USER_EMAIL=dev@example.com\nADMIN_EMAILS=dev@example.com\n' > .dev.vars   # 手元だけの裏口（localhost でしか効かない）
ruby publish.rb --local          # 手元の D1 / R2 に一覧を入れる
npx wrangler dev --port 8799     # http://localhost:8799/
```

`x-dev-user: other@example.com` のヘッダで別の人になれる。GitHub の設定が無い間、コメントは「Issue 待ち」のまま貯まる。

## 初回の設定（画面操作。一度だけ）

### 1. Cloudflare Access（ログイン）

1. Cloudflare のダッシュボード → **Zero Trust** を開く。初めてならチーム名を決めて Free プランを選ぶ（チーム名は `<チーム名>.cloudflareaccess.com` になる）
2. GitHub に OAuth App を作る: rubima org の Settings → Developer settings → OAuth Apps → New OAuth App
   - Homepage URL: `https://<チーム名>.cloudflareaccess.com`
   - Authorization callback URL: `https://<チーム名>.cloudflareaccess.com/cdn-cgi/access/callback`
   - 作ったら Client ID を控え、Client secret を生成する
3. Zero Trust → Settings → Authentication → Login methods → Add new → **GitHub** に、Client ID と Client secret を入れる
4. Workers & Pages → `rubima-kenbuncho` → Settings → Domains & Routes → `workers.dev` の行 → **Enable Cloudflare Access**。
   出てくる **Audience (AUD) Tag** を控える
5. Zero Trust → Access → Applications に `rubima-kenbuncho` ができているので、ポリシーを直す:
   Action **Allow**、Include は **GitHub organization = `rubima`**。ログイン方法は GitHub だけにする（One-time PIN は外す）
6. 同じ Applications で、もう一つ Self-hosted のアプリを足す（Access の外に出す口）:
   - ドメイン `rubima-kenbuncho.igiari.workers.dev`、パスは `img/*` と `webhook/github` の二つ
   - ポリシーは Action **Bypass**、Include **Everyone**
7. Worker に教える:
   ```bash
   cd tools/kenbuncho
   npx wrangler secret put ACCESS_TEAM_DOMAIN     # <チーム名>
   npx wrangler secret put ACCESS_AUD             # 4 で控えた AUD
   npx wrangler secret put ADMIN_EMAILS           # 管理する人のメール（カンマ区切り）
   ```

### 2. GitHub App（Issue とのつなぎ）

1. rubima org の Settings → Developer settings → GitHub Apps → New GitHub App
   - GitHub App name: `rubima-kenbuncho`、Homepage URL: `https://rubima-kenbuncho.igiari.workers.dev/`
   - Webhook: Active、URL `https://rubima-kenbuncho.igiari.workers.dev/webhook/github`、Secret は `openssl rand -hex 32` の値
   - Repository permissions: **Issues: Read and write**、**Pull requests: Read-only**（Issue を閉じた PR の番号を引く）
   - Subscribe to events: **Issues**
   - Where can this GitHub App be installed: Only on this account
2. 作ったら **App ID** を控え、**Generate a private key** で `.pem` を落とす
3. Install App → rubima → Only select repositories → `rubima-renewal`。入れた後の URL の末尾の数字が **Installation ID**
4. Worker に教える:
   ```bash
   cd tools/kenbuncho
   npx wrangler secret put GITHUB_APP_ID
   npx wrangler secret put GITHUB_APP_INSTALLATION_ID
   npx wrangler secret put GITHUB_WEBHOOK_SECRET
   npx wrangler secret put GITHUB_APP_PRIVATE_KEY < ~/Downloads/<落とした>.pem
   ```
5. rubima-renewal に `検分帳` ラベルを作る（`gh label create 検分帳 --repo rubima/rubima-renewal`）

## 罠

- **画面のファイルも Worker を通している**（`run_worker_first`）。Access の設定が無い間は何も出さない（503）。Access を外しても中身は漏れない
- **無料枠は一回の起動で外への要求が 50 回まで**。cron の突き合わせは一回 12 件 + 最近動いた Issue 100 件に抑えてある。貯まったぶんは次の回に回る
- **コメントの状態の正本は Issue**。検分帳で切り替えると Issue も閉じる / 開く。GitHub に届かなかった変更は `issue_dirty` を立てて cron がやり直す
- **GitHub の .pem は PKCS#1**（`BEGIN RSA PRIVATE KEY`）。WebCrypto は PKCS#8 しか読まないので `src/github.js` が包んでいる。変換は要らない
- **Access の JWT にあるのはメールだけ**。表示名と GitHub の ID は、画面右上の名前のボタンから本人が直す
