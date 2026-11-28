from pathlib import Path
import os
import subprocess,time,shutil
base=Path(__file__).resolve().parents[1];loader=Path(os.environ['AZURLUA_LOADER_ROOT']).resolve();root=base/'build'/('vehicle-tests-'+str(time.time_ns()));mod=root/'mods/probe';mod.mkdir(parents=True);(root/'runtime').mkdir();shutil.copy2(loader/'runtime/bootstrap.lua',root/'runtime/bootstrap.lua')
(mod/'mod.ini').write_text('[mod]\napi=azlua1\nid=probe\nentry=test.lua\nenabled=true\n',encoding='utf-8')
shutil.copy2(base/'mod/adapter.lua',mod/'adapter.lua');shutil.copy2(base/'mod/main.lua',mod/'vehicle_main.lua')
(mod/'bridge.lua').write_text(r'''
return {environment=function()return {}end,execute=function(g,env,source,chunk)
 if chunk=='@AzurLua/vehicle-catalog'then return {'500927\tGround\t1\ttrue\n500929\tFlight\t2\ttrue\n500999\tMissing\t2\tfalse'}end
 if chunk=='@AzurLua/vehicle-local-resource'then return {g.resource_available~=false}end
 assert(chunk=='@AzurLua/vehicle-ride-args',chunk)
 return {g.wrap({kind='method'}),g.wrap({kind='args',id=assert(tonumber(source:match('local vehicleId=(%d+)')))})}
end}
''',encoding='utf-8')
(mod/'test.lua').write_text(r'''
return {on_start=function(host)
 local ready,focused,typing=true,true,false
 local world={kind='world'};local manager={kind='manager',config=0,adapter=nil,riding=false,state=0}
 local finds,rides,leaves=0,0,0;local delayed,partial=false,false;local keys={};local options={};local receipts={}
 local function wrap(ref)return ref and {ref=ref}or nil end
 local function clear()manager.config=0;manager.adapter=nil;manager.riding=false;manager.state=0 end
 local g={wrap=wrap}
 function g.find(ns,name)finds=finds+1;return {kind='class',name=ns..'.'..name}end
 function g.get(value,name)local r=value.ref;assert(r.kind=='manager');if name=='m_LocalMountConfigId'then return r.config elseif name=='m_LocalMountAdapter'then return wrap(r.adapter)end;error(name)end
 function g.invoke(value,name,signature,...)
  local a={...};local r=value.ref or value
  if r.kind=='class'then
   if name=='get_WorldCreated'then return ready end
   if name=='get_Instance'then return wrap(world)end
   if name=='get_mountMgr'then return wrap(manager)end
   if name=='ReferenceEquals'then return a[1].ref==a[2].ref end
   if name=='get_isFocused'then return focused end
   if name=='get_current'then return typing and wrap({kind='event'})or nil end
  elseif r.kind=='world'and name=='get_inGame'then return ready
  elseif r.kind=='event'then return wrap({kind='selected'})
  elseif r.kind=='selected'then return typing and wrap({kind='field'})or nil
  elseif r.kind=='field'then return typing
  elseif r.kind=='method'and name=='Invoke'then
   rides=rides+1;local args=a[2].ref;manager.config=args.id;manager.adapter={kind='adapter'};manager.riding=true;manager.state=3;if partial then error('native request failed after allocation')end;return nil
  elseif r.kind=='manager'then
   if name=='CheckContainsVehicleByCfgId'then return false end
   if name=='IsRidingAnyMount'then return r.riding end
   if name=='get_IsLocalMount'then return r.config~=0 and r.riding end
   if name=='LeaveLocalMount'then leaves=leaves+1;assert(a[1]==nil and a[2]==true,'Native force-leave signature');if not delayed then clear()end;return nil end
  end
  error('Unknown invocation '..tostring(name)..' on '..tostring(r.kind))
 end
 local ctx={game=g,world_ready=function()return ready end,key_down=function(k)return keys[k]==true end,setting=function(k,d)return options[k]==nil and d or options[k]end,log=function()end,report=function(s,m)receipts[#receipts+1]={state=s,message=m}end,write_state=function()end}
 local api=require('adapter');local e=api.new(ctx)
 ready=false;assert(not e:available()and finds==0,'Cold startup touched metadata/player');ready=true;assert(e:available());e:catalog()
 local function reject(fn)local ok=pcall(fn);assert(not ok,'Invalid request accepted')end
 reject(function()e:ride(-1)end);reject(function()e:ride(500999)end);g.resource_available=false;reject(function()e:ride(500927)end);g.resource_available=true;assert(rides==0,'Unavailable or removed model triggered native spawn')
 e:ride(500927);assert(e:poll()=='active');local oldAdapter=manager.adapter;assert(e:owns(),'Changing SDK wrapper identities lost ownership');reject(function()e:ride(500929)end)
 delayed=true;local n=leaves;assert(not e:leave()and not e:leave()and leaves==n+1,'Deferred leave repeats native disposal');clear();assert(e:leave());delayed=false
 e:ride(500929);manager.adapter={kind='external'};n=leaves;assert(e:leave()and leaves==n,'Foreign mount adapter disposed')
 clear();partial=true;reject(function()e:ride(500927)end);assert(e.record and e:owns(),'Partially allocated mount lost restoration ownership');assert(e:leave());partial=false
 local main=require('vehicle_main');options={revision='old',action='ride',vehicle_id=500927};ready=false;finds=0;main.on_start(ctx);for i=1,4 do main.on_tick(ctx,.2)end;assert(finds==0,'Main initialized game Lua during loading')
 local before=rides;ready=true;main.on_tick(ctx,.2);assert(rides==before,'Saved command replayed at startup')
 local nonce=0;local function command(action,id)nonce=nonce+1;options.revision='new'..nonce;options.action=action;options.vehicle_id=id;main.on_tick(ctx,.2)end
 command('ride',500927);assert(manager.config==500927 and rides==before+1)
 keys[84]=true;main.on_tick(ctx,.016);assert(manager.config==500927,'Held T on focus gain caused dismount');keys[84]=false;main.on_tick(ctx,.016);keys[84]=true;main.on_tick(ctx,.016);assert(manager.config==0,'Short T tap missed by slow status timer')
 keys[84]=false;command('ride',500929);main.on_tick(ctx,.016);typing=true;keys[84]=true;main.on_tick(ctx,.016);assert(manager.config==500929,'Typing T in chat caused dismount');typing=false;main.on_tick(ctx,.016);assert(manager.config==500929,'Blocked held key replayed');keys[84]=false;main.on_tick(ctx,.016);keys[84]=true;main.on_tick(ctx,.016);assert(manager.config==0,'T failed after chat released')
 keys[84]=false;command('ride',500927);main.on_tick(ctx,.016);focused=false;main.on_tick(ctx,.016);focused=true;keys[84]=true;main.on_tick(ctx,.016);assert(manager.config==500927,'Focus-return held key dismounted');keys[84]=false;main.on_tick(ctx,.016)
 n=rides;command('ride',500999);assert(manager.config==500927 and rides==n,'Invalid selection displaced current mount');command('ride',500929);assert(manager.config==500929,'Switch did not leave before respawn');n=rides;command('ride',500929);assert(rides==n,'Same vehicle rebuilt repeatedly')
 command('leave',0);assert(manager.config==0);ready=false;command('ride',500927);ready=true;main.on_tick(ctx,.2);assert(manager.config==0,'Loading-screen request replayed later')
 command('ride',500927);delayed=true;n=leaves;assert(main.on_stop(ctx)==false and leaves==n+1);main.on_tick(ctx,.2);assert(leaves==n+1,'Disable retried native force-leave');clear();assert(main.on_stop(ctx)==true);delayed=false
 assert(main.on_stop(ctx)==true,'Repeated stop failed')
 host.write_state('proof.txt','PASS cold/loading gates, no stale commands, native typed invocation, local resource validation, stable ownership across SDK wrappers, foreign adapter preservation, deferred/idempotent restoration, partial-error cleanup, per-frame T, held/focus/chat suppression, native vehicle switching and safe disable')
end}
''',encoding='utf-8')
r=subprocess.run([str(loader/'build/VMFixture.exe'),str(root)],capture_output=True,timeout=12)
assert r.returncode==0,(r.returncode,r.stdout,r.stderr)
proof=root/'state/probe/proof.txt';assert proof.exists(),(root/'status.json').read_text(encoding='utf-8');print(proof.read_text(encoding='utf-8'));print(str(root))
