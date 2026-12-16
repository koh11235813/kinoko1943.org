# frozen_string_literal: true

# Builds the site: Typst posts -> HTML (one typst bundle compile) -> docs/,
# then adds the Markdown copies and llms.txt that AI agents read.
#
#   ruby scripts/build.rb

require "fileutils"
require "json"
require "open3"

ROOT = File.expand_path("..", __dir__)
SOURCE_DIR = File.join(ROOT, "content/posts")
DOCS_DIR = File.join(ROOT, "docs")
# Built beside docs/ and swapped in at the end, so a failed build leaves the last good site in place
# (scripts/dev.py keeps serving it).
SITE_DIR = File.join(ROOT, "docs.tmp")
OLD_DIR = File.join(ROOT, "docs.old")
at_exit { FileUtils.rm_rf(SITE_DIR) }

def run!(*cmd)
  out, err, status = Open3.capture3(*cmd, chdir: ROOT)
  abort "#{cmd.join(' ')} failed:\n#{err}" unless status.success?
  out
end

Post = Struct.new(:slug, :meta, :body, keyword_init: true)

def read_post(path)
  rel = path.delete_prefix("#{ROOT}/")
  meta = JSON.parse(run!("typst", "eval", "query(<frontmatter>).first().value",
                         "--in", rel, "--root", ".", "--format", "json"))
  # The metadata element has no visible output; pandoc still leaves its label behind.
  body = run!("pandoc", "-f", "typst", "-t", "gfm", "--wrap=none",
             "--lua-filter", "scripts/markdown.lua", rel)
         .sub(%r{\A\s*<span id="frontmatter"></span>\s*}, "")
  slug = File.basename(path, ".typ").sub(/\A\d{4}-\d{2}-\d{2}-/, "")
  Post.new(slug: slug, meta: meta, body: body)
end

def write_agent_markdown(posts, config)
  url = config.fetch("url")
  posts.each do |post|
    dir = File.join(SITE_DIR, "posts", post.slug)
    abort "missing page for #{post.slug}" unless Dir.exist?(dir)
    header = "# #{post.meta['title']}\n\n" \
             "- date: #{post.meta['date']}\n" \
             "- url: #{url}/posts/#{post.slug}/\n\n"
    File.write(File.join(dir, "index.md"), header + post.body)
  end

  lines = ["# #{config['title']}", "", "> #{config['description'].strip}", "",
           "Each post is also served as Markdown at `/posts/<slug>/index.md`.", "",
           "## Posts", ""]
  posts.sort_by { |p| p.meta["date"].to_s }.reverse_each do |p|
    lines << "- [#{p.meta['title']}](#{url}/posts/#{p.slug}/index.md): #{p.meta['date'].to_s[0, 10]}"
  end
  File.write(File.join(SITE_DIR, "llms.txt"), lines.join("\n") + "\n")
end

paths = Dir[File.join(SOURCE_DIR, "*.typ")].sort
FileUtils.rm_rf(SITE_DIR)
system("typst", "compile", "--root", ".", "--features", "html,bundle", "--format", "bundle",
       "--input", "posts=#{paths.map { |p| p.delete_prefix(ROOT) }.join(',')}",
       "site/site.typ", SITE_DIR, chdir: ROOT) or abort "typst compile failed"
FileUtils.mkdir_p(File.join(SITE_DIR, "assets"))
FileUtils.cp_r(File.join(ROOT, "assets/img"), File.join(SITE_DIR, "assets"))
FileUtils.cp(File.join(ROOT, "_headers"), SITE_DIR)

config = JSON.parse(run!("typst", "eval", 'import "/site/config.typ": site; site', "--root", ".", "--format", "json"))
write_agent_markdown(paths.map { |p| read_post(p) }, config)
# Two renames instead of rm_rf + rename, so docs/ is missing only between them, not while rm_rf runs.
FileUtils.rm_rf(OLD_DIR)
File.rename(DOCS_DIR, OLD_DIR) if Dir.exist?(DOCS_DIR)
File.rename(SITE_DIR, DOCS_DIR)
FileUtils.rm_rf(OLD_DIR)
puts "Built #{paths.size} posts into docs/"
