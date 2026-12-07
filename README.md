# kinoko1943 Home Page Source

自分の別ハンドルkinoko1943のホームページのソースコードです．

https://kinoko1943.org

記事は [Typst](https://typst.app/) で書き，[pandoc](https://pandoc.org/) で Markdown に変換してから
Jekyll（[jekyll-theme-chirpy](https://github.com/cotes2020/jekyll-theme-chirpy) 7.5）でサイトにしています．
ビルドとデプロイは GitHub Actions が行い，Cloudflare Workers の静的アセットとして配信しています．

## 記事を書く

`content/posts/YYYY-MM-DD-slug.typ` を作ります．`slug` が URL（`/posts/slug/`）になります．
先頭にフロントマターを Typst の `metadata` で書きます．

```typst
#metadata((
  title: "記事のタイトル",
  date: "2026-12-07 12:00:00 +0900",
  author: "kinoko1943",
  categories: ("linux",),
)) <frontmatter>

== 最初の見出し

本文．*強調*，`code`，#link("https://example.com")[リンク]．

#image("/assets/img/example.png", alt: "画像の説明")
```

本文は pandoc が読める素直な Typst で書きます（見出し，リスト，`#link`，`#image`，コードブロック，`#table`，`#quote(block: true)` など）．
レイアウト用の関数やパッケージはサイトには反映されません．
画像は `assets/img/` に置き，`/assets/img/...` の絶対パスで参照します．

書けたら main に push するか PR を出せば，CI がビルドします．main に入ると自動でデプロイされます．

## ローカルでビルドする

必要なもの：Ruby（bundler），typst 0.15 以上，pandoc 3.9 以上

```bash
bundle install

# docs/ にサイト一式をビルド
LANG=C.UTF-8 ruby scripts/build.rb

# 確認用サーバー（http://localhost:4000）
LANG=C.UTF-8 ruby scripts/build.rb --posts && bundle exec jekyll serve
```

`scripts/build.rb` は次の順に処理します．

1. `content/posts/*.typ` のフロントマターを `typst eval` で読み，本文を pandoc で Markdown に変換して `_posts/` に書き出す
2. `bundle exec jekyll build` で `docs/` にサイトを生成する
3. AI エージェント向けの Markdown と `llms.txt` を `docs/` に書き出す

`_posts/` と `docs/` は生成物なので git には入れません．

## AI エージェント向けの配信

- 各記事の Markdown 版：`https://kinoko1943.org/posts/<slug>/index.md`
- 記事一覧：[`https://kinoko1943.org/llms.txt`](https://kinoko1943.org/llms.txt)

## CI とセキュリティ

| ワークフロー | 内容 |
|------|-----------|
| `.github/workflows/deploy-workers.yml` | push と PR ごとにビルド．main では Cloudflare Workers にデプロイ |
| `.github/workflows/security.yml` | push，PR，毎週月曜に gitleaks（秘密情報のスキャン）と bundler-audit（gem の脆弱性チェック） |
| `.github/dependabot.yml` | GitHub Actions と gem の更新を毎週チェック |

- `_headers` で CSP，HSTS，`X-Content-Type-Options` などのセキュリティヘッダーを付けています
- Actions は SHA で固定し，pandoc と gitleaks はチェックサムを確認してから使っています
- デプロイには リポジトリの Secrets の `CLOUDFLARE_API_TOKEN` と `CLOUDFLARE_ACCOUNT_ID` を使います

## ライセンス

このリポジトリはコードと記事本文で別のライセンスを適用しています．

| 対象 | ライセンス |
|------|-----------|
| ソースコード（`_includes/`, `_layouts/`, `_sass/`, `assets/css/`, `assets/js/`, `scripts/` など） | [MIT License](LICENSE) |
| 記事本文・画像（`content/posts/`, `_tabs/`, `assets/img/`） | [CC BY 4.0](LICENSE-CONTENT) |

テーマとして [jekyll-theme-chirpy](https://github.com/cotes2020/jekyll-theme-chirpy)
(Copyright (c) 2019 Cotes Chung, MIT License) を使用しており，
その一部ファイルを複製・改変して本リポジトリに含めています．
該当ファイルの一覧は [LICENSE](LICENSE) を参照してください．
