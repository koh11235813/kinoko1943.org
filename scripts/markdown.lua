-- Shapes pandoc's Typst -> GFM output so kramdown renders it like the old
-- hand-written Markdown.

-- pandoc reads every Typst list as loose (<li><p>); Typst lists are tight by
-- default.
local function tighten(list)
  for _, item in ipairs(list.content) do
    if #item == 1 and item[1].t == "Para" then
      item[1] = pandoc.Plain(item[1].content)
    end
  end
  return list
end

-- The GFM writer indents code blocks without a language, and two indented
-- blocks in a row read back as one. Fence them instead.
local function fence(block)
  if #block.classes > 0 then return nil end
  local ticks = "```"
  while block.text:find(ticks, 1, true) do ticks = ticks .. "`" end
  return pandoc.RawBlock("gfm", ticks .. "\n" .. block.text .. "\n" .. ticks)
end

return { { BulletList = tighten, OrderedList = tighten, CodeBlock = fence } }
