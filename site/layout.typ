#import "config.typ": site

// Pages are built in code mode: whitespace in markup would become
// `<span style="white-space: pre-wrap"> </span>` between elements.
#let e(tag, attrs: (:), ..children) = {
  let body = children.pos().join()
  if body == none { html.elem(tag, attrs: attrs) } else { html.elem(tag, attrs: attrs, body) }
}
#let a(href, ..children) = e("a", attrs: (href: href), ..children)

#let plain(c) = {
  if type(c) == str { c }
  else if c.has("text") { c.text }
  else if c.has("children") { c.children.map(plain).sum(default: "") }
  else if c.has("body") { plain(c.body) }
  else if c.func() == [ ].func() { " " }
  else { "" }
}

#let slugify(s) = lower(s).replace(regex("[^\p{L}\p{N}\s_-]"), "").trim().replace(regex("\s+"), "-")

// Ids for `headings`, suffixed like "-1" when a text repeats within a post.
#let heading-ids(headings) = {
  let seen = (:)
  for h in headings {
    let id = slugify(plain(h.body))
    let n = seen.at(id, default: 0)
    seen.insert(id, n + 1)
    (if n == 0 { id } else { id + "-" + str(n) },)
  }
}

#let category-url(c) = "/categories/" + c + "/"
#let categories(cs) = cs.map(c => a(category-url(c), c)).join(", ")

// First block of the post as plain text, like Jekyll's excerpt: a leading
// heading's text, or else the first paragraph.
#let excerpt(body) = {
  let out = ""
  for c in body.children {
    let f = c.func()
    if f == metadata { continue }
    if f == heading { if out.trim() == "" { return plain(c.body) } else { break } }
    if f == parbreak { if out.trim() == "" { continue } else { break } }
    out += plain(c)
  }
  out.replace(regex("\s+"), " ").trim()
}

#let load-post(path) = {
  let body = include path
  let fm = body.children.find(c => c.func() == metadata and c.at("label", default: none) == <frontmatter>).value
  let slug = path.split("/").last().slice(11).trim(".typ", at: end)
  // Posts disagree on their top heading level (`=` or `==`); `shift` maps
  // whichever comes first to <h2>.
  let depths = body.children.filter(c => c.func() == heading).map(h => h.depth)
  (
    author: site.author,
    ..fm,
    slug: slug,
    url: "/posts/" + slug + "/",
    day: fm.date.slice(0, 10),
    description: excerpt(body),
    shift: if depths.len() == 0 { 0 } else { calc.min(..depths) - 1 },
    body: body,
  )
}

// Drawn as SVG, not text glyphs: a glyph like "◐" sits on the font's baseline
// and would not line up with the other icons.
#let icon(..paths) = e("svg", attrs: (viewBox: "0 0 24 24", width: "22", height: "22", "aria-hidden": "true"),
  ..paths.pos().map(d => e("path", attrs: (fill: "currentColor", "fill-rule": "evenodd", d: d))))
#let github-icon = icon("M12 .297c-6.63 0-12 5.373-12 12 0 5.303 3.438 9.8 8.205 11.385.6.113.82-.258.82-.577 0-.285-.01-1.04-.015-2.04-3.338.724-4.042-1.61-4.042-1.61C4.422 18.07 3.633 17.7 3.633 17.7c-1.087-.744.084-.729.084-.729 1.205.084 1.838 1.236 1.838 1.236 1.07 1.835 2.809 1.305 3.495.998.108-.776.417-1.305.76-1.605-2.665-.3-5.466-1.332-5.466-5.93 0-1.31.465-2.38 1.235-3.22-.135-.303-.54-1.523.105-3.176 0 0 1.005-.322 3.3 1.23.96-.267 1.98-.399 3-.405 1.02.006 2.04.138 3 .405 2.28-1.552 3.285-1.23 3.285-1.23.645 1.653.24 2.873.12 3.176.765.84 1.23 1.91 1.23 3.22 0 4.61-2.805 5.625-5.475 5.92.42.36.81 1.096.81 2.22 0 1.606-.015 2.896-.015 3.286 0 .315.21.69.825.57C20.565 22.092 24 17.592 24 12.297c0-6.627-5.373-12-12-12")
#let x-icon = icon("M18.901 1.153h3.68l-8.04 9.19L24 22.846h-7.406l-5.8-7.584-6.638 7.584H.474l8.6-9.83L0 1.154h7.594l5.243 6.932ZM17.61 20.644h2.039L6.486 3.24H4.298Z")
#let theme-icon = icon("M12 2a10 10 0 1 0 0 20 10 10 0 0 0 0-20Zm0 2v16a8 8 0 0 1 0-16Z")

#let nav-items = (("ホーム", "/"), ("カテゴリー", "/categories/"), ("アーカイブ", "/articles/"))

#let sidebar(current) = e("aside", attrs: (class: "sidebar", id: "sidebar"),
  a("/", e("img", attrs: (class: "avatar", src: site.avatar, alt: site.title))),
  e("a", attrs: (class: "site-title", href: "/"), site.title),
  e("p", attrs: (class: "tagline"), site.tagline),
  e("nav", ..nav-items.map(((label, href)) => e("a",
    attrs: if href == current { (href: href, "aria-current": "page") } else { (href: href) }, label))),
  e("div", attrs: (class: "sidebar-bottom"),
    e("a", attrs: (href: site.github, "aria-label": "GitHub"), github-icon),
    e("a", attrs: (href: site.x, "aria-label": "X"), x-icon),
    e("button", attrs: (type: "button", class: "theme-toggle", "aria-label": "テーマ切替"), theme-icon)),
)

// `path` is the output file; `url` the page's public directory URL.
#let page(path, url, title: none, current: none, description: site.description, type: "website", body) = document(path, e("html", attrs: (lang: site.lang, "data-theme": "dark"),
  e("head",
    e("meta", attrs: (charset: "utf-8")),
    e("meta", attrs: (name: "viewport", content: "width=device-width, initial-scale=1")),
    e("title", if title == none { site.title } else { title + " | " + site.title }),
    e("meta", attrs: (name: "description", content: description)),
    e("meta", attrs: (property: "og:title", content: if title == none { site.title } else { title })),
    e("meta", attrs: (property: "og:description", content: description)),
    e("meta", attrs: (property: "og:url", content: site.url + url)),
    e("meta", attrs: (property: "og:type", content: type)),
    e("meta", attrs: (property: "og:site_name", content: site.title)),
    e("meta", attrs: (property: "og:locale", content: site.lang.replace("-", "_"))),
    e("meta", attrs: (name: "twitter:card", content: "summary")),
    e("meta", attrs: (name: "theme-color", content: "#1c1c1c")),
    e("link", attrs: (rel: "canonical", href: site.url + url)),
    e("link", attrs: (rel: "alternate", type: "application/atom+xml", href: "/feed.xml", title: site.title)),
    e("link", attrs: (rel: "icon", type: "image/png", sizes: "96x96", href: "/assets/img/favicons/favicon-96x96.png")),
    e("link", attrs: (rel: "icon", href: "/assets/img/favicons/favicon.ico")),
    e("link", attrs: (rel: "apple-touch-icon", sizes: "180x180", href: "/assets/img/favicons/apple-touch-icon.png")),
    e("link", attrs: (rel: "preconnect", href: "https://fonts.googleapis.com")),
    e("link", attrs: (rel: "preconnect", href: "https://fonts.gstatic.com", crossorigin: "")),
    e("link", attrs: (rel: "stylesheet", href: "/assets/site.css")),
    // Runs before first paint so a stored light theme does not flash dark.
    e("script", "try{var t=localStorage.getItem('theme');if(t)document.documentElement.dataset.theme=t}catch(e){}"),
    e("script", attrs: (src: "/assets/site.js", defer: "")),
  ),
  e("body",
    e("header", attrs: (class: "topbar"),
      e("button", attrs: (type: "button", class: "menu-toggle", "aria-label": "メニュー", "aria-controls": "sidebar"), "☰"),
      a("/", site.title)),
    sidebar(current),
    e("div", attrs: (class: "scrim")),
    e("div", attrs: (class: "main"),
      e("main", body),
      e("footer",
        e("p", "© " + str(datetime.today().year()) + " ", a(site.github, site.author), ". ",
          a("https://creativecommons.org/licenses/by/4.0/", "CC BY 4.0")),
        e("p", "Source code licensed under the MIT License."))),
  ),
))

#let toc(post, headings, ids) = e("details", attrs: (class: "toc"),
  e("summary", "目次"),
  e("ul", ..headings.zip(ids).filter(((h, _)) => h.level - post.shift <= 3).map(((h, id)) =>
    e("li", attrs: (class: "toc-l" + str(h.level - post.shift)), a("#" + id, plain(h.body))))),
)

#let post-page(post) = page("posts/" + post.slug + "/index.html", post.url, title: post.title, description: post.description, type: "article", {
  let start = label("start-" + post.slug)
  let end = label("end-" + post.slug)
  let in-post = selector(heading).after(start).before(end)
  e("article", attrs: (class: "post"),
    e("header", attrs: (class: "post-header"),
      e("h1", post.title),
      e("p", attrs: (class: "post-meta"),
        "投稿日 ", e("time", attrs: (datetime: post.day), post.day.replace("-", "/")),
        " · 投稿者 ", post.author,
        " · ", categories(post.categories))),
    context {
      let hs = query(in-post)
      if hs.len() > 0 { toc(post, hs, heading-ids(hs)) }
    },
    e("div", attrs: (class: "content"), {
      show image: it => html.elem("img", attrs: (src: it.source, alt: if it.alt == none { "" } else { it.alt }, loading: "lazy"))
      show heading: it => context {
        let hs = query(in-post)
        let i = hs.position(h => h.location() == it.location())
        html.elem("h" + str(calc.min(it.level - post.shift + 1, 6)), attrs: (id: heading-ids(hs).at(i)), it.body)
      }
      [#metadata(none)#start]
      post.body
      [#metadata(none)#end]
    }),
    e("footer", attrs: (class: "post-tail"),
      e("p", "カテゴリー: ", categories(post.categories)),
      e("p", "この投稿は投稿者によって ", a("https://creativecommons.org/licenses/by/4.0/", "CC BY 4.0"), " の下でライセンスされています。")),
  )
})

#let post-table(posts) = e("table", attrs: (class: "post-table"),
  e("thead", e("tr", e("th", "Article Title"), e("th", "Category"), e("th", "Wrote on"))),
  e("tbody", ..posts.map(p => e("tr",
    e("td", a(p.url, p.title)),
    e("td", categories(p.categories)),
    e("td", e("time", attrs: (datetime: p.day), p.day))))),
)
