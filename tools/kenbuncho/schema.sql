-- るびま検分帳の D1（Issue #128）。何度流しても同じ結果になる（IF NOT EXISTS）。
--   npx wrangler d1 execute rubima-kenbuncho --remote --file schema.sql

-- ページの一覧。撮り直しのたびに publish.rb が入れ替える（コメントは page_id の文字列で結ぶので消えない）
CREATE TABLE IF NOT EXISTS pages (
  id        TEXT PRIMARY KEY,        -- 例: 0042-0042-FukuokaRubyKaigi01Report / 0042-index
  vol       TEXT NOT NULL,           -- 号（0042 / RubyKaja / backnumber …）
  kind      TEXT NOT NULL,           -- volume / article
  url       TEXT NOT NULL,           -- /articles/0042/0042-FukuokaRubyKaigi01Report.html
  title     TEXT,
  authors   TEXT NOT NULL DEFAULT '[]',   -- JSON: [{name, github, role}]（guests は role: "登場" を付けて同じ並びに）
  warnings  TEXT NOT NULL DEFAULT '[]',   -- JSON: [{from, level, msg}]
  links     TEXT NOT NULL DEFAULT '[]',   -- JSON: 本文のリンク切れと読めない画像 [{kind: link|img, url, text, state: dead|unsure, note}]（tools/review/links.mjs）
  shot      TEXT,                    -- R2 の鍵（shots/<id>.jpg）
  shot_at   TEXT,
  sort      INTEGER NOT NULL DEFAULT 0
);
CREATE INDEX IF NOT EXISTS pages_vol ON pages (vol, sort);

-- コメント。一件につき Issue を一件立てる。status は Issue の open / closed の写し
CREATE TABLE IF NOT EXISTS comments (
  id            INTEGER PRIMARY KEY AUTOINCREMENT,
  page_id       TEXT NOT NULL,
  author_email  TEXT NOT NULL,
  body          TEXT NOT NULL,
  status        TEXT NOT NULL DEFAULT 'open',   -- open（未対応）/ done（対応済み）
  issue_number  INTEGER,                         -- まだ立っていなければ NULL（cron がやり直す）
  issue_dirty   INTEGER NOT NULL DEFAULT 0,      -- 1 = Issue へ写し損ねた変更がある（cron がやり直す）
  resolved_pr   INTEGER,                         -- Issue を閉じた PR の番号（分かれば）
  created_at    TEXT NOT NULL,
  updated_at    TEXT NOT NULL,
  deleted_at    TEXT
);
CREATE INDEX IF NOT EXISTS comments_page ON comments (page_id);
CREATE UNIQUE INDEX IF NOT EXISTS comments_issue ON comments (issue_number) WHERE issue_number IS NOT NULL;

-- コメントに貼った画像。中身は R2（img/<id>）。id は推測できない乱数で、/img/<id> は Access の外から読める
-- （Issue の本文に画像を出すため）
CREATE TABLE IF NOT EXISTS comment_images (
  id            TEXT PRIMARY KEY,
  comment_id    INTEGER,             -- 貼った時点では NULL。コメントを保存した時に結ぶ
  uploader      TEXT NOT NULL,
  content_type  TEXT NOT NULL,
  created_at    TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS comment_images_comment ON comment_images (comment_id);

-- 編集者の名簿。初めて開いた時に勝手にできる。表示名と GitHub の ID は本人が画面で直せる
CREATE TABLE IF NOT EXISTS editors (
  email       TEXT PRIMARY KEY,
  name        TEXT NOT NULL,
  github      TEXT,
  created_at  TEXT NOT NULL
);

-- 「見た」の印（編集者ごと・ページごと）
CREATE TABLE IF NOT EXISTS checks (
  page_id     TEXT NOT NULL,
  email       TEXT NOT NULL,
  checked_at  TEXT NOT NULL,
  PRIMARY KEY (page_id, email)
);

-- 雑記（撮影時刻など）
CREATE TABLE IF NOT EXISTS meta (
  key    TEXT PRIMARY KEY,
  value  TEXT
);
