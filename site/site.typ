#import "config.typ": site
#import "layout.typ": *

// Typst cannot list a directory, so scripts/build.rb passes the post files in.
#let posts = sys.inputs.posts.split(",").map(load-post).sorted(key: p => p.date).rev()
#let cats = posts.map(p => p.categories).flatten().dedup().sorted()
#let in-cat(c) = posts.filter(p => c in p.categories)

#let esc(s) = s.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")
// Atom wants RFC 3339; date-only posts are midnight in the site's timezone (Asia/Tokyo).
#let rfc3339(d) = if d.len() == 10 { d + "T00:00:00+09:00" } else {
  d.slice(0, 10) + "T" + d.slice(11, 19) + d.slice(20, 23) + ":" + d.slice(23, 25)
}
// Sitemap URLs must be percent-encoded; the category "スマートシステム研究室" is not ASCII.
#let pct(s) = array(bytes(s)).map(b => if b < 128 { str.from-unicode(b) } else { "%" + upper(str(b, base: 16)) }).join()

#page("index.html", "/", current: "/", post-table(posts))

#for p in posts { post-page(p) }

#page("articles/index.html", "/articles/", title: "アーカイブ", current: "/articles/", {
  e("h1", "アーカイブ")
  for year in posts.map(p => p.day.slice(0, 4)).dedup() {
    e("h2", year)
    e("ul", attrs: (class: "archive"), ..posts.filter(p => p.day.starts-with(year)).map(p =>
      e("li", e("time", attrs: (datetime: p.day), p.day.slice(5).replace("-", "/")), " ", a(p.url, p.title))))
  }
})

#page("categories/index.html", "/categories/", title: "カテゴリー", current: "/categories/", {
  e("h1", "カテゴリー")
  e("ul", attrs: (class: "archive"), ..cats.map(c => e("li", a(category-url(c), c), " (" + str(in-cat(c).len()) + ")")))
})

#for c in cats {
  page("categories/" + c + "/index.html", category-url(c), title: c, current: "/categories/", {
    e("h1", c)
    post-table(in-cat(c))
  })
}

#page("404.html", "/404.html", title: "ページが見つかりません", {
  e("h1", "ページが見つかりません")
  e("p", a("/", "ホームへ戻る"))
})

// theme.css comes first so its @import stays the first rule.
#asset("assets/site.css", read("theme.css") + "\n" + read("site.css"))
#asset("assets/site.js", read("site.js"))

#asset("robots.txt", "User-agent: *\n\nDisallow: /norobots/\n\nSitemap: " + site.url + "/sitemap.xml\n")

#asset("sitemap.xml", {
  let urls = ("/", "/articles/", "/categories/") + cats.map(c => category-url(pct(c))) + posts.map(p => p.url)
  "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<urlset xmlns=\"http://www.sitemaps.org/schemas/sitemap/0.9\">\n"
  urls.map(u => "<url><loc>" + site.url + u + "</loc></url>\n").join()
  "</urlset>\n"
})

#asset("feed.xml", {
  "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<feed xmlns=\"http://www.w3.org/2005/Atom\">\n"
  "<id>" + site.url + "/</id>\n<title>" + esc(site.title) + "</title>\n<subtitle>" + esc(site.description) + "</subtitle>\n"
  "<updated>" + rfc3339(posts.first().date) + "</updated>\n<author><name>" + esc(site.author) + "</name></author>\n"
  "<link rel=\"self\" href=\"" + site.url + "/feed.xml\"/>\n<link rel=\"alternate\" type=\"text/html\" href=\"" + site.url + "/\"/>\n"
  for p in posts {
    "<entry><title>" + esc(p.title) + "</title><link href=\"" + site.url + p.url + "\"/><id>" + site.url + p.url + "</id>"
    "<published>" + rfc3339(p.date) + "</published><updated>" + rfc3339(p.date) + "</updated>"
    p.categories.map(c => "<category term=\"" + esc(c) + "\"/>").join()
    "</entry>\n"
  }
  "</feed>\n"
})
