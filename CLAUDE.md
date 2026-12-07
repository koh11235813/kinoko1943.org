# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Build & Development Commands

```bash
# Requirements: Ruby (bundler), typst 0.15+, pandoc 3.9+
bundle install

# Full build into docs/ (Typst -> _posts/ -> Jekyll -> Markdown copies + llms.txt)
ruby scripts/build.rb

# Local development server (http://localhost:4000)
ruby scripts/build.rb --posts && bundle exec jekyll serve
```

`docs/` and `_posts/` are build output and are gitignored. GitHub Actions (`.github/workflows/deploy-workers.yml`) builds on every push and PR, and deploys `docs/` to Cloudflare Workers (https://kinoko1943.org) on pushes to `main`.

## Architecture

This is a Jekyll static site using the **jekyll-theme-chirpy ~7.5.0** theme, served by Cloudflare Workers at https://kinoko1943.org.

### Key Directories

| Path | Purpose |
|------|---------|
| `content/posts/` | Blog posts in Typst (`YYYY-MM-DD-slug.typ`) — the source of truth |
| `_posts/` | **Generated** from `content/posts/` by `scripts/build.rb`, gitignored |
| `scripts/` | `build.rb` (build pipeline) and `markdown.lua` (pandoc filter) |
| `_tabs/` | Static pages (articles archive, etc.) |
| `_includes/` | Chirpy theme HTML component overrides |
| `_sass/` | SCSS overrides (fonts, themes) |
| `_data/origin/cors.yml` | External CDN resource definitions |
| `assets/` | Static assets (images, CSS, JS) |
| `docs/` | **Compiled output**, gitignored; deployed by CI |
| `_headers` | Security and content-type headers for Cloudflare Workers static assets |
| `Source/` | Staging area for articles (excluded from Jekyll build) |
| `Build/` | Pre-compiled HTML from Source/ (excluded from Jekyll build) |

### Theme Customizations

- **Font**: Noto Sans JP — configured in `_sass/abstracts/_variables.scss` and `assets/css/jekyll-theme-chirpy.scss`
- **Color themes**: `_sass/themes/_light.scss` (light) and `_sass/themes/_dark.scss` (dark)
- **External resources**: CDN URLs in `_data/origin/cors.yml`

## Content Workflow

### Adding a Blog Post

Create `content/posts/YYYY-MM-DD-slug.typ`. The slug becomes the URL (`/posts/slug/`). Start it with the front matter as Typst metadata:

```typst
#metadata((
  title: "Post Title",
  date: "YYYY-MM-DD HH:MM:SS +0900",
  author: "kinoko1943",
  categories: ("Category",),
)) <frontmatter>

== First section
```

Write the body in plain Typst markup (headings, lists, `#link`, `#image("/assets/img/x.png", alt: "...")`, raw blocks, `#table`, `#quote(block: true)`). pandoc converts it to Markdown, so stick to constructs pandoc understands; layout functions and packages are not rendered. Push or open a PR and CI builds it.

### Markdown for AI agents

`scripts/build.rb` writes each post as Markdown to `/posts/<slug>/index.md` and an index to `/llms.txt`.

### Source/Build Pipeline

`Source/articles/` contains staging articles with `YYYYMMDD-title.md` naming. These are manually compiled to `Build/articles/` as HTML. Both directories are excluded from the Jekyll build (`_config.yml` exclude list).
