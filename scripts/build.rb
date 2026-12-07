# frozen_string_literal: true

# Builds the site: Typst posts -> Jekyll posts -> docs/, then adds the
# Markdown copies and llms.txt that AI agents read.
#
#   ruby scripts/build.rb           # full build into docs/
#   ruby scripts/build.rb --posts   # only regenerate _posts/ (for `jekyll serve`)

require "fileutils"
require "json"
require "open3"
require "yaml"

ROOT = File.expand_path("..", __dir__)
SOURCE_DIR = File.join(ROOT, "content/posts")
POSTS_DIR = File.join(ROOT, "_posts")
SITE_DIR = File.join(ROOT, "docs")

def run!(*cmd, chdir: ROOT)
  out, err, status = Open3.capture3(*cmd, chdir: chdir)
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

def write_jekyll_posts(posts_with_paths)
  FileUtils.rm_rf(POSTS_DIR)
  FileUtils.mkdir_p(POSTS_DIR)
  posts_with_paths.each do |path, post|
    # Code samples contain `{{ }}`, which Liquid would otherwise eat.
    front = post.meta.merge("render_with_liquid" => false)
    File.write(File.join(POSTS_DIR, "#{File.basename(path, '.typ')}.md"),
               "#{front.to_yaml}---\n\n#{post.body}")
  end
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
posts_with_paths = paths.map { |p| [p, read_post(p)] }
write_jekyll_posts(posts_with_paths)
exit if ARGV.include?("--posts")

system({ "JEKYLL_ENV" => "production" }, "bundle", "exec", "jekyll", "build", chdir: ROOT) or abort "jekyll build failed"
write_agent_markdown(posts_with_paths.map(&:last), YAML.safe_load_file(File.join(ROOT, "_config.yml")))
puts "Built #{paths.size} posts into docs/"
