---
name: site-maintenance
description: How to build, preview, restyle, and deploy this Typst site, and how to add a post. Use when building or previewing the site, writing a post under content/posts/, changing fonts/colours/spacing, touching scripts/, site/, _headers or the GitHub workflows, or debugging a deploy.
---

# Site maintenance

kinoko1943.org is a static site. Typst renders `content/posts/*.typ` straight to HTML; Cloudflare Workers serves the result.

## Build

Needs Ruby, typst 0.15+, pandoc 3.9+.

```bash
ruby scripts/build.rb
```

- One `typst compile --features html,bundle --format bundle site/site.typ` writes every page, the feed, the sitemap, `/assets/site.css` and `/assets/site.js`. Both features are experimental in typst: after a typst upgrade, rebuild and look at the pages before trusting it.
- typst cannot list a directory, so `build.rb` passes the post list in with `--input posts=...`.
- pandoc is used only for the copies for AI agents: `/posts/<slug>/index.md` and `/llms.txt`.
- The build writes `docs.tmp/` and swaps it into `docs/`, so a failed build keeps the old site. `docs/` is gitignored.
- Done when the command prints `Built N posts into docs/` with N equal to the number of files in `content/posts/`.

## Preview

Needs Python 3.

```bash
python3 scripts/dev.py 47815    # http://127.0.0.1:47815/
```

- Rebuilds when `content/`, `site/` (except `site/editor/`) or `assets/img/` change, and reloads the page.
- Pass a port. The default, 8000, is shared by many dev servers: a browser that once ran another app there can keep showing that app from its Service Worker.
- Binds 127.0.0.1 only. It does not check the Host header.
- `_headers` (the CSP) is applied by Cloudflare only. A font or script the CSP blocks still loads in the preview, so after adding an external origin, check `_headers` too.

## Add a post

Create `content/posts/YYYY-MM-DD-slug.typ`. The slug is the URL: `/posts/slug/`.

```typst
#metadata((
  title: "Post Title",
  date: "2026-12-07 12:00:00 +0900",
  author: "kinoko1943",
  categories: ("linux",),
)) <frontmatter>

== First section

Body. *strong*, `code`, #link("https://example.com")[link].

#image("/assets/img/example.png", alt: "what the image shows")
```

- Write plain Typst that both typst's HTML export and pandoc read: headings, lists, `#link`, `#image`, raw blocks, `#table`, `#quote(block: true)`. Layout functions and packages do not reach the site.
- Images live in `assets/img/` and are referenced by the absolute path `/assets/img/...`.
- A raw block with language `mermaid` is drawn as a diagram in the browser.
- The title comes from the metadata. A leading heading that repeats it shows the title twice.
- Done when the build passes and the post appears on the home page of the preview.

## Change the look

Everything adjustable is a CSS variable `--<style>-<prop>` in `site/theme.css`, in three blocks: shared (fonts, sizes, spacing), dark colours, light colours. `site/site.css` only consumes those variables: keep literal colours, fonts and sizes out of it.

- With the preview running, open `/__edit/`. Click an element to select its style (body, heading 1, link, code block, ...), change values in the inspector, and save. Save rewrites `site/theme.css` and rebuilds.
- Hand-editing `site/theme.css` is equally valid.
- The editor is `site/editor/`. It is served by `dev.py` and never copied to `docs/`. After editing `site/editor/editor.js`, reload the editor tab: an open tab keeps the old script and saves with the old logic.
- The first line of `theme.css` is the Google Fonts `@import`. The editor writes it with only the weights the theme uses, plus 400 and 700. Requesting every weight of a Japanese family costs about 1MB of render-blocking CSS.
- Structure (sidebar, icons, table of contents) is in `site/layout.typ`; site name, links and avatar are in `site/config.typ`.

## Deploy and CI

Push to `main` deploys. Nothing is deployed by hand.

| File | What it does |
|---|---|
| `.github/workflows/deploy-workers.yml` | Builds on every push and PR. On `main`, deploys `docs/` with wrangler |
| `.github/workflows/security.yml` | gitleaks over the git history on push, PR and every Monday |
| `.github/dependabot.yml` | Weekly update check for GitHub Actions |
| `wrangler.jsonc` | Serves `./docs` as static assets |
| `_headers` | CSP, HSTS and the other security headers; content types for `*.md` and `llms.txt` |

- Actions are pinned by commit SHA. pandoc and gitleaks are downloaded by version and verified against a SHA-256 in the workflow: bump the version and the checksum together.
- The typst version is pinned as `TYPST_VERSION` in `deploy-workers.yml`. Keep it equal to the version used locally.
- Deploy reads the repository secrets `CLOUDFLARE_API_TOKEN` and `CLOUDFLARE_ACCOUNT_ID`.
