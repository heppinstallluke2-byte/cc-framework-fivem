local schemaReady, callbacksRegistered = false, false
local busy, cooldowns, activeStores = {}, {}, {}
local function log(s) print(('[cc_clothing] %s'):format(tostring(s))) end
local function db(method, sql, params)
 local ok, result, err = pcall(function()
  if method=='DbQuery' then return exports.cc_core:DbQuery(sql,params or {}) end
  if method=='DbSingle' then return exports.cc_core:DbSingle(sql,params or {}) end
  if method=='DbInsert' then return exports.cc_core:DbInsert(sql,params or {}) end
  if method=='DbUpdate' then return exports.cc_core:DbUpdate(sql,params or {}) end
  error('unsupported database method')
 end)
 if not ok then return nil, tostring(result) end
 if err then return nil, tostring(err) end
 return result
end
local function ensureSchema()
 if schemaReady then return true end
 local ok, ready = pcall(function() return exports.cc_core:IsDatabaseReady() end)
 if not ok or ready ~= true then return false, 'database bridge is not ready' end
 local sqls={
 [[CREATE TABLE IF NOT EXISTS `cc_character_appearances` (`character_id` INT UNSIGNED NOT NULL, `license` VARCHAR(96) NOT NULL, `appearance_json` JSON NOT NULL, `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP, `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP, PRIMARY KEY (`character_id`), KEY `idx_cc_appearance_license` (`license`)) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci]],
 [[CREATE TABLE IF NOT EXISTS `cc_character_outfits` (`id` BIGINT UNSIGNED NOT NULL AUTO_INCREMENT, `character_id` INT UNSIGNED NOT NULL, `license` VARCHAR(96) NOT NULL, `outfit_name` VARCHAR(32) NOT NULL, `appearance_json` JSON NOT NULL, `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP, PRIMARY KEY (`id`), UNIQUE KEY `uq_cc_outfit_character_name` (`character_id`,`outfit_name`), KEY `idx_cc_outfit_license` (`license`)) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci]]}
 for i=1,#sqls do local _,err=db('DbQuery',sqls[i],{}); if err then log('schema initialisation failed: '..err); return false,err end end
 schemaReady=true; log('appearance and outfit tables ready'); return true
end
local function context(src)
 if type(src)~='number' or src<=0 or GetPlayerEndpoint(src)==nil then return nil,'Invalid session.' end
 local ok,ready=pcall(function() return exports.cc_core:IsDatabaseReady() end)
 if not ok or ready~=true then return nil,'Your account is still loading.' end
 local charOk,char=pcall(function() return exports.cc_characters:GetActiveCharacter(src) end)
 local playerOk,player=pcall(function() return exports.cc_core:GetPlayer(src) end)
 if not charOk or type(char)~='table' or not tonumber(char.id) then return nil,'Select a character before using the clothing shop.' end
 if not playerOk or type(player)~='table' or type(player.license)~='string' or player.license=='' then return nil,'Your account is still loading.' end
 return {id=tonumber(char.id),license=player.license}
end
local function storeById(id)
 if type(id)~='string' then return nil end
 for i=1,#CC_CLOTHING_CONFIG.Stores do if CC_CLOTHING_CONFIG.Stores[i].id==id then return CC_CLOTHING_CONFIG.Stores[i] end end
end
local function atStore(src,store)
 local ped=GetPlayerPed(src); if not ped or ped==0 or not DoesEntityExist(ped) then return false end
 local a=GetEntityCoords(ped); local b=vector3(store.coords.x,store.coords.y,store.coords.z)
 return #(a-b)<=CC_CLOTHING_CONFIG.MaxServerDistance
end
local function cooldown(src,key,seconds)
 local now=GetGameTimer(); cooldowns[src]=cooldowns[src] or {}
 if now<(cooldowns[src][key] or 0) then return false end
 cooldowns[src][key]=now+math.floor(seconds*1000); return true
end
local function integer(v,min,max)
 v=tonumber(v); return v and v==v and v%1==0 and v>=min and v<=max and v~=math.huge and v~=-math.huge
end
local function cleanAppearance(v)
 if type(v)~='table' or not integer(v.model,-2147483648,4294967295) or type(v.components)~='table' or type(v.props)~='table' then return nil end
 local out={model=tonumber(v.model),components={},props={}}
 local function safeCollection(value)
  if value==nil then return '' end
  if type(value)~='string' or #value>96 or value:find('[^%w_%-]') then return nil end
  return value
 end
 for id=0,11 do local x=v.components[tostring(id)] or v.components[id]; local collection=type(x)=='table' and safeCollection(x.collection) or nil; if type(x)~='table' or collection==nil or not integer(x.drawable,0,2000) or not integer(x.texture,0,200) or not integer(x.palette or 0,0,3) then return nil end; out.components[tostring(id)]={collection=collection,drawable=tonumber(x.drawable),texture=tonumber(x.texture),palette=tonumber(x.palette) or 0} end
 for id=0,7 do local x=v.props[tostring(id)] or v.props[id]; local collection=type(x)=='table' and safeCollection(x.collection) or nil; if type(x)~='table' or collection==nil or not integer(x.drawable,-1,2000) or not integer(x.texture or 0,0,200) then return nil end; out.props[tostring(id)]={collection=collection,drawable=tonumber(x.drawable),texture=tonumber(x.texture) or 0} end
 return out
end
local function decode(raw)
 if type(raw)~='string' then return nil end; local ok,v=pcall(json.decode,raw); return ok and type(v)=='table' and v or nil
end
local function readAppearance(ctx)
 local row,err=db('DbSingle','SELECT `appearance_json` FROM `cc_character_appearances` WHERE `character_id` = ? AND `license` = ? LIMIT 1',{ctx.id,ctx.license})
 if err then return nil,err end; return row and cleanAppearance(decode(row.appearance_json)) or nil
end
local function writeAppearance(ctx,v)
 local _,err=db('DbQuery',[[INSERT INTO `cc_character_appearances` (`character_id`,`license`,`appearance_json`) VALUES (?,?,?) ON DUPLICATE KEY UPDATE `appearance_json`=VALUES(`appearance_json`),`updated_at`=CURRENT_TIMESTAMP]],{ctx.id,ctx.license,json.encode(v)})
 return err==nil,err
end
local function outfits(ctx)
 local rows,err=db('DbQuery','SELECT `id`,`outfit_name` FROM `cc_character_outfits` WHERE `character_id` = ? AND `license` = ? ORDER BY `outfit_name` ASC',{ctx.id,ctx.license})
 if err or type(rows)~='table' then return {},err end
 local out={}; for i=1,#rows do out[#out+1]={id=tonumber(rows[i].id),name=tostring(rows[i].outfit_name)} end; return out
end
local function changes(a,b)
 local list={}
 for id=0,11 do local x,y=a.components[tostring(id)],b.components[tostring(id)]; if x.collection~=y.collection or x.drawable~=y.drawable or x.texture~=y.texture or x.palette~=y.palette then list[#list+1]={kind='component',slot=id} end end
 for id=0,7 do local x,y=a.props[tostring(id)],b.props[tostring(id)]; if x.collection~=y.collection or x.drawable~=y.drawable or x.texture~=y.texture then list[#list+1]={kind='prop',slot=id} end end
 return list
end
local function requireOpenShop(src,ctx)
 local id=activeStores[src]; local shop=id and storeById(id)
 if not shop or not atStore(src,shop) then activeStores[src]=nil; return nil,'Open a clothing shop before using the wardrobe.' end
 return shop
end
local function register()
 if callbacksRegistered then return end; callbacksRegistered=true
 exports.cc_lib:RegisterServerCallback('cc_clothing:loadAppearance',function(src,initial)
  local ctx,err=context(src); if not ctx then return {ok=false,error=err} end
  local ready,e=ensureSchema(); if not ready then return {ok=false,error=e} end
  local v,readErr=readAppearance(ctx); if readErr then return {ok=false,error='Saved appearance could not be loaded.'} end
  if not v then v=cleanAppearance(initial); if not v then return {ok=false,error='Current appearance is invalid.'} end; local saved,se=writeAppearance(ctx,v); if not saved then return {ok=false,error=se or 'Appearance could not be saved.'} end end
  return {ok=true,appearance=v}
 end)
 exports.cc_lib:RegisterServerCallback('cc_clothing:openStore',function(src,id,initial)
  local ctx,err=context(src); if not ctx then return {ok=false,error=err} end
  local shop=storeById(id); if not shop or not atStore(src,shop) then return {ok=false,error='You must be inside a clothing shop to browse.'} end
  local ready,e=ensureSchema(); if not ready then return {ok=false,error=e} end
  local v,readErr=readAppearance(ctx); if readErr then return {ok=false,error='Saved appearance could not be loaded.'} end
  if not v then v=cleanAppearance(initial); if not v then return {ok=false,error='Current appearance could not be read.'} end; local saved,se=writeAppearance(ctx,v); if not saved then return {ok=false,error=se or 'Appearance could not be initialised.'} end end
  local list,listErr=outfits(ctx); if listErr then return {ok=false,error='Saved outfits could not be loaded.'} end
  activeStores[src]=shop.id
  return {ok=true,store={id=shop.id,label=shop.label},appearance=v,outfits=list,categories=CC_CLOTHING_CONFIG.Categories,componentPrices=CC_CLOTHING_CONFIG.ComponentPrices,propPrices=CC_CLOTHING_CONFIG.PropPrices,currency=CC_CLOTHING_CONFIG.CurrencySymbol}
 end)
 exports.cc_lib:RegisterServerCallback('cc_clothing:purchase',function(src,id,raw,payment)
  if busy[src] then return {ok=false,error='A purchase is already processing.'} end; busy[src]=true
  local function done(v) busy[src]=nil; return v end
  local ctx,err=context(src); if not ctx then return done({ok=false,error=err}) end
  local shop=storeById(id); if not shop or activeStores[src]~=id or not atStore(src,shop) then return done({ok=false,error='Remain at the clothing shop to purchase.'}) end
  if not cooldown(src,'purchase',CC_CLOTHING_CONFIG.PurchaseCooldownSeconds) then return done({ok=false,error='Please wait before purchasing again.'}) end
  if payment~='cash' and payment~='bank' then return done({ok=false,error='Choose cash or bank payment.'}) end
  local v=cleanAppearance(raw); if not v then return done({ok=false,error='Outfit data is invalid.'}) end
  local old,readErr=readAppearance(ctx); if readErr or not old then return done({ok=false,error='Saved outfit could not be verified.'}) end
  if old.model~=v.model then return done({ok=false,error='Character model changed; reopen the shop.'}) end
  local diff=changes(old,v); if #diff==0 then return done({ok=false,error='Choose at least one new item before checkout.'}) end
  local total=0
  for i=1,#diff do local x=diff[i]; local price=x.kind=='component' and CC_CLOTHING_CONFIG.ComponentPrices[x.slot] or CC_CLOTHING_CONFIG.PropPrices[x.slot]; if type(price)~='number' or price<=0 then return done({ok=false,error='An item could not be priced.'}) end; total=total+price end
  total=math.floor(total*100+0.5)/100
  local ok,paid,payErr=pcall(function() return exports.cc_core:RemoveMoney(src,payment,total,'Clothing shop purchase') end)
  if not ok or paid~=true then return done({ok=false,error=payErr or 'Insufficient funds.'}) end
  local saved,saveErr=writeAppearance(ctx,v)
  if not saved then pcall(function() exports.cc_core:AddMoney(src,payment,total,'Clothing purchase refund') end); return done({ok=false,error=saveErr or 'Save failed; payment refunded.'}) end
  return done({ok=true,total=total,formattedTotal=('%s%.2f'):format(CC_CLOTHING_CONFIG.CurrencySymbol,total),appearance=v})
 end)
 exports.cc_lib:RegisterServerCallback('cc_clothing:listOutfits',function(src)
  local ctx,err=context(src); if not ctx then return {ok=false,error=err} end
  local shop,shopErr=requireOpenShop(src,ctx); if not shop then return {ok=false,error=shopErr} end
  local ready,e=ensureSchema(); if not ready then return {ok=false,error=e} end
  local list,listErr=outfits(ctx); if listErr then return {ok=false,error='Could not load outfits.'} end; return {ok=true,outfits=list}
 end)
 exports.cc_lib:RegisterServerCallback('cc_clothing:saveOutfit',function(src,name,raw)
  local ctx,err=context(src); if not ctx then return {ok=false,error=err} end
  local shop,shopErr=requireOpenShop(src,ctx); if not shop then return {ok=false,error=shopErr} end
  local ready,e=ensureSchema(); if not ready then return {ok=false,error=e} end
  if not cooldown(src,'outfit',CC_CLOTHING_CONFIG.OutfitCooldownSeconds) then return {ok=false,error='Please wait before saving another outfit.'} end
  name=exports.cc_lib:SanitizeInput(tostring(name or ''),CC_CLOTHING_CONFIG.MaxOutfitNameLength); name=tostring(name or ''):gsub('^%s+',''):gsub('%s+$','')
  if #name<2 then return {ok=false,error='Outfit name must be at least two characters.'} end
  local v=cleanAppearance(raw); if not v then return {ok=false,error='Outfit data is invalid.'} end
  local old,readErr=readAppearance(ctx); if readErr or not old or json.encode(old)~=json.encode(v) then return {ok=false,error='Purchase your current selections before saving an outfit.'} end
  local list,listErr=outfits(ctx); if listErr then return {ok=false,error='Could not check saved outfits.'} end
  if #list>=CC_CLOTHING_CONFIG.MaxOutfits then return {ok=false,error='Saved outfit limit reached.'} end
  local _,e=db('DbQuery','INSERT INTO `cc_character_outfits` (`character_id`,`license`,`outfit_name`,`appearance_json`) VALUES (?,?,?,?)',{ctx.id,ctx.license,name,json.encode(v)})
  if e then return {ok=false,error='That outfit name may already be in use.'} end
  return {ok=true,outfits=outfits(ctx)}
 end)
 exports.cc_lib:RegisterServerCallback('cc_clothing:wearOutfit',function(src,id)
  local ctx,err=context(src); if not ctx then return {ok=false,error=err} end
  local shop,shopErr=requireOpenShop(src,ctx); if not shop then return {ok=false,error=shopErr} end
  local ready,e=ensureSchema(); if not ready then return {ok=false,error=e} end; id=tonumber(id)
  if not id or id<1 or id%1~=0 then return {ok=false,error='Choose a valid outfit.'} end
  local row,e=db('DbSingle','SELECT `appearance_json` FROM `cc_character_outfits` WHERE `id` = ? AND `character_id` = ? AND `license` = ? LIMIT 1',{id,ctx.id,ctx.license})
  local v=not e and row and cleanAppearance(decode(row.appearance_json)) or nil
  if not v then return {ok=false,error='Saved outfit could not be loaded.'} end
  local saved,se=writeAppearance(ctx,v); if not saved then return {ok=false,error=se or 'Outfit could not be equipped.'} end
  return {ok=true,appearance=v}
 end)
 exports.cc_lib:RegisterServerCallback('cc_clothing:deleteOutfit',function(src,id)
  local ctx,err=context(src); if not ctx then return {ok=false,error=err} end
  local shop,shopErr=requireOpenShop(src,ctx); if not shop then return {ok=false,error=shopErr} end
  local ready,e=ensureSchema(); if not ready then return {ok=false,error=e} end; id=tonumber(id)
  if not id or id<1 or id%1~=0 then return {ok=false,error='Choose a valid outfit.'} end
  local _,e=db('DbQuery','DELETE FROM `cc_character_outfits` WHERE `id` = ? AND `character_id` = ? AND `license` = ?',{id,ctx.id,ctx.license})
  if e then return {ok=false,error='Outfit could not be deleted.'} end; return {ok=true}
 end)
end
RegisterNetEvent('cc_clothing:server:closeStore',function() activeStores[source]=nil end)
AddEventHandler('onResourceStart',function(name)
 if name~=GetCurrentResourceName() then return end; register()
 CreateThread(function() for _=1,90 do if ensureSchema() then return end; Wait(1000) end; log('DB not ready; schema will initialise at first use') end)
 log(('clothing service ready (%d stores)'):format(#CC_CLOTHING_CONFIG.Stores))
end)
AddEventHandler('playerDropped',function() local src=source; busy[src]=nil; cooldowns[src]=nil; activeStores[src]=nil end)
