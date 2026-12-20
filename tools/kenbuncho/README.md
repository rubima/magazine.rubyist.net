# るびま検分帳（編集部と共有する版）

リニューアル版の全ページを編集部で見て回り、気づいたことをコメントで残す帳面（Issue #128）。
https://rubima-kenbuncho.igiari.workers.dev/ （GitHub でログイン。rubima org のメンバーだけ）

- 左に号の一覧、右に一ページ一枚のカード（画面写真・staging と本家へのリンク・リンク切れ・コメント欄）
- **コメント一件 = Issue 一件**。コメントを書くと rubima-renewal に `検分帳` ラベルの Issue が立つ
- **Issue が閉じるとコメントが「対応済み」になる**（閉じ方は問わない。手で閉じても、PR の `closes #N` で閉じてもよい。開き直すと「未対応」に戻る）
- コメントには画面写真を貼れる（貼り付けかドロップ）。本人は編集・削除ができる（削除すると Issue は not planned で閉じる）
- 絞り込み: 未対応あり / 自分のコメント / リンク切れあり / まだ見ていない
- 「見た」の印は**編集者ごと**（自分がどこまで見たかが号の一覧に出る。ほかの人の印はカードに名前が並ぶだけ）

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
bundle exec jekyll serve --port 4011 --skip-initial-build --no-watch &     # 別のウィンドウでもよい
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

## 直したページだけ送り直す（リンク切れ）

記事のリンクを直して `renewal` にマージしたら、そのページの「リンク切れ」だけを送り直す。撮り直しの材料は要らない。

```bash
git switch renewal && git pull
bundle exec ruby tools/kenbuncho/relink.rb --since HEAD~1             # マージコミットで変わった記事
bundle exec ruby tools/kenbuncho/relink.rb articles/0043/_posts/….md  # 記事を名指しで
```

- `--dry-run` を付けると、ページごとの「切れている / 要確認」の数がどう変わるかだけ見せる（D1 に書かない）
- 書き換えるのは `pages.links` だけ。画面写真・警告・ページの一覧はそのまま（新しく足したページは撮り直しで入る）
- web.archive.org は node の fetch に 429 を返すので、写しへ張り替えたリンクは「要確認」に残る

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

Cloudflare の画面はよく作り替わる。下は 2026-12 に実際に通した道（文言が違っていたら、近い名前を探す）。

1. Cloudflare のダッシュボード → **Zero Trust** を開く。初めてならチーム名を決めて Free プランを選ぶ（チーム名は `<チーム名>.cloudflareaccess.com` になる。
   確かめる場所は Zero Trust → Settings → Team domain。いまは `igiari`）
2. GitHub に OAuth App を作る（ログインのボタン用。Issue を立てる GitHub App とは別物）: rubima org の Settings → Developer settings → OAuth Apps → New OAuth App
   - Homepage URL: `https://<チーム名>.cloudflareaccess.com`
   - Authorization callback URL: `https://<チーム名>.cloudflareaccess.com/cdn-cgi/access/callback`
   - 作ったら Client ID を控え、Client secret を生成する
3. Zero Trust → **Integrations → Identity providers** → Add → **GitHub** に、Client ID（欄の名前は App ID）と Client secret を入れる。
   Finish の前に **finish setup** のリンクを押して GitHub の認可を済ませる（Organization access の `rubima` にチェックが付いていること）。保存したら Test で確かめる
4. Workers & Pages → `rubima-kenbuncho` → **Access** のタブ → **Protect this Worker behind Access**。
   Scope は **All traffic**（Previews only だと本番が素通しになる）。ポリシーはいったん出来合いの **Cloudflare account** を選ぶ（Email domain は選ばない）
5. Zero Trust → Access controls → **Applications** → `rubima-kenbuncho - Cloudflare Workers` を開く:
   - **Create new policy**: 名前 `rubima org`、Action **Allow**、Include **GitHub Organization** = `rubima`（Team は空）。出来たら `Cloudflare account members` は外す
   - **Login methods** のタブ: **GitHub だけ**にする（4 の出来合いを選ぶと Cloudflare のアカウントでのログインに固定されている）
   - 保存する
6. 同じ Applications で、もう一つアプリを足す（Access の外に出す口）: Create new application → Self-hosted and private → **Public DNS**
   - 的は `rubima-kenbuncho.igiari.workers.dev` のパス `img/*` と `webhook/github` の二つ
   - ポリシーは Action **Bypass**、Include **Everyone**（Allow にするとログインを求められて届かない）。
     **この Bypass を 5 のアプリ（Worker まるごと）に付けない**。付けると検分帳がログイン無しで開く
7. Worker に教える:
   ```bash
   cd tools/kenbuncho
   npx wrangler secret put ACCESS_TEAM_DOMAIN     # <チーム名>
   npx wrangler secret put ACCESS_AUD             # アプリの Audience (AUD) Tag。5 のアプリの Details にある。
                                                  # ログイン画面へ飛ばされる URL の kid= の値も同じもの
   npx wrangler secret put ADMIN_EMAILS           # 管理する人のメール（カンマ区切り）
   ```
8. 外から確かめる（ログイン無しで）: `/` と `/api/bootstrap` と `/shots/…` は 302（ログイン画面へ）、`/img/zzz.png` は 404、`POST /webhook/github` は 401 なら狙いどおり

編集者に案内する時: 初めて開くと GitHub の認可画面が出る。**Authorize** を押す（org の一覧の Request / Grant は押さなくてよい）。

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
- **GitHub でログインしたのに「That account does not have access.」と出る時**は、まず Access のポリシーの保存漏れを疑う。
  Zero Trust → Access controls → Applications → `rubima-kenbuncho - Cloudflare Workers` を開き、ポリシーに `rubima org` が付いていること・
  Login methods が GitHub になっていることを見て、**保存し直す**（初回の設定の時、保存し直したら通った。設定を変えた後の保存が抜けていたらしい）。
  それでも弾かれるなら Zero Trust の Access のログ（Logs の中の Access authentication logs）で、弾かれた人の記録（どのポリシーに落ちたか）を見る。
  本人が rubima org のメンバーでない・別の GitHub アカウントで入っている、もここで分かる
- **Access の JWT にあるのはメールだけ**。表示名と GitHub の ID は、画面右上の名前のボタンから本人が直す
