local shopOpen, openingShop, stopping = false, false, false
local activeStore, previewCam, originalHeading, currentCategory = nil, nil, nil, nil
local storeBlips, storeZones = {}, {}
local originalAppearance, currentAppearance = nil, nil
local cameraDistance, cameraRotation = 2.35, 0.0
local function notify(text,kind) pcall(function() exports.cc_lib:Notify(text,kind or 'inform') end) end
local function captureAppearance()
 local ped=PlayerPedId(); if ped==0 or not DoesEntityExist(ped) then return nil end
 local a={model=GetEntityModel(ped),components={},props={}}
 for id=0,11 do a.components[tostring(id)]={collection=GetPedDrawableVariationCollectionName(ped,id) or '',drawable=GetPedDrawableVariationCollectionLocalIndex(ped,id),texture=GetPedTextureVariation(ped,id),palette=GetPedPaletteVariation(ped,id)} end
 for id=0,7 do local d=GetPedPropCollectionLocalIndex(ped,id); a.props[tostring(id)]={collection=GetPedPropCollectionName(ped,id) or '',drawable=d,texture=d>=0 and GetPedPropTextureIndex(ped,id) or 0} end
 return a
end
local function applyAppearance(a)
 local ped=PlayerPedId(); if ped==0 or not DoesEntityExist(ped) or type(a)~='table' or tonumber(a.model)~=GetEntityModel(ped) then return false end
 for id=0,11 do local x=a.components and (a.components[tostring(id)] or a.components[id]); if type(x)=='table' then SetPedCollectionComponentVariation(ped,id,tostring(x.collection or ''),tonumber(x.drawable) or 0,tonumber(x.texture) or 0,tonumber(x.palette) or 0) end end
 for id=0,7 do local x=a.props and (a.props[tostring(id)] or a.props[id]); if type(x)=='table' then local d=tonumber(x.drawable) or -1; if d<0 then ClearPedProp(ped,id) else SetPedCollectionPropIndex(ped,id,tostring(x.collection or ''),d,tonumber(x.texture) or 0,true) end end end
 return true
end
local function callback(name,args,done)
 local ok,id=pcall(function() return exports.cc_lib:TriggerServerCallback(name,function(success,result) done(success==true,result) end,table.unpack(args or {})) end)
 if not ok or id==false then done(false,{error='Could not contact the clothing service.'}) end
end
local function focusCamera()
 if not previewCam or not currentCategory then return end
 local ped=PlayerPedId(); if ped==0 or not DoesEntityExist(ped) then return end
 local c=GetEntityCoords(ped); PointCamAtCoord(previewCam,c.x,c.y,c.z+(tonumber(currentCategory.focus) or 0.35))
end
local function updateCamera()
 if not previewCam then return end
 local ped=PlayerPedId(); if ped==0 or not DoesEntityExist(ped) then return end
 local c=GetOffsetFromEntityInWorldCoords(ped,0.0,cameraDistance,0.22); SetCamCoord(previewCam,c.x,c.y,c.z); focusCamera()
end
local function openCamera()
 local ped=PlayerPedId(); if ped==0 or not DoesEntityExist(ped) then return end
 originalHeading=GetEntityHeading(ped); FreezeEntityPosition(ped,true)
 previewCam=CreateCam('DEFAULT_SCRIPTED_CAMERA',true); cameraDistance=2.35; cameraRotation=0.0
 updateCamera(); SetCamFov(previewCam,38.0); SetCamActive(previewCam,true); RenderScriptCams(true,true,350,true,true)
end
local function closeCamera()
 if previewCam then RenderScriptCams(false,true,300,true,true); DestroyCam(previewCam,false); previewCam=nil end
 local ped=PlayerPedId(); if ped~=0 and DoesEntityExist(ped) then FreezeEntityPosition(ped,false); if originalHeading then SetEntityHeading(ped,originalHeading) end end
 originalHeading=nil
end
local function closeShop(cancel)
 TriggerServerEvent('cc_clothing:server:closeStore')
 if not shopOpen then openingShop=false; SetNuiFocus(false,false); SetNuiFocusKeepInput(false); return end
 shopOpen=false; if cancel and originalAppearance then applyAppearance(originalAppearance) end
 SendNUIMessage({action='close'}); SetNuiFocus(false,false); SetNuiFocusKeepInput(false); closeCamera()
 activeStore=nil; currentCategory=nil; originalAppearance=nil; currentAppearance=nil
end
local function openStore(id)
 if stopping or shopOpen or openingShop then return end
 local char=LocalPlayer.state.ccActiveCharacter
 if type(char)~='table' or not tonumber(char.id) then notify('Select a character before visiting a clothing shop.','error'); return end
 local initial=captureAppearance(); if not initial then notify('Your character is not ready to change clothes.','error'); return end
 openingShop=true
 callback('cc_clothing:openStore',{id,initial},function(ok,r)
  openingShop=false
  if stopping then TriggerServerEvent('cc_clothing:server:closeStore'); return end
  if not ok or type(r)~='table' or r.ok~=true then notify(type(r)=='table' and r.error or 'Clothing shop unavailable.','error'); return end
  local ped=PlayerPedId(); if ped==0 or not DoesEntityExist(ped) then TriggerServerEvent('cc_clothing:server:closeStore'); return end
  shopOpen=true; activeStore=id; originalAppearance=r.appearance or initial; applyAppearance(originalAppearance); currentAppearance=captureAppearance(); openCamera()
  SetNuiFocus(true,true); SetNuiFocusKeepInput(false)
  SendNUIMessage({action='open',store=r.store,categories=r.categories,appearance=currentAppearance,outfits=r.outfits or {},componentPrices=r.componentPrices,propPrices=r.propPrices,currency=r.currency or '£',pageSize=40})
 end)
end
AddEventHandler('cc_clothing:client:targetOpenStore', function(storeId)
 if type(storeId)=='string' then openStore(storeId) end
end)
local function setupStores()
 for i=1,#CC_CLOTHING_CONFIG.Stores do
  local store=CC_CLOTHING_CONFIG.Stores[i]
  if CC_CLOTHING_CONFIG.Blips then
   local b=AddBlipForCoord(store.coords.x,store.coords.y,store.coords.z); SetBlipSprite(b,CC_CLOTHING_CONFIG.StoreBlip.sprite); SetBlipDisplay(b,4); SetBlipScale(b,CC_CLOTHING_CONFIG.StoreBlip.scale); SetBlipColour(b,CC_CLOTHING_CONFIG.StoreBlip.colour); SetBlipAsShortRange(b,true); BeginTextCommandSetBlipName('STRING'); AddTextComponentSubstringPlayerName(store.label); EndTextCommandSetBlipName(b); storeBlips[#storeBlips+1]=b
  end
  local zone='cc_clothing_'..store.id
  exports.cc_target:AddSphereZone({name=zone,coords=vector3(store.coords.x,store.coords.y,store.coords.z),radius=6.5,maxDistance=CC_CLOTHING_CONFIG.InteractionDistance,options={{name=zone..'_browse',label='Browse clothing',icon='fa-solid fa-shirt',distance=CC_CLOTHING_CONFIG.InteractionDistance,event='cc_clothing:client:targetOpenStore',args=store.id,onSelect=function() openStore(store.id) end}}})
  storeZones[#storeZones+1]=zone
 end
end
RegisterNUICallback('close',function(_,cb) closeShop(true); cb({ok=true}) end)
RegisterNUICallback('capture',function(_,cb) cb({ok=true,appearance=captureAppearance()}) end)
local function collectionNames(ped)
 local names={}
 for i=0,GetPedCollectionsCount(ped)-1 do names[#names+1]=GetPedCollectionName(ped,i) or '' end
 return names
end
local function collectionDrawableCount(ped,cat,collection)
 if cat.kind=='component' then return GetNumberOfPedCollectionDrawableVariations(ped,cat.slot,collection) end
 return GetNumberOfPedCollectionPropDrawableVariations(ped,cat.slot,collection)
end
local function collectionTextureCount(ped,cat,collection,drawable)
 if cat.kind=='component' then return GetNumberOfPedCollectionTextureVariations(ped,cat.slot,collection,drawable) end
 return GetNumberOfPedCollectionPropTextureVariations(ped,cat.slot,collection,drawable)
end
local function collectionSource(collection)
 if collection=='' then return 'Base game' end
 if collection:lower():find('smscivilian',1,true) then return 'Lore Friendly Clothing' end
 return collection
end
local function currentInCollection(ped,cat,collection,drawable)
 if cat.kind=='component' then return GetPedDrawableVariationCollectionName(ped,cat.slot)==collection and GetPedDrawableVariationCollectionLocalIndex(ped,cat.slot)==drawable end
 return GetPedPropCollectionName(ped,cat.slot)==collection and GetPedPropCollectionLocalIndex(ped,cat.slot)==drawable
end
RegisterNUICallback('catalogue',function(data,cb)
 if not shopOpen or type(data)~='table' then cb({ok=false,error='Shop session is closed.'}); return end
 local cat; for i=1,#CC_CLOTHING_CONFIG.Categories do if CC_CLOTHING_CONFIG.Categories[i].id==tostring(data.category) then cat=CC_CLOTHING_CONFIG.Categories[i]; break end end
 if not cat then cb({ok=false,error='Choose a valid category.'}); return end
 currentCategory=cat; focusCamera(); local ped=PlayerPedId(); local names=collectionNames(ped); local collections={}; local count=0
 for i=1,#names do local n=names[i]; local c=collectionDrawableCount(ped,cat,n); collections[#collections+1]={name=n,count=c}; count=count+c end
 local hasRemove=cat.kind=='prop'; local total=count+(hasRemove and 1 or 0)
 local page=math.max(0,math.floor(tonumber(data.page) or 0)); local size=CC_CLOTHING_CONFIG.PageSize; local first=page*size; local last=math.min(total-1,first+size-1); local items={}
 for absolute=first,last do
  if hasRemove and absolute==0 then items[#items+1]={collection='',drawable=-1,texture=0,textures=1,selected=GetPedPropCollectionLocalIndex(ped,cat.slot)<0,label='Remove'}
  else
   local offset=absolute-(hasRemove and 1 or 0)
   for i=1,#collections do local c=collections[i]; if offset<c.count then
    local drawable=offset; local textures=collectionTextureCount(ped,cat,c.name,drawable); if textures<1 then textures=1 end
    local current=currentInCollection(ped,cat,c.name,drawable); local texture=current and (cat.kind=='component' and GetPedTextureVariation(ped,cat.slot) or GetPedPropTextureIndex(ped,cat.slot)) or 0
    items[#items+1]={collection=c.name,source=collectionSource(c.name),drawable=drawable,texture=texture,textures=textures,selected=current==true}; break
   else offset=offset-c.count end end
  end
 end
 local price=cat.kind=='component' and CC_CLOTHING_CONFIG.ComponentPrices[cat.slot] or CC_CLOTHING_CONFIG.PropPrices[cat.slot]
 cb({ok=true,category=cat.id,items=items,page=page,pages=math.max(1,math.ceil(total/size)),total=total,price=price})
end)
RegisterNUICallback('preview',function(data,cb)
 if not shopOpen or type(data)~='table' then cb({ok=false}); return end
 local cat; for i=1,#CC_CLOTHING_CONFIG.Categories do if CC_CLOTHING_CONFIG.Categories[i].id==data.category then cat=CC_CLOTHING_CONFIG.Categories[i]; break end end
 local d,t=tonumber(data.drawable),tonumber(data.texture); local collection=type(data.collection)=='string' and data.collection or ''; local ped=PlayerPedId()
 if not cat or not d or not t or d%1~=0 or t%1~=0 or ped==0 or not DoesEntityExist(ped) then cb({ok=false}); return end
 if cat.kind=='component' then
  local valid=false; for _,name in ipairs(collectionNames(ped)) do if name==collection then local count=GetNumberOfPedCollectionDrawableVariations(ped,cat.slot,name); if d>=0 and d<count then local tc=GetNumberOfPedCollectionTextureVariations(ped,cat.slot,name,d); valid=t>=0 and t<math.max(1,tc) end; break end end
  if not valid then cb({ok=false}); return end
  SetPedCollectionComponentVariation(ped,cat.slot,collection,d,t,0)
 else
  if d==-1 then ClearPedProp(ped,cat.slot) else
   local valid=false; for _,name in ipairs(collectionNames(ped)) do if name==collection then local count=GetNumberOfPedCollectionPropDrawableVariations(ped,cat.slot,name); if d>=0 and d<count then local tc=GetNumberOfPedCollectionPropTextureVariations(ped,cat.slot,name,d); valid=t>=0 and t<math.max(1,tc) end; break end end
   if not valid then cb({ok=false}); return end
   SetPedCollectionPropIndex(ped,cat.slot,collection,d,t,true)
  end
 end
 currentAppearance=captureAppearance(); cb({ok=true})
end)
RegisterNUICallback('rotate',function(data,cb)
 if shopOpen then cameraRotation=cameraRotation+(tonumber(data.direction) or 0)*12.0; local ped=PlayerPedId(); if ped~=0 and DoesEntityExist(ped) then SetEntityHeading(ped,(originalHeading+cameraRotation)%360.0); updateCamera() end end; cb({ok=true})
end)
RegisterNUICallback('zoom',function(data,cb)
 if shopOpen and previewCam then cameraDistance=math.max(1.2,math.min(4.2,cameraDistance+(tonumber(data.direction) or 0)*0.25)); updateCamera() end; cb({ok=true})
end)
RegisterNUICallback('purchase',function(data,cb)
 if not shopOpen or type(data)~='table' then cb({ok=false,error='Shop session is closed.'}); return end
 callback('cc_clothing:purchase',{activeStore,captureAppearance(),tostring(data.payment or '')},function(ok,r)
  if ok and type(r)=='table' and r.ok then originalAppearance=r.appearance; currentAppearance=r.appearance; SendNUIMessage({action='purchaseComplete',total=r.formattedTotal,appearance=r.appearance}); cb({ok=true,total=r.formattedTotal}) else cb({ok=false,error=type(r)=='table' and r.error or 'Purchase failed.'}) end
 end)
end)
RegisterNUICallback('outfits',function(_,cb) callback('cc_clothing:listOutfits',{},function(ok,r) cb(ok and type(r)=='table' and r.ok and {ok=true,outfits=r.outfits} or {ok=false,error=type(r)=='table' and r.error or 'Could not load outfits.'}) end) end)
RegisterNUICallback('saveOutfit',function(data,cb)
 if not shopOpen or type(data)~='table' then cb({ok=false,error='Shop session is closed.'}); return end
 callback('cc_clothing:saveOutfit',{data.name,captureAppearance()},function(ok,r) if ok and type(r)=='table' and r.ok then cb({ok=true,outfits=r.outfits}) else cb({ok=false,error=type(r)=='table' and r.error or 'Could not save outfit.'}) end end)
end)
RegisterNUICallback('wearOutfit',function(data,cb)
 if not shopOpen or type(data)~='table' then cb({ok=false,error='Shop session is closed.'}); return end
 callback('cc_clothing:wearOutfit',{data.id},function(ok,r)
  if not ok or type(r)~='table' or not r.ok then cb({ok=false,error=type(r)=='table' and r.error or 'Could not equip outfit.'}); return end
  if applyAppearance(r.appearance) then originalAppearance=r.appearance; currentAppearance=captureAppearance(); SendNUIMessage({action='appearanceChanged',appearance=currentAppearance}); cb({ok=true}) else cb({ok=false,error='Outfit character model does not match.'}) end
 end)
end)
RegisterNUICallback('deleteOutfit',function(data,cb) callback('cc_clothing:deleteOutfit',{data.id},function(ok,r) cb(ok and type(r)=='table' and r.ok and {ok=true} or {ok=false,error=type(r)=='table' and r.error or 'Could not delete outfit.'}) end) end)
local function loadSavedAppearance()
 SetTimeout(1800,function()
  if stopping then return end
  local char=LocalPlayer.state.ccActiveCharacter; if type(char)~='table' or not tonumber(char.id) then return end
  local a=captureAppearance(); if not a then return end
  callback('cc_clothing:loadAppearance',{a},function(ok,r) if ok and type(r)=='table' and r.ok and applyAppearance(r.appearance) then currentAppearance=r.appearance end end)
 end)
end
RegisterNetEvent('cc_characters:client:characterLoaded',loadSavedAppearance)
local function clearStoreRegistrations()
 for i=1,#storeZones do exports.cc_target:RemoveZone(storeZones[i]) end
 storeZones={}
 for i=1,#storeBlips do if DoesBlipExist(storeBlips[i]) then RemoveBlip(storeBlips[i]) end end
 storeBlips={}
end
AddEventHandler('onClientResourceStart',function(name)
 if name==GetCurrentResourceName() then
  setupStores(); loadSavedAppearance()
 elseif name=='cc_target' then
  -- Target options are held by cc_target. Restore clothing shop zones after
  -- its restart, which otherwise leaves the UI opening with an empty list.
  clearStoreRegistrations(); setupStores()
 end
end)
AddEventHandler('onResourceStop',function(name)
 if name~=GetCurrentResourceName() then return end; stopping=true; closeShop(true)
 for i=1,#storeBlips do if DoesBlipExist(storeBlips[i]) then RemoveBlip(storeBlips[i]) end end
 for i=1,#storeZones do exports.cc_target:RemoveZone(storeZones[i]) end
end)
