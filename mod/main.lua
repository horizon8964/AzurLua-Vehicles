local adapter=require('adapter')
local mod={manages_status=true}
local engine,started,stopping,phase,message,revision,elapsed,catalogElapsed,pending,age,armed,lastDown,notice,noticeAge
local function report(ctx,state,text)
 if noticeAge>0 and notice then text=notice..'；'..text end
 if phase~=state or message~=text then phase=state;message=text;ctx.report(state,text);ctx.log(state..' '..text)end
end
local function failure(ctx,text)
 notice=tostring(text);noticeAge=4;ctx.log('载具操作未完成：'..notice)
end
function mod.on_start(ctx)
 engine=adapter.new(ctx);started=false;stopping=false;phase=nil;message=nil
 revision=ctx.setting('revision','');elapsed=0;catalogElapsed=0;pending=nil;age=0;armed=false;lastDown=true;notice=nil;noticeAge=0
 report(ctx,'waiting_world','等待大世界载具控制器')
end
function mod.on_tick(ctx,dt)
 dt=math.min(dt,1);elapsed=elapsed+dt;catalogElapsed=catalogElapsed+dt;noticeAge=math.max(0,noticeAge-dt)
 -- Poll T each frame: a short tap must not be lost to the slower state timer.
 if started and engine.record and not stopping then
  local down=ctx.key_down(84);local focused=engine:focused()
  if not focused then armed=false;lastDown=true
  elseif not armed then if not down then armed=true;lastDown=false end
  else
   local pressed=down and not lastDown;lastDown=down
   if pressed and not ctx.key_down(16)and not ctx.key_down(17)and not ctx.key_down(18)and engine:available()and not engine:text_focused()then
    pending=nil;local ok,err=pcall(engine.leave,engine);if not ok then failure(ctx,err)end
   end
  end
 else armed=false;lastDown=true end
 if elapsed<.2 then return end;elapsed=0
 if stopping then local ok=engine:leave();if ok then report(ctx,'ready','已下车')end;return end
 if not engine:available()then
  pending=nil;revision=ctx.setting('revision','');armed=false;report(ctx,'waiting_world','等待大世界载具控制器');return
 end
 if not started then engine:catalog();started=true;catalogElapsed=0 end
 if catalogElapsed>=60 then local ok,err=pcall(engine.catalog,engine);if not ok then ctx.log('载具目录稍后刷新：'..tostring(err))end;catalogElapsed=0 end
 local current=ctx.setting('revision','')
 if current~=revision then
  revision=current;local action=ctx.setting('action','')
  if action=='leave'then
   pending=nil;local ok,err=pcall(engine.leave,engine);if not ok then failure(ctx,err)end
  elseif action=='ride'then
   local id=ctx.setting('vehicle_id',500927);local ok,row=pcall(engine.validate,engine,id)
   if not ok then failure(ctx,row)
   elseif not engine.record or engine.record.id~=id then
    pending=id;age=0
    if engine.record then local left,err=pcall(engine.leave,engine);if not left then pending=nil;failure(ctx,err)end end
   end
  end
 end
 if engine.record and engine.record.leaving then engine:leave()end
 if pending and not engine.record then
  local id=pending;pending=nil;age=0;local ok,err=pcall(engine.ride,engine,id)
  if not ok then failure(ctx,err);if engine.record then engine:leave()end end
  armed=false;lastDown=true
 end
 local state,text=engine:poll()
 if state=='creating'then
  age=age+.2;if age>=25 then pending=nil;engine:leave();failure(ctx,'载具加载超时，已请求还原');state,text=engine:poll()end
 else age=0 end
 report(ctx,state,text)
end
function mod.on_stop(ctx)
 stopping=true;pending=nil
 if not engine or not engine.record then return true end
 local ok,text=engine:leave();if not ok then ctx.report('leaving',text)end
 return ok
end
return mod
