local bridge=require('bridge')
local api={}
local function quote(s)
 return '"'..tostring(s):gsub('[%z\1-\31\\"]',function(c)return c=='"'and'\\"'or c=='\\'and'\\\\'or string.format('\\u%04x',c:byte())end)..'"'
end
function api.new(ctx)
 local self={ctx=ctx,classes={},entries={},record=nil}
 local g=ctx.game
 function self:class(ns,name)
  local key=ns..'.'..name
  if not self.classes[key]then self.classes[key]=assert(g.find(ns,name),'Game class unavailable: '..key)end
  return self.classes[key]
 end
 function self:run(source,chunk)
  self.environment=self.environment or bridge.environment(g)
  return bridge.execute(g,self.environment,source,chunk)
 end
 function self:available()
  if ctx.world_ready and not ctx.world_ready()then return false end
  local w=self:class('Lens.Gameplay.Modules.Azur','AzurWorld')
  if not g.invoke(w,'get_WorldCreated',{})then return false end
  local world=g.invoke(w,'get_Instance',{})
  if not world or not g.invoke(world,'get_inGame',{})then return false end
  local mm=g.invoke(w,'get_mountMgr',{})
  if not mm then return false end
  self.manager=mm;self.world=world;return true
 end
 function self:same(a,b)
  return a~=nil and b~=nil and g.invoke(self:class('System','Object'),'ReferenceEquals',{'System.Object','System.Object'},a,b)==true
 end
 function self:owns()
  local r=self.record;if not r then return false end
  return g.get(r.manager,'m_LocalMountConfigId')==r.id and self:same(g.get(r.manager,'m_LocalMountAdapter'),r.adapter)
 end
 function self:catalog()
  local rows=self:run([=[
   local output={};local configs=CS.Azur.Gameplay.Table.TDVehicleTable
   local keys=configs.GetInstance(false):GetKeysEnumerator();local packages=CS.YooAsset.YooAssets.GetAllPackages()
   while keys:MoveNext()do
    local id=keys.Current;local c=configs.GetData(id)
    local path=CS.Azur.Gameplay.Table.TDUnitTable.GetData(c.unitId):GetModelPath(0,0)
    local available=false
    if path and path~=''then for i=0,packages.Count-1 do local p=packages[i];if p:CheckLocationValid(path)and not p:IsNeedDownloadFromRemote(path)then available=true;break end end end
    local name=tostring(c.name):gsub(': %-?%d+$',''):gsub('[\r\n\t]',' ')
    output[#output+1]=id..'\t'..name..'\t'..c.defaultMoveType..'\t'..tostring(available)
   end
   return table.concat(output,'\n')
  ]=],'@AzurLua/vehicle-catalog')
  local entries,items={},{}
  for line in (rows[1]or''):gmatch('[^\r\n]+')do
   local id,name,mode,available=line:match('^(%d+)\t(.-)\t(%d+)\t(%a+)$')
   if id then
    id=tonumber(id);mode=tonumber(mode)
    local row={id=id,name=name,kind=mode==2 and'飞行' or mode==5 and'滑翔' or'陆行',local_available=available=='true'}
    entries[id]=row
    local owned=g.invoke(self.manager,'CheckContainsVehicleByCfgId',{'System.Int32'},id)
    items[#items+1]='{"id":'..id..',"name":'..quote(name)..',"kind":'..quote(row.kind)..',"local_available":'..tostring(row.local_available)..',"owned":'..tostring(owned)..'}'
   end
  end
  assert(#items>0,'Local vehicle catalog is unavailable')
  self.entries=entries;ctx.write_state('catalog.json','{"schema":1,"vehicles":['..table.concat(items,',')..']}')
 end
 function self:validate(id)
  assert(math.type(id)=='integer'and id>0 and id<=2147483647,'请选择有效载具')
  local row=assert(self.entries[id],'该载具不在本地目录中')
  assert(row.local_available,'载具模型尚未下载，无法本地试用')
  local available=self:run('local id='..id..';'..[=[
   local c=CS.Azur.Gameplay.Table.TDVehicleTable.GetData(id)
   local path=CS.Azur.Gameplay.Table.TDUnitTable.GetData(c.unitId):GetModelPath(0,0)
   if not path or path==''then return false end
   local packages=CS.YooAsset.YooAssets.GetAllPackages()
   for i=0,packages.Count-1 do local p=packages[i];if p:CheckLocationValid(path)and not p:IsNeedDownloadFromRemote(path)then return true end end
   return false
  ]=],'@AzurLua/vehicle-local-resource')[1]
  assert(available,'载具资源当前不可用，骑乘请求未发送')
  return row
 end
 function self:ride(id)
  assert(self:available(),'请进入大世界后再骑乘');local row=self:validate(id)
  assert(not self.record,'请先完成当前载具的下车')
  local mm=self.manager
  assert(g.get(mm,'m_LocalMountConfigId')==0 and not g.invoke(mm,'IsRidingAnyMount',{}),'请先从当前载具下车')
  local args=self:run('local vehicleId='..id..';'..[=[
   local methods=typeof(CS.Azur.Gameplay.PlayerModule.MountManager):GetMethods(62);local method
   for i=0,methods.Length-1 do if methods[i].Name=='RideLocalMount'then method=methods[i];break end end
   assert(method,'Native local mount API unavailable')
   local args=CS.System.Array.CreateInstance(typeof(CS.System.Object),6)
   local ids=CS.System.Array.CreateInstance(typeof(CS.System.Int32),1);ids[0]=vehicleId;CS.System.Array.Copy(ids,0,args,0,1)
   local flags=CS.System.Array.CreateInstance(typeof(CS.System.Boolean),1);CS.System.Array.Copy(flags,0,args,1,1)
   local createTypes=CS.System.Array.CreateInstance(method:GetParameters()[4].ParameterType,1);CS.System.Array.Copy(createTypes,0,args,4,1)
   return method,args
  ]=],'@AzurLua/vehicle-ride-args')
  local ok,err=pcall(g.invoke,args[1],'Invoke',{'System.Object','System.Object[]'},mm,args[2])
  local adapter=g.get(mm,'m_LocalMountAdapter')
  if g.get(mm,'m_LocalMountConfigId')==id and adapter then self.record={id=id,name=row.name,manager=mm,adapter=adapter}end
  assert(ok,err)
  assert(self.record,'骑乘请求未被原生载具控制器接受')
  return row.name
 end
 function self:leave()
  local r=self.record;if not r then return true,'已下车' end
  if not self:owns()then self.record=nil;return true,'载具控制已交还游戏' end
  if not r.leaving then
   g.invoke(r.manager,'LeaveLocalMount',{'System.Action','System.Boolean'},nil,true)
   r.leaving=true
  end
  if not self:owns()then self.record=nil;return true,'已下车并恢复角色操控' end
  return false,'正在恢复角色操控'
 end
 function self:poll()
  local r=self.record;if not r then return 'ready','选择载具后点击骑乘；T 下车' end
  if not self:owns()then self.record=nil;return 'ready','已下车，或载具控制已交还游戏' end
  if r.leaving then return 'leaving','正在恢复角色操控' end
  local riding=g.invoke(r.manager,'IsRidingAnyMount',{})
  local localMount=g.invoke(r.manager,'get_IsLocalMount',{})
  if riding and localMount then return 'active','正在骑乘 '..r.name..'；T 下车' end
  return 'creating','正在加载 '..r.name
 end
 function self:focused()
  return g.invoke(self:class('UnityEngine','Application'),'get_isFocused',{})==true
 end
 function self:text_focused()
  local ok,result=pcall(function()
   local typ=self:class('UnityEngine.EventSystems','EventSystem');local system=g.invoke(typ,'get_current',{})
   if not system then return false end
   local selected=g.invoke(system,'get_currentSelectedGameObject',{});if not selected then return false end
   for _,name in ipairs({'TMP_InputField','InputField'})do
    local field=g.invoke(selected,'GetComponent',{'System.String'},name)
    if field and g.invoke(field,'get_isFocused',{})then return true end
   end
   return false
  end)
  return ok and result==true
 end
 return self
end
return api
