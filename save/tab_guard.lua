-- Two dangers a web page has that a desktop game does not: the game open in
-- two tabs, each about to write its own idea of the save, and a browser that
-- keeps no storage at all. The newest tab owns the save; an older one stops
-- writing rather than undo what the newer one did. Nothing leaves the browser.
local M = {}

local SETUP = "(function(){if(window.atlasSave)return;var s=window.atlasSave={id:String(Math.random()),store:'ok'};" ..
  "try{localStorage.setItem('atlas-tab',s.id)}catch(e){}" ..
  "try{var q=indexedDB.open('atlas-probe');q.onerror=function(){s.store='blocked'};" ..
  "q.onsuccess=function(){q.result.close();indexedDB.deleteDatabase('atlas-probe')}}catch(e){s.store='blocked'}" ..
  "s.state=function(){try{var t=localStorage.getItem('atlas-tab');if(t&&t!==s.id)return 'other'}catch(e){}return s.store}})();"

M.NOTICE = {
  other = "The game was opened in another tab, and that one now keeps the save. Reload this page to carry on from there.",
  blocked = "This browser is not keeping saves (a private window, or storage is off). Your semester lasts until the page closes.",
}

M.SHORT = { other = "NOT SAVING: other tab", blocked = "NOT SAVING" }

function M.claim() if html5 then html5.run(SETUP) end end

-- "ok", "other" (a newer tab owns the save) or "blocked" (nothing is kept).
function M.state()
  if not html5 then return "ok" end
  local s = html5.run(SETUP .. "window.atlasSave.state()")
  return M.NOTICE[s] and s or "ok"
end

return M
