-- A tap on a trackpad can press and release within one frame. The engine looks
-- at the mouse and the keys once a frame, so it never sees such a press. The
-- page notices when no frame came between the two and presses again, for two
-- frames. Space is left alone: its letter would be typed twice.
local M = {}

M.SETUP = [[(function(){
if(window.atlasQuick)return;window.atlasQuick=true;
var down={},again=false;
function frames(n,f){requestAnimationFrame(function(){n>1?frames(n-1,f):f()})}
function press(id){if(again)return;var d=down[id]={seen:false};frames(1,function(){d.seen=true})}
function release(id,make,target){if(again)return;var d=down[id];delete down[id];if(!d||d.seen)return;
send(make(true),target);frames(2,function(){if(!down[id])send(make(false),target)})}
function send(e,target){again=true;try{target.dispatchEvent(e)}finally{again=false}}
function mouse(e){return function(on){return new MouseEvent(on?'mousedown':'mouseup',{bubbles:true,cancelable:true,view:window,
button:e.button,buttons:on?1<<e.button:0,clientX:e.clientX,clientY:e.clientY,screenX:e.screenX,screenY:e.screenY})}}
function key(e){return function(on){return new KeyboardEvent(on?'keydown':'keyup',{bubbles:true,cancelable:true,view:window,
key:e.key,code:e.code,location:e.location,keyCode:e.keyCode,which:e.keyCode,shiftKey:e.shiftKey})}}
var canvas=document.getElementById('canvas');
window.addEventListener('mousedown',function(e){if(e.target===canvas)press('m'+e.button)},true);
window.addEventListener('mouseup',function(e){release('m'+e.button,mouse(e),canvas)},true);
window.addEventListener('keydown',function(e){if(e.keyCode!==32&&!e.repeat&&!e.ctrlKey&&!e.altKey&&!e.metaKey)press('k'+e.keyCode)},true);
window.addEventListener('keyup',function(e){release('k'+e.keyCode,key(e),e.target)},true);
window.addEventListener('blur',function(){down={}});
})();]]

function M.start() if html5 then html5.run(M.SETUP) end end

return M
