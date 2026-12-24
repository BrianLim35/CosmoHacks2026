-- Mirrors what the interface says into the web page around the canvas, where
-- screen readers can find it: a picture of text says nothing to them. The
-- region holds the open panel's words and controls; the live line announces
-- the focused control or a new message. Nothing leaves the page.
local M = {}

local last_region, last_live, last_news

local ESCAPES = { ["\\"] = "\\\\", ["'"] = "\\'", ["\n"] = " ", ["\r"] = " ", ["<"] = "\\x3c", ["\226"] = "" }
local function quote(s) return "'" .. s:gsub("[\\'\n\r<\226]", ESCAPES) .. "'" end
M.quote = quote

local SETUP = "(function(){var m=window.atlasText;if(m)return;function e(id,a,v){var d=document.createElement('div');d.id=id;" ..
  "d.setAttribute(a,v);d.style.cssText='position:absolute;width:1px;height:1px;overflow:hidden;clip-path:inset(50%);white-space:pre-line';" ..
  "document.body.appendChild(d);return d}var r=e('atlas-region','role','region');r.setAttribute('aria-label','Game text');" ..
  "var l=e('atlas-live','aria-live','polite');var n=e('atlas-news','role','status');" ..
  "window.atlasText=function(a,b,c,d){r.textContent=a;r.dataset.controls=c;if(l.textContent!==b)l.textContent=b;if(n.textContent!==d)n.textContent=d}})();"

-- texts: what the panel says, in reading order. controls: { id, label, x, y }.
-- live: the focused control. news: a message or a refusal, spoken whatever has the focus.
function M.publish(texts, controls, live, news)
  if not html5 then return end
  local places = {}
  for _, c in ipairs(controls) do
    places[#places + 1] = c.id .. "\t" .. c.label .. "\t" .. math.floor(c.x) .. "\t" .. math.floor(c.y)
  end
  local region = table.concat(texts, "\30") .. "\31" .. table.concat(places, "\30")
  if region == last_region and live == last_live and news == last_news then return end
  last_region, last_live, last_news = region, live, news
  html5.run(SETUP .. "window.atlasText(" .. quote(table.concat(texts, ". ")) .. "," .. quote(live or "") .. "," ..
    quote(table.concat(places, "|")) .. "," .. quote(news or "") .. ")")
end

return M
