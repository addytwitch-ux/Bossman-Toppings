-- Bossman Toppings v1.0.55
-- Select consumables on first startup; selections and tracker settings are saved.
-- Tracker behavior: available items first, missing items faded to the right,
-- active buffs hidden until <= 5 minutes remain, then shown with a red timer/pulse.

-- SavedVariables are only loaded by WoW AFTER this file has run (right before
-- ADDON_LOADED fires). So DB is just a placeholder here; initDB() below binds it to
-- the real saved table once ADDON_LOADED arrives. (Before 1.0.2 the addon grabbed the
-- table at file load, kept using a stale copy, and so never saw or saved your choices.)
local DB = { selected = {} }
local ICON_PATH = "Interface\\AddOns\\BossmanToppings\\Icon"
local defaults = { scale=1, size=38, gap=5, missingAlpha=.4, x=0, y=-170, raidOnly=false, readyCheckOnly=false,
  hidden=false, minimapHidden=false, minimapAngle=215,
  borderStyle="cooldown",
  timeFontSize=12, countFontSize=10, fontName="Default", altRanks=true, showDowngrades=true,
  hideTitle=false, combatResources=false }
local dbReady, onDBReady = false
local function initDB()
  if type(ElementalShamanConsumesDB) ~= "table" then ElementalShamanConsumesDB = {} end
  DB = ElementalShamanConsumesDB
  -- Border thickness is now fixed; the Cooldown Manager style is the new-install default.
  DB.borderSize = 1
  if DB.borderStyle == "soft" or DB.borderStyle == "rounded" or DB.borderStyle == "dark" or DB.borderStyle == "shadow" then DB.borderStyle = "thin" end
  if type(DB.selected) ~= "table" then DB.selected = {} end
  if type(DB.profiles) ~= "table" then DB.profiles = {} end
  for k,v in pairs(defaults) do if DB[k] == nil then DB[k] = v end end
  if not DB.showAllDefaultSet then DB.showAllDefaultSet = true; DB.showDowngrades = true end -- one-time: "Show All" now starts ticked
  dbReady = true
  if onDBReady then onDBReady() end -- applies the items added / removed with the Manage window
end

local CATEGORIES = {
  { name="Flask", items={
    {13511,"Flask of Distilled Wisdom"}, {13512,"Flask of Supreme Power"},
    {13510,"Flask of the Titans"}, {274273,"Flask of Natural Accuracy"},
    {274274,"Flask of Natural Aggression"}, {274275,"Flask of Natural Precision"},
    {274276,"Flask of Natural Swiftness"},
  }},
  { name="Elixir - Strength", items={
    {250351,"Elixir of the Grizzly"}, {9206,"Elixir of Greater Strength"},
  }},
  { name="Elixir - Agility", items={
    {13452,"Elixir of the Mongoose"}, {9187,"Elixir of Greater Agility"}, {250328,"Elixir of Cunning"},
  }},
  { name="Elixir - Intellect", items={
    {250337,"Elixir of the Owl"}, {9179,"Elixir of Greater Intellect"}
  }},
  { name="Elixir - Spirit", items={
    {250338,"Elixir of Sages"}, {250348,"Elixir of the Whale"}, {250347,"Elixir of Greater Spirit"},
  }},
  { name="Elixir - Healing", items={ {250333,"Greater Cleric's Elixir"} }},
  { name="Elixir - Attack Power", items={
    {12820,"Winterfall Firewater"}, {246948,"Distilled Firewater"},
  }},
  { name="Elixir - Spell Power", items={
    {13454,"Greater Arcane Elixir"}, {250343,"Elixir of Nature Power"}, {6373,"Elixir of Firepower"},
    {17708,"Elixir of Frost Power"}, {21546,"Elixir of Holy Power"}, {9264,"Elixir of Shadow Power"},
  }},
  { name="Elixir - Maximum Health", items={
    {250329,"Elixir of the Phalanx"}, {250335,"Elixir of Greater Fortitude"},
  }},
  { name="Elixir - MP5", items={ {250341,"Greater Mageblood Elixir"} }},
  { name="Elixir - Physical Damage", items={ {247755,"Elixir of Minor Force"}, {5206,"Bogling Root"} }},
  { name="Food - Strength", items={
    {250070,"Bear Bruscitti"}, {250071,"Steaming Stag Steak"}, {20452,"Smoked Desert Dumplings"},
  }},
  { name="Food - Agility", items={ {250069,"Flank au Poivre"}, {250072,"Swiftstrike Steak"} }},
  { name="Food - Attack Power", items={ {13932,"Poached Sunscale Salmon"}, {13934,"Mightfish Steak"} }},
  { name="Food - Spell Power", items={ {13933,"Lobster Stew"}, {13935,"Baked Salmon"} }},
  { name="Food - Healing", items={ {249870,"Sage's Tea"} }},
  { name="Food - Intellect", items={ {250066,"Soaring Pamplona"}, {250067,"Bat Hachee"} }},
  { name="Food - Spirit", items={ {249876,"Wicked Smoothie"} }},
  { name="Food - Unique", items={ {12217,"Dragonbreath Chili"} }},
  { name="Potions", items={
    {250937,"Major Spellblasting Potion"}, {250943,"Major Frenzy Potion"}, {13442,"Mighty Rage Potion"},
    {13444,"Major Mana Potion"}, {13443,"Superior Mana Potion"}, {13446,"Major Healing Potion"}, {3928,"Superior Healing Potion"}, {9224,"Potion of Demon Slaying"}, {250955,"Potion of Beast Slaying"},
  }},
  { name="Runes", items={
    {9421,"Major Healthstone"}, {8008,"Mana Ruby"}, {8007,"Mana Citrine"}, {12662,"Demonic Rune"}, {20520,"Dark Rune"},
    {13603,"Major Spellstone"}, {13701,"Major Firestone"},
  }},
  { name="Scrolls", items={
    {277493,"Scroll of Cat Familiar"}, {277502,"Scroll of Imbue Precision"}, {277500,"Scroll of Imbue Greater Flame"},
  }},
  { name="Other", items={
    {8410,"R.O.I.D.S."}, {12451,"Juju Power"}, {12460,"Juju Might"}, {12458,"Juju Guile"},
  }},
  { name="Weapon Buff", items={
    {18262,"Elemental Sharpening Stone"}, {12404,"Dense Sharpening Stone"}, {12643,"Dense Weightstone"},
    {20749,"Brilliant Wizard Oil"}, {20750,"Wizard Oil"},
    {20748,"Brilliant Mana Oil"}, {20747,"Lesser Mana Oil"},
    {3824,"Shadow Oil"}, {3829,"Frost Oil"} 
  }},
}

-- Item ID -> exact buff (aura) name shown on the character. Items that are not listed
-- here fall back to the item name. Every item in a "Food - ..." category is mapped to
-- "Well Fed" automatically (see FOOD_EXCEPTIONS below).
local AURA_BY_ITEM = {
  -- Flasks
  [13512]="Supreme Power",                  -- Flask of Supreme Power
  [13511]="Distilled Wisdom",               -- Flask of Distilled Wisdom
  [274273]="Flask of Natural Accuracy",
  [274274]="Flask of Natural Aggression",
  [274275]="Flask of Natural Precision",
  -- Elixirs
  [9206]="Greater Strength",                -- Elixir of Greater Strength
  [9187]="Greater Agility",                 -- Elixir of Greater Agility
  [250328]="Elixir of Cunning",
  [13452]="Elixir of the Mongoose",
  [250351]="Elixir of the Grizzly",
  [12820]="Winterfall Firewater",
  [246948]="Winterfall Firewater",          -- Distilled Firewater gives the same buff
  [250338]="Elixir of Sages",
  [250348]="Elixir of the Whale",
  [250337]="Elixir of the Owl",
  [9179]="Greater Intellect",               -- Elixir of Greater Intellect
  [250329]="Elixir of the Phalanx",
  [250335]="Elixir of Greater Fortitude",
  [250341]="Greater Mageblood Elixir",
  [5206]="Fury of the Bogling",             -- Bogling Root
  [250343]="Elixir of Nature Power",        -- replaces the old "Nature Power" entry
  -- Kept from the previous version
  [13454]="Greater Arcane Elixir", [6373]="Fire Power",
  [277493]="Cat Familiar",                  -- Scroll of Cat Familiar
  [277502]="Imbue Precision",               -- Scroll of Imbue Precision
  [277500]="Imbue Greater Flame",           -- Scroll of Imbue Greater Flame
  [8410]="Rage of Ages",                    -- R.O.I.D.S.
  [12451]="Juju Power",
  [12460]="Juju Might",
  [12458]="Juju Guile",
  [9264]="Shadow Power",                    -- Elixir of Shadow Power
  [17708]="Frost Power",                    -- Elixir of Frost Power
  -- Food with its own buff name
  [12217]="Dragonbreath Chili",
}
-- Buffs matched by spell ID (in addition to the name), for items whose aura name may differ.
local AURA_SPELL_BY_ITEM = {
  [250347]=1250979, -- Elixir of Greater Spirit
  [20747]=25120,    -- Lesser Mana Oil
  [20748]=25123,    -- Brilliant Mana Oil
  [20749]=25122,    -- Brilliant Wizard Oil
}
-- A tracked elixir is NOT shown in the tracker while a class buff already covers it.
local COVERED_BY = {
  [9179]={"Arcane Intellect","Arcane Brilliance"},    -- Elixir of Greater Intellect
  [250347]={"Divine Spirit","Prayer of Spirit"},      -- Elixir of Greater Spirit
}
-- Food items that do NOT give "Well Fed".
local FOOD_EXCEPTIONS = { [12217]=true }
-- Oils / stones that are applied to the weapon: they count as buffed while the weapon carries the enchant
-- (read from the weapon, not from an aura). 20749 Brilliant Wizard Oil, 20747 Lesser Mana Oil, 20748 Brilliant Mana Oil.
local WEAPON_ENCHANTS = { [12404]=true, [12643]=true, [20750]=true, [20749]=true, [20747]=true, [20748]=true, [3824]=true, [3829]=true, [18262]=true }

-- Categories shown on a second line under the other consumables in the tracker.
local SECOND_LINE_CATEGORIES = { ["Potions"]=true, ["Runes"]=true, ["Scrolls"]=true }
-- Warlock weapon stones: applied like an oil, but tracked separately because they stack with oils.
-- Value = word that appears in the weapon tooltip line of the enchant.
local STONE_WORDS = { [13603]="spellstone", [13701]="firestone", [277502]="precision", [277500]="greater flame" }
-- Auras of the imbue scrolls: while one is up, an unexplained weapon enchant is the scroll, not an oil.
local IMBUE_SCROLL_AURAS = { ["Imbue Precision"]=true, ["Imbue Greater Flame"]=true }

-- Other ranks: a tracked consumable can be stood in for by another rank of it.
--   RANKS.better: tracked item -> better items; shown whenever you carry one (best first)
--   RANKS.lesser: tracked item -> lower items; shown only when the tracked item is NOT in your bags
-- If both are in your bags the tracked / better one is shown. The tracked item always comes back
-- as soon as it is in your bags again. A stand-in counts as buffed only through ITS OWN buff, so a
-- lower oil's buff never hides a better oil that you carry (you can overwrite it).
-- RANKS.downgrade = the lower versions; their tick boxes are hidden unless "Show All" is on.
local RANKS = {
  better = {
    [12404]={18262},   -- Dense Sharpening Stone -> Elemental Sharpening Stone
    [12643]={18262},   -- Dense Weightstone      -> Elemental Sharpening Stone
    [20750]={20749},   -- Wizard Oil             -> Brilliant Wizard Oil
    [20747]={20748},   -- Lesser Mana Oil        -> Brilliant Mana Oil
    [13443]={13444},   -- Superior Mana Potion   -> Major Mana Potion
    [3928]={13446},    -- Superior Healing Potion -> Major Healing Potion
  },
  lesser = {
    [20749]={20750},   -- Brilliant Wizard Oil   -> Wizard Oil
    [20748]={20747},   -- Brilliant Mana Oil     -> Lesser Mana Oil
    [13444]={13443},   -- Major Mana Potion      -> Superior Mana Potion
    [13446]={3928},    -- Major Healing Potion   -> Superior Healing Potion
  },
  downgrade = { [20747]=true, [13443]=true, [12404]=true, [12643]=true, [20750]=true, [3928]=true,
                [9206]=true, [9187]=true, [9179]=true, [250347]=true },  -- + Elixir of Greater Strength / Agility / Intellect / Spirit
  -- Items that only exist as an alternative and are not in the selection window (none right now).
  items = {},
  -- Oils that must be applied to a weapon when clicked (left = main hand, right = off hand).
  useOnWeapon = { [20748]=true, [20747]=true, [20749]=true },
  rows = {},
}

local ALL_BY_ID, ITEMS = {}, {}
-- Builds one row per item of the list (also called again after items were added / removed in "Manage").
function RANKS.buildRows()
  for k in pairs(ALL_BY_ID) do ALL_BY_ID[k]=nil end
  for _,cat in ipairs(CATEGORIES) do
    local isFood = cat.name:sub(1,7)=="Food - "
    for _,entry in ipairs(cat.items) do
      local id,name=entry[1],entry[2]
      if not ALL_BY_ID[id] then
        local buff=AURA_BY_ITEM[id]
        if not buff and isFood and not FOOD_EXCEPTIONS[id] then buff="Well Fed" end
        -- Fallback alias: the item name without "Elixir of (the)" / "Flask of (the)",
        -- e.g. "Elixir of Holy Power" -> "Holy Power", because many auras use the short name.
        local alt=name:gsub("^Elixir of the ",""):gsub("^Elixir of ",""):gsub("^Flask of the ",""):gsub("^Flask of ","")
        if alt==name or alt==(buff or name) then alt=nil end
        local row={ item=id, name=name, alt=alt, buff=buff or name, weaponEnchant=WEAPON_ENCHANTS[id] or STONE_WORDS[id] and true or nil, stoneWord=STONE_WORDS[id], useOnWeapon=RANKS.useOnWeapon[id], line2=SECOND_LINE_CATEGORIES[cat.name] and true or false }
        row.spellId=AURA_SPELL_BY_ITEM[id]
        ALL_BY_ID[id]=row
      end
    end
  end
end
RANKS.buildRows()
for id,d in pairs(RANKS.items) do
  RANKS.rows[id]={ item=id, name=d.name, buff=d.buff or d.name, useOnWeapon=d.useOnWeapon, line2=false }
end
local function buildSelectedItems()
  ITEMS={}
  for _,cat in ipairs(CATEGORIES) do
    for _,entry in ipairs(cat.items) do
      local id=entry[1]
      if DB.selected[id] and ALL_BY_ID[id] then
        local already=false
        for _,r in ipairs(ITEMS) do if r.item==id then already=true; break end end
        if not already then table.insert(ITEMS,ALL_BY_ID[id]) end
      end
    end
  end
end

local function bagSlots(bag)
  if C_Container and C_Container.GetContainerNumSlots then return C_Container.GetContainerNumSlots(bag) end
  if GetContainerNumSlots then return GetContainerNumSlots(bag) end
  return 0
end
local function bagItemID(bag,slot)
  if C_Container and C_Container.GetContainerItemID then return C_Container.GetContainerItemID(bag,slot) end
  if GetContainerItemID then return GetContainerItemID(bag,slot) end
end
local function bagInfo(bag,slot)
  if C_Container and C_Container.GetContainerItemInfo then
    local info=C_Container.GetContainerItemInfo(bag,slot)
    if info then return info.iconFileID or info.icon,info.stackCount end
  elseif GetContainerItemInfo then
    local texture,count=GetContainerItemInfo(bag,slot); return texture,count
  end
end
local function inventoryInfo(itemID)
  local total,texture=0,nil
  for bag=0,NUM_BAG_SLOTS do
    for slot=1,bagSlots(bag) do
      if bagItemID(bag,slot)==itemID then
        local tex,count=bagInfo(bag,slot); texture=texture or tex; total=total+(count or 1)
      end
    end
  end
  if GetItemCount then local n=GetItemCount(itemID) or 0; if n>total then total=n end end
  return total,texture
end
local function itemTexture(itemID,bagTexture)
  if bagTexture then return bagTexture end
  if GetItemIcon then local t=GetItemIcon(itemID); if t then return t end end
  if C_Item and C_Item.GetItemIconByID then local t=C_Item.GetItemIconByID(itemID); if t then return t end end
  if GetItemInfo then local _,_,_,_,_,_,_,_,_,t=GetItemInfo(itemID); if t then return t end end
  return "Interface\\Icons\\INV_Misc_QuestionMark"
end
local function scanAuras(callback)
  -- In combat and during boss encounters the game makes aura data "secret" and addon code may not read it
  -- (that starts slightly before InCombatLockdown() turns true), so never touch auras while that is active.
  if C_Secrets and C_Secrets.ShouldAurasBeSecret then
    local ok,locked=pcall(C_Secrets.ShouldAurasBeSecret)
    if ok and locked then return end
  end
  if type(UnitAura)=="function" then
    for i=1,40 do
      local name,rank,icon,count,debuffType,duration,expiration,source,stealable,personal,spellID=UnitAura("player",i)
      if not name then break end
      callback(name,duration,expiration,spellID)
    end
  elseif C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
    for i=1,40 do local a=C_UnitAuras.GetAuraDataByIndex("player",i,"HELPFUL"); if not a then break end; callback(a.name,a.duration,a.expirationTime,a.spellId) end
  elseif AuraUtil and AuraUtil.ForEachAura then
    AuraUtil.ForEachAura("player","HELPFUL",nil,function(a) callback(a.name,a.duration,a.expirationTime,a.spellId) end,true)
  end
end
-- True when a class buff (Arcane Intellect, Divine Spirit ...) already covers this tracked item.
local function coveredByClassBuff(itemID)
  local names=COVERED_BY[itemID]; if not names then return false end
  local hit=false
  scanAuras(function(name) for _,n in ipairs(names) do if name==n then hit=true end end end)
  return hit
end
-- True when the off-hand slot holds a real weapon (not a shield / held-in-off-hand item).
local WEAPON_LOCS = { INVTYPE_WEAPON=true, INVTYPE_WEAPONOFFHAND=true, INVTYPE_WEAPONMAINHAND=true, INVTYPE_2HWEAPON=true }
local function offhandIsWeapon()
  if not GetInventoryItemLink then return false end
  local link=GetInventoryItemLink("player",17)
  if not link then return false end
  local loc
  if GetItemInfoInstant then local _,_,_,l=GetItemInfoInstant(link); loc=l end
  if not loc and GetItemInfo then loc=select(9,GetItemInfo(link)) end
  return loc and WEAPON_LOCS[loc] and true or false
end
-- Returns hasMain, mainSeconds, hasOff, offSeconds. Handles both return layouts of
-- GetWeaponEnchantInfo (6 values in old clients, 8 values with enchant IDs in newer ones).
local function rawWeaponEnchants()
  if not GetWeaponEnchantInfo then return false,0,false,0 end
  local n=select("#",GetWeaponEnchantInfo())
  local a,b,c,d,e,f,g,h=GetWeaponEnchantInfo()
  if n>=8 then return a and true or false,(b or 0)/1000,e and true or false,(f or 0)/1000 end
  return a and true or false,(b or 0)/1000,d and true or false,(e or 0)/1000
end
-- Class weapon buffs (shaman imbues, warlock firestone / spellstone) stack with oils and
-- stones on WoW Forever, so they must NOT make an oil / stone count as "buffed".
-- GetWeaponEnchantInfo can't tell them apart, so the weapon tooltip is scanned: each
-- temporary enchant is a line like "Windfury Weapon (29 min)".
local CLASS_WEAPON_WORDS = { "rockbiter","flametongue","frostbrand","windfury","earthliving","firestone","spellstone","imbue","precision","greater flame" }
local function isClassWeaponBuff(lower)
  for _,w in ipairs(CLASS_WEAPON_WORDS) do if lower:find(w,1,true) then return true end end
  return false
end
local function timeInParens(lower) -- "(1 hour 30 min)" -> 5400, "(29 min)" -> 1740, otherwise nil
  if lower:find("cooldown",1,true) then return nil end
  local inner=lower:match("%(([^%(%)]-)%)%s*$"); if not inner then return nil end
  local total,seen=0,false
  for num,unit in inner:gmatch("([%d%.]+)%s*(%a+)") do
    local n=tonumber(num)
    if n then
      if unit:sub(1,3)=="min" then total=total+n*60; seen=true
      elseif unit:sub(1,2)=="hr" or unit:sub(1,4)=="hour" then total=total+n*3600; seen=true
      elseif unit:sub(1,3)=="sec" then total=total+n; seen=true end
    end
  end
  return seen and total or nil
end
local scanTip
-- Returns the enchant lines found on an equipped weapon: list of { text=, seconds=, class= }
local function weaponTooltipEnchants(slot)
  local out={}
  if not CreateFrame then return out end
  if not scanTip then scanTip=CreateFrame("GameTooltip","BossmanToppingsScanTip",UIParent,"GameTooltipTemplate") end
  scanTip:SetOwner(UIParent,"ANCHOR_NONE"); scanTip:ClearLines()
  if not pcall(scanTip.SetInventoryItem,scanTip,"player",slot) then return out end
  for i=2,scanTip:NumLines() do
    local fs=_G["BossmanToppingsScanTipTextLeft"..i]
    local text=fs and fs:GetText()
    if text and text~="" then
      local lower=text:lower()
      local secs=timeInParens(lower)
      local cls=isClassWeaponBuff(lower)
      -- timed line = enchant; an untimed short line without ":" naming a class buff counts as one too
      if secs or (cls and not lower:find(":",1,true) and #lower<=40) then
        table.insert(out,{ text=text, seconds=secs, class=cls })
      end
    end
  end
  return out
end
local scanCache={}
local function cachedLines(slot)
  local now=GetTime and GetTime() or 0
  local c=scanCache[slot]
  if not c or now-c.t>0.3 then c={ t=now, lines=weaponTooltipEnchants(slot) }; scanCache[slot]=c end
  return c.lines
end
-- hasApi/secApi come from GetWeaponEnchantInfo. Returns the corrected has/seconds.
local function filterSlot(slot,hasApi,secApi)
  if not hasApi then return false,0 end
  local c={ lines=cachedLines(slot) }
  local otherSec,otherFound,classFound=nil,false,false
  for _,l in ipairs(c.lines) do
    if l.class then classFound=true
    else otherFound=true; if l.seconds and (not otherSec or l.seconds<otherSec) then otherSec=l.seconds end end
  end
  if otherFound then return true,otherSec or secApi end -- oil / stone present (maybe next to an imbue)
  if classFound then return false,0 end                 -- only a class buff -> not buffed
  -- tooltip told us nothing: an imbue scroll aura explains the enchant, otherwise trust the API
  local scroll=false
  scanAuras(function(name) if IMBUE_SCROLL_AURAS[name] then scroll=true end end)
  if scroll then return false,0 end
  return true,secApi
end
local function weaponEnchants()
  local hasMain,mainSec,hasOff,offSec=rawWeaponEnchants()
  local m,ms=filterSlot(16,hasMain,mainSec)
  local o,os_=filterSlot(17,hasOff,offSec)
  return m,ms,o,os_
end
-- Is a warlock stone (word = "firestone" / "spellstone") applied to this weapon slot?
local function stoneOnSlot(slot,word,hasApi,secApi)
  if not hasApi then return false,0 end
  for _,l in ipairs(cachedLines(slot)) do
    if l.class and l.text:lower():find(word,1,true) then return true,l.seconds or secApi end
  end
  return false,0
end
local function auraActive(row)
  if row.stoneWord then
    local hasMainApi,mainSec,hasOffApi,offSec=rawWeaponEnchants()
    local m,ms=stoneOnSlot(16,row.stoneWord,hasMainApi,mainSec)
    if offhandIsWeapon() then
      local o,os_=stoneOnSlot(17,row.stoneWord,hasOffApi,offSec)
      if m and o then return true,math.min(ms,os_) end
    elseif m then return true,ms end
    -- not found on the weapon: fall through to the aura check (imbue scrolls also have an aura)
  elseif row.weaponEnchant then
    local hasMain,mainSec,hasOff,offSec=weaponEnchants()
    -- Dual wielding (warrior / rogue / hunter ...): the off-hand needs the buff as well,
    -- the icon only disappears once BOTH weapons are buffed.
    if offhandIsWeapon() then
      if hasMain and hasOff then return true,math.min(mainSec,offSec) end
    elseif hasMain then return true,mainSec end
    -- Not found on the weapon. Oils that have an aura spell ID (the mana oils, Brilliant Wizard Oil) can show
    -- up as an aura instead, so they fall through to the aura check below; all others are simply not buffed.
    if not row.spellId then return false,0 end
  end
  if not row.buff then return false,0 end
  local found,remaining=false,0
  scanAuras(function(name,duration,expiration,spellID)
    if name==row.buff or (row.alt and name==row.alt) or (row.spellId and spellID==row.spellId) then found=true; remaining=(expiration and expiration>0 and GetTime) and math.max(0,expiration-GetTime()) or 0 end
  end)
  return found,remaining
end

-- Name used in "/use <name>". Prefer the real in-game name looked up from the item ID
-- (the hand-typed names in CATEGORIES may differ on custom servers).
local function useName(row)
  local n
  if GetItemInfo then n = GetItemInfo(row.item) end
  if not n and C_Item and C_Item.GetItemNameByID then n = C_Item.GetItemNameByID(row.item) end
  return n or row.name
end
-- Left click = /use <item>; for weapon oils/stones it also applies to main hand (left)
-- or off hand (right click).
local function applyUseAttributes(b,row)
  if InCombatLockdown and InCombatLockdown() then return end
  local name=useName(row)
  if b.useName==name then return end
  b.useName=name
  local text="/use "..name
  local mh,oh=text,text
  if row.weaponEnchant or row.useOnWeapon then mh=text.."\n/use 16"; oh=text.."\n/use 17" end
  b:SetAttribute("type","macro"); b:SetAttribute("type1","macro"); b:SetAttribute("type2","macro")
  b:SetAttribute("macrotext",mh); b:SetAttribute("macrotext1",mh); b:SetAttribute("macrotext2",oh)
  -- Shift + click does nothing ("none" is not an action): Shift + drag is for moving the tracker.
  b:SetAttribute("shift-type1","none"); b:SetAttribute("shift-type2","none"); b:SetAttribute("shift-type*","none")
end

local tracker=CreateFrame("Frame","BossmanToppingsTracker",UIParent)
-- Per-character state: the tracked consumables and the active profile are remembered for each
-- character separately (the profile list itself stays shared by all characters).
function tracker.charKey() return (UnitName("player") or "?").."-"..(GetRealmName and GetRealmName() or "?") end
function tracker.saveChar()
  if type(DB.charSelected)~="table" then DB.charSelected={} end
  local copy={}; for id,on in pairs(DB.selected or {}) do if on then copy[id]=true end end
  DB.charSelected[tracker.charKey()]=copy
end
function tracker.applyChar() -- at login: restore this character's own selection
  local snap=type(DB.charSelected)=="table" and DB.charSelected[tracker.charKey()]
  if snap then
    local copy={}; for id,on in pairs(snap) do if on then copy[id]=true end end
    DB.selected=copy; DB.configured=true
  else
    -- A character that has never used the addon before starts clean: nothing tracked yet and an
    -- empty profile named after the character as its active profile (more items can simply be ticked into it).
    -- Exception: selections saved by an older version (before per-character saving existed) are
    -- adopted by the first character that logs in, instead of being thrown away on update.
    local legacy=(type(DB.charSelected)~="table" or next(DB.charSelected)==nil) and type(DB.selected)=="table" and next(DB.selected)~=nil
    if legacy then local keep={}; for id,on in pairs(DB.selected) do if on then keep[id]=true end end; DB.selected=keep; DB.configured=true
    else DB.selected={} end
    tracker.saveChar()
    -- full character name (also for names made of two words); GetUnitName gives the complete name
    local name=(GetUnitName and GetUnitName("player",false)) or UnitName("player") or "Default"
    name=tostring(name):gsub("|",""):gsub("%s+"," "):match("^%s*(.-)%s*$")
    if name=="" then name="Default" end
    for existing in pairs(DB.profiles) do if existing:lower()==name:lower() then name=existing end end
    if not DB.profiles[name] then
      local start={}; if legacy then for id,on in pairs(DB.selected) do if on then start[id]=true end end end
      DB.profiles[name]=start
    end
    tracker.setActive(name)
  end
end
function tracker.getActive() return type(DB.charProfile)=="table" and DB.charProfile[tracker.charKey()] or nil end
function tracker.setActive(name)
  if type(DB.charProfile)~="table" then DB.charProfile={} end
  DB.charProfile[tracker.charKey()]=name
end
function tracker.clearActive(name) -- a profile was deleted: no character shows it any more
  if type(DB.charProfile)=="table" then for k,v in pairs(DB.charProfile) do if v==name then DB.charProfile[k]=nil end end end
end
if RegisterStateDriver then RegisterStateDriver(tracker,"visibility","[combat] hide; show") end
tracker.combatModeApplied=false
-- Line 1 buttons live in their own container frame, so "Show Combat Resources" can hide just that frame
-- in combat without touching the buttons' own Show / Hide (which refresh() controls).
tracker.line1=CreateFrame("Frame",nil,tracker); tracker.line1:SetAllPoints(tracker)
-- Line 2 (potions, runes ...) has its own container too, so it can stay visible in combat even when the
-- Raid / Readycheck options keep the rest of the tracker hidden outside of combat.
tracker.line2=CreateFrame("Frame",nil,tracker); tracker.line2:SetAllPoints(tracker)
tracker:SetMovable(true); tracker:SetClampedToScreen(true)
local header=tracker:CreateFontString(nil,"OVERLAY","GameFontNormal"); header:SetPoint("BOTTOM",tracker,"TOP",0,4); header:SetText("Bossman Toppings")

-- Unlock / position handling. While unlocked, a green overlay covers the tracker and
-- can be dragged. It is never saved as "unlocked", so after a relog icons are clickable again.
local unlocked=false
local lockUISync -- set by the options panel
local setMinimapHidden -- set by the minimap button code further down
local mover=CreateFrame("Frame",nil,tracker)
mover:SetPoint("TOPLEFT",tracker,"TOPLEFT",-4,4); mover:SetPoint("BOTTOMRIGHT",tracker,"BOTTOMRIGHT",4,-4)
mover:SetFrameLevel(tracker:GetFrameLevel()+50); mover:EnableMouse(true); mover:RegisterForDrag("LeftButton"); mover:Hide()
local moverTex=mover:CreateTexture(nil,"BACKGROUND"); moverTex:SetAllPoints(mover)
if moverTex.SetColorTexture then moverTex:SetColorTexture(0,1,0,.35) else moverTex:SetTexture(0,1,0,.35) end
mover:SetScript("OnDragStart",function() if not (InCombatLockdown and InCombatLockdown()) then tracker:StartMoving() end end)
mover:SetScript("OnDragStop",function()
  tracker:StopMovingOrSizing(); local p,_,rp,x,y=tracker:GetPoint(); DB.point,DB.relativePoint,DB.x,DB.y=p,rp,x,y
end)
mover:SetScript("OnHide",function() if not (InCombatLockdown and InCombatLockdown()) then tracker:StopMovingOrSizing() end end)
-- Flat modern button (replaces Blizzard's red UIPanelButtonTemplate): dark fill, thin gold border,
-- brighter fill + gold border on hover, darker while pressed, greyed out when disabled.
-- Same colours as the profile list, so the whole window looks consistent.
do -- (own block: keeps the main chunk under the 200 local variable limit)
local function flatColor(t,c)
  if t.SetColorTexture then t:SetColorTexture(c[1],c[2],c[3],c[4]) else t:SetTexture(c[1],c[2],c[3],c[4]) end
end
local FLAT = {
  fill={.13,.13,.16,.95},  edge={.75,.6,.2,.9},
  fillHover={.19,.19,.23,.98}, edgeHover={.88,.77,.48,1}, textHover={1,.95,.82},
  fillDown={.07,.07,.09,1},
  fillOff={.10,.10,.12,.9}, edgeOff={.35,.35,.35,.8},
}
function tracker.FlatButton(parent,name)
  local b=CreateFrame("Button",name,parent)
  b:SetSize(100,24)
  local edge=b:CreateTexture(nil,"BACKGROUND"); edge:SetAllPoints()
  local fill=b:CreateTexture(nil,"BORDER"); fill:SetPoint("TOPLEFT",1,-1); fill:SetPoint("BOTTOMRIGHT",-1,1)
  local fs=b:CreateFontString(nil,"OVERLAY","GameFontHighlight")
  fs:SetPoint("LEFT",6,0); fs:SetPoint("RIGHT",-6,0); fs:SetJustifyH("CENTER")
  b:SetFontString(fs) -- makes SetText / GetText work like on a normal button
  local function paint()
    if not b:IsEnabled() then flatColor(edge,FLAT.edgeOff); flatColor(fill,FLAT.fillOff); fs:SetTextColor(.5,.5,.5)
    elseif b.isDown then flatColor(edge,b.edgeOver or FLAT.edgeHover); flatColor(fill,FLAT.fillDown); fs:SetTextColor(unpack(b.textOver or FLAT.textHover))
    elseif b.isOver then flatColor(edge,b.edgeOver or FLAT.edgeHover); flatColor(fill,FLAT.fillHover); fs:SetTextColor(unpack(b.textOver or FLAT.textHover))
    else flatColor(edge,b.edgeNormal or FLAT.edge); flatColor(fill,FLAT.fill); fs:SetTextColor(unpack(b.textNormal or {1,1,1})) end
  end
  b.repaint=paint -- lets a button get its own text colours (b.textNormal / b.textOver), then b:repaint()
  -- HookScript (not SetScript): other code can still set its own OnEnter / OnLeave tooltips
  b:HookScript("OnEnter",function() b.isOver=true; paint() end)
  b:HookScript("OnLeave",function() b.isOver=false; b.isDown=false; paint() end)
  b:HookScript("OnMouseDown",function() b.isDown=true; paint() end)
  b:HookScript("OnMouseUp",function() b.isDown=false; paint() end)
  b:HookScript("OnEnable",paint); b:HookScript("OnDisable",paint)
  b:HookScript("OnHide",function() b.isOver=false; b.isDown=false; paint() end)
  paint()
  return b
end
end

local lockButton=tracker.FlatButton(mover,nil)
lockButton:SetSize(80,22); lockButton:SetPoint("TOP",mover,"BOTTOM",0,-4); lockButton:SetText("Lock")
local moverHelp=mover:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
moverHelp:SetPoint("TOP",lockButton,"BOTTOM",0,-4); moverHelp:SetText("Drag the green box, then press Lock")
-- Click and hold the "Bossman Toppings" title to drag the tracker around (also without unlocking).
local dragHeader=CreateFrame("Frame",nil,tracker)
dragHeader:SetPoint("TOPLEFT",header,"TOPLEFT",-6,6); dragHeader:SetPoint("BOTTOMRIGHT",header,"BOTTOMRIGHT",6,-6)
dragHeader:EnableMouse(true); dragHeader:RegisterForDrag("LeftButton")
dragHeader:SetScript("OnDragStart",function() if not (InCombatLockdown and InCombatLockdown()) then tracker:StartMoving() end end)
dragHeader:SetScript("OnDragStop",function()
  tracker:StopMovingOrSizing(); local p,_,rp,x,y=tracker:GetPoint(); if p then DB.point,DB.relativePoint,DB.x,DB.y=p,rp,x,y end
end)
dragHeader:SetScript("OnHide",function() if not (InCombatLockdown and InCombatLockdown()) then tracker:StopMovingOrSizing() end end)
local function closeOptionsWindow()
  pcall(function()
    if SettingsPanel and SettingsPanel:IsShown() then
      -- the Blizzard Settings window: its own Close() first, then the generic ways as fallbacks
      if SettingsPanel.Close then pcall(SettingsPanel.Close,SettingsPanel,true) end
      if SettingsPanel:IsShown() and HideUIPanel then pcall(HideUIPanel,SettingsPanel) end
      if SettingsPanel:IsShown() then pcall(SettingsPanel.Hide,SettingsPanel) end
    end
    if InterfaceOptionsFrame and InterfaceOptionsFrame:IsShown() then InterfaceOptionsFrame:Hide() end
  end)
end
local function setUnlocked(v)
  if v and InCombatLockdown and InCombatLockdown() then print("Bossman Toppings: you can't unlock the tracker in combat."); v=false end
  unlocked=v and true or false
  mover:SetShown(unlocked)
  if lockUISync then lockUISync() end
  if unlocked then
    print("Bossman Toppings: tracker unlocked - drag the green box, then click Lock (or /bt lock).")
    closeOptionsWindow()
  end
end
lockButton:SetScript("OnClick",function() setUnlocked(false) end)
local function resetPosition()
  if InCombatLockdown and InCombatLockdown() then print("Bossman Toppings: can't move the tracker in combat."); return end
  DB.point,DB.relativePoint,DB.x,DB.y=nil,nil,0,-170
  tracker:ClearAllPoints(); tracker:SetPoint("CENTER",UIParent,"CENTER",0,-170)
end

-- Visibility rules (Options: "Only show in raids" / "Only show during ready checks").
-- The zone IDs below are compared against every ID the client can give us for the
-- current location (instance ID, map IDs incl. parent maps, area ID). Use /bt zone
-- inside a raid to see which IDs your client reports.
local RAID_ZONE_IDS = {
  [2981]=true,  -- Hyjal Summit
  [249]=true,  -- Onyxia's Lair
  [3052]=true, -- The Barrow Deeps
}
local function currentZoneIDs()
  local ids,seen={},{}
  local function add(kind,id)
    id=tonumber(id)
    if id and id>0 and not seen[kind..id] then seen[kind..id]=true; table.insert(ids,{kind=kind,id=id}) end
  end
  if GetInstanceInfo then local ok,_,_,_,_,_,_,_,instID=pcall(GetInstanceInfo); if ok then add("instanceID",instID) end end
  if C_Map and C_Map.GetBestMapForUnit then
    local ok,mapID=pcall(C_Map.GetBestMapForUnit,"player")
    local depth=0
    while ok and mapID and mapID>0 and depth<6 do
      add("mapID",mapID)
      local ok2,info=pcall(C_Map.GetMapInfo,mapID)
      mapID=ok2 and info and info.parentMapID or nil; depth=depth+1
    end
  end
  if GetCurrentMapAreaID then local ok,id=pcall(GetCurrentMapAreaID); if ok then add("mapAreaID",id) end end
  if GetCurrentMapZone then local ok,id=pcall(GetCurrentMapZone); if ok then add("mapZone",id) end end
  if GetAreaID then local ok,id=pcall(GetAreaID); if ok then add("areaID",id) end end
  return ids
end
local function inRaidZone()
  local ids=currentZoneIDs()
  if #ids==0 then return true end -- no zone info available from the client: don't hide everything
  for _,e in ipairs(ids) do if RAID_ZONE_IDS[e.id] then return true end end
  return false
end
local readyCheckEnd=0
-- Ready check glow: the golden animated proc glow around an icon. Uses Blizzard's own overlay glow
-- when the client has it, otherwise a simple pulsing golden border.
local function fallbackGlow(b,on)
  local f=b.fallbackGlow
  if not f then
    if not on then return end
    f=CreateFrame("Frame",nil,b); f:SetFrameLevel(b:GetFrameLevel()+5); f:SetPoint("CENTER",b,"CENTER",0,0)
    f:SetSize(b:GetWidth()*1.75,b:GetHeight()*1.75)
    local t=f:CreateTexture(nil,"OVERLAY"); t:SetAllPoints(); t:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
    t:SetBlendMode("ADD"); t:SetVertexColor(1,.85,.2)
    local ag=f:CreateAnimationGroup(); ag:SetLooping("BOUNCE")
    local a=ag:CreateAnimation("Alpha"); a:SetDuration(.6)
    if a.SetFromAlpha then a:SetFromAlpha(1); a:SetToAlpha(.35) elseif a.SetChange then a:SetChange(-.65) end
    f.ag=ag; b.fallbackGlow=f
  end
  if on then f:Show(); f.ag:Play() else f.ag:Stop(); f:Hide() end
end
local function setGlow(b,on)
  on=on and true or false
  if (b.readyGlow or false)==on then return end
  b.readyGlow=on
  if ActionButton_ShowOverlayGlow and ActionButton_HideOverlayGlow then
    local ok=pcall(on and ActionButton_ShowOverlayGlow or ActionButton_HideOverlayGlow,b)
    if ok then return end
  end
  fallbackGlow(b,on)
end
local function readyCheckActive() return GetTime and GetTime()<readyCheckEnd end
local function trackerAllowed()
  if unlocked then return true end -- always visible while you are moving it
  if DB.hidden then return false end -- hidden via /bt hide or the minimap menu
  if tracker.auctionOpen then return true end -- auction house open: always show what you are missing
  if DB.raidOnly and not inRaidZone() then return false end
  if DB.readyCheckOnly and not readyCheckActive() then return false end
  return true
end

-- "Combat" (combatResources): line 2 stays usable in combat. Raid still limits WHERE (a raid-only tracker
-- stays away outside raids, also in combat); Readycheck only limits the tracker outside of combat.
local function combatRowWanted()
  if not DB.combatResources or DB.hidden then return false end
  if DB.raidOnly and not inRaidZone() then return false end
  return true
end

-- True while the tracker must not read aura data or change anything: in combat, or while the game has
-- switched aura data to "secret" (boss encounters; this can begin a moment before combat lockdown does).
function tracker.auraLocked()
  if C_Secrets and C_Secrets.ShouldAurasBeSecret then
    local ok,locked=pcall(C_Secrets.ShouldAurasBeSecret)
    if ok and locked then return true end
  end
  return (InCombatLockdown and InCombatLockdown()) and true or false
end

local buttons={}

-- Cooldown swipe on the icons (global cooldown and item cooldowns, e.g. potions): read from the
-- game for every item, so every icon that shares a cooldown shows it.
local function isSecret(v) return issecretvalue and issecretvalue(v) or false end
-- Cooldown of the item's own "Use:" spell. Runes and mana gems share their cooldown with other items
-- (Demonic / Dark Rune, Mana Ruby / Citrine ...); the spell shows that shared cooldown even where the item
-- itself reports none.
local function itemSpellCooldown(id)
  local spellID
  if C_Item and C_Item.GetItemSpell then local _,sid=C_Item.GetItemSpell(id); spellID=sid
  elseif GetItemSpell then local _,sid=GetItemSpell(id); spellID=sid end
  if not spellID then return end
  if C_Spell and C_Spell.GetSpellCooldown then
    local t=C_Spell.GetSpellCooldown(spellID)
    if t then return t.startTime,t.duration,t.isEnabled end
  elseif GetSpellCooldown then return GetSpellCooldown(spellID) end
end
local function itemCooldown(id)
  local start,dur,enable
  if GetItemCooldown then start,dur,enable=GetItemCooldown(id)
  elseif C_Container and C_Container.GetItemCooldown then start,dur,enable=C_Container.GetItemCooldown(id)
  elseif C_Item and C_Item.GetItemCooldown then start,dur,enable=C_Item.GetItemCooldown(id) end
  -- the item reports no cooldown (and the numbers are readable): ask the item's spell as well
  if not isSecret(start) and not isSecret(dur) and (not start or not dur or dur<=0) then
    local ok,s2,d2,e2=pcall(itemSpellCooldown,id)
    if ok and s2 and d2 and not isSecret(s2) and not isSecret(d2) and d2>2 then return s2,d2,e2 end
  end
  return start,dur,enable
end
-- Cooldown countdown text like the bags: "2m", then "1:59" ... "0:60" -> seconds.
local function formatCooldown(rem)
  if rem>=3600 then return string.format("%dh",math.ceil(rem/3600))
  elseif rem>=120 then return string.format("%dm",math.ceil(rem/60))
  elseif rem>=60 then local t=math.floor(rem); return string.format("%d:%02d",math.floor(t/60),t%60)
  else return tostring(math.min(59,math.ceil(rem))) end
end
local function updateCooldowns()
  for i,b in ipairs(buttons) do
    local row=b.row or ITEMS[i]
    if b.cooldown and row then
      local ok,start,dur,enable=pcall(itemCooldown,row.item)
      if ok and (isSecret(start) or isSecret(dur) or isSecret(enable)) then
        -- In combat the game can hand over "secret" numbers: they cannot be compared or calculated with, but
        -- the cooldown frame accepts them and draws the swipe itself. Line 2 then shows the frame's own
        -- countdown number instead of the addon's text.
        pcall(b.cooldown.SetCooldown,b.cooldown,start,dur)
        b.cdStart,b.cdDur,b.cdEnd,b.cdShown=nil,nil,nil,nil
        if b.cdText then
          b.cdText:SetText("")
          if b.cooldown.SetHideCountdownNumbers then pcall(b.cooldown.SetHideCountdownNumbers,b.cooldown,false) end
          b.cdSecret=true
        end
      else
        if b.cdSecret then -- values are readable again: back to the addon's own countdown text
          b.cdSecret=false; b.cdStart=nil
          if b.cooldown.SetHideCountdownNumbers then pcall(b.cooldown.SetHideCountdownNumbers,b.cooldown,true) end
        end
        if not ok or not start or not dur or dur<=0 or enable==0 or enable==false then start,dur=0,0 end
        if b.cdStart~=start or b.cdDur~=dur then b.cdStart,b.cdDur=start,dur; b.cooldown:SetCooldown(start,dur) end
        -- Second line (potions, runes ...): also show the remaining time as text (not for the short global cooldown).
        if b.cdText then
          if dur>2 then b.cdEnd=start+dur else b.cdEnd=nil; b.cdShown=nil; b.cdText:SetText("") end
        end
      end
    end
  end
end

-- Click feedback: the icon is pressed in for a moment, flashes white, and a golden ring expands.
local CLICK_TIME=.34
local function playClick(b)
  local now=GetTime and GetTime() or 0
  if b.lastClickFx and now-b.lastClickFx<.25 then return end -- the button reacts to down AND up
  b.lastClickFx=now
  local f=b.clickFx
  if not f then
    f=CreateFrame("Frame",nil,b); f:SetAllPoints(b); f:SetFrameLevel(b:GetFrameLevel()+8)
    f.flash=f:CreateTexture(nil,"OVERLAY"); f.flash:SetAllPoints(f)
    if f.flash.SetColorTexture then f.flash:SetColorTexture(1,1,1,1) else f.flash:SetTexture("Interface\\Buttons\\WHITE8X8") end
    f.flash:SetBlendMode("ADD")
    f.ring=f:CreateTexture(nil,"OVERLAY"); f.ring:SetPoint("CENTER",f,"CENTER",0,0)
    f.ring:SetTexture("Interface\\Buttons\\UI-ActionButton-Border"); f.ring:SetBlendMode("ADD"); f.ring:SetVertexColor(1,.85,.3)
    f:SetScript("OnUpdate",function(self,dt)
      self.t=self.t+dt
      local p=self.t/CLICK_TIME
      if p>=1 then
        self:Hide(); b.icon:ClearAllPoints(); b.icon:SetAllPoints(b); return
      end
      local inset=(p<.25) and (3*p/.25) or (3*(1-(p-.25)/.75)) -- pressed in, then spring back
      b.icon:ClearAllPoints(); b.icon:SetPoint("TOPLEFT",b,"TOPLEFT",inset,-inset); b.icon:SetPoint("BOTTOMRIGHT",b,"BOTTOMRIGHT",-inset,inset)
      local q=1-p
      self.flash:SetAlpha(.5*q*q)
      local size=b:GetWidth()*(1.5+.6*p)
      self.ring:SetSize(size,size); self.ring:SetAlpha(.9*q)
    end)
    b.clickFx=f
  end
  f.t=0; f:Show()
end

-- Tracker fade-in whenever it appears (for example when a ready check starts).
local TRACKER_FADE_TIME=.45
local trackerWasAllowed=false
local trackerFadeStart=nil
local function updateTrackerFade()
  if not trackerFadeStart then return end
  local p=((GetTime and GetTime() or 0)-trackerFadeStart)/TRACKER_FADE_TIME
  if p>=1 then trackerFadeStart=nil; tracker:SetAlpha(1)
  else tracker:SetAlpha(1-(1-p)*(1-p)*(1-p)) end -- ease out: quick start, soft landing
end

local function refresh()
  if tracker.auraLocked() then return end
  tracker.applyCombatMode() -- keeps the combat-time visibility rules in step with Raid / Readycheck / Combat
  if trackerAllowed() then
    if not trackerWasAllowed then trackerWasAllowed=true; trackerFadeStart=GetTime and GetTime() or 0; tracker:SetAlpha(0) end
    if DB.hideTitle then header:Hide(); dragHeader:Hide() else header:Show(); dragHeader:Show() end
  else
    trackerWasAllowed=false; trackerFadeStart=nil; tracker:SetAlpha(1)
    header:Hide(); dragHeader:Hide()
    -- Combat row wanted: carry on and lay the icons out anyway; the containers stay hidden outside of combat.
    if not combatRowWanted() then
      for _,b in ipairs(buttons) do b:Hide() end
      return
    end
  end
  local available,missing={},{}
  local available2,missing2={},{}
  local trackedSet,usedAlt={},{}
  for _,r in ipairs(ITEMS) do trackedSet[r.item]=true end
  for i,trow in ipairs(ITEMS) do
    local b=buttons[i]
    if b then
      local row=trow
      local count,bagTexture=inventoryInfo(trow.item)
      do
        -- Other ranks: a better rank in the bags wins; a lesser rank only stands in when the tracked item is missing.
        local function tryAlts(list)
          for _,altID in ipairs(list or {}) do
            if not trackedSet[altID] and not usedAlt[altID] then
              local c,t=inventoryInfo(altID)
              local altRow=RANKS.rows[altID] or ALL_BY_ID[altID]
              if c>0 and altRow then usedAlt[altID]=true; row=altRow; count,bagTexture=c,t; return true end
            end
          end
        end
        if not tryAlts(RANKS.better[trow.item]) and count<=0 then tryAlts(RANKS.lesser[trow.item]) end
      end
      b.row=row
      local have=count>0
      local active,remain=auraActive(row)
      applyUseAttributes(b,row)
      b.icon:SetTexture(itemTexture(row.item,bagTexture))
      local borderStyle=DB.borderStyle or "cooldown"
      if borderStyle=="classic" then borderStyle="thin"; DB.borderStyle="thin" end
      if borderStyle=="soft" or borderStyle=="rounded" then borderStyle="shadow"; DB.borderStyle="shadow" end
      local borderSize=1
      if borderStyle=="cropped" then b.icon:SetTexCoord(.07,.93,.07,.93) else b.icon:SetTexCoord(0,1,0,1) end
      -- Match Blizzard's Cooldown Manager icon treatment: rounded atlas mask,
      -- oversized decorative ring overlay, and its native cooldown swipe.
      if borderStyle=="cooldown" then
        if b.iconMask and not b.cooldownManagerMasked then
          local ok=pcall(b.icon.AddMaskTexture,b.icon,b.iconMask)
          b.cooldownManagerMasked=ok or false
        end
        if b.cooldownManagerOverlay then b.cooldownManagerOverlay:Show() end
        if b.cooldown and b.cooldown.SetSwipeTexture then
          pcall(b.cooldown.SetSwipeTexture,b.cooldown,"Interface\\HUD\\UI-HUD-CoolDownManager-Icon-Swipe",1,1,1,1)
          if b.cooldown.SetEdgeTexture then pcall(b.cooldown.SetEdgeTexture,b.cooldown,"Interface\\Cooldown\\UI-HUD-ActionBar-SecondaryCooldown") end
        end
      else
        if b.iconMask and b.cooldownManagerMasked then
          pcall(b.icon.RemoveMaskTexture,b.icon,b.iconMask)
          b.cooldownManagerMasked=false
        end
        if b.cooldownManagerOverlay then b.cooldownManagerOverlay:Hide() end
      end
      -- Blizzard's default cooldown look: the icon just gets darker (black swipe), never bright white.
      if b.cooldown and b.cooldown.SetSwipeColor then pcall(b.cooldown.SetSwipeColor,b.cooldown,0,0,0,.8) end
      if b.iconBorder then
        local signature=borderStyle..":"..borderSize
        if b.iconBorder._styleSignature~=signature then
          b.iconBorder._styleSignature=signature
          b.iconBorder:Hide(); b.iconBorder:SetBackdrop(nil)
          if b.iconShade then
            b.iconShade:SetShown(borderStyle=="shadow" and borderSize>0)
            if borderStyle=="shadow" and borderSize>0 then b.iconShade:SetColorTexture(0,0,0,math.min(.72,.35+borderSize*.035)) end
          end
          if b.iconInner then b.iconInner:Hide() end
          if borderSize>0 and (borderStyle=="thin" or borderStyle=="shadow") then
            b.iconBorder:SetBackdrop({edgeFile="Interface\\Buttons\\WHITE8X8",edgeSize=borderSize})
            b.iconBorder:SetBackdropBorderColor(0,0,0,1)
            b.iconBorder:Show()
          end
        end
      end
      b.countText:SetText(count>1 and tostring(count) or ""); b.countText:SetShown(count>1)
      b:SetAlpha(have and 1 or DB.missingAlpha); b.icon:SetDesaturated(not have)
      local show=(not active) or (remain>0 and remain<=300)
      if show and coveredByClassBuff(trow.item) then show=false end -- e.g. Arcane Intellect up: no Greater Intellect needed
      b:SetShown(show)
      local warning=active and remain>0 and remain<=300
      if warning then b.timeText:SetText(string.format("%dm",math.max(1,math.ceil(remain/60)))); b.timeText:Show()
      else b.timeText:SetText(""); b.timeText:Hide() end
      if b.icon.pulse then
        if warning then if not b.icon.pulse:IsPlaying() then b.icon.pulse:Play() end
        elseif b.icon.pulse:IsPlaying() then b.icon.pulse:Stop(); b.icon:SetAlpha(1) end
      end
      if show then
        if trow.line2 then if have then table.insert(available2,b) else table.insert(missing2,b) end
        else if have then table.insert(available,b) else table.insert(missing,b) end end
      end
      local tooltipItem,tooltipCount,tooltipHave,tooltipActive,tooltipWarning=row.item,count,have,active,warning
      b:SetScript("OnEnter",function(self)
        GameTooltip:SetOwner(self,"ANCHOR_RIGHT"); GameTooltip:SetItemByID(tooltipItem)
        GameTooltip:AddLine(tooltipHave and ("In bags: "..tooltipCount) or "Missing from bags",tooltipHave and .2 or 1,tooltipHave and 1 or .2,.2)
        if tooltipActive then GameTooltip:AddLine(tooltipWarning and "Buff expires in 5 minutes or less" or "Buff active",tooltipWarning and 1 or .2,tooltipWarning and .7 or 1,.2) end
        if row~=trow then GameTooltip:AddLine("Other rank - stands in for "..trow.name,1,.82,.2) end
        GameTooltip:AddLine((row.weaponEnchant or row.useOnWeapon) and "Left click: main hand / Right click: off hand" or "Click to use if available",.8,.8,.8)
        GameTooltip:AddLine("Shift + drag: move the tracker",.6,.6,.6); GameTooltip:Show()
      end)
      b:SetScript("OnLeave",GameTooltip_Hide)
    end
  end
  -- Line 1: flasks, elixirs, food, weapon buffs. Line 2 (underneath): potions, healthstone, runes, mana ruby.
  local ordered={}; for _,b in ipairs(available) do table.insert(ordered,b) end; for _,b in ipairs(missing) do table.insert(ordered,b) end
  local ordered2={}; for _,b in ipairs(available2) do table.insert(ordered2,b) end; for _,b in ipairs(missing2) do table.insert(ordered2,b) end
  for i,b in ipairs(buttons) do b:Hide() end
  for i,b in ipairs(ordered) do b:ClearAllPoints(); b:SetPoint("LEFT",tracker,"LEFT",(i-1)*(DB.size+DB.gap),0); b:Show() end
  -- The second line hangs below the tracker frame and is centered under line 1, so the
  -- first line never moves. If line 1 is empty, line 2 takes its place at the top.
  local step=DB.size+DB.gap
  local w1=#ordered>0 and (#ordered*DB.size+(#ordered-1)*DB.gap) or 0
  local w2=#ordered2>0 and (#ordered2*DB.size+(#ordered2-1)*DB.gap) or 0
  local line2Y=(#ordered>0) and -step or 0
  local line2X=(#ordered>0) and (w1-w2)/2 or 0
  for i,b in ipairs(ordered2) do b:ClearAllPoints(); b:SetPoint("TOPLEFT",tracker,"TOPLEFT",line2X+(i-1)*step,line2Y); b:Show() end
  -- During a ready check only the top line glows (not the potions / runes line, not greyed-out items missing from your bags).
  local glowOn=readyCheckActive()
  local topLine={}; for _,b in ipairs(available) do topLine[b]=true end -- only items you have in your bags
  for _,b in ipairs(buttons) do pcall(setGlow,b,glowOn and topLine[b]) end -- a glow problem must never break the tracker
  tracker:SetWidth(math.max(DB.size,(#ordered>0) and w1 or w2))
  tracker:SetHeight(DB.size)
  -- Make the green "unlock" box cover the second line too (also when line 2 is wider than line 1).
  local extra=(#ordered>0 and #ordered2>0) and step or 0
  local overhang=(#ordered>0) and math.max(0,(w2-w1)/2) or 0
  mover:SetPoint("TOPLEFT",tracker,"TOPLEFT",-4-overhang,4)
  mover:SetPoint("BOTTOMRIGHT",tracker,"BOTTOMRIGHT",4+overhang,-4-extra)
  updateCooldowns()
end
-- Text on the icons: the duration number (orange-gold, thin black outline) and the stack count.
-- Fonts offered in the options window: the default font, Blizzard's own fonts that this client actually has,
-- and every font registered with LibSharedMedia-3.0 (ElvUI, WeakAuras, the "SharedMedia" addon ... register
-- theirs there, so installing more fonts through those addons adds them to this list automatically).
local DEFAULT_FONT = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
local BLIZZARD_FONTS = {
  { "Friz Quadrata",          "Fonts\\FRIZQT__.TTF" },
  { "Arial Narrow",           "Fonts\\ARIALN.TTF" },
  { "Skurri",                 "Fonts\\skurri.ttf" },
  { "Morpheus",               "Fonts\\MORPHEUS.TTF" },
  { "Nimrod",                 "Fonts\\NIM_____.ttf" },
  { "Damage",                 "Fonts\\K_Damage.TTF" },
  { "Page Text",              "Fonts\\K_Pagetext.TTF" },
  { "2002",                   "Fonts\\2002.TTF" },
  { "2002 Bold",              "Fonts\\2002B.TTF" },
  { "AR Kai",                 "Fonts\\ARKai_C.ttf" },
  { "AR Hei",                 "Fonts\\ARHei.ttf" },
  { "Blizzard Hei",           "Fonts\\bHEI01B.TTF" },
}
local TIME_COLOR = { 1, .7, .1 } -- orange / gold
-- Returns the sorted list { { "Name", "path" }, ... }; built fresh each time because other addons may register fonts late.
function tracker.fontChoices(refresh)
  if tracker.fontCache and not refresh then return tracker.fontCache end
  local list,seenName,seenPath={},{ Default=true },{}
  if not tracker.fontProbe and UIParent then
    tracker.fontProbe=UIParent:CreateFontString(nil,"OVERLAY"); tracker.fontProbe:Hide()
  end
  local probe=tracker.fontProbe
  -- Does the client load this font file? (SetFont returns false for a file that does not exist)
  local filter=true
  local function loads(path)
    if not probe or not filter then return true end
    local ok,r=pcall(probe.SetFont,probe,path,12,"")
    return ok and r and true or false
  end
  if probe and not loads(DEFAULT_FONT) then filter=false end -- this client's SetFont reports nothing: do not filter
  local function add(name,path)
    if not name or not path or seenName[name] or seenPath[path:lower()] then return end
    if not loads(path) then return end
    seenName[name]=true; seenPath[path:lower()]=true; table.insert(list,{ name,path })
  end
  for _,f in ipairs(BLIZZARD_FONTS) do add(f[1],f[2]) end
  local LSM=LibStub and LibStub("LibSharedMedia-3.0",true)
  if LSM and LSM.List and LSM.Fetch then
    for _,name in ipairs(LSM:List("font") or {}) do
      local ok,path=pcall(LSM.Fetch,LSM,"font",name,true)
      if ok and type(path)=="string" then add(name,path) end
    end
  end
  table.sort(list,function(a,b) return a[1]:lower()<b[1]:lower() end)
  table.insert(list,1,{ "Default",DEFAULT_FONT })
  tracker.fontCache=list
  return list
end
function tracker.fontPath(name)
  if not name or name=="Default" then return DEFAULT_FONT end
  for pass=1,2 do -- second pass: rebuild the list once, another addon may have registered the font since
    for _,f in ipairs(tracker.fontChoices(pass==2)) do if f[1]==name then return f[2] end end
  end
  return DEFAULT_FONT
end
local function setFontSafe(fs,path,size)
  size=math.max(6,tonumber(size) or 10)
  -- OUTLINE = thin black outline. Fall back to the default font if the chosen one can't be loaded.
  if fs:SetFont(path,size,"OUTLINE")==false then fs:SetFont(DEFAULT_FONT,size,"OUTLINE") end
end
-- Font object for the cooldown frame's own countdown number (used in combat, when the real remaining time is secret).
local function styleCdFont(path)
  if not tracker.cdFont and CreateFont then tracker.cdFont=CreateFont("BossmanToppingsCooldownFont") end
  if tracker.cdFont then
    if tracker.cdFont:SetFont(path,math.max(6,tonumber(DB.timeFontSize) or 12),"OUTLINE")==false then
      tracker.cdFont:SetFont(DEFAULT_FONT,math.max(6,tonumber(DB.timeFontSize) or 12),"OUTLINE")
    end
    tracker.cdFont:SetTextColor(1,1,1,1)
  end
end
local function applyTextStyleTo(b,path)
  path=path or tracker.fontPath(DB.fontName)
  styleCdFont(path)
  if b.cooldown and b.cooldown.SetCountdownFont and tracker.cdFont then pcall(b.cooldown.SetCountdownFont,b.cooldown,"BossmanToppingsCooldownFont") end
  if b.timeText then setFontSafe(b.timeText,path,DB.timeFontSize); b.timeText:SetTextColor(TIME_COLOR[1],TIME_COLOR[2],TIME_COLOR[3],1) end
  if b.countText then setFontSafe(b.countText,path,DB.countFontSize) end
  if b.cdText then setFontSafe(b.cdText,path,DB.timeFontSize); b.cdText:SetTextColor(1,1,1,1) end
end
local function applyTextStyle()
  local path=tracker.fontPath(DB.fontName) -- resolve once for all buttons
  for _,b in ipairs(buttons) do applyTextStyleTo(b,path) end
end

-- "Show Combat Resources": normally the whole tracker disappears in combat. With the option on, the
-- tracker stays and only line 1 (flasks, elixirs, food ...) is hidden, so line 2 (potions, runes ...)
-- remains usable. Done with secure state drivers, which is the only way to show / hide secure
-- buttons while in combat. Registering them is not allowed in combat, so a change waits until it ends.
function tracker.applyCombatMode()
  if not RegisterStateDriver then return end
  if InCombatLockdown and InCombatLockdown() then tracker.combatModePending=true; return end
  tracker.combatModePending=false
  local rowOn=combatRowWanted()
  local allowed=trackerAllowed() -- outside of combat: is the tracker supposed to be visible right now?
  -- tracker: stays through combat only when the combat row is wanted
  local mTracker=rowOn and "show" or "[combat] hide; show"
  -- line 1 (flasks, elixirs, food ...): never in combat; outside of combat only when allowed
  -- line 2 (potions, runes ...): in combat always; outside of combat only when allowed
  local m1,m2
  if rowOn then
    m1=allowed and "[combat] hide; show" or "hide"
    m2=allowed and "show" or "[combat] show; hide"
  end
  local key=mTracker.."|"..tostring(m1).."|"..tostring(m2)
  if tracker.combatModeKey==key then return end -- registering a driver briefly hides the frame: only when something changed
  tracker.combatModeKey=key
  RegisterStateDriver(tracker,"visibility",mTracker)
  for _,e in ipairs({ {tracker.line1,m1}, {tracker.line2,m2} }) do
    local f,m=e[1],e[2]
    if m then RegisterStateDriver(f,"visibility",m)
    else
      if UnregisterStateDriver then UnregisterStateDriver(f,"visibility") end
      f:Show()
    end
  end
end
-- Shift + drag: the tracker follows the cursor, driven by its own little frame instead of by
-- StartMoving, so it keeps working even when the icon under the mouse is hidden / re-laid out
-- while dragging. Stops when the mouse button is released; the position is saved then.
do
  local dragger=CreateFrame("Frame")
  local offX,offY=0,0
  local function stopDrag()
    dragger:SetScript("OnUpdate",nil)
    local p,_,rp,x,y=tracker:GetPoint(); if p then DB.point,DB.relativePoint,DB.x,DB.y=p,rp,x,y end
  end
  function tracker.beginShiftDrag()
    if InCombatLockdown and InCombatLockdown() then return end
    local left,bottom=tracker:GetLeft(),tracker:GetBottom()
    if not left then return end
    local E=tracker:GetEffectiveScale()
    local cx,cy=GetCursorPosition()
    offX,offY=left*E-cx,bottom*E-cy
    dragger:SetScript("OnUpdate",function()
      if not IsMouseButtonDown("LeftButton") or (InCombatLockdown and InCombatLockdown()) then stopDrag(); return end
      local mx,my=GetCursorPosition()
      tracker:ClearAllPoints()
      tracker:SetPoint("BOTTOMLEFT",UIParent,"BOTTOMLEFT",(mx+offX)/E,(my+offY)/E)
    end)
  end
end
local function rebuild()
  if InCombatLockdown and InCombatLockdown() then return end
  buildSelectedItems()
  for _,b in ipairs(buttons) do b:Hide() end; buttons={}
  tracker:SetSize(math.max(1,#ITEMS*DB.size+math.max(0,#ITEMS-1)*DB.gap),DB.size)
  for i,row in ipairs(ITEMS) do
    local b=CreateFrame("Button",nil,row.line2 and tracker.line2 or tracker.line1,"SecureActionButtonTemplate") -- each line has its own container
    if not pcall(b.RegisterForClicks,b,"AnyDown","AnyUp") then b:RegisterForClicks("AnyUp") end
    applyUseAttributes(b,row)
    b:SetSize(DB.size,DB.size); b:SetPoint("LEFT",tracker,"LEFT",(i-1)*(DB.size+DB.gap),0)
    b.icon=b:CreateTexture(nil,"ARTWORK"); b.icon:SetAllPoints(b); b.icon:SetTexture(itemTexture(row.item))
    b.iconMask=b:CreateMaskTexture(); b.iconMask:SetAtlas("UI-HUD-CoolDownManager-Mask"); b.iconMask:SetAllPoints(b.icon)
    b.cooldownManagerOverlay=b:CreateTexture(nil,"OVERLAY")
    b.cooldownManagerOverlay:SetAtlas("UI-HUD-CoolDownManager-IconOverlay")
    b.cooldownManagerOverlay:SetPoint("CENTER",b,"CENTER",0,0)
    b.cooldownManagerOverlay:SetSize(DB.size*1.35,DB.size*1.35); b.cooldownManagerOverlay:Hide()
    b.iconShade=b:CreateTexture(nil,"OVERLAY"); b.iconShade:SetAllPoints(b.icon); b.iconShade:SetColorTexture(0,0,0,.4); b.iconShade:Hide()
    b.iconBorder=CreateFrame("Frame",nil,b,BackdropTemplateMixin and "BackdropTemplate" or nil)
    b.iconBorder:SetFrameLevel(b:GetFrameLevel()+2)
    b.iconBorder:SetPoint("TOPLEFT",b,"TOPLEFT",0,0); b.iconBorder:SetPoint("BOTTOMRIGHT",b,"BOTTOMRIGHT",0,0)
    b.iconBorder:SetBackdrop(nil)
    b.iconBorder:Hide()
    -- Inset edge used by the Classic style for a deeper pitch-black frame.
    b.iconInner=CreateFrame("Frame",nil,b,BackdropTemplateMixin and "BackdropTemplate" or nil)
    b.iconInner:SetFrameLevel(b:GetFrameLevel()+3)
    b.iconInner:SetPoint("TOPLEFT",b,"TOPLEFT",2,-2); b.iconInner:SetPoint("BOTTOMRIGHT",b,"BOTTOMRIGHT",-2,2)
    b.iconInner:SetBackdrop({edgeFile="Interface\\Buttons\\WHITE8X8",edgeSize=1})
    b.iconInner:SetBackdropBorderColor(.22,.22,.22,.9); b.iconInner:Hide()
    b.timeText=b:CreateFontString(nil,"OVERLAY","GameFontNormalSmall")
    b.timeText:SetPoint("CENTER",b,"CENTER",0,0); b.timeText:SetShadowColor(0,0,0,1); b.timeText:SetShadowOffset(1,-1); b.timeText:Hide()
    b.countText=b:CreateFontString(nil,"OVERLAY","GameFontNormalSmall"); b.countText:SetPoint("BOTTOMRIGHT",b,"BOTTOMRIGHT",-2,3); b.countText:SetTextColor(1,1,1,1)
    b.countText:SetShadowColor(0,0,0,1); b.countText:SetShadowOffset(1,-1); b.countText:Hide()
    b.cooldown=CreateFrame("Cooldown",nil,b,"CooldownFrameTemplate"); b.cooldown:SetAllPoints(b)
    if b.cooldown.SetHideCountdownNumbers then b.cooldown:SetHideCountdownNumbers(true) end
    if b.cooldown.EnableMouse then b.cooldown:EnableMouse(false) end
    if row.line2 then
      -- white, centered cooldown text above the swipe
      local tf=CreateFrame("Frame",nil,b); tf:SetAllPoints(b); tf:SetFrameLevel(b:GetFrameLevel()+6)
      b.cdText=tf:CreateFontString(nil,"OVERLAY","GameFontNormalSmall"); b.cdText:SetPoint("CENTER",b,"CENTER",0,0)
      b.cdText:SetShadowColor(0,0,0,1); b.cdText:SetShadowOffset(1,-1); b.cdText:SetText("")
      tf:SetScript("OnUpdate",function()
        if not b.cdEnd then return end
        local rem=b.cdEnd-(GetTime and GetTime() or 0)
        if rem<=0 then b.cdEnd=nil; b.cdShown=nil; b.cdText:SetText(""); return end
        local txt=formatCooldown(rem)
        if txt~=b.cdShown then b.cdShown=txt; b.cdText:SetText(txt) end
      end)
    end
    b:HookScript("PostClick",function(self) if IsShiftKeyDown() then return end; playClick(self); updateCooldowns() end)
    -- Shift + left mouse drag on any icon moves the whole tracker (see tracker.beginShiftDrag).
    b:HookScript("OnMouseDown",function(_,button) if button=="LeftButton" and IsShiftKeyDown() then tracker.beginShiftDrag() end end)
    applyTextStyleTo(b)
    b.icon.pulse=b.icon:CreateAnimationGroup(); b.icon.pulse:SetLooping("REPEAT")
    local fi=b.icon.pulse:CreateAnimation("Alpha"); fi:SetFromAlpha(.35); fi:SetToAlpha(1); fi:SetDuration(.8); fi:SetOrder(1)
    local fo=b.icon.pulse:CreateAnimation("Alpha"); fo:SetFromAlpha(1); fo:SetToAlpha(.35); fo:SetDuration(.8); fo:SetOrder(2)
    buttons[i]=b
  end
  tracker:SetScale(DB.scale); tracker:ClearAllPoints(); tracker:SetPoint(DB.point or "CENTER",UIParent,DB.relativePoint or "CENTER",DB.x or 0,DB.y or -170)
  tracker.applyCombatMode()
  refresh()
end

-- Selection window, shared by first-run setup and the Options panel.
-- Visibility checkboxes ("only in raids" / "only during ready checks"). They exist in the selection
-- window AND in the options panel; all copies of one setting are kept in sync here.
local visChecks={}
local function syncVisChecks()
  for key,list in pairs(visChecks) do
    for _,cb in ipairs(list) do cb:SetChecked(DB[key] and true or false) end
  end
end
local function makeVisCheck(parent,name,label,key,tip)
  local c=CreateFrame("CheckButton",name,parent,"UICheckButtonTemplate"); c:SetSize(24,24)
  local txt=_G[c:GetName().."Text"]; txt:SetText(label)
  txt:ClearAllPoints(); txt:SetPoint("LEFT",c,"RIGHT",6,1) -- a little space between the box and its text
  c:SetChecked(DB[key] and true or false)
  c:SetScript("OnClick",function(self) DB[key]=self:GetChecked() and true or false; syncVisChecks(); refresh() end)
  if tip then
    c:SetScript("OnEnter",function(self) GameTooltip:SetOwner(self,"ANCHOR_RIGHT"); GameTooltip:SetText(tip,1,1,1,1,true); GameTooltip:Show() end)
    c:SetScript("OnLeave",GameTooltip_Hide)
  end
  visChecks[key]=visChecks[key] or {}; table.insert(visChecks[key],c)
  return c
end
local RAID_TIP="Only show the tracker in raids (Hyjal Summit, Onyxia's Lair, The Barrow Deeps)."
local READY_TIP="Only show the tracker during ready checks."

local chooserTemplate = BackdropTemplateMixin and "BackdropTemplate" or nil
local chooser=CreateFrame("Frame","BossmanToppingsChooser",UIParent,chooserTemplate)
chooser:SetSize(620,712); chooser:SetScale(1.1); chooser:SetPoint("CENTER"); chooser:SetFrameStrata("DIALOG"); chooser:SetClampedToScreen(true); chooser:EnableMouse(true); chooser:Hide()
-- flat, modern window: dark fill and a thin soft-gold line (no stone dialog border)
chooser:SetBackdrop({bgFile="Interface\\Buttons\\WHITE8X8",edgeFile="Interface\\Buttons\\WHITE8X8",edgeSize=1})
chooser:SetBackdropColor(.07,.07,.09,.97); chooser:SetBackdropBorderColor(.55,.45,.22,.9)
local title=chooser:CreateFontString(nil,"OVERLAY","GameFontNormalLarge"); title:SetPoint("TOP",0,-22); title:SetText("Bossman Toppings - Select Consumables")
local chooserIcon=chooser:CreateTexture(nil,"ARTWORK"); chooserIcon:SetTexture(ICON_PATH); chooserIcon:SetSize(52,52); chooserIcon:SetPoint("TOPLEFT",chooser,"TOPLEFT",24,-16)
local subtitle=chooser:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall"); subtitle:SetPoint("TOP",title,"BOTTOM",0,-8); subtitle:SetText("Choose the consumables you want to track. Drag the title bar to move the window.")
local scroll=CreateFrame("ScrollFrame","BossmanToppingsChooserScroll",chooser,"UIPanelScrollFrameTemplate")
scroll:SetPoint("TOPLEFT",24,-116); scroll:SetPoint("BOTTOMRIGHT",-34,118)
local content=CreateFrame("Frame",nil,scroll); content:SetSize(562,1); scroll:SetScrollChild(content)
-- thinner scroll bar, tucked close to the list
do
  local sb=_G["BossmanToppingsChooserScrollScrollBar"]
  if sb then
    sb:SetWidth(12)
    sb:ClearAllPoints(); sb:SetPoint("TOPLEFT",scroll,"TOPRIGHT",3,-14); sb:SetPoint("BOTTOMLEFT",scroll,"BOTTOMRIGHT",3,14)
    local th=sb.GetThumbTexture and sb:GetThumbTexture(); if th then th:SetSize(12,22) end
  end
  for _,n in ipairs({"BossmanToppingsChooserScrollScrollBarScrollUpButton","BossmanToppingsChooserScrollScrollBarScrollDownButton"}) do
    local b=_G[n]; if b then b:SetSize(12,12) end
  end
end
local checks={}
local workingSelection={}
local function updateCheckmarks()
  for id,list in pairs(checks) do
    for _,cb in ipairs(list) do cb:SetChecked(not not workingSelection[id]) end
  end
end
-- Every tick / untick is saved right away (no Save button). The tracker is rebuilt at once;
-- in combat it is rebuilt as soon as combat ends.
local rebuildPending=false
local function commitSelection()
  DB.selected={}; for id,enabled in pairs(workingSelection) do if enabled then DB.selected[id]=true end end
  DB.configured=true; tracker.saveChar()
  -- the active profile follows every change you make
  local active=tracker.getActive()
  if active and type(DB.profiles)=="table" and DB.profiles[active] then
    local copy={}; for id,on in pairs(DB.selected) do if on then copy[id]=true end end
    DB.profiles[active]=copy
  end
  if InCombatLockdown and InCombatLockdown() then rebuildPending=true else rebuild() end
end
local function openChooser()
  if InCombatLockdown and InCombatLockdown() then print("Bossman Toppings: open the selection window out of combat."); return end
  DB.showDowngrades=true -- start every opening with "Show All" enabled
  workingSelection={}
  for id,enabled in pairs(DB.selected) do if enabled then workingSelection[id]=true end end
  chooser:Show(); updateCheckmarks()
end
-- Layout: two columns, each a stack of sections.
-- "names" = exact category names; "prefix" = every category starting with that text
-- (shown as sub-headings with the prefix removed).
local COLUMN_X = { 4, 288 }
local COLUMNS = {
  { { title="Flasks",  names={"Flask"} },
    { title="Elixirs", prefix="Elixir - " },
    { title="Scrolls", names={"Scrolls"} },
    { title="Other", names={"Other"} } },
  { { title="Potions",      names={"Potions"} },
    { title="Food",         prefix="Food - " },
    { title="Weapon Buffs", names={"Weapon Buff"} },
    { title="Runes",        names={"Runes"} } },
}
-- Category heading sizes (points added on top of the default fonts).
local HEADER_BOOST, SUBHEADER_BOOST = 4, 2
local function boostFont(fs,add)
  local f,sz,fl=fs:GetFont(); if f then fs:SetFont(f,(sz or 12)+add,fl) end
end

local function addItem(x,y,id,name)
  local cb=CreateFrame("CheckButton",nil,content,"UICheckButtonTemplate"); cb:SetPoint("TOPLEFT",x,y); cb:SetSize(24,24)

  -- Show the actual item icon beside its name in the selection list.
  local iconButton=CreateFrame("Button",nil,content)
  iconButton:SetSize(20,20)
  iconButton:SetPoint("LEFT",cb,"RIGHT",3,0)
  local itemIcon=iconButton:CreateTexture(nil,"ARTWORK")
  itemIcon:SetAllPoints(iconButton)
  itemIcon:SetTexture(itemTexture(id))

  local label=content:CreateFontString(nil,"ARTWORK","GameFontHighlight")
  label:SetPoint("LEFT",iconButton,"RIGHT",5,0)
  label:SetWidth(195); label:SetJustifyH("LEFT"); if label.SetWordWrap then label:SetWordWrap(false) end
  label:SetText(name)

  local itemID=id
  local function showItemTooltip(self)
    GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
    GameTooltip:SetItemByID(itemID)
    -- SetItemByID supplies the game's item name, type, stats and description.
    -- Add a fallback in case this custom-server item has no cached item data yet.
    if not GetItemInfo or not GetItemInfo(itemID) then
      GameTooltip:AddLine(name,1,1,1)
      GameTooltip:AddLine("Item ID: "..itemID,.7,.7,.7)
    end
    GameTooltip:Show()
  end
  cb:SetScript("OnEnter",showItemTooltip)
  cb:SetScript("OnLeave",GameTooltip_Hide)
  iconButton:SetScript("OnEnter",showItemTooltip)
  iconButton:SetScript("OnLeave",GameTooltip_Hide)
  -- Items listed in several categories get several checkboxes; keep them in sync.
  cb:SetScript("OnClick",function(self) workingSelection[itemID]=self:GetChecked() and true or nil; updateCheckmarks(); commitSelection() end)
  checks[itemID]=checks[itemID] or {}; table.insert(checks[itemID],cb)
  return { cb=cb, icon=iconButton, label=label }
end

local function categoriesFor(spec)
  local list={}
  for _,cat in ipairs(CATEGORIES) do
    local match=false
    if spec.names then for _,n in ipairs(spec.names) do if cat.name==n then match=true end end end
    if spec.prefix and cat.name:sub(1,#spec.prefix)==spec.prefix then match=true end
    if match then table.insert(list,cat) end
  end
  return list
end

-- Search: lowercase text without spaces / punctuation, so "clerics" finds "Greater Cleric's Elixir".
local function searchNorm(s) return (tostring(s):lower():gsub("[^%w]","")) end

-- Creates the widgets of one section; returns its elements in order. Positions are set by
-- content.layout(), which skips hidden items so the list closes up without gaps.
content.sectionWidth=272 -- width of the border around a section
local function buildColumn(x,spec)
  local els={}
  -- Subtle frame around the section: a thin, faint line plus a barely visible fill. It is created
  -- first so it sits behind the check boxes, and it has no mouse, so clicks pass straight through.
  local box=CreateFrame("Frame",nil,content,chooserTemplate)
  box:SetBackdrop({edgeFile="Interface\\Buttons\\WHITE8X8",edgeSize=1}); box:SetBackdropBorderColor(1,1,1,.2)
  local fill=content:CreateTexture(nil,"BACKGROUND"); fill:SetAllPoints(box)
  if fill.SetColorTexture then fill:SetColorTexture(1,1,1,.035) else fill:SetTexture(1,1,1,.035) end
  table.insert(els,{ open=true, box=box, fill=fill, x=x, title=spec.title })
  local h=content:CreateFontString(nil,"ARTWORK","GameFontNormalLarge"); boostFont(h,HEADER_BOOST); h:SetText(spec.title)
  h:SetWidth(content.sectionWidth); h:SetJustifyH("CENTER")
  table.insert(els,{ fs=h, x=x-2, advance=34, isHeader=true })
  for _,cat in ipairs(categoriesFor(spec)) do
    if spec.prefix then
      local sh=content:CreateFontString(nil,"ARTWORK","GameFontNormal"); boostFont(sh,SUBHEADER_BOOST); sh:SetText(cat.name:sub(#spec.prefix+1))
      table.insert(els,{ fs=sh, x=x+8, advance=25, isSub=true })
    end
    local seen={}
    for _,entry in ipairs(cat.items) do
      local id,name=entry[1],entry[2]
      if not seen[id] then seen[id]=true; table.insert(els,{ item=addItem(x+8,0,id,name), id=id, x=x+8, advance=25, norm=searchNorm(name) }) end
    end
    table.insert(els,{ gap=(spec.prefix and 14 or 6), catGap=true })
  end
  table.insert(els,{ close=true, box=box })
  return els
end

-- Builds the whole list from CATEGORIES. Called once, and again after items were added / removed in
-- "Manage"; whatever an earlier build created is hidden and forgotten first.
function content.build()
  if content.columns then
    for _,els in ipairs(content.columns) do
      for _,e in ipairs(els) do
        if e.box then e.box:Hide() end
        if e.fill then e.fill:Hide() end
        if e.fs then e.fs:Hide() end
        if e.item then e.item.cb:Hide(); e.item.icon:Hide(); e.item.label:Hide() end
      end
    end
  end
  for k in pairs(checks) do checks[k]=nil end
  content.columns={}
  for ci,col in ipairs(COLUMNS) do
    local els={}
    for _,spec in ipairs(col) do
      for _,e in ipairs(buildColumn(COLUMN_X[ci],spec)) do table.insert(els,e) end
      table.insert(els,{ gap=14 })
    end
    content.columns[ci]=els
  end
end
content.build()
-- Hides what is not wanted and closes up the gaps: the lower versions (RANKS.downgrade) while
-- "Show All" is off, and everything that does not match the search words (content.searchWords).
-- Sub-headings and whole sections without a visible item are hidden as well.
function content.layout()
  local words=content.searchWords or {}
  local searching=#words>0
  local function matchesSearch(e)
    for _,w in ipairs(words) do if not e.norm:find(w,1,true) then return false end end
    return true
  end
  -- A search that names a section ("food", "elixir", "weapon", "scrolls") shows only that section.
  -- Every search word must equal a word of the section title (singular or plural).
  local function wordMatches(q,w) return q==w or q==w.."s" or w==q.."s" end
  local function titleMatches(title)
    if not searching then return false end
    local tw={}
    for w in title:gmatch("%S+") do table.insert(tw,searchNorm(w)) end
    for _,q in ipairs(words) do
      local hit=false
      for _,w in ipairs(tw) do if wordMatches(q,w) then hit=true; break end end
      if not hit then return false end
    end
    return true
  end
  local catMode=false
  for _,els in ipairs(content.columns) do
    for _,e in ipairs(els) do
      if e.open then e.matched=titleMatches(e.title); if e.matched then catMode=true end end
    end
  end
  -- pass 1: which items are visible, and how many per category / section
  local totalShown=0
  for _,els in ipairs(content.columns) do
    local sec,group
    for _,e in ipairs(els) do
      if e.open then sec={count=0,matched=e.matched}; group={count=0}; e.sec=sec
      elseif e.isHeader or e.close then e.sec=sec
      elseif e.isSub then e.group=group
      elseif e.catGap then e.group=group; group={count=0}
      elseif e.item then
        local downgraded=RANKS.downgrade[e.id] and not DB.showDowngrades
        local wanted
        if catMode then wanted=sec.matched else wanted=matchesSearch(e) end
        -- Search includes lower-rank items even when "Show All" is unticked.
        e.vis=(not downgraded or searching) and wanted
        if e.vis then sec.count=sec.count+1; group.count=group.count+1; totalShown=totalShown+1 end
      end
    end
  end
  -- pass 2: position the visible things
  local lowest=-4
  for _,els in ipairs(content.columns) do
    local y=-4
    local secTop,secBox,secX
    local skipSec,skipGap=false,false
    for _,e in ipairs(els) do
      if e.catGap then
        if not skipSec and e.group.count>0 then y=y-e.gap end
      elseif e.gap then
        if skipGap then skipGap=false else y=y-e.gap end
      elseif e.open then
        skipSec=(e.sec.count==0); secBox,secTop,secX=e.box,y+3,e.x
        if skipSec then e.box:Hide(); e.fill:Hide() else e.box:Show(); e.fill:Show() end
      elseif e.close then
        if skipSec then skipGap=true; skipSec=false
        else
          -- frame from the top of the heading down to just below the last visible item
          secBox:ClearAllPoints(); secBox:SetPoint("TOPLEFT",content,"TOPLEFT",secX-2,secTop); secBox:SetSize(content.sectionWidth,secTop-(y+1))
        end
      elseif e.item then
        if skipSec or not e.vis then
          e.item.cb:Hide(); e.item.icon:Hide(); e.item.label:Hide()
        else
          e.item.cb:ClearAllPoints(); e.item.cb:SetPoint("TOPLEFT",content,"TOPLEFT",e.x,y)
          e.item.cb:Show(); e.item.icon:Show(); e.item.label:Show()
          y=y-e.advance
        end
      elseif e.isSub and (skipSec or e.group.count==0) then
        e.fs:Hide()
      elseif e.fs and skipSec then
        e.fs:Hide()
      else
        e.fs:ClearAllPoints(); e.fs:SetPoint("TOPLEFT",content,"TOPLEFT",e.x,y); e.fs:Show(); y=y-e.advance
      end
    end
    lowest=math.min(lowest,y)
  end
  -- message when nothing matches
  if not content.noResults then
    content.noResults=content:CreateFontString(nil,"ARTWORK","GameFontNormal")
    content.noResults:SetPoint("TOP",content,"TOP",0,-40); content.noResults:SetWidth(480)
  end
  if searching and totalShown==0 then
    content.noResults:SetText("No consumables found.")
    content.noResults:Show()
  else
    content.noResults:Hide()
  end
  content:SetHeight(math.max(math.abs(lowest)+12,100))
end
content.layout()
-- Okay: closes the window (everything is already saved).
local okay=tracker.FlatButton(chooser,nil); okay:SetSize(100,26); okay:SetPoint("BOTTOMRIGHT",chooser,"BOTTOMRIGHT",-24,24); okay:SetText("Okay")
okay:SetScript("OnClick",function() chooser:Hide() end)
-- Close: X button in the top right corner, and the Esc key.
local closeButton=tracker.FlatButton(chooser,nil); closeButton:SetSize(22,22); closeButton:SetText("x")
closeButton:SetPoint("TOPRIGHT",chooser,"TOPRIGHT",-8,-8); closeButton:SetFrameLevel(chooser:GetFrameLevel()+10)
closeButton:SetScript("OnClick",function() chooser:Hide() end)

-- Cogwheel button left of the X: opens the options. (openOptions is defined further down, so it is
-- handed over through tracker.openOptions instead of a local.) Icon: Cog.tga in the addon folder.
do
  local cog=tracker.FlatButton(chooser,nil); cog:SetSize(22,22); cog:SetText("")
  cog:SetPoint("RIGHT",closeButton,"LEFT",-4,0); cog:SetFrameLevel(chooser:GetFrameLevel()+10)
  local icon=cog:CreateTexture(nil,"OVERLAY"); icon:SetSize(14,14); icon:SetPoint("CENTER")
  icon:SetTexture("Interface\\AddOns\\BossmanToppings\\Cog")
  local function tint(over) if over then icon:SetVertexColor(1,.95,.82) else icon:SetVertexColor(.88,.74,.35) end end
  tint(false)
  -- small spin on hover (guarded: skipped on clients without texture rotation animations)
  local spin
  pcall(function()
    spin=icon:CreateAnimationGroup()
    local r=spin:CreateAnimation("Rotation"); r:SetDegrees(-180); r:SetDuration(.45); r:SetSmoothing("OUT")
  end)
  cog:HookScript("OnEnter",function(self)
    tint(true)
    if spin then pcall(function() spin:Stop(); spin:Play() end) end
    GameTooltip:SetOwner(self,"ANCHOR_BOTTOM"); GameTooltip:SetText("Options"); GameTooltip:Show()
  end)
  cog:HookScript("OnLeave",function() tint(false); GameTooltip:Hide() end)
  cog:HookScript("OnMouseDown",function() icon:SetSize(13,13) end)
  cog:HookScript("OnMouseUp",function() icon:SetSize(14,14) end)
  cog:SetScript("OnClick",function()
    chooser:Hide()
    if tracker.openOptions then tracker.openOptions() end
  end)
end
-- Esc closes the window through our own key handler (instead of adding it to Blizzard's
-- UISpecialFrames list, which taints the default UI and can block actions in combat).
-- SetPropagateKeyboardInput is a protected function: calling it in combat is blocked by the game ("BLOCKED"
-- message in chat). So it is only ever called out of combat: the window is set to pass all keys through when
-- it is shown, and only Esc changes that (and only when not in combat).
function tracker.setPropagate(frame,value)
  if not frame.SetPropagateKeyboardInput then return end
  if InCombatLockdown and InCombatLockdown() then return end
  pcall(frame.SetPropagateKeyboardInput,frame,value)
end
-- Keyboard input is only enabled while the window is actually shown, so a hidden window can never react to keys.
chooser:EnableKeyboard(false)
chooser:HookScript("OnShow",function(self) self:EnableKeyboard(true); tracker.setPropagate(self,true) end)
chooser:HookScript("OnHide",function(self) self:EnableKeyboard(false) end)
chooser:SetScript("OnKeyDown",function(self,key)
  if key=="ESCAPE" then
    tracker.setPropagate(self,false)
    self:Hide()
  end
end)
-- Movable: drag the title bar (or any empty part of the window). The position is remembered.
chooser:SetMovable(true); chooser:RegisterForDrag("LeftButton")
local function chooserDragStart() chooser:StartMoving() end
local function chooserDragStop()
  chooser:StopMovingOrSizing()
  local p,_,rp,x,y=chooser:GetPoint(); if p then DB.chooserPos={p,rp,x,y} end
end
chooser:SetScript("OnDragStart",chooserDragStart); chooser:SetScript("OnDragStop",chooserDragStop)
local dragBar=CreateFrame("Frame",nil,chooser); dragBar:SetPoint("TOPLEFT",12,-8); dragBar:SetPoint("TOPRIGHT",-12,-8); dragBar:SetHeight(64)
dragBar:EnableMouse(true); dragBar:RegisterForDrag("LeftButton")
dragBar:SetScript("OnDragStart",chooserDragStart); dragBar:SetScript("OnDragStop",chooserDragStop)
chooser:SetScript("OnHide",function() chooser:StopMovingOrSizing() end)
chooser:HookScript("OnShow",function()
  syncVisChecks(); content.layout()
  local pos=DB.chooserPos
  if type(pos)=="table" and pos[1] then chooser:ClearAllPoints(); chooser:SetPoint(pos[1],UIParent,pos[2] or pos[1],pos[3] or 0,pos[4] or 0) end
end)

-- Options row (bottom middle, between "Clear All" and "Okay"): where to show the tracker.
-- "Show All" sits in the profile row at the top, "Manage" above the Okay button on the right.
do
  local DOWN_TIP="Show every item in this list. Unticked, it will hide lesser versions of consumables"
  local line=chooser:CreateTexture(nil,"ARTWORK"); if line.SetColorTexture then line:SetColorTexture(1,1,1,.15) else line:SetTexture(1,1,1,.15) end; line:SetHeight(1)
  line:SetPoint("BOTTOMLEFT",chooser,"BOTTOMLEFT",24,98); line:SetPoint("BOTTOMRIGHT",chooser,"BOTTOMRIGHT",-24,98)
  -- the holder doubles as the border box around "Show: Raid Readycheck Combat"
  local holder=CreateFrame("Frame",nil,chooser,chooserTemplate) -- size and position are set below, once the Okay width is known
  holder:SetBackdrop({bgFile="Interface\\Buttons\\WHITE8X8",edgeFile="Interface\\Buttons\\WHITE8X8",edgeSize=1})
  holder:SetBackdropColor(1,1,1,.04); holder:SetBackdropBorderColor(.55,.45,.22,.7)
  local PAD=12 -- space between the border and the content
  local vh=holder:CreateFontString(nil,"ARTWORK","GameFontNormal"); vh:SetText("Show:")
  local c1=makeVisCheck(holder,"BossmanToppingsChooserRaidOnlyCheck","Raid","raidOnly",RAID_TIP)
  local t1=_G[c1:GetName().."Text"]
  local c2=makeVisCheck(holder,"BossmanToppingsChooserReadyCheckOnlyCheck","Readycheck","readyCheckOnly",READY_TIP)
  local t2=_G[c2:GetName().."Text"]
  -- "Combat": same setting as "Show Combat Resources" in the options window (kept in sync by makeVisCheck)
  local c4=makeVisCheck(holder,"BossmanToppingsChooserCombatCheck","Combat","combatResources","Shows Potion/Rune Bar during combat")
  c4:HookScript("OnClick",function() tracker.applyCombatMode(); refresh() end)
  local t4=_G[c4:GetName().."Text"]
  chooser.loadHolder=holder
  -- right side, directly above Okay; the text ends at the right edge of the Okay button
  local c3=makeVisCheck(chooser,"BossmanToppingsChooserShowDowngradesCheck","Display All","showDowngrades",DOWN_TIP)
  c3:SetSize(30,30)
  local t3=_G[c3:GetName().."Text"]
  t3:SetFontObject("GameFontNormal"); boostFont(t3,1); t3:SetTextColor(1,.82,0)
  -- the Okay button is exactly as wide as the check box + its text, which sit right above it
  local total=30+6+t3:GetStringWidth()
  okay:SetWidth(total)
  -- Layout of the bottom row: the box fills the space between "Clear All" and "Okay" (equal margin on
  -- both sides, same height and baseline as those buttons); its four items (label + 3 tick boxes)
  -- are spread with exactly equal gaps.
  do
    local MARGIN=20
    local leftEdge=24+110+MARGIN                 -- right edge of Clear All / Auto Detect + margin
    local rightEdge=chooser:GetWidth()-24-total-MARGIN -- left edge of Okay / Manage - margin
    local widths={ vh:GetStringWidth(), 24+6+t1:GetStringWidth(), 24+6+t2:GetStringWidth(), 24+6+t4:GetStringWidth() }
    local sum=0; for _,w in ipairs(widths) do sum=sum+w end
    local holderW=math.max(rightEdge-leftEdge, sum+3*10+2*PAD)
    holder:ClearAllPoints(); holder:SetPoint("BOTTOMLEFT",chooser,"BOTTOMLEFT",leftEdge+((rightEdge-leftEdge)-holderW)/2,24); holder:SetSize(holderW,26)
    local gap=(holderW-2*PAD-sum)/3
    local x=PAD
    vh:ClearAllPoints(); vh:SetPoint("LEFT",holder,"LEFT",x,1) -- +1 = same lift as the tick-box texts, so the label sits level with them
    x=x+widths[1]+gap
    for i,c in ipairs({c1,c2,c4}) do
      c:ClearAllPoints(); c:SetPoint("LEFT",holder,"LEFT",x,0)
      x=x+widths[i+1]+gap
    end
  end
  c3:HookScript("OnClick",function() content.layout() end)
  chooser.showAll=c3; chooser.showAllWidth=total -- placed in the profile row at the top (see below)
  -- "Manage" sits where "Show All" used to be, directly above Okay, same size
  local manage=tracker.FlatButton(chooser,nil); manage:SetSize(total,26); manage:SetPoint("BOTTOMLEFT",okay,"TOPLEFT",0,8); manage:SetText("Manage")
  manage:SetScript("OnClick",function() if tracker.openManage then tracker.openManage() end end)
end

-- Search bar (above the "Show" row): type part of a consumable's name; only fitting items stay
-- in the list. Several words must all appear in the name ("supreme power", "elix grea").
do
  local edit=CreateFrame("EditBox","BossmanToppingsChooserSearch",chooser,"InputBoxTemplate")
  local holder=chooser.loadHolder
  edit:SetHeight(26) -- same height as the buttons next to it
  edit:SetAutoFocus(false); edit:SetMaxLetters(40); edit:SetTextInsets(6,18,0,0)
  -- same width as the bordered "Show" box below (the edit box art sticks out 5px on the left)
  edit:SetPoint("BOTTOMLEFT",holder,"TOPLEFT",5,8); edit:SetPoint("BOTTOMRIGHT",holder,"TOPRIGHT",0,8)
  local hint=edit:CreateFontString(nil,"ARTWORK","GameFontDisableSmall"); hint:SetPoint("LEFT",edit,"LEFT",6,0); hint:SetText("Search consumables...")
  local clear=CreateFrame("Button",nil,edit); clear:SetSize(18,18); clear:SetPoint("RIGHT",edit,"RIGHT",-1,0)
  local clearText=clear:CreateFontString(nil,"OVERLAY","GameFontNormal"); clearText:SetPoint("CENTER"); clearText:SetText("x")
  clear:SetScript("OnEnter",function() clearText:SetTextColor(1,1,1) end)
  clear:SetScript("OnLeave",function() clearText:SetTextColor(1,.82,0) end)
  clear:Hide()
  local function apply()
    local text=edit:GetText() or ""
    local words={}
    for w in text:gmatch("%S+") do local n=searchNorm(w); if n~="" then table.insert(words,n) end end
    content.searchWords=words
    if text=="" and not edit:HasFocus() then hint:Show() else hint:Hide() end
    if text=="" then clear:Hide() else clear:Show() end
    content.layout()
    scroll:SetVerticalScroll(0)
  end
  edit:SetScript("OnTextChanged",apply)
  edit:SetScript("OnEditFocusGained",function() hint:Hide() end)
  edit:SetScript("OnEditFocusLost",function(self) if (self:GetText() or "")=="" then hint:Show() end end)
  edit:SetScript("OnEnterPressed",function(self) self:ClearFocus() end)
  edit:SetScript("OnEscapePressed",function(self) self:SetText(""); self:ClearFocus() end) -- first Esc clears the search
  clear:SetScript("OnClick",function() edit:SetText(""); edit:ClearFocus() end)
  -- start with an empty search every time the window opens
  chooser:HookScript("OnShow",function() if (edit:GetText() or "")~="" then edit:SetText("") end end)
end

local none=tracker.FlatButton(chooser,nil); none:SetSize(110,26); none:SetPoint("BOTTOMLEFT",chooser,"BOTTOMLEFT",24,24); none:SetText("Clear All")
none:SetScript("OnClick",function() workingSelection={}; updateCheckmarks(); commitSelection() end)

-- ---------------------------------------------------------------------------------------
-- Recommended: detects class + talent tree and ticks the matching consumables.
-- Only items that exist in the list above are ticked (matched by name).
-- Talent trees are detected by tab INDEX, so this works on any client language.
-- ---------------------------------------------------------------------------------------
local function normName(n) return (tostring(n):lower():gsub("[^%w]","")) end
local idByName={}
for _,cat in ipairs(CATEGORIES) do
  for _,entry in ipairs(cat.items) do idByName[normName(entry[2])]=idByName[normName(entry[2])] or entry[1] end
end
local function join(...)
  local out={}
  for _,l in ipairs({...}) do for _,n in ipairs(l) do table.insert(out,n) end end
  return out
end

local recommendFor
do -- keeps the REC_* lists out of the 200-local limit of the main chunk
local REC_BALANCE={"Baked Salmon","Brilliant Wizard Oil","Flask of Supreme Power","Greater Mageblood Elixir","Elixir of the Owl","Elixir of Nature Power","Greater Arcane Elixir","Major Mana Potion","Major Spellblasting Potion","Demonic Rune"}
local REC_ENH={"Flask of Supreme Power","Elixir of the Mongoose","Elixir of Nature Power","Elixir of Fire Power","Greater Arcane Elixir","Greater Mageblood Elixir","Winterfall Firewater","Major Mana Potion","Demonic Rune","Shadow Oil","Dragonbreath Chili"}
local REC_ELE={"Baked Salmon","Brilliant Wizard Oil","Flask of Supreme Power","Greater Mageblood Elixir","Elixir of the Owl","Elixir of Nature Power","Elixir of Fire Power","Greater Arcane Elixir","Major Mana Potion","Major Spellblasting Potion","Demonic Rune"}
local REC_WARR_DPS={"Flask of Natural Aggression","Smoked Desert Dumplings","Elemental Sharpening Stone","Dragonbreath Chili","Elixir of the Mongoose","Elixir of the Phalanx","Mighty Rage Potion","Elixir of Minor Force","Elixir of Greater Strength","Winterfall Firewater"}
local REC_WARR_PROT={"Flask of Natural Precision","Elixir of the Mongoose","Elixir of the Phalanx","Bear Bruscitti","Elemental Sharpening Stone","Mighty Rage Potion"}
local REC_ROGUE={"Flask of Natural Precision","Elixir of the Mongoose","Winterfall Firewater","Poached Sunscale Salmon","Dragonbreath Chili","Major Frenzy Potion","Elemental Sharpening Stone"}
local REC_SHADOW={"Flask of Supreme Power","Elixir of the Owl","Elixir of Shadow Power","Greater Arcane Elixir","Greater Mageblood Elixir","Baked Salmon","Major Mana Potion","Major Spellblasting Potion","Demonic Rune","Brilliant Wizard Oil"}
local REC_HEALER={"Flask of Distilled Wisdom","Greater Cleric's Elixir","Greater Mageblood Elixir","Demonic Rune","Major Mana Potion","Sage's Tea"}
local REC_LOCK={"Flask of Supreme Power","Brilliant Wizard Oil","Demonic Rune","Major Mana Potion","Major Spellstone","Major Spellblasting Potion","Major Healthstone","Baked Salmon","Greater Arcane Elixir","Elixir of Shadow Power","Elixir of the Owl"}
local REC_PALA_PROT={"Flask of the Titans","Baked Salmon","Greater Arcane Elixir","Elixir of Holy Power","Elixir of the Mongoose","Elixir of the Phalanx","Dragonbreath Chili","Major Mana Potion","Major Spellblasting Potion","Brilliant Wizard Oil"}
local REC_PALA_RET={"Shadow Oil","Baked Salmon","Flask of Supreme Power","Major Spellblasting Potion","Greater Arcane Elixir","Elixir of Holy Power","Elixir of the Mongoose","Major Mana Potion","Dragonbreath Chili","Demonic Rune"}
local REC_MAGE={"Flask of Supreme Power","Major Spellblasting Potion","Baked Salmon","Brilliant Wizard Oil","Scroll of Cat Familiar","Elixir of the Owl","Greater Arcane Elixir","Greater Mageblood Elixir","Major Mana Potion","Demonic Rune","Mana Ruby","Mana Citrine"}
local REC_HUNTER={"Elixir of the Mongoose","Major Frenzy Potion","Major Mana Potion","Dragonbreath Chili","Swiftstrike Steak"}
local REC_FERAL={"Dragonbreath Chili","Elixir of the Phalanx","Elixir of the Mongoose","Dense Weightstone","Mighty Rage Potion"}

-- Talent tab order is the same on every client: tab 1 / 2 / 3.
function recommendFor(class,tab,bearForm)
  if class=="DRUID" then
    if tab==1 then return "Balance Druid",REC_BALANCE
    elseif tab==2 then
      if bearForm then return "Feral Tank Druid",join(REC_FERAL,{"Flask of Natural Precision","Bear Bruscitti"})
      else return "Feral DPS Druid",join(REC_FERAL,{"Flask of Natural Aggression","Flank au Poivre"}) end
    else return "Restoration Druid",join(REC_HEALER,{"Elixir of the Whale"}) end
  elseif class=="SHAMAN" then
    if tab==1 then return "Elemental Shaman",REC_ELE
    elseif tab==2 then return "Enhancement Shaman",REC_ENH
    else return "Restoration Shaman",join(REC_HEALER,{"Elixir of the Whale"}) end
  elseif class=="WARRIOR" then
    if tab==3 then return "Protection Warrior",REC_WARR_PROT end
    return (tab==1 and "Arms Warrior" or "Fury Warrior"),REC_WARR_DPS
  elseif class=="ROGUE" then return "Rogue",REC_ROGUE
  elseif class=="PRIEST" then
    if tab==3 then return "Shadow Priest",REC_SHADOW end
    return (tab==1 and "Discipline Priest" or "Holy Priest"),REC_HEALER
  elseif class=="WARLOCK" then
    local list=join(REC_LOCK)
    if tab==2 or tab==3 then table.insert(list,"Elixir of Fire Power") end -- Demonology / Destruction only
    return (tab==1 and "Affliction Warlock" or tab==2 and "Demonology Warlock" or "Destruction Warlock"),list
  elseif class=="PALADIN" then
    if tab==1 then return "Holy Paladin",join(REC_HEALER,{"Elixir of the Owl"})
    elseif tab==2 then return "Protection Paladin",REC_PALA_PROT
    else return "Retribution Paladin",REC_PALA_RET end
  elseif class=="MAGE" then
    local list=join(REC_MAGE)
    if tab==2 then table.insert(list,"Scroll of Imbue Greater Flame")      -- Fire
    else table.insert(list,"Scroll of Imbue Precision") end                -- Arcane / Frost
    if tab==1 or tab==2 then table.insert(list,"Elixir of Fire Power") end -- Arcane / Fire
    return (tab==1 and "Arcane Mage" or tab==2 and "Fire Mage" or "Frost Mage"),list
  elseif class=="HUNTER" then
    local flask = (tab==3) and "Flask of Natural Precision" or "Flask of Natural Aggression"
    local list=join({flask},REC_HUNTER)
    if tab==3 then table.insert(list,"Dense Sharpening Stone") end -- Survival only (melee weapon)
    return (tab==1 and "Beast Mastery Hunter" or tab==2 and "Marksmanship Hunter" or "Survival Hunter"),list
  end
end
end -- do (REC_* lists are private to recommendFor)

-- Points per talent tree: points spent from GetTalentTabInfo, or (if that gives nothing)
-- the sum of all talent ranks from GetTalentInfo. Uses the active talent group if there is one.
local cachedTab,cachedTotal
-- 1 = primary spec, 2 = secondary spec (dual specialization); nil if the client has no such call.
local function activeGroup()
  local fns={ GetActiveTalentGroup, GetActiveSpecGroup, C_SpecializationInfo and C_SpecializationInfo.GetActiveSpecGroup }
  for i=1,3 do
    local fn=fns[i]
    if fn then local ok,g=pcall(fn); g=ok and tonumber(g) or nil; if g and g>0 then return g end end
  end
end
local function readTalentTabs()
  local group = activeGroup()
  local numTabs = GetNumTalentTabs and tonumber(GetNumTalentTabs()) or 0
  local best,bestPts,total=1,-1,0
  local points={}
  for tab=1,numTabs do
    -- Classic/TBC/Wrath: name, icon, pointsSpent, ...   Cataclysm style: id, name, desc, icon, pointsSpent, ...
    local r={pcall(GetTalentTabInfo,tab,false,false,group)}
    local spent = (type(r[2])=="number") and r[6] or r[4]
    local pts = r[1] and tonumber(spent) or 0
    if pts==0 and GetNumTalents and GetTalentInfo then
      for i=1,(tonumber(GetNumTalents(tab)) or 0) do
        local ok2,name,_,_,_,rank=pcall(GetTalentInfo,tab,i,false,false,group)
        if ok2 and name then pts=pts+(tonumber(rank) or 0) end
      end
    end
    total=total+pts
    points[tab]=pts
    if pts>bestPts then best,bestPts=tab,pts end
  end
  return best,total,points
end
-- Newer clients (dual spec / Cataclysm / Mists style) have no talent-tab functions. They tell
-- us the main tree directly: GetPrimaryTalentTree() or GetSpecialization(). Both give 1..3
-- in the usual tree order (Mists-style Druids have 4 specs: Balance, Feral, Guardian, Restoration).
local function altDetect()
  local group = activeGroup()
  if GetPrimaryTalentTree then
    local ok,idx=pcall(GetPrimaryTalentTree,false,false,group)
    if ok and tonumber(idx) and idx>0 then return idx,nil end
  end
  local fn = GetSpecialization or (C_SpecializationInfo and C_SpecializationInfo.GetSpecialization)
  if fn then
    local ok,idx=pcall(fn,false,false,group)
    idx=ok and tonumber(idx) or nil
    if idx and idx>0 then
      local _,class=UnitClass("player")
      if class=="DRUID" and GetNumSpecializations and tonumber(GetNumSpecializations())==4 then
        if idx==3 then return 2,true elseif idx==4 then return 3,nil else return idx,false end
      end
      return idx,nil
    end
  end
end
-- Most reliable for dual spec: which signature talent spells does the ACTIVE spec know?
-- (Spells of the inactive spec are not known, so this always follows the spec you are in.)
local MARKERS={
  DRUID={ {1,24858}, {2,17007}, {3,18562} },                      -- Moonkin Form / Leader of the Pack / Swiftmend
  HUNTER={ {1,19574}, {2,19506}, {3,19386,19306} },               -- Bestial Wrath / Trueshot Aura / Wyvern Sting, Counterattack
  MAGE={ {1,12042}, {2,11366}, {3,11426} },                       -- Arcane Power / Pyroblast / Ice Barrier
  PALADIN={ {1,20473}, {2,20925}, {3,20066} },                    -- Holy Shock / Holy Shield / Repentance
  PRIEST={ {1,10060}, {2,724}, {3,15286,15473} },                 -- Power Infusion / Lightwell / Vampiric Embrace, Shadowform
  SHAMAN={ {1,16166}, {2,17364}, {3,16190,16188} },               -- Elemental Mastery / Stormstrike / Mana Tide Totem, Nature's Swiftness
  WARLOCK={ {1,18265}, {2,19028}, {3,17962} },                    -- Siphon Life / Soul Link / Conflagrate
  WARRIOR={ {1,12294}, {2,23881}, {3,23922} },                    -- Mortal Strike / Bloodthirst / Shield Slam
}
local function spellKnown(id)
  if IsPlayerSpell and IsPlayerSpell(id) then return true end
  if IsSpellKnown and IsSpellKnown(id) then return true end
  return false
end
local function markerDetect()
  if not (IsPlayerSpell or IsSpellKnown) then return nil end
  local _,class=UnitClass("player")
  local m=MARKERS[class]; if not m then return nil end
  local found,count
  count=0
  for _,e in ipairs(m) do
    for i=2,#e do
      if spellKnown(e[i]) then found=e[1]; count=count+1; break end
    end
  end
  if count==1 then return found end
end
-- WoW Forever uses the modern trait API for its three Classic talent-tree columns.
-- The active spec group selects a combat config; that config contains one trait tree
-- whose display groups are the three classic trees (Affliction / Demonology / Destruction,
-- for example). Group orderIndex maps to the old tab order: 0 -> tab 1, 1 -> tab 2, 2 -> tab 3.
_G.BossmanToppingsReadForeverTalentGroups = function()
  local specAPI = C_SpecializationInfo
  local traits = C_Traits
  if not (specAPI and traits
      and specAPI.GetActiveSpecGroup
      and specAPI.GetCombatConfigIDForSpecGroup
      and traits.GetConfigInfo
      and traits.GetGroupDisplayInfoByTreeID
      and traits.GetGroupCurrencyInfo) then
    return nil, 0
  end

  local ok, group = pcall(specAPI.GetActiveSpecGroup)
  group = ok and tonumber(group) or nil
  if not group or group < 1 then group = activeGroup() end
  if not group or group < 1 then return nil, 0 end

  local okConfig, configID = pcall(specAPI.GetCombatConfigIDForSpecGroup, group)
  configID = okConfig and tonumber(configID) or nil
  if not configID then return nil, 0 end

  local okInfo, configInfo = pcall(traits.GetConfigInfo, configID)
  local treeID = okInfo and configInfo and configInfo.treeIDs and tonumber(configInfo.treeIDs[1])
  if not treeID then return nil, 0 end

  local okGroups, displayGroups = pcall(traits.GetGroupDisplayInfoByTreeID, treeID)
  if not okGroups or type(displayGroups) ~= "table" or #displayGroups == 0 then
    return nil, 0
  end

  local ordered = {}
  for _, info in ipairs(displayGroups) do
    if info and tonumber(info.groupID) then
      table.insert(ordered, {
        groupID = tonumber(info.groupID),
        orderIndex = tonumber(info.orderIndex) or 999,
      })
    end
  end
  table.sort(ordered, function(a, b)
    if a.orderIndex == b.orderIndex then return a.groupID < b.groupID end
    return a.orderIndex < b.orderIndex
  end)
  if #ordered == 0 then return nil, 0 end

  local groupIDs = {}
  for _, info in ipairs(ordered) do table.insert(groupIDs, info.groupID) end

  local okSpent, groupInfo = pcall(traits.GetGroupCurrencyInfo, configID, groupIDs)
  if not okSpent or type(groupInfo) ~= "table" then return nil, 0 end

  -- The API returns one GroupCurrencyInfo per display group. Match by group ID
  -- rather than assuming the returned array is in the same order as the request.
  local spentByGroup = {}
  for i, info in ipairs(groupInfo) do
    if info then
      local groupID = tonumber(info.traitNodeGroupID) or groupIDs[i]
      local spent = 0
      for _, currency in ipairs(info.currencyInfos or {}) do
        if currency then
          spent = spent + (tonumber(currency.spent) or tonumber(currency.spentInTree) or 0)
        end
      end
      spentByGroup[groupID] = spent
    end
  end

  local points, bestTab, bestPoints, total = {}, nil, -1, 0
  for tab, info in ipairs(ordered) do
    local spent = tonumber(spentByGroup[info.groupID]) or 0
    points[tab] = spent
    total = total + spent
    if spent > bestPoints then
      bestTab, bestPoints = tab, spent
    end
  end

  if total <= 0 or not bestTab then return nil, 0, points end

  -- Feral DPS and Feral Tank share the same tree. Detect Thick Hide by its
  -- spell IDs, not its localized display name, so this also works on non-English clients.
  local feralTank
  local _, playerClass = UnitClass("player")
  if playerClass == "DRUID"
      and traits.GetTreeNodes and traits.GetNodeInfo
      and traits.GetEntryInfo and traits.GetDefinitionInfo then
    local okNodes, nodeIDs = pcall(traits.GetTreeNodes, treeID)
    if okNodes and type(nodeIDs) == "table" then
      feralTank = false
      for _, nodeID in ipairs(nodeIDs) do
        local okNode, nodeInfo = pcall(traits.GetNodeInfo, configID, nodeID)
        local activeEntry = okNode and nodeInfo and nodeInfo.activeEntry
        if activeEntry and (tonumber(activeEntry.rank) or 0) > 0 and activeEntry.entryID then
          local okEntry, entryInfo = pcall(traits.GetEntryInfo, configID, activeEntry.entryID)
          local definitionID = okEntry and entryInfo and tonumber(entryInfo.definitionID)
          if definitionID then
            local okDefinition, definitionInfo = pcall(traits.GetDefinitionInfo, definitionID)
            local spellID = okDefinition and definitionInfo and tonumber(definitionInfo.spellID)
            if spellID and spellID >= 16929 and spellID <= 16933 then
              feralTank = true
              break
            end
          end
        end
      end
    end
  end

  return bestTab, total, points, feralTank
end

-- The tree with the MOST talent points wins. The signature-spell check is no longer the
-- primary method (a single known spell of another tree could outvote the real main tree);
-- it only breaks an exact tie, or is used when the talent points can't be read at all.
local function detectTab()
  -- WoW Forever first: its legacy GetNumTalentTabs/GetTalentInfo APIs are absent.
  local foreverTab,foreverTotal,foreverPoints,feralTank=_G.BossmanToppingsReadForeverTalentGroups()
  if foreverTab and foreverTotal>0 then
    local tied=0
    for _,p in pairs(foreverPoints or {}) do
      if p==(foreverPoints or {})[foreverTab] then tied=tied+1 end
    end
    if tied>1 then
      local mk=markerDetect()
      if mk and foreverPoints[mk]==foreverPoints[foreverTab] then foreverTab=mk end
    end
    cachedTab,cachedTotal=foreverTab,foreverTotal
    return foreverTab,foreverTotal,feralTank
  end

  -- Keep the legacy reader for Classic/TBC clients that still expose talent tabs.
  local tab,total,points=readTalentTabs()
  if total>0 then
    local tied=0
    for _,p in pairs(points) do if p==points[tab] then tied=tied+1 end end
    if tied>1 then
      local mk=markerDetect()
      if mk and points[mk]==points[tab] then tab=mk end
    end
    cachedTab,cachedTotal=tab,total
    return tab,total
  end
  local mk=markerDetect()
  if mk then return mk,1 end
  local alt,bear=altDetect()
  if alt then return alt,1,bear end
  if cachedTotal and cachedTotal>0 then return cachedTab,cachedTotal end
  return tab,0
end
-- Read the talents whenever the game reports them, so the data is ready when the button is clicked.
do
  local f=CreateFrame("Frame")
  for _,e in ipairs({
    "PLAYER_ENTERING_WORLD",
    "PLAYER_TALENT_UPDATE",
    "CHARACTER_POINTS_CHANGED",
    "ACTIVE_TALENT_GROUP_CHANGED",
    "ACTIVE_COMBAT_CONFIG_CHANGED",
    "TRAIT_CONFIG_UPDATED",
    "TRAIT_TREE_CURRENCY_INFO_UPDATED",
    "SPELLS_CHANGED"
  }) do
    pcall(f.RegisterEvent,f,e)
  end
  f:SetScript("OnEvent",function()
    local t,n=_G.BossmanToppingsReadForeverTalentGroups()
    if t and n>0 then
      cachedTab,cachedTotal=t,n
    else
      local legacyTab,legacyTotal=readTalentTabs()
      if legacyTotal>0 then cachedTab,cachedTotal=legacyTab,legacyTotal end
    end
  end)
end

local function inBearForm()
  if not GetNumShapeshiftForms then return false end
  for i=1,GetNumShapeshiftForms() do
    local icon,a,b=GetShapeshiftFormInfo(i)
    if icon and tostring(icon):lower():find("bearform") and (a==true or b==true) then return true end
  end
  return false
end

local function applyFor(class,tab,bear)
  local label,list=recommendFor(class,tab,bear)
  if not list then print("Bossman Toppings: no recommendation available for your class."); return end
  workingSelection={}
  local count=0
  for _,name in ipairs(list) do
    local id=idByName[normName(name)]
    if id and not workingSelection[id] then workingSelection[id]=true; count=count+1 end
  end
  -- The recommendation goes into its own profile "Default (<class>)", which becomes the active
  -- profile, so the profile that was active before is left untouched.
  local className=UnitClass("player") or class
  local pname="Default ("..className..")"
  if type(DB.profiles)~="table" then DB.profiles={} end
  for existing in pairs(DB.profiles) do if existing:lower()==pname:lower() then pname=existing end end
  DB.profiles[pname]={}
  tracker.setActive(pname)
  updateCheckmarks(); commitSelection() -- also copies the ticked items into the active profile
  if tracker.refreshProfileUI then tracker.refreshProfileUI() end
  print("Bossman Toppings: ticked "..count.." recommended consumables for "..label..", saved as profile \""..pname.."\".")
end

local function applyRecommended()
  local _,class=UnitClass("player")
  if class=="ROGUE" then applyFor(class,1,false); return end
  local tab,total,bear=detectTab()
  if total==0 then
    print("Bossman Toppings: could not read your talents (api: tabs="..type(GetNumTalentTabs)..", primary="..type(GetPrimaryTalentTree)..", spec="..type(GetSpecialization)..").")
    return
  end
  if bear==nil then bear=inBearForm() end
  applyFor(class,tab,bear)
end

local recommended=tracker.FlatButton(chooser,nil); recommended:SetSize(110,26); recommended:SetPoint("BOTTOMLEFT",chooser,"BOTTOMLEFT",24,58); recommended:SetText("Auto Detect")
recommended:SetScript("OnClick",applyRecommended)
recommended:SetScript("OnEnter",function(self) GameTooltip:SetOwner(self,"ANCHOR_RIGHT"); GameTooltip:SetText("Automatically detects your class/spec with recommended consumables",1,1,1,1,true); GameTooltip:Show() end)
recommended:SetScript("OnLeave",GameTooltip_Hide)

-- ---------------------------------------------------------------------------------------
-- Profiles: named sets of tracked consumables (e.g. one per spec or per alt character).
-- They are stored in DB.profiles (account-wide), so every character can load them.
-- The same controls appear at the top of the selection window and in the options panel.
-- ---------------------------------------------------------------------------------------
local Profiles = { selected=nil, uis={}, ddCount=0 }
local PROFILE_NAME_MAX = 30

local function cleanProfileName(s)
  s = tostring(s or ""):gsub("|",""):gsub("%s+"," ")
  return (s:match("^%s*(.-)%s*$"))
end
local function profs()
  if type(DB.profiles)~="table" then DB.profiles={} end
  return DB.profiles
end
function Profiles.names()
  local list={}
  for n in pairs(profs()) do table.insert(list,n) end
  table.sort(list,function(a,b) return a:lower()<b:lower() end)
  return list
end
-- Case-insensitive lookup; returns the stored name or nil.
function Profiles.find(name)
  name=cleanProfileName(name):lower()
  if name=="" then return nil end
  for n in pairs(profs()) do if n:lower()==name then return n end end
end
-- The selection to store: the (possibly unsaved) checkmarks while the selection window is
-- open, otherwise the currently saved selection.
function Profiles.currentSelection()
  local src = chooser:IsShown() and workingSelection or DB.selected
  local sel,count={},0
  for id,on in pairs(src) do if on and ALL_BY_ID[id] then sel[id]=true; count=count+1 end end
  return sel,count
end
function Profiles.save(name)
  name=cleanProfileName(name)
  if name=="" then name=Profiles.selected or "" end
  if name=="" then print("Bossman Toppings: type a name for the profile first."); return end
  local existing=Profiles.find(name)
  local key=existing or name:sub(1,PROFILE_NAME_MAX)
  local sel,count=Profiles.currentSelection()
  profs()[key]=sel
  Profiles.selected=key; tracker.setActive(key)
  Profiles.sync(true)
  print("Bossman Toppings: profile \""..key.."\" "..(existing and "updated" or "saved").." ("..count.." items).")
end
function Profiles.load(name)
  local key=Profiles.find(name)
  if not key then print("Bossman Toppings: no profile named \""..cleanProfileName(name).."\"."); return false end
  if InCombatLockdown and InCombatLockdown() then print("Bossman Toppings: you can't load a profile in combat."); return false end
  local sel={}
  for id,on in pairs(profs()[key]) do if on and ALL_BY_ID[id] then sel[id]=true end end
  DB.selected=sel; DB.configured=true; tracker.saveChar()
  workingSelection={}; for id in pairs(sel) do workingSelection[id]=true end
  updateCheckmarks()
  Profiles.selected=key; tracker.setActive(key)
  rebuild()
  Profiles.sync(true)
  print("Bossman Toppings: profile \""..key.."\" loaded.")
  return true
end
function Profiles.delete(name)
  local key=Profiles.find(name)
  if not key then return end
  profs()[key]=nil
  if Profiles.selected==key then Profiles.selected=nil end
  tracker.clearActive(key)
  Profiles.sync(true)
  print("Bossman Toppings: profile \""..key.."\" deleted.")
end
if StaticPopupDialogs then
  StaticPopupDialogs["BOSSMANTOPPINGS_DELETE_PROFILE"]={
    text="Delete the Bossman Toppings profile \"%s\"?", button1=YES or "Yes", button2=NO or "No",
    OnAccept=function(self,data) Profiles.delete(data or (self and self.data)) end,
    timeout=0, whileDead=true, hideOnEscape=true, preferredIndex=3,
  }
end
function Profiles.confirmDelete(name)
  local key=Profiles.find(name or Profiles.selected)
  if not key then return end
  if StaticPopup_Show and StaticPopupDialogs and StaticPopupDialogs["BOSSMANTOPPINGS_DELETE_PROFILE"] then
    StaticPopup_Show("BOSSMANTOPPINGS_DELETE_PROFILE",key,nil,key)
  else
    Profiles.delete(key)
  end
end

-- Refreshes every profile control (dropdown text, edit box).
function Profiles.sync(updateEdit)
  -- after a reload / relog, show the profile that was last saved or loaded
  if not Profiles.selected and tracker.getActive() then Profiles.selected=Profiles.find(tracker.getActive()) end
  -- Nothing recorded for this character yet (e.g. you loaded the profile before this feature
  -- existed): take the saved profile that is most similar to the tracked consumables.
  if not Profiles.selected and type(DB.selected)=="table" and next(DB.selected) then
    local best,bestScore
    for n,sel in pairs(profs()) do
      local common,total=0,0
      for id,on in pairs(DB.selected) do if on then total=total+1; if sel[id] then common=common+1 end end end
      for id,on in pairs(sel) do if on and not DB.selected[id] then total=total+1 end end
      local score=(total>0) and common/total or 0
      if score>0 and (not bestScore or score>bestScore) then best,bestScore=n,score end
    end
    if best then Profiles.selected=best; tracker.setActive(best) end
  end
  if Profiles.selected and not Profiles.find(Profiles.selected) then Profiles.selected=nil end
  local hasAny = #Profiles.names()>0
  for _,ui in ipairs(Profiles.uis) do
    ui.setText(Profiles.selected or (hasAny and "Select profile..." or "No profiles yet"))
    if updateEdit then ui.edit:SetText(Profiles.selected or "") end
  end
end

function tracker.refreshProfileUI()
  local a=tracker.getActive()
  Profiles.selected=a and Profiles.find(a) or nil
  Profiles.sync(true)
end

local function profileTooltip(btn,text)
  btn:SetScript("OnEnter",function(self) GameTooltip:SetOwner(self,"ANCHOR_TOP"); GameTooltip:SetText(text,1,1,1,1,true); GameTooltip:Show() end)
  btn:SetScript("OnLeave",function() GameTooltip:Hide() end)
end

-- Modern profile list (replaces Blizzard's dropdown list): flat dark panel, thin gold border,
-- row highlight on hover, check mark on the active profile, mouse wheel for long lists.
function Profiles.openMenu(ui)
  local M=Profiles.menu
  if not M then
    M={ rows={}, offset=0, maxRows=10 }
    M.catcher=CreateFrame("Button",nil,UIParent); M.catcher:SetAllPoints(UIParent)
    M.catcher:SetFrameStrata("FULLSCREEN_DIALOG"); M.catcher:SetFrameLevel(1); M.catcher:Hide()
    M.frame=CreateFrame("Frame",nil,UIParent,BackdropTemplateMixin and "BackdropTemplate" or nil)
    M.frame:SetFrameStrata("FULLSCREEN_DIALOG"); M.frame:SetFrameLevel(10); M.frame:SetClampedToScreen(true); M.frame:EnableMouse(true); M.frame:Hide()
    if M.frame.SetBackdrop then
      M.frame:SetBackdrop({bgFile="Interface\\Buttons\\WHITE8X8",edgeFile="Interface\\Buttons\\WHITE8X8",edgeSize=1})
      M.frame:SetBackdropColor(.06,.06,.08,.97); M.frame:SetBackdropBorderColor(.75,.6,.2,.9)
    end
    M.measure=M.frame:CreateFontString(nil,"ARTWORK","GameFontHighlight"); M.measure:Hide()
    M.catcher:SetScript("OnClick",function() M.frame:Hide() end)
    M.frame:SetScript("OnShow",function() M.catcher:Show() end)
    M.frame:SetScript("OnHide",function() M.catcher:Hide() end)
    M.frame:EnableMouseWheel(true)
    M.frame:SetScript("OnMouseWheel",function(_,d)
      M.offset=math.max(0,math.min((M.total or 0)-M.maxRows,(M.offset or 0)-d)); M.render()
    end)
    function M.render()
      local names=Profiles.names(); M.total=#names
      local shown=math.max(1,math.min(M.total,M.maxRows))
      local width=150; if M.owner and M.owner.dd then width=math.max(width,M.owner.dd:GetWidth()) end
      for _,n in ipairs(names) do M.measure:SetText(n); width=math.max(width,M.measure:GetStringWidth()+66) end
      M.frame:SetSize(width,shown*24+8)
      for i=1,math.max(shown,#M.rows) do
        local r=M.rows[i]
        if not r and i<=shown then
          r=CreateFrame("Button",nil,M.frame); r:SetHeight(24)
          r.hl=r:CreateTexture(nil,"BACKGROUND"); r.hl:SetAllPoints(); r.hl:SetColorTexture(1,.82,0,.14); r.hl:Hide()
          r.mark=r:CreateTexture(nil,"ARTWORK"); r.mark:SetSize(14,14); r.mark:SetPoint("LEFT",6,0); r.mark:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
          r.text=r:CreateFontString(nil,"ARTWORK","GameFontHighlight"); r.text:SetPoint("LEFT",24,0); r.text:SetPoint("RIGHT",-26,0); r.text:SetJustifyH("LEFT")
          -- red X on the right: deletes this profile (after a confirmation)
          r.del=CreateFrame("Button",nil,r); r.del:SetSize(16,16); r.del:SetPoint("RIGHT",-6,0); r.del.row=r
          r.del.tex=r.del:CreateTexture(nil,"ARTWORK"); r.del.tex:SetAllPoints(); r.del.tex:SetTexture("Interface\\RaidFrame\\ReadyCheck-NotReady"); r.del.tex:SetAlpha(.7)
          r.del:SetScript("OnEnter",function(self)
            self.tex:SetAlpha(1); self.row.hl:Show()
            GameTooltip:SetOwner(self,"ANCHOR_RIGHT"); GameTooltip:SetText("Delete profile",1,1,1); GameTooltip:Show()
          end)
          r.del:SetScript("OnLeave",function(self) self.tex:SetAlpha(.7); self.row.hl:Hide(); GameTooltip:Hide() end)
          r.del:SetScript("OnClick",function(self)
            local name=self.row.profile
            if name then GameTooltip:Hide(); M.frame:Hide(); Profiles.confirmDelete(name) end
          end)
          r:SetScript("OnEnter",function(self) if self.profile then self.hl:Show() end end)
          r:SetScript("OnLeave",function(self) self.hl:Hide() end)
          r:SetScript("OnClick",function(self) if self.profile then M.frame:Hide(); Profiles.load(self.profile) end end)
          M.rows[i]=r
        end
        if r then
          if i<=shown then
            r:ClearAllPoints(); r:SetPoint("TOPLEFT",M.frame,"TOPLEFT",4,-4-(i-1)*24); r:SetPoint("TOPRIGHT",M.frame,"TOPRIGHT",-4,-4-(i-1)*24)
            local n=names[i+M.offset]
            r.profile=n
            if n then
              r.text:SetText(n)
              local active=(n==Profiles.selected)
              r.mark:SetShown(active); if active then r.text:SetTextColor(1,.82,0) else r.text:SetTextColor(1,1,1) end
              r.del:Show()
            else
              r.text:SetText("No profiles saved yet"); r.text:SetTextColor(.6,.6,.6); r.mark:Hide(); r.del:Hide()
            end
            r:Show()
          else r:Hide() end
        end
      end
    end
    Profiles.menu=M
  end
  if M.frame:IsShown() and M.owner==ui then M.frame:Hide(); return end
  M.owner=ui; M.offset=0
  M.render()
  M.frame:SetScale(ui.dd:GetEffectiveScale()/UIParent:GetEffectiveScale())
  M.frame:ClearAllPoints(); M.frame:SetPoint("TOPLEFT",ui.dd,"BOTTOMLEFT",0,-2)
  M.frame:Show()
end

-- Creates the profile widgets on "parent" and returns them; the caller positions them.
function Profiles.createControls(parent)
  local ui={}
  Profiles.ddCount=Profiles.ddCount+1
  ui.label=parent:CreateFontString(nil,"ARTWORK","GameFontNormal"); ui.label:SetText("Profile:")
  -- Flat profile field (same look as the buttons): the name on the left, a small arrow on the right.
  -- A click opens our own list (Profiles.openMenu).
  ui.dd=tracker.FlatButton(parent,nil); ui.dd:SetSize(150,22)
  local ddText=ui.dd:GetFontString()
  ddText:ClearAllPoints(); ddText:SetPoint("LEFT",ui.dd,"LEFT",8,0); ddText:SetPoint("RIGHT",ui.dd,"RIGHT",-22,0)
  ddText:SetJustifyH("LEFT"); if ddText.SetWordWrap then ddText:SetWordWrap(false) end
  local ddArrow=ui.dd:CreateTexture(nil,"OVERLAY"); ddArrow:SetSize(12,12); ddArrow:SetPoint("RIGHT",ui.dd,"RIGHT",-6,0)
  ddArrow:SetTexture("Interface\\ChatFrame\\ChatFrameExpandArrow"); ddArrow:SetVertexColor(.9,.8,.5)
  if ddArrow.SetRotation then ddArrow:SetRotation(-math.pi/2) end -- the texture points right; turn it down
  ui.setText=function(t) ui.dd:SetText(t) end
  ui.dd:SetScript("OnClick",function() Profiles.openMenu(ui) end)
  parent:HookScript("OnHide",function() if Profiles.menu then Profiles.menu.frame:Hide() end end)
  ui.saveLabel=parent:CreateFontString(nil,"ARTWORK","GameFontNormal"); ui.saveLabel:SetText("Save as:")
  ui.edit=CreateFrame("EditBox",nil,parent,"InputBoxTemplate"); ui.edit:SetSize(110,20); ui.edit:SetAutoFocus(false); ui.edit:SetMaxLetters(PROFILE_NAME_MAX)
  ui.edit:SetScript("OnEnterPressed",function(self) Profiles.save(self:GetText()); self:ClearFocus() end)
  ui.edit:SetScript("OnEscapePressed",function(self) self:ClearFocus() end)
  ui.save=tracker.FlatButton(parent,nil); ui.save:SetSize(60,22); ui.save:SetText("Save")
  ui.save:SetScript("OnClick",function() Profiles.save(ui.edit:GetText()); ui.edit:ClearFocus() end)
  profileTooltip(ui.save,"Save your current selection under this name. An existing profile with the same name is overwritten.")
  table.insert(Profiles.uis,ui)
  return ui
end

-- Profile row at the top of the selection window.
do
  local row=Profiles.createControls(chooser)
  row.label:SetPoint("TOPLEFT",chooser,"TOPLEFT",24,-84)
  row.dd:SetPoint("LEFT",row.label,"RIGHT",8,0)
  row.dd:SetWidth(90) -- as long as the name field
  -- Name field, its label and the Save button sit at the right edge of the window.
  row.saveLabel:SetText("Name:")
  row.edit:SetWidth(85)
  row.save:SetPoint("RIGHT",chooser,"TOPRIGHT",-30,-90)
  row.edit:SetPoint("RIGHT",row.save,"LEFT",-4,0)
  row.saveLabel:SetPoint("RIGHT",row.edit,"LEFT",-10,0)
  chooser:HookScript("OnShow",function() Profiles.sync(true) end)
  -- "Show All": centered in the free space between the profile field and "Name:" / Save
  local gap=CreateFrame("Frame",nil,chooser); gap:SetHeight(22)
  gap:SetPoint("LEFT",row.dd,"RIGHT",8,0); gap:SetPoint("RIGHT",row.saveLabel,"LEFT",-8,0)
  chooser.showAll:ClearAllPoints(); chooser.showAll:SetPoint("LEFT",gap,"CENTER",-chooser.showAllWidth/2,0)
end


-- ---------------------------------------------------------------------------------------
-- Manage: add, change and remove items of the selection list ("Manage" button in /bt select).
-- User changes are saved in DB.userItems (added / changed items) and DB.removedItems (built-in
-- items that were removed). They are applied on top of the built-in CATEGORIES list.
-- (Everything lives inside one function so it does not use up the main chunk's local variables.)
-- ---------------------------------------------------------------------------------------
tracker.buildManage=function()
  local M={}
  tracker.manage=M

  -- categories offered in the dropdown, named like the sections of the /bt window
  M.cats={}
  for _,col in ipairs(COLUMNS) do
    for _,spec in ipairs(col) do
      for _,cat in ipairs(categoriesFor(spec)) do
        local label=spec.title
        if spec.prefix then label=spec.title.." > "..cat.name:sub(#spec.prefix+1) end
        table.insert(M.cats,{ name=cat.name, label=label })
      end
    end
  end
  -- Item / spell lookups that work on both old and new clients (GetItemInfo / GetSpellInfo may not exist).
  local function itemNameTex(id)
    local name,tex
    if GetItemInfo then
      local ok,n,_,_,_,_,_,_,_,_,t=pcall(GetItemInfo,id); if ok then name,tex=n,t end
    end
    if not name and C_Item and C_Item.GetItemNameByID then local ok,n=pcall(C_Item.GetItemNameByID,id); if ok then name=n end end
    if not name and C_Item and C_Item.GetItemInfo then
      local ok,n,_,_,_,_,_,_,_,_,t=pcall(C_Item.GetItemInfo,id); if ok and type(n)=="string" then name=n; tex=tex or t end
    end
    if name and not tex and C_Item and C_Item.GetItemIconByID then local ok,t=pcall(C_Item.GetItemIconByID,id); if ok then tex=t end end
    return name,tex
  end
  local function spellNameOf(id)
    if GetSpellInfo then local ok,sn=pcall(GetSpellInfo,id); if ok and type(sn)=="string" then return sn end end
    if C_Spell and C_Spell.GetSpellName then local ok,sn=pcall(C_Spell.GetSpellName,id); if ok and sn then return sn end end
    if C_Spell and C_Spell.GetSpellInfo then local ok,i=pcall(C_Spell.GetSpellInfo,id); if ok and type(i)=="table" and i.name then return i.name end end
  end
  local function catLabel(name) for _,c in ipairs(M.cats) do if c.name==name then return c.label end end return name end

  -- ---- data: apply the user's changes to the built-in list ----
  function M.apply()
    if not M.base then -- snapshot of the built-in list, taken once before anything is changed
      M.base={ cats={}, aura={}, ids={}, weapon={} }
      for _,cat in ipairs(CATEGORIES) do
        local copy={}
        for _,e in ipairs(cat.items) do copy[#copy+1]={e[1],e[2]}; M.base.ids[e[1]]=true end
        M.base.cats[cat.name]=copy
      end
      for id,a in pairs(AURA_BY_ITEM) do M.base.aura[id]=a end
      for id,v in pairs(RANKS.useOnWeapon) do M.base.weapon[id]=v end
    end
    local user,removed=DB.userItems or {},DB.removedItems or {}
    for _,cat in ipairs(CATEGORIES) do
      local items={}
      for _,e in ipairs(M.base.cats[cat.name]) do
        if not removed[e[1]] and not user[e[1]] then items[#items+1]={e[1],e[2]} end
      end
      cat.items=items
    end
    for id in pairs(AURA_BY_ITEM) do AURA_BY_ITEM[id]=nil end
    for id,a in pairs(M.base.aura) do AURA_BY_ITEM[id]=a end
    for id in pairs(RANKS.useOnWeapon) do RANKS.useOnWeapon[id]=nil end
    for id,v in pairs(M.base.weapon) do RANKS.useOnWeapon[id]=v end
    local ids={}; for id in pairs(user) do ids[#ids+1]=id end; table.sort(ids)
    for _,id in ipairs(ids) do
      local u=user[id]
      local target,other
      for _,cat in ipairs(CATEGORIES) do
        if cat.name==u.cat then target=cat end
        if cat.name=="Other" then other=cat end
      end
      target=target or other
      if target then
        table.insert(target.items,{id,u.name})
        if u.aura and u.aura~="" then AURA_BY_ITEM[id]=u.aura end
        if target.name=="Weapon Buff" then RANKS.useOnWeapon[id]=true end -- oils / stones are applied to the weapon
      end
    end
    RANKS.buildRows()
  end
  function M.refreshAll()
    M.apply()
    content.build(); updateCheckmarks(); content.layout()
    if InCombatLockdown and InCombatLockdown() then rebuildPending=true else rebuild() end
  end
  onDBReady=function() M.apply(); content.build(); content.layout() end

  local function inList(id)
    for _,cat in ipairs(CATEGORIES) do for _,e in ipairs(cat.items) do if e[1]==id then return cat.name end end end
  end

  -- ---- window ----
  local f=CreateFrame("Frame","BossmanToppingsManage",UIParent,chooserTemplate)
  f:SetSize(430,362); f:SetScale(chooser:GetScale()); f:SetPoint("CENTER",chooser,"CENTER",0,0)
  f:SetFrameStrata("DIALOG"); f:SetFrameLevel(chooser:GetFrameLevel()+40); f:SetClampedToScreen(true); f:EnableMouse(true); f:Hide()
  f:SetBackdrop({bgFile="Interface\\Buttons\\WHITE8X8",edgeFile="Interface\\Buttons\\WHITE8X8",edgeSize=1})
  f:SetBackdropColor(.07,.07,.09,.99); f:SetBackdropBorderColor(.55,.45,.22,.9)
  f:SetMovable(true); f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart",function() f:StartMoving() end)
  f:SetScript("OnDragStop",function() f:StopMovingOrSizing() end)
  local title=f:CreateFontString(nil,"OVERLAY","GameFontNormalLarge"); title:SetPoint("TOP",0,-14); title:SetText("Manage Consumables")
  local closeX=tracker.FlatButton(f,nil); closeX:SetSize(22,22); closeX:SetText("x"); closeX:SetPoint("TOPRIGHT",-8,-8)
  closeX:SetScript("OnClick",function() f:Hide() end)
  f:EnableKeyboard(false)
  f:HookScript("OnShow",function(self) self:EnableKeyboard(true); tracker.setPropagate(self,true) end)
  f:HookScript("OnHide",function(self) self:EnableKeyboard(false) end)
  f:SetScript("OnKeyDown",function(self,key)
    if key=="ESCAPE" then
      tracker.setPropagate(self,false)
      self:Hide()
    end
  end)
  chooser:HookScript("OnHide",function() f:Hide() end)

  local function label(text,x,y)
    local l=f:CreateFontString(nil,"ARTWORK","GameFontNormal"); l:SetPoint("TOPLEFT",x,y); l:SetText(text); return l
  end
  local function editBox(x,y,w)
    local e=CreateFrame("EditBox",nil,f,"InputBoxTemplate"); e:SetSize(w,22); e:SetPoint("TOPLEFT",x+5,y); e:SetAutoFocus(false)
    e:SetTextInsets(4,4,0,0); e:SetScript("OnEscapePressed",function(self) self:ClearFocus() end)
    return e
  end
  local function hintOn(e,text)
    local h=e:CreateFontString(nil,"ARTWORK","GameFontDisableSmall"); h:SetPoint("LEFT",e,"LEFT",6,0); h:SetText(text); return h
  end

  -- search field + results
  local search=editBox(15,-44,395); search:SetMaxLetters(40)
  search:SetHeight(35); search:ClearAllPoints(); search:SetPoint("TOPLEFT",f,"TOPLEFT",20,-34) -- taller search bar (bottom edge at -69)
  search:SetTextInsets(6,6,0,0)
  local searchHint=hintOn(search,"Search your list: name or item ID ...")
  -- Result lists use the look of the "Profiles" dropdown in /bt select: flat dark panel, thin gold
  -- border, 24px rows with a soft gold highlight on hover (no check mark, no delete button).
  local MENU_ROW=24
  local function menuPanel(parent)
    local p=CreateFrame("Frame",nil,parent,chooserTemplate)
    if p.SetBackdrop then
      p:SetBackdrop({bgFile="Interface\\Buttons\\WHITE8X8",edgeFile="Interface\\Buttons\\WHITE8X8",edgeSize=1})
      p:SetBackdropColor(.06,.06,.08,.97); p:SetBackdropBorderColor(.75,.6,.2,.9)
    end
    return p
  end
  local function menuRow(parent,noIcon)
    local r=CreateFrame("Button",nil,parent); r:SetHeight(MENU_ROW)
    r.hl=r:CreateTexture(nil,"BACKGROUND"); r.hl:SetAllPoints(); r.hl:SetColorTexture(1,.82,0,.14); r.hl:Hide()
    if not noIcon then r.tex=r:CreateTexture(nil,"ARTWORK"); r.tex:SetSize(16,16); r.tex:SetPoint("LEFT",r,"LEFT",6,0) end
    local fs=r:CreateFontString(nil,"ARTWORK","GameFontHighlight")
    fs:SetPoint("LEFT",r,"LEFT",noIcon and 10 or 28,0); fs:SetPoint("RIGHT",r,"RIGHT",-6,0); fs:SetJustifyH("LEFT")
    if fs.SetWordWrap then fs:SetWordWrap(false) end
    r:SetFontString(fs) -- SetText / GetText work like on a normal button
    r:SetScript("OnEnter",function(self) self.hl:Show() end)
    r:SetScript("OnLeave",function(self) self.hl:Hide() end)
    r:HookScript("OnHide",function(self) self.hl:Hide() end)
    return r
  end

  local ROWS=5
  local listPanel=menuPanel(f); listPanel:SetPoint("TOPLEFT",f,"TOPLEFT",20,-72); listPanel:SetPoint("TOPRIGHT",f,"TOPRIGHT",-20,-72); listPanel:SetHeight(8+MENU_ROW); listPanel:SetFrameLevel(f:GetFrameLevel()+30); listPanel:EnableMouse(true); listPanel:Hide() -- floats over the form like a dropdown
  local rows={}
  for i=1,ROWS do
    local r=menuRow(listPanel)
    r:SetPoint("TOPLEFT",listPanel,"TOPLEFT",4,-4-(i-1)*MENU_ROW); r:SetPoint("TOPRIGHT",listPanel,"TOPRIGHT",-4,-4-(i-1)*MENU_ROW)
    -- item ID and category sit in their own right-aligned columns, so every result lines up
    local fs=r:GetFontString(); fs:ClearAllPoints(); fs:SetPoint("LEFT",r,"LEFT",28,0); fs:SetPoint("RIGHT",r,"RIGHT",-168,0)
    r.catText=r:CreateFontString(nil,"ARTWORK","GameFontDisable"); r.catText:SetPoint("RIGHT",r,"RIGHT",-8,0); r.catText:SetWidth(90); r.catText:SetJustifyH("RIGHT")
    r.idText=r:CreateFontString(nil,"ARTWORK","GameFontDisable"); r.idText:SetPoint("RIGHT",r.catText,"LEFT",-10,0); r.idText:SetWidth(50); r.idText:SetJustifyH("RIGHT")
    if r.catText.SetWordWrap then r.catText:SetWordWrap(false); r.idText:SetWordWrap(false) end
    r:Hide(); rows[i]=r
  end
  local resultInfo=listPanel:CreateFontString(nil,"ARTWORK","GameFontDisableSmall"); resultInfo:SetJustifyH("LEFT"); resultInfo:SetWidth(370)
  local divider=f:CreateTexture(nil,"ARTWORK"); if divider.SetColorTexture then divider:SetColorTexture(1,1,1,.15) else divider:SetTexture(1,1,1,.15) end
  divider:SetHeight(1); divider:SetPoint("TOPLEFT",20,-81); divider:SetPoint("TOPRIGHT",-20,-81)

  -- form
  label("Item ID:",20,-97)
  local idEdit=editBox(150,-93,255); idEdit:SetMaxLetters(10); idEdit:SetNumeric(true) -- item ID only: digits, no letters
  local itemIcon=f:CreateTexture(nil,"ARTWORK"); itemIcon:SetSize(18,18); itemIcon:SetPoint("TOPLEFT",f,"TOPLEFT",158,-120); itemIcon:Hide()
  -- hovering the found item's icon shows its tooltip
  local iconHit=CreateFrame("Button",nil,f); iconHit:SetAllPoints(itemIcon)
  iconHit:SetScript("OnEnter",function(self)
    if not (itemIcon:IsShown() and M.id) then return end
    GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
    if GameTooltip.SetItemByID then GameTooltip:SetItemByID(M.id) else GameTooltip:SetHyperlink("item:"..M.id) end
    GameTooltip:Show()
  end)
  iconHit:SetScript("OnLeave",function() GameTooltip:Hide() end)
  iconHit:SetScript("OnHide",function() GameTooltip:Hide() end)
  local itemStatus=f:CreateFontString(nil,"ARTWORK","GameFontHighlightSmall"); itemStatus:SetPoint("LEFT",itemIcon,"RIGHT",6,0); itemStatus:SetWidth(226); itemStatus:SetJustifyH("LEFT")
  if itemStatus.SetWordWrap then itemStatus:SetWordWrap(false) end

  label("Spell ID or Name:",20,-153)
  local auraEdit=editBox(150,-149,255); auraEdit:SetMaxLetters(60)
  local auraHint=f:CreateFontString(nil,"ARTWORK","GameFontDisableSmall"); auraHint:SetPoint("TOPLEFT",158,-173); auraHint:SetWidth(250); auraHint:SetJustifyH("LEFT")

  label("Category:",20,-201)
  local catButton=tracker.FlatButton(f,nil); catButton:SetSize(255,22); catButton:SetPoint("TOPLEFT",155,-197)
  do
    local fs=catButton:GetFontString(); fs:ClearAllPoints(); fs:SetPoint("LEFT",catButton,"LEFT",8,0); fs:SetPoint("RIGHT",catButton,"RIGHT",-22,0); fs:SetJustifyH("LEFT")
    local arrow=catButton:CreateTexture(nil,"OVERLAY"); arrow:SetSize(12,12); arrow:SetPoint("RIGHT",catButton,"RIGHT",-6,0)
    arrow:SetTexture("Interface\\ChatFrame\\ChatFrameExpandArrow"); arrow:SetVertexColor(.9,.8,.5)
    if arrow.SetRotation then arrow:SetRotation(-math.pi/2) end
  end

  local addBtn=tracker.FlatButton(f,nil); addBtn:SetSize(120,26); addBtn:SetPoint("TOPLEFT",20,-255); addBtn:SetText("Add")
  addBtn.textNormal={1,.82,0}; addBtn.textOver={1,.9,.4}; addBtn:repaint() -- standard Blizzard yellow
  local removeBtn=tracker.FlatButton(f,nil); removeBtn:SetSize(120,26); removeBtn:SetPoint("TOPRIGHT",f,"TOPRIGHT",-20,-255); removeBtn:SetText("Remove")
  removeBtn.textNormal={.9,.5,.5}; removeBtn.textOver={1,.65,.65}; removeBtn.edgeNormal={.9,.5,.5,1}; removeBtn.edgeOver={1,.65,.65,1}; removeBtn:repaint() -- soft red
  local message=f:CreateFontString(nil,"ARTWORK","GameFontHighlightSmall"); message:SetPoint("TOPLEFT",22,-291); message:SetWidth(386); message:SetJustifyH("LEFT")
  local notice=f:CreateFontString(nil,"ARTWORK","GameFontDisableSmall"); notice:SetPoint("TOP",f,"TOP",0,-324); notice:SetWidth(386); notice:SetJustifyH("CENTER"); notice:SetTextColor(.6,.6,.6)
  notice:SetText('Item ID and Spell ID can both be found on WoWhead\n(Click the green "Use: ..." Text to show the Spell ID)')

  -- state: M.id / M.name / M.tex (item found), M.catName, M.auraName
  local function setStatus(text,r,g,b) itemStatus:SetText(text or ""); itemStatus:SetTextColor(r or .7,g or .7,b or .7) end
  local scan -- hidden tooltip, used to ask the server about an item that is not cached yet
  local function requestItem(id)
    if C_Item and C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id); return end
    if not scan then scan=CreateFrame("GameTooltip","BossmanToppingsManageScan",UIParent,"GameTooltipTemplate") end
    scan:SetOwner(UIParent,"ANCHOR_NONE"); pcall(scan.SetHyperlink,scan,"item:"..id)
  end

  function M.update()
    local id=M.id
    local inCat=id and inList(id)
    local aura=(auraEdit:GetText() or ""):gsub("^%s+",""):gsub("%s+$","")
    local auraOk=true
    M.auraName=nil
    if aura~="" then
      local n=tonumber(aura)
      if n then
        local sn=spellNameOf(n)
        if sn then M.auraName=sn; auraHint:SetText("Spell: "..sn); auraHint:SetTextColor(1,1,1)
        else auraOk=false; auraHint:SetText("Spell ID not found"); auraHint:SetTextColor(1,.4,.4) end
      else M.auraName=aura; auraHint:SetText(""); end
    else
      auraHint:SetText("Optional (Potions etc.)"); auraHint:SetTextColor(.5,.5,.5)
    end
    local canAdd=(M.name~=nil) and (M.catName~=nil) and auraOk
    if inCat then addBtn:SetText("Update") else addBtn:SetText("Add") end
    if canAdd then addBtn:Enable() else addBtn:Disable() end
    if inCat then removeBtn:Enable() else removeBtn:Disable() end
    catButton:SetText(M.catName and catLabel(M.catName) or "Choose a category ...")
  end

  function M.checkItem()
    local raw=(idEdit:GetText() or ""):gsub("^%s+",""):gsub("%s+$","")
    local id=raw:match("^%d+$") and tonumber(raw) or nil
    M.id=(id and id>0) and id or nil
    M.name,M.tex,M.pending=nil,nil,nil
    M.rawText=raw
    itemIcon:Hide()
    if not M.id then
      if raw=="" or id then setStatus(""); M.pop:Hide()
      else
        M.runNameSearch()
        if M.results and #M.results==0 then setStatus("No useable item found",1,.4,.4)
        else setStatus("Pick an item from the results list",.7,.7,.7) end
      end
      M.update(); return
    end
    M.pop:Hide()
    local name,tex=itemNameTex(M.id)
    if name then
      M.name,M.tex=name,tex
      if tex then itemIcon:SetTexture(tex); itemIcon:Show() end
      setStatus(name,1,1,1)
    elseif C_Item and C_Item.DoesItemExistByID and C_Item.DoesItemExistByID(M.id)==false then
      setStatus("No useable item found",1,.4,.4)
    else
      M.pending=M.id; M.pendingUntil=(GetTime and GetTime() or 0)+4
      setStatus("Looking up item ...",.7,.7,.7)
      requestItem(M.id)
    end
    M.update()
  end
  idEdit:SetScript("OnTextChanged",function() message:SetText(""); M.checkItem() end)
  auraEdit:SetScript("OnTextChanged",function() message:SetText(""); M.update() end)
  f:RegisterEvent("GET_ITEM_INFO_RECEIVED")
  f:SetScript("OnEvent",function(_,_,id,ok)
    if M.onItemInfo then M.onItemInfo(id,ok) end
    if M.pending and f:IsShown() then M.checkItem() end
  end)
  f:SetScript("OnUpdate",function()
    if M.pending and (GetTime and GetTime() or 0)>M.pendingUntil then
      M.pending=nil; setStatus("No useable item found",1,.4,.4); M.update()
    end
  end)


  -- ---- search by item name ----
  -- WoW has no "find items by name" function. So a list of usable items is built from the game
  -- client's own item data: every item id is checked with GetItemInfoInstant (answers at once, no
  -- server query) and only consumables that cannot be equipped are kept - weapons, armor and any
  -- other gear never get into the list. The names are filled in afterwards. This runs in the
  -- background the first time the window opens (kept in memory only; the game caches the names).
  local IDX_MAX=320000 -- highest item id that is checked
  local POPROWS=6
  local ix={ state="idle", pos=1, cands={}, names={}, need={}, npos=1, lpos=1, pending={}, npend=0, timeouts=0, requests=0 }
  M.ix=ix

  local function instantFn() return (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant end
  -- usable = a consumable (flask, potion, elixir, food, scroll, oil, bandage ...) that is not equipment
  local function usableItem(id)
    local fn=instantFn(); if not fn then return false end
    local ok,iid,itemType,_,equipLoc,_,classID=pcall(fn,id)
    if not ok or not iid then return false end
    if (equipLoc or "")~="" then return false end
    if classID~=nil then return classID==0 end
    local cn=GetItemClassInfo and GetItemClassInfo(0)
    return cn~=nil and itemType==cn
  end
  local function quickName(id) local n=itemNameTex(id); if type(n)=="string" and n~="" then return n end end
  local function overBudget(t0,n)
    if debugprofilestop then return n%100==0 and debugprofilestop()-t0>6 end
    return n>=800
  end

  function M.indexStep()
    local t0=debugprofilestop and debugprofilestop() or 0
    local n=0
    if ix.state=="scan" then -- 1) which ids are usable items?
      while ix.pos<=IDX_MAX do
        local id=ix.pos; ix.pos=id+1; n=n+1
        if usableItem(id) then ix.cands[#ix.cands+1]=id end
        if overBudget(t0,n) then return end
      end
      ix.state="names"
    end
    if ix.state=="names" then -- 2) names the client already has
      while ix.npos<=#ix.cands do
        local id=ix.cands[ix.npos]; ix.npos=ix.npos+1; n=n+1
        local nm=quickName(id)
        if nm then ix.names[id]=nm else ix.need[#ix.need+1]=id end
        if overBudget(t0,n) then return end
      end
      -- 3) the rest has to be asked from the server: items close to the ones in your list first
      local known={}; for _,cat in ipairs(CATEGORIES) do for _,e in ipairs(cat.items) do known[#known+1]=e[1] end end
      local near,far={},{}
      for _,id in ipairs(ix.need) do
        local close=false
        for _,k in ipairs(known) do if id>=k-3000 and id<=k+3000 then close=true; break end end
        if close then near[#near+1]=id else far[#far+1]=id end
      end
      for _,id in ipairs(far) do near[#near+1]=id end
      ix.need=near; ix.lpos=1; ix.state="load"
    end
    if ix.state=="load" then
      local now=GetTime and GetTime() or 0
      for id,t in pairs(ix.pending) do
        if now-t>6 then ix.pending[id]=nil; ix.npend=ix.npend-1; ix.timeouts=ix.timeouts+1 end
      end
      -- stop when the server no longer answers (those items do not exist there) or after enough requests
      if ix.timeouts>=250 or ix.requests>=4000 or (ix.lpos>#ix.need and ix.npend<=0) then ix.state="done"; ix.dirty=true; return end
      while ix.npend<30 and ix.lpos<=#ix.need do
        local id=ix.need[ix.lpos]; ix.lpos=ix.lpos+1
        if not ix.names[id] then ix.pending[id]=now; ix.npend=ix.npend+1; ix.requests=ix.requests+1; requestItem(id) end
      end
    end
  end
  function M.onItemInfo(id,ok)
    if not (id and ix.pending[id]) then return end
    ix.pending[id]=nil; ix.npend=ix.npend-1
    if ok~=false then
      local nm=quickName(id)
      if nm then ix.names[id]=nm; ix.timeouts=0; ix.dirty=true end
    end
  end
  function M.indexProgress()
    if ix.state=="scan" then return "Building item index "..math.floor(ix.pos*100/IDX_MAX).."% ..." end
    if ix.state=="names" or ix.state=="load" then return "Loading item names ..." end
    if ix.state=="unavailable" then return "Name search of unknown items is not available on this client." end
  end

  -- results popup under the item field
  local pop=CreateFrame("Frame",nil,UIParent,chooserTemplate)
  M.pop=pop
  pop:SetFrameStrata("FULLSCREEN_DIALOG"); pop:SetFrameLevel(20); pop:Hide(); pop:SetSize(265,8+POPROWS*MENU_ROW+18)
  pop:SetBackdrop({bgFile="Interface\\Buttons\\WHITE8X8",edgeFile="Interface\\Buttons\\WHITE8X8",edgeSize=1})
  pop:SetBackdropColor(.06,.06,.08,.97); pop:SetBackdropBorderColor(.75,.6,.2,.9) -- same as the Profiles dropdown
  local popInfo=pop:CreateFontString(nil,"ARTWORK","GameFontDisableSmall"); popInfo:SetJustifyH("LEFT"); popInfo:SetWidth(253)
  local popRows={}
  function M.pickResult(i)
    local it=M.results and M.results[i]; if not it then return end
    pop:Hide()
    idEdit:SetText(tostring(it.id))
    if it.inList then auraEdit:SetText(AURA_BY_ITEM[it.id] or ""); M.catName=inList(it.id) end
    idEdit:ClearFocus()
    M.checkItem()
  end
  for i=1,POPROWS do
    local b=menuRow(pop); b:SetPoint("TOPLEFT",pop,"TOPLEFT",4,-4-(i-1)*MENU_ROW); b:SetPoint("TOPRIGHT",pop,"TOPRIGHT",-4,-4-(i-1)*MENU_ROW)
    -- the full item ID sits in its own right-aligned column
    local bfs=b:GetFontString(); bfs:ClearAllPoints(); bfs:SetPoint("LEFT",b,"LEFT",28,0); bfs:SetPoint("RIGHT",b,"RIGHT",-66,0)
    b.idText=b:CreateFontString(nil,"ARTWORK","GameFontDisable"); b.idText:SetPoint("RIGHT",b,"RIGHT",-8,0); b.idText:SetWidth(54); b.idText:SetJustifyH("RIGHT")
    b:SetScript("OnClick",function() M.pickResult(i) end)
    b:Hide(); popRows[i]=b
  end

  -- everything that matches: your list, the items in your bags and the index
  function M.nameMatches(words)
    local res,seen={},{}
    local function add(id,name,inl)
      if seen[id] then return end
      local hay=searchNorm(name)
      for _,w in ipairs(words) do if not hay:find(w,1,true) then return end end
      seen[id]=true; res[#res+1]={ id=id, name=name, hay=hay, inList=inl }
    end
    for _,cat in ipairs(CATEGORIES) do for _,e in ipairs(cat.items) do add(e[1],e[2],true) end end
    for bag=0,NUM_BAG_SLOTS do
      for slot=1,bagSlots(bag) do
        local id=bagItemID(bag,slot)
        if id and not seen[id] and usableItem(id) then local nm=quickName(id); if nm then add(id,nm,false) end end
      end
    end
    for id,nm in pairs(ix.names) do add(id,nm,false) end
    local w1=words[1]
    table.sort(res,function(a,b)
      local pa,pb=a.hay:sub(1,#w1)==w1,b.hay:sub(1,#w1)==w1
      if pa~=pb then return pa end
      if #a.hay~=#b.hay then return #a.hay<#b.hay end
      return a.id<b.id
    end)
    return res
  end

  function M.runNameSearch()
    local words={}
    for w in (M.rawText or ""):gmatch("%S+") do local n=searchNorm(w); if n~="" then words[#words+1]=n end end
    if #words==0 then pop:Hide(); return end
    M.startIndex()
    local res=M.nameMatches(words)
    M.results=res
    local shown=math.min(#res,POPROWS)
    for i=1,POPROWS do
      local b,it=popRows[i],res[i]
      if it then
        b.tex:SetTexture(itemTexture(it.id))
        b:SetText(it.name); b.idText:SetText(tostring(it.id)); b:Show()
      else b:Hide() end
    end
    local prog=M.indexProgress()
    local info
    if #res==0 then info="No useable item found"..(prog and "  (still indexing)" or "")
    elseif #res>POPROWS then info="+ "..(#res-POPROWS).." more - type more letters"..(prog and ("  |  "..prog) or "")
    else info=prog or "" end
    popInfo:ClearAllPoints(); popInfo:SetPoint("TOPLEFT",pop,"TOPLEFT",8,-(8+shown*MENU_ROW)); popInfo:SetText(info)
    pop:SetHeight(8+shown*MENU_ROW+18)
    pop:SetScale(f:GetEffectiveScale()/UIParent:GetEffectiveScale())
    pop:ClearAllPoints(); pop:SetPoint("TOPLEFT",idEdit,"BOTTOMLEFT",-4,-1)
    pop:Show()
  end

  -- background indexing: starts with the first name search, stops itself when finished
  local idxFrame=CreateFrame("Frame")
  function M.startIndex()
    if ix.state~="idle" then return end
    if not instantFn() then ix.state="unavailable"; return end
    ix.state="scan"
    local acc=0
    idxFrame:SetScript("OnUpdate",function(_,dt)
      M.indexStep()
      acc=acc+(dt or 0)
      if acc>0.4 or ix.state=="done" then
        acc=0
        if ix.dirty and pop:IsShown() then ix.dirty=false; M.runNameSearch() end
        if ix.state=="done" then idxFrame:SetScript("OnUpdate",nil) end
      end
    end)
  end

  idEdit:SetScript("OnEnterPressed",function(self) if pop:IsShown() and M.results and M.results[1] then M.pickResult(1) end self:ClearFocus() end)
  idEdit:SetScript("OnEscapePressed",function(self) pop:Hide(); self:ClearFocus() end)
  f:HookScript("OnHide",function() pop:Hide() end)

  -- category menu: one column; "Elixirs" and "Food" open a sub menu with their sub categories
  local menu=CreateFrame("Frame",nil,UIParent,chooserTemplate)
  menu:SetFrameStrata("FULLSCREEN_DIALOG"); menu:SetFrameLevel(10); menu:Hide()
  menu:SetBackdrop({bgFile="Interface\\Buttons\\WHITE8X8",edgeFile="Interface\\Buttons\\WHITE8X8",edgeSize=1})
  menu:SetBackdropColor(.06,.06,.08,.97); menu:SetBackdropBorderColor(.75,.6,.2,.9) -- same as the Profiles dropdown
  local catcher=CreateFrame("Button",nil,UIParent); catcher:SetAllPoints(UIParent); catcher:SetFrameStrata("FULLSCREEN_DIALOG"); catcher:SetFrameLevel(5); catcher:Hide()
  local tree={} -- top level entries: { label, name } = a category, { label, subs } = a sub menu
  for _,col in ipairs(COLUMNS) do
    for _,spec in ipairs(col) do
      local cats=categoriesFor(spec)
      if spec.prefix then
        local subs={}
        for _,cat in ipairs(cats) do subs[#subs+1]={ name=cat.name, label=cat.name:sub(#spec.prefix+1) } end
        tree[#tree+1]={ label=spec.title, subs=subs }
      else
        for _,cat in ipairs(cats) do tree[#tree+1]={ label=spec.title, name=cat.name } end
      end
    end
  end
  -- menu order: these first, everything else (Scrolls, Other ...) after them in its usual order
  do
    local first={ ["Flasks"]=1, ["Potions"]=2, ["Elixirs"]=3, ["Food"]=4, ["Weapon Buffs"]=5, ["Runes"]=6 }
    for i,e in ipairs(tree) do e.order=i end
    table.sort(tree,function(a,b)
      local ra,rb=first[a.label] or 100,first[b.label] or 100
      if ra~=rb then return ra<rb end
      return a.order<b.order
    end)
  end
  M.tree=tree
  local function hideSubs() for _,e in ipairs(tree) do if e.frame then e.frame:Hide() end if e.row then e.row.hl:Hide() end end end
  local function closeMenu() hideSubs(); menu:Hide(); catcher:Hide() end
  catcher:SetScript("OnClick",closeMenu)
  f:HookScript("OnHide",closeMenu)
  local function choose(name) M.catName=name; closeMenu(); message:SetText(""); M.update() end
  local function openSub(e,row)
    hideSubs()
    if not e.frame then return end
    e.frame:SetScale(menu:GetScale()); e.frame:ClearAllPoints(); e.frame:SetPoint("TOPLEFT",row,"TOPRIGHT",4,4); e.frame:Show()
    if e.row then e.row.hl:Show() end -- keep the parent row lit while its sub menu is open
  end
  for i,e in ipairs(tree) do
    local b=menuRow(menu,true); b:SetPoint("TOPLEFT",menu,"TOPLEFT",4,-4-(i-1)*MENU_ROW); b:SetPoint("TOPRIGHT",menu,"TOPRIGHT",-4,-4-(i-1)*MENU_ROW)
    local fs=b:GetFontString(); fs:ClearAllPoints(); fs:SetPoint("LEFT",b,"LEFT",10,0); fs:SetPoint("RIGHT",b,"RIGHT",e.subs and -26 or -8,0)
    b:SetText(e.label); e.row=b
    if e.subs then
      local arrow=b:CreateTexture(nil,"OVERLAY"); arrow:SetSize(12,12); arrow:SetPoint("RIGHT",b,"RIGHT",-8,0)
      arrow:SetTexture("Interface\\ChatFrame\\ChatFrameExpandArrow"); arrow:SetVertexColor(.9,.8,.5)
      local sub=CreateFrame("Frame",nil,UIParent,chooserTemplate)
      sub:SetFrameStrata("FULLSCREEN_DIALOG"); sub:SetFrameLevel(12); sub:Hide()
      sub:SetBackdrop({bgFile="Interface\\Buttons\\WHITE8X8",edgeFile="Interface\\Buttons\\WHITE8X8",edgeSize=1})
      sub:SetBackdropColor(.06,.06,.08,.97); sub:SetBackdropBorderColor(.75,.6,.2,.9)
      sub:SetSize(8+170,8+#e.subs*MENU_ROW)
      for j,c in ipairs(e.subs) do
        local sb=menuRow(sub,true); sb:SetPoint("TOPLEFT",sub,"TOPLEFT",4,-4-(j-1)*MENU_ROW); sb:SetPoint("TOPRIGHT",sub,"TOPRIGHT",-4,-4-(j-1)*MENU_ROW)
        sb:SetText(c.label)
        sb:SetScript("OnClick",function() choose(c.name) end)
      end
      e.frame=sub
      b:HookScript("OnEnter",function() openSub(e,b) end)
      b:HookScript("OnLeave",function(self) if e.frame:IsShown() then self.hl:Show() end end)
      b:SetScript("OnClick",function() openSub(e,b) end)
    else
      b:HookScript("OnEnter",hideSubs)
      b:SetScript("OnClick",function() choose(e.name) end)
    end
  end
  menu:SetSize(255,8+#tree*MENU_ROW)
  catButton:SetScript("OnClick",function()
    M.pop:Hide()
    if menu:IsShown() then closeMenu(); return end
    menu:SetScale(f:GetEffectiveScale()/UIParent:GetEffectiveScale()); hideSubs()
    menu:ClearAllPoints(); menu:SetPoint("TOPLEFT",catButton,"BOTTOMLEFT",0,-2)
    menu:Show(); catcher:Show()
  end)

  -- search
  local function categoryOf(id) return inList(id) end
  function M.runSearch()
    local text=search:GetText() or ""
    local words={}
    for w in text:gmatch("%S+") do local n=searchNorm(w); if n~="" then words[#words+1]=n end end
    if text=="" and not search:HasFocus() then searchHint:Show() else searchHint:Hide() end
    local found,seen={},{}
    if #words>0 then
      for _,cat in ipairs(CATEGORIES) do
        for _,e in ipairs(cat.items) do
          if not seen[e[1]] then
            local hay=searchNorm(e[2])..tostring(e[1]); local ok=true
            for _,w in ipairs(words) do if not hay:find(w,1,true) then ok=false; break end end
            if ok then seen[e[1]]=true; found[#found+1]={id=e[1],name=e[2],cat=cat.name} end
          end
        end
      end
    end
    for i=1,ROWS do
      local r=rows[i]; local it=found[i]
      if it then
        r.tex:SetTexture(itemTexture(it.id))
        r:SetText(it.name); r.idText:SetText(tostring(it.id)); r.catText:SetText(catLabel(it.cat)); r:Show()
        r:SetScript("OnClick",function()
          idEdit:SetText(tostring(it.id)); auraEdit:SetText(AURA_BY_ITEM[it.id] or ""); M.catName=it.cat
          message:SetText("")
          M.listOpen=false; listPanel:Hide(); search:ClearFocus() -- picked: close the list
          M.checkItem()
        end)
      else r:Hide() end
    end
    local info=""
    if #words==0 then info=""
    elseif #found==0 then info="Nothing in your list matches. Enter an item ID below to add it."
    elseif #found>ROWS then info="... and "..(#found-ROWS).." more - type more letters to narrow it down." end
    local shown=math.min(#found,ROWS)
    resultInfo:SetText(info); resultInfo:ClearAllPoints()
    resultInfo:SetPoint("TOPLEFT",listPanel,"TOPLEFT",8,-(6+shown*MENU_ROW+(shown>0 and 2 or 0)))
    listPanel:SetHeight(8+shown*MENU_ROW+(info~="" and 16 or 0))
    listPanel:SetShown(#words>0 and M.listOpen~=false) -- stays closed after a click elsewhere, until you type again
  end
  search:SetScript("OnTextChanged",function() M.listOpen=true; M.runSearch() end)
  search:SetScript("OnEditFocusGained",function() searchHint:Hide(); M.listOpen=true; M.runSearch() end)
  search:SetScript("OnEditFocusLost",function() M.runSearch() end)

  -- A click anywhere outside a result list closes it (typing, or clicking back into the field, opens it again).
  -- Is the cursor inside this frame? (several ways, because not every client has every one)
  local function mouseOver(fr)
    if not (fr and fr:IsShown()) then return false end
    if fr.IsMouseOver then local ok,v=pcall(fr.IsMouseOver,fr); if ok then return v and true or false end end
    if MouseIsOver then local ok,v=pcall(MouseIsOver,fr); if ok then return v and true or false end end
    local l,b,w,h=fr:GetRect()
    if l and GetCursorPosition then
      local x,y=GetCursorPosition(); local sc=fr:GetEffectiveScale(); x,y=x/sc,y/sc
      return x>=l and x<=l+w and y>=b and y<=b+h
    end
    return true -- cannot tell: better to leave the list open than to swallow a click on a result
  end
  local function closeLists()
    if listPanel:IsShown() and not mouseOver(listPanel) and not mouseOver(search) then M.listOpen=false; listPanel:Hide() end
    if pop:IsShown() and not mouseOver(pop) and not mouseOver(idEdit) then pop:Hide() end
  end
  local clickWatcher=CreateFrame("Frame")
  if pcall(clickWatcher.RegisterEvent,clickWatcher,"GLOBAL_MOUSE_DOWN") then
    clickWatcher:SetScript("OnEvent",function() if f:IsShown() then closeLists() end end)
  end
  f:HookScript("OnMouseDown",closeLists) -- fallback: a click on empty window space
  idEdit:HookScript("OnEditFocusGained",function()
    local raw=M.rawText or ""
    if raw~="" and not raw:match("^%d+$") and not pop:IsShown() then M.runNameSearch() end
  end)

  -- buttons
  local function reset()
    idEdit:SetText(""); auraEdit:SetText(""); M.catName=nil; M.id=nil; M.name=nil
    message:SetText(""); M.checkItem()
  end
  addBtn:SetScript("OnClick",function()
    if not (M.id and M.name and M.catName) then return end
    local id,name,cat=M.id,M.name,M.catName
    local existed=inList(id)
    DB.userItems=DB.userItems or {}; DB.removedItems=DB.removedItems or {}
    DB.removedItems[id]=nil
    DB.userItems[id]={ name=name, cat=cat, aura=M.auraName }
    M.refreshAll()
    updateCheckmarks(); commitSelection() -- the tick is left as it was: new items start unticked, ticked ones stay ticked
    message:SetText((existed and "Updated " or "Added ")..name.." ("..catLabel(cat)..").")
    message:SetTextColor(.4,1,.4)
    M.update()
  end)
  removeBtn:SetScript("OnClick",function()
    local id=M.id
    if not (id and inList(id)) then return end
    local name=M.name or tostring(id)
    DB.userItems=DB.userItems or {}; DB.removedItems=DB.removedItems or {}
    DB.userItems[id]=nil
    if M.base and M.base.ids[id] then DB.removedItems[id]=true end
    workingSelection[id]=nil
    M.refreshAll()
    commitSelection()
    message:SetText("Removed "..name..". Enter its ID again to add it back.")
    message:SetTextColor(1,.82,0)
    M.update()
  end)

  f:SetScript("OnShow",function() search:SetText(""); reset(); M.runSearch() end)
  function tracker.openManage()
    if InCombatLockdown and InCombatLockdown() then print("Bossman Toppings: open Manage out of combat."); return end
    f:Show()
  end
end
tracker.buildManage()

local panel=CreateFrame("Frame","BossmanToppingsConfig",UIParent)
panel.name="Bossman Toppings"
panel:SetScript("OnShow",function()
  if lockUISync then lockUISync() end
  syncVisChecks()
  if panel.done then return end; panel.done=true
  local h=panel:CreateFontString(nil,"ARTWORK","GameFontNormalLarge"); h:SetPoint("TOPLEFT",16,-16); h:SetText("Bossman Toppings")
  local function slider(label,min,max,step,key,ypos)
    local s=CreateFrame("Slider","ESC_"..key,panel,"OptionsSliderTemplate"); s:SetPoint("TOPLEFT",20,ypos); s:SetWidth(260); s:SetMinMaxValues(min,max); s:SetValueStep(step); s:SetObeyStepOnDrag(true)
    _G[s:GetName().."Text"]:SetText(label); _G[s:GetName().."Low"]:SetText(min); _G[s:GetName().."High"]:SetText(max)
    s:SetValue(DB[key]); s:SetScript("OnValueChanged",function(_,v) DB[key]=v; if not (InCombatLockdown and InCombatLockdown()) then rebuild() end end)
  end
  slider("Scale",.5,2,.05,"scale",-55); slider("Icon size",24,72,2,"size",-110); slider("Spacing",0,20,1,"gap",-165); slider("Missing item opacity",.1,1,.05,"missingAlpha",-220)
  -- Right column sits RX pixels further right than before (more room next to the sliders).
  local RX=30
  -- Makes the yellow label of a tick box a bit bigger (+2 px).
  local function bigCheckText(cb)
    local t=_G[cb:GetName().."Text"]
    if not t then return end
    local f,sz,fl=t:GetFont()
    if f then t:SetFont(f,(sz or 12)+2,fl) end
  end
  local borderLabel=panel:CreateFontString(nil,"ARTWORK","GameFontNormal")
  borderLabel:SetPoint("TOPLEFT",310+RX,-45); borderLabel:SetText("Icon border style")
  local borderChoices={
    {"CDM (default)","cooldown"},
    {"Zoomed","cropped"},
    {"Classic","thin"},
  }
  local borderDD=CreateFrame("Frame","BossmanToppingsBorderStyleDropdown",panel,"UIDropDownMenuTemplate")
  borderDD:SetPoint("TOPLEFT",294+RX,-62) -- the dropdown template has ~16px of left padding: this puts its box flush under the label; UIDropDownMenu_SetWidth(borderDD,190)
  local function borderChoiceText()
    for _,choice in ipairs(borderChoices) do if choice[2]==(DB.borderStyle or "cooldown") then return choice[1] end end
    return "CDM (default)"
  end
  local previewIcon,previewBorder,previewShade,previewFrame,previewMask,previewOverlay
  local previewMasked=false
  local function updateBorderPreview()
    if not previewIcon or not previewBorder then return end
    local style=DB.borderStyle or "cooldown"
    if style=="dark" or style=="classic" then style="thin"; DB.borderStyle="thin" end
    if style=="soft" or style=="rounded" then style="shadow"; DB.borderStyle="shadow" end
    local px=1
    previewBorder:Hide(); previewBorder:SetBackdrop(nil)
    if style=="cropped" then previewIcon:SetTexCoord(.07,.93,.07,.93) else previewIcon:SetTexCoord(0,1,0,1) end
    if style=="cooldown" then
      if previewMask and not previewMasked then
        local ok=pcall(previewIcon.AddMaskTexture,previewIcon,previewMask); previewMasked=ok or false
      end
      if previewOverlay then previewOverlay:Show() end
    else
      if previewMask and previewMasked then pcall(previewIcon.RemoveMaskTexture,previewIcon,previewMask); previewMasked=false end
      if previewOverlay then previewOverlay:Hide() end
    end
    if previewShade then
      previewShade:SetShown(style=="shadow" and px>0)
      if style=="shadow" and px>0 then previewShade:SetColorTexture(0,0,0,math.min(.72,.35+px*.035)) end
    end
    if px>0 and (style=="thin" or style=="shadow") then
      previewBorder:SetBackdrop({edgeFile="Interface\\Buttons\\WHITE8X8",edgeSize=px})
      previewBorder:SetBackdropBorderColor(0,0,0,1)
      previewBorder:Show()
    end
  end
  UIDropDownMenu_Initialize(borderDD,function(_,level)
    for _,choice in ipairs(borderChoices) do
      local info=UIDropDownMenu_CreateInfo(); info.text=choice[1]; info.checked=(DB.borderStyle or "cooldown")==choice[2]
      info.func=function()
        DB.borderStyle=choice[2]; UIDropDownMenu_SetText(borderDD,choice[1]); updateBorderPreview()
        if not (InCombatLockdown and InCombatLockdown()) then refresh() end
      end
      UIDropDownMenu_AddButton(info,level)
    end
  end)
  UIDropDownMenu_SetText(borderDD,borderChoiceText())
  -- Live preview of the selected border style.
  local previewTitle=panel:CreateFontString(nil,"ARTWORK","GameFontNormal")
  previewTitle:SetPoint("TOPLEFT",panel,"TOPLEFT",368+RX,-119); previewTitle:SetText("Preview Icon")
  previewFrame=CreateFrame("Frame",nil,panel,BackdropTemplateMixin and "BackdropTemplate" or nil)
  previewFrame:SetSize(44,44); previewFrame:SetPoint("TOPLEFT",panel,"TOPLEFT",314+RX,-104)
  previewIcon=previewFrame:CreateTexture(nil,"ARTWORK"); previewIcon:SetAllPoints(previewFrame)
  previewIcon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
  previewMask=previewFrame:CreateMaskTexture(); previewMask:SetAtlas("UI-HUD-CoolDownManager-Mask"); previewMask:SetAllPoints(previewIcon)
  previewOverlay=previewFrame:CreateTexture(nil,"OVERLAY"); previewOverlay:SetAtlas("UI-HUD-CoolDownManager-IconOverlay")
  previewOverlay:SetPoint("CENTER",previewFrame,"CENTER",0,0); previewOverlay:SetSize(44*1.35,44*1.35); previewOverlay:Hide()
  previewShade=previewFrame:CreateTexture(nil,"ARTWORK"); previewShade:SetAllPoints(previewIcon); previewShade:SetColorTexture(0,0,0,.4); previewShade:Hide()
  previewBorder=CreateFrame("Frame",nil,previewFrame,BackdropTemplateMixin and "BackdropTemplate" or nil)
  previewBorder:SetFrameLevel(previewFrame:GetFrameLevel()+2); previewBorder:SetAllPoints(previewFrame)
  updateBorderPreview()
  local b=tracker.FlatButton(panel,nil); panel.changeButton=b; b:SetSize(200,28); b:SetPoint("TOPLEFT",panel,"TOPLEFT",385,-530); b:SetText("Select Consumables")
  b:SetScript("OnClick",function()
    if InCombatLockdown and InCombatLockdown() then openChooser(); return end -- prints the combat notice, keeps options open
    -- close the Blizzard options window, then open /bt select
    closeOptionsWindow()
    openChooser()
    -- second attempt a moment later in case the first close was ignored
    if C_Timer and C_Timer.After then C_Timer.After(0.1,closeOptionsWindow) end
  end)
  Profiles.sync(true)
  -- Text (left column, under the sliders): font style and sizes of the duration / stack numbers
  local th=panel:CreateFontString(nil,"ARTWORK","GameFontNormal"); th:SetPoint("TOPLEFT",20,-278); th:SetText("Text duration & stack numbers")
  -- Font picker: a button showing the current font; it opens a scrolling list in which every font is shown in its own look.
  local fbtn=tracker.FlatButton(panel,nil); fbtn:SetSize(250,24); fbtn:SetPoint("TOPLEFT",20,-300)
  local picker=CreateFrame("Frame","BossmanToppingsFontPicker",UIParent,chooserTemplate)
  picker:SetSize(270,320); picker:SetPoint("TOPLEFT",fbtn,"BOTTOMLEFT",0,-2)
  picker:SetFrameStrata("FULLSCREEN_DIALOG"); picker:SetClampedToScreen(true); picker:EnableMouse(true); picker:Hide()
  if picker.SetBackdrop then
    picker:SetBackdrop({bgFile="Interface\\Buttons\\WHITE8X8",edgeFile="Interface\\Buttons\\WHITE8X8",edgeSize=1})
    picker:SetBackdropColor(.05,.05,.05,.97); picker:SetBackdropBorderColor(.8,.65,.2,1)
  end
  local scroll=CreateFrame("ScrollFrame","BossmanToppingsFontScroll",picker,"UIPanelScrollFrameTemplate")
  scroll:SetPoint("TOPLEFT",6,-6); scroll:SetPoint("BOTTOMRIGHT",-26,6)
  local content=CreateFrame("Frame",nil,scroll); content:SetSize(236,10); scroll:SetScrollChild(content)
  scroll:EnableMouseWheel(true)
  scroll:SetScript("OnMouseWheel",function(self,delta)
    local cur,max=self:GetVerticalScroll(),self:GetVerticalScrollRange()
    self:SetVerticalScroll(math.max(0,math.min(max,cur-delta*44)))
  end)
  local rows={}
  local function showFontName() fbtn:SetText(DB.fontName or "Default") end
  local function pickFont(name) DB.fontName=name; applyTextStyle(); showFontName(); picker:Hide() end
  local function fillPicker()
    local list=tracker.fontChoices(true)
    for i,f in ipairs(list) do
      local r=rows[i]
      if not r then
        r=CreateFrame("Button",nil,content); r:SetSize(236,22)
        r.bg=r:CreateTexture(nil,"BACKGROUND"); r.bg:SetAllPoints(); r.bg:SetColorTexture(1,1,1,0)
        r.fs=r:CreateFontString(nil,"OVERLAY","GameFontNormal"); r.fs:SetPoint("LEFT",6,0)
        r:SetScript("OnEnter",function(self) self.bg:SetColorTexture(1,1,1,.12) end)
        r:SetScript("OnLeave",function(self) self.bg:SetColorTexture(1,1,1,0) end)
        r:SetScript("OnClick",function(self) pickFont(self.fontName) end)
        rows[i]=r
      end
      r:ClearAllPoints(); r:SetPoint("TOPLEFT",content,"TOPLEFT",0,-(i-1)*22)
      r.fontName=f[1]
      if r.fs:SetFont(f[2],14,"")==false then r.fs:SetFont(DEFAULT_FONT,14,"") end -- each name drawn in its own font
      r.fs:SetText(f[1])
      if (DB.fontName or "Default")==f[1] then r.fs:SetTextColor(1,.82,0,1) else r.fs:SetTextColor(1,1,1,1) end
      r:Show()
    end
    for i=#list+1,#rows do rows[i]:Hide() end
    content:SetHeight(math.max(10,#list*22))
  end
  fbtn:SetScript("OnClick",function()
    if picker:IsShown() then picker:Hide() else fillPicker(); scroll:SetVerticalScroll(0); picker:Show() end
  end)
  panel:HookScript("OnHide",function() picker:Hide() end)
  showFontName()
  local function textSlider(label,min,max,key,xpos,ypos)
    local s=CreateFrame("Slider","ESC_"..key,panel,"OptionsSliderTemplate"); s:SetPoint("TOPLEFT",xpos,ypos); s:SetWidth(260); s:SetMinMaxValues(min,max); s:SetValueStep(1); s:SetObeyStepOnDrag(true)
    local txt=_G[s:GetName().."Text"]
    local function showValue(v) txt:SetText(label..": "..math.floor((tonumber(v) or 0)+.5).." px") end -- current size next to the label
    _G[s:GetName().."Low"]:SetText(min); _G[s:GetName().."High"]:SetText(max)
    s:SetValue(DB[key]); showValue(DB[key])
    s:SetScript("OnValueChanged",function(_,v) DB[key]=v; showValue(v); applyTextStyle() end)
  end
  textSlider("Duration text size",8,32,"timeFontSize",20,-358)
  textSlider("Stack number size",8,32,"countFontSize",20,-413)
  local mc -- "Show minimap button" checkbox (created below, after the visibility options)
  lockUISync=function() if mc then mc:SetChecked(not DB.minimapHidden) end end
  local vis=panel:CreateFontString(nil,"ARTWORK","GameFontNormal"); vis:SetPoint("TOPLEFT",310+RX,-175); vis:SetText("Visibility")
  local function visCheck(name,label,key,ypos)
    local c=makeVisCheck(panel,name,label,key,nil); c:SetPoint("TOPLEFT",306+RX,ypos); bigCheckText(c)
  end
  visCheck("BossmanToppingsRaidOnlyCheck","Only show in raids","raidOnly",-195)
  visCheck("BossmanToppingsReadyCheckOnlyCheck","Only show during ready checks","readyCheckOnly",-223)
  mc=CreateFrame("CheckButton","BossmanToppingsMinimapCheck",panel,"UICheckButtonTemplate"); mc:SetPoint("TOPLEFT",306+RX,-279); mc:SetSize(24,24)
  local mcText=_G[mc:GetName().."Text"]
  mcText:SetText("Show minimap button"); mcText:ClearAllPoints(); mcText:SetPoint("LEFT",mc,"RIGHT",6,1); bigCheckText(mc)
  mc:SetScript("OnClick",function(self) if setMinimapHidden then setMinimapHidden(not self:GetChecked()) end end)
  lockUISync()

  -- Bottom section: thin gold dividing line, with the Select Consumables button centered below it.
  local divider=panel:CreateTexture(nil,"ARTWORK"); divider:SetColorTexture(.75,.6,.2,.55); divider:SetHeight(1)
  divider:SetPoint("TOPLEFT",panel,"TOPLEFT",16,-500); divider:SetPoint("TOPRIGHT",panel,"TOPRIGHT",-16,-500)
  local hideTitleCheck=makeVisCheck(panel,"BossmanToppingsHideTitleCheck","Hide Title","hideTitle",
    'Hides the "Bossman Toppings" text above the icons.')
  hideTitleCheck:SetPoint("TOPLEFT",306+RX,-307); bigCheckText(hideTitleCheck)
  local combatCheck=makeVisCheck(panel,"BossmanToppingsCombatResourcesCheck","Show Combat Resources","combatResources",
    "Shows Potion/Rune Bar during combat")
  combatCheck:SetPoint("TOPLEFT",306+RX,-251); bigCheckText(combatCheck)
  panel.changeButton:ClearAllPoints(); panel.changeButton:SetPoint("TOP",panel,"TOP",0,-530) -- bottom of the panel, horizontally centered
  combatCheck:HookScript("OnClick",function() tracker.applyCombatMode(); refresh() end)
  syncVisChecks()
end)
local settingsCategory=nil
if Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory then
  settingsCategory=Settings.RegisterCanvasLayoutCategory(panel,panel.name)
  Settings.RegisterAddOnCategory(settingsCategory)
elseif InterfaceOptions_AddCategory then
  InterfaceOptions_AddCategory(panel)
end
local function openOptions()
  if settingsCategory and Settings and Settings.OpenToCategory then
    Settings.OpenToCategory(settingsCategory:GetID())
  elseif InterfaceOptionsFrame_OpenToCategory then
    InterfaceOptionsFrame_OpenToCategory(panel); InterfaceOptionsFrame_OpenToCategory(panel)
  else
    openChooser()
  end
end
tracker.openOptions=openOptions -- used by the cogwheel button in the chooser window

-- Show / hide the tracker display (/bt show, /bt hide, minimap menu).
local function setDisplayHidden(v)
  DB.hidden=v and true or false
  refresh()
  print("Bossman Toppings: tracker "..(DB.hidden and "hidden. Type /bt show (or use the minimap button menu) to show it again." or "shown."))
end

-- Minimap button: left click = selection window, right click = menu, drag = move around the minimap.
local MINIMAP_SHAPES = {
  ["ROUND"]={true,true,true,true}, ["SQUARE"]={false,false,false,false},
  ["CORNER-TOPLEFT"]={false,false,false,true}, ["CORNER-TOPRIGHT"]={false,false,true,false},
  ["CORNER-BOTTOMLEFT"]={false,true,false,false}, ["CORNER-BOTTOMRIGHT"]={true,false,false,false},
  ["SIDE-LEFT"]={false,true,false,true}, ["SIDE-RIGHT"]={true,false,true,false},
  ["SIDE-TOP"]={false,false,true,true}, ["SIDE-BOTTOM"]={true,true,false,false},
  ["TRICORNER-TOPLEFT"]={false,true,true,true}, ["TRICORNER-TOPRIGHT"]={true,false,true,true},
  ["TRICORNER-BOTTOMLEFT"]={true,true,false,true}, ["TRICORNER-BOTTOMRIGHT"]={true,true,true,false},
}
local atan2=math.atan2 or function(y,x) return math.atan(y,x) end
local minimapButton=CreateFrame("Button","BossmanToppingsMinimapButton",Minimap)
minimapButton:SetSize(31,31); minimapButton:SetFrameStrata("MEDIUM"); minimapButton:SetFrameLevel(8)
minimapButton:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
minimapButton:RegisterForClicks("LeftButtonUp","RightButtonUp"); minimapButton:RegisterForDrag("LeftButton")
minimapButton:SetMovable(true)
local mmBackground=minimapButton:CreateTexture(nil,"BACKGROUND"); mmBackground:SetSize(22,22); mmBackground:SetPoint("TOPLEFT",5,-5)
mmBackground:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
local mmIcon=minimapButton:CreateTexture(nil,"ARTWORK"); mmIcon:SetSize(22,22); mmIcon:SetPoint("TOPLEFT",5,-5); mmIcon:SetTexture(ICON_PATH)
local mmBorder=minimapButton:CreateTexture(nil,"OVERLAY"); mmBorder:SetSize(53,53); mmBorder:SetPoint("TOPLEFT")
mmBorder:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")

local function updateMinimapPosition()
  local angle=math.rad(DB.minimapAngle or 215)
  local x,y=math.cos(angle),math.sin(angle)
  local q=1; if x<0 then q=q+1 end; if y>0 then q=q+2 end
  local shape=(GetMinimapShape and GetMinimapShape()) or "ROUND"
  local quad=MINIMAP_SHAPES[shape] or MINIMAP_SHAPES["ROUND"]
  local w,h=(Minimap:GetWidth()/2)+5,(Minimap:GetHeight()/2)+5
  if quad[q] then x,y=x*w,y*h
  else
    local dw,dh=math.sqrt(2*w*w)-10,math.sqrt(2*h*h)-10
    x=math.max(-w,math.min(x*dw,w)); y=math.max(-h,math.min(y*dh,h))
  end
  minimapButton:ClearAllPoints(); minimapButton:SetPoint("CENTER",Minimap,"CENTER",x,y)
end
local function minimapSync()
  if DB.minimapHidden then minimapButton:Hide() else minimapButton:Show(); updateMinimapPosition() end
  if lockUISync then lockUISync() end
end
setMinimapHidden=function(v)
  DB.minimapHidden=v and true or false
  minimapSync()
  if DB.minimapHidden then print("Bossman Toppings: minimap button hidden. Type /bt minimap (or tick \"Show minimap button\" in the options) to bring it back.") end
end

minimapButton:SetScript("OnDragStart",function(self)
  GameTooltip:Hide()
  self:SetScript("OnUpdate",function()
    local mx,my=Minimap:GetCenter()
    local px,py=GetCursorPosition()
    local scale=Minimap:GetEffectiveScale()
    DB.minimapAngle=math.deg(atan2(py/scale-my,px/scale-mx))%360
    updateMinimapPosition()
  end)
end)
minimapButton:SetScript("OnDragStop",function(self) self:SetScript("OnUpdate",nil) end)

-- Right-click dropdown: Show / Hide, Select Consumables, Options, Hide Minimap Button.
local minimapMenu
local function menuEntries()
  local list={
    { text="Select Consumables", func=function() openChooser() end },
    { text="Options", func=function() openOptions() end },
  }
  -- one "Load Profile" entry with a submenu, instead of one line per profile
  local subs={}
  for _,n in ipairs(Profiles.names()) do
    table.insert(subs,{ text=n, func=function() Profiles.load(n) end, checked=(tracker.getActive()==n) })
  end
  if #subs>0 then table.insert(list,{ text="Load Profile", submenu=subs }) end
  table.insert(list,{ text=DB.hidden and "Show Tracker" or "Hide Tracker", func=function() setDisplayHidden(not DB.hidden) end })
  table.insert(list,{ text="Hide Minimap Button", func=function() setMinimapHidden(true) end })
  return list
end
local function showMinimapMenu(anchor)
  if UIDropDownMenu_Initialize and ToggleDropDownMenu then
    if not minimapMenu then minimapMenu=CreateFrame("Frame","BossmanToppingsMinimapMenu",UIParent,"UIDropDownMenuTemplate") end
    UIDropDownMenu_Initialize(minimapMenu,function(_,level)
      level=level or 1
      if level==2 then -- submenu of "Load Profile"
        if UIDROPDOWNMENU_MENU_VALUE=="BT_LOAD_PROFILE" then
          for _,e in ipairs(menuEntries()) do
            if e.submenu then
              for _,sub in ipairs(e.submenu) do
                local si=UIDropDownMenu_CreateInfo(); si.text=sub.text; si.func=sub.func; si.checked=sub.checked
                si.keepShownOnClick=false
                UIDropDownMenu_AddButton(si,2)
              end
            end
          end
        end
        return
      end
      local info=UIDropDownMenu_CreateInfo(); info.isTitle=true; info.notCheckable=true; info.text="Bossman Toppings"
      UIDropDownMenu_AddButton(info,level)
      for _,e in ipairs(menuEntries()) do
        info=UIDropDownMenu_CreateInfo(); info.text=e.text
        if e.submenu then
          info.notCheckable=true; info.hasArrow=true; info.value="BT_LOAD_PROFILE"
        else info.notCheckable=true; info.func=e.func end
        UIDropDownMenu_AddButton(info,level)
      end
    end,"MENU")
    ToggleDropDownMenu(1,nil,minimapMenu,"cursor",0,0)
  elseif MenuUtil and MenuUtil.CreateContextMenu then
    MenuUtil.CreateContextMenu(anchor,function(_,root)
      root:CreateTitle("Bossman Toppings")
      for _,e in ipairs(menuEntries()) do
        if e.submenu then
          local sub=root:CreateButton(e.text)
          for _,se in ipairs(e.submenu) do
            if sub.CreateRadio then
              local fn,name=se.func,se.text
              sub:CreateRadio(name,function() return tracker.getActive()==name end,function() fn() end)
            else sub:CreateButton(se.text,se.func) end
          end
        else root:CreateButton(e.text,e.func) end
      end
    end)
  else
    setDisplayHidden(not DB.hidden) -- no menu API available: right click just toggles the display
  end
end
minimapButton:SetScript("OnClick",function(self,btn)
  if btn=="RightButton" then showMinimapMenu(self) else openChooser() end
end)
minimapButton:SetScript("OnEnter",function(self)
  GameTooltip:SetOwner(self,"ANCHOR_LEFT")
  GameTooltip:SetText("Bossman Toppings")
  GameTooltip:AddLine("Left click: select consumables",1,1,1)
  GameTooltip:AddLine("Right click: menu",1,1,1)
  GameTooltip:AddLine("Drag: move this button",.7,.7,.7)
  GameTooltip:Show()
end)
minimapButton:SetScript("OnLeave",function() GameTooltip:Hide() end)

tracker:RegisterEvent("SPELL_UPDATE_COOLDOWN"); tracker:RegisterEvent("BAG_UPDATE_COOLDOWN")
tracker:RegisterEvent("ADDON_LOADED"); tracker:RegisterEvent("PLAYER_LOGIN"); tracker:RegisterEvent("PLAYER_ENTERING_WORLD"); tracker:RegisterEvent("PLAYER_REGEN_DISABLED"); tracker:RegisterEvent("PLAYER_REGEN_ENABLED"); tracker:RegisterEvent("UNIT_AURA"); tracker:RegisterEvent("BAG_UPDATE"); tracker:RegisterEvent("ZONE_CHANGED_NEW_AREA"); tracker:RegisterEvent("ZONE_CHANGED"); tracker:RegisterEvent("ZONE_CHANGED_INDOORS"); tracker:RegisterEvent("READY_CHECK"); tracker:RegisterEvent("READY_CHECK_FINISHED")
tracker:SetScript("OnEvent",function(_,event,unit,arg2)
  if event=="ADDON_LOADED" then
    if unit=="BossmanToppings" then initDB(); minimapSync() end
    return
  end
  if not dbReady then initDB() end
  if event=="SPELL_UPDATE_COOLDOWN" or event=="BAG_UPDATE_COOLDOWN" then
    pcall(updateCooldowns) -- also in combat: potion / rune cooldowns must show while fighting
    return
  end
  -- Ready check state is tracked even in combat; READY_CHECK passes (initiator, timeout seconds).
  local now=GetTime and GetTime() or 0
  if event=="READY_CHECK" then
    local t=tonumber(arg2); if not t or t<5 or t>300 then t=35 end
    readyCheckEnd=now+t+2
  elseif event=="READY_CHECK_FINISHED" then readyCheckEnd=0 end -- ready check over: the tracker vanishes again
  if event=="PLAYER_REGEN_DISABLED" and DB.combatResources then pcall(header.Hide,header); pcall(dragHeader.Hide,dragHeader) end -- no title over the hidden line 1
  if tracker.auraLocked() then
    -- locked by secret auras but not (yet) by combat: look again a moment later so the display does not go stale
    if not (InCombatLockdown and InCombatLockdown()) and C_Timer and C_Timer.After and not tracker.retryQueued then
      tracker.retryQueued=true
      C_Timer.After(1,function() tracker.retryQueued=false; if not tracker.auraLocked() then refresh() end end)
    end
    return
  end
  if tracker.combatModePending then tracker.applyCombatMode() end
  if event=="UNIT_AURA" and unit~="player" then return end
  if event=="PLAYER_LOGIN" then
    tracker.applyChar()
    rebuild()
    if not DB.configured then openChooser() end
  elseif event=="PLAYER_ENTERING_WORLD" then rebuild()
  elseif rebuildPending then rebuildPending=false; rebuild()
  else refresh() end
end)
-- Blocked actions: if the game blocks something this addon tried to do (the "Interface action failed
-- because of an addon" message), say exactly what it was.
do -- (scoped: the main chunk is close to the 200 local variable limit)
local blockWatch=CreateFrame("Frame")
blockWatch:RegisterEvent("ADDON_ACTION_BLOCKED"); blockWatch:RegisterEvent("ADDON_ACTION_FORBIDDEN")
local myName=select(1,...)
blockWatch:SetScript("OnEvent",function(_,event,addonName,funcName)
  local n=tostring(addonName or ""):lower()
  if n==tostring(myName or ""):lower() or n:find("bossman") or n:find("toppings") then
    local line=(event=="ADDON_ACTION_FORBIDDEN" and "FORBIDDEN: " or "BLOCKED: ")..tostring(funcName)
    print("Bossman Toppings - "..line)
  end
end)
end
local elapsed=0
tracker:SetScript("OnUpdate",function(_,dt)
  if InCombatLockdown and InCombatLockdown() then return end
  updateTrackerFade()
  elapsed=elapsed+dt; if elapsed>=1 then elapsed=0; refresh() end
end)

-- Auction house: "Search Toppings" button under the auction house window.
-- Works with the newer Buy/Sell/Auctions window (AuctionHouseFrame) and with the old
-- single-page window (AuctionFrame). It searches for all tracked (selected) consumables at
-- once; names are joined with a separator in the search box. If your selection is too long
-- for one search (AH_MAX_LEN characters) it is split into batches and each click searches
-- the next batch. Searches are limited to the Consumable item class, so recipes are not listed.
local AH_SEPARATOR = "|"
-- The auction house only handles about 63 characters per search. With the short search terms
-- below that fits most selections in ONE search; only if it does not, the selection is split
-- into batches of at most this many characters (the button then shows 1/2 etc.).
local AH_MAX_LEN = 63
local ahButton, ahNext = nil, 1

local function ahWindow()
  if AuctionHouseFrame and AuctionHouseFrame.SearchBar then return AuctionHouseFrame,"new" end
  if AuctionFrame then return AuctionFrame,"old" end
  return nil
end

-- Short search terms: a leading "Flask of" / "Elixir of (the)" is cut away, "of"/"the" are dropped
-- and every remaining word is shortened to its first 3 letters.
--   Flask of Nature Power -> nat pow     Flask of Supreme Power -> sup pow
--   Baked Salmon -> bak sal              Flask of the Titans -> tita (see AH_LONG_WORDS)
local AH_PREFIXES = { "flask of the ", "flask of ", "elixir of the ", "elixir of " }
local AH_SKIP_WORDS = { of=true, the=true }
-- words that need more than 3 letters to stay unambiguous: word = number of letters
local AH_LONG_WORDS = { titans=4 }
-- Soulbound items: never searched (they cannot be bought in the auction house).
local AH_SKIP_ITEMS = {
  [13603]=true, -- Major Spellstone (warlock-made)
  [13701]=true, -- Major Firestone (warlock-made)
  [8007]=true,  -- Mana Citrine
  [12662]=true, -- Demonic Rune
  [9421]=true,  -- Major Healthstone
  [8008]=true,  -- Mana Ruby
}
-- fixed search term for single items (item ID = term), used instead of the automatic shortening
local AH_TERM_OVERRIDE = {
  [6373]="fir pow",  -- Elixir of Fire Power ("fir" alone finds far too many items)
  [12217]="dra chil", -- Dragonbreath Chili (one word in the item list, so it needs its own term)
  [13452]="mong",     -- Elixir of the Mongoose ("mon" also finds Salmon, Lemon, ...)
}
local function ahShortName(name)
  local lower=name:lower()
  lower=lower:gsub("\226\128\153",""):gsub("'","")
  for _,pre in ipairs(AH_PREFIXES) do
    if lower:sub(1,#pre)==pre then lower=lower:sub(#pre+1); break end
  end
  local words={}
  for w in lower:gmatch("%w+") do
    if not AH_SKIP_WORDS[w] and #w>1 then words[#words+1]=w:sub(1,AH_LONG_WORDS[w] or 3) end
  end
  if #words==0 then return lower end
  return table.concat(words," ")
end

local function ahBatches()
  buildSelectedItems()
  local batches,seen={},{}
  local cur
  for _,row in ipairs(ITEMS) do
    if not AH_SKIP_ITEMS[row.item] then
    local full=(GetItemInfo and GetItemInfo(row.item)) or row.name
    local term=AH_TERM_OVERRIDE[row.item] or (full and ahShortName(full))
    if term and term~="" and not seen[term] then
      seen[term]=true
      if cur and (#cur+#AH_SEPARATOR+#term)<=AH_MAX_LEN then
        cur=cur..AH_SEPARATOR..term; batches[#batches]=cur
      else
        cur=term; batches[#batches+1]=cur
      end
    end
    end
  end
  return batches
end

local function ahUpdateLabel()
  if not ahButton then return end
  local n=#ahBatches()
  if n>1 then ahButton:SetText("Search Toppings "..ahNext.."/"..n) else ahButton:SetText("Search Toppings") end
end

-- Every search started by our button is done in the "Consumables" category: the browse query's
-- item class filter is set to Consumable (recipes, trade goods etc. are other classes, so they
-- drop out). The left category list is not highlighted, but the results are filtered.
local ahForce, ahForceHit, ahWrapped, ahForceText = nil, false, false, nil
local ahQueries, ahCategoryByUs = 0, false
local ahFilterActive, ahMineUntil, ahResultsWrapped, ahRemoved = false, 0, false, 0
local function ahInstallFilter()
  if ahWrapped or not (C_AuctionHouse and C_AuctionHouse.SendBrowseQuery) then return end
  local orig=C_AuctionHouse.SendBrowseQuery
  local ok=pcall(function()
    C_AuctionHouse.SendBrowseQuery=function(query,...)
      ahQueries=ahQueries+1
      ahFilterActive=(GetTime()<=ahMineUntil) -- only searches started by our button are filtered
      if ahForce and GetTime()<=ahForce and type(query)=="table" then
        query.itemClassFilters={ { classID=(Enum and Enum.ItemClass and Enum.ItemClass.Consumable) or 0 } }
        if ahForceText then query.searchString=ahForceText end
        ahForceHit=true; ahForce=nil
      end
      return orig(query,...)
    end
  end)
  if ok then ahWrapped=true end
end

-- Finds the "Consumables" category button in the category list on the left of the window.
local function ahTextOf(f)
  if f.GetText then local t=f:GetText(); if type(t)=="string" and t~="" then return t end end
  for _,k in ipairs({"Text","NormalText","text","Label","Name"}) do
    local fs=f[k]
    if type(fs)=="table" and fs.GetText then local t=fs:GetText(); if type(t)=="string" and t~="" then return t end end
  end
  if f.GetRegions then
    for _,r in ipairs({f:GetRegions()}) do
      if r.GetObjectType and r:GetObjectType()=="FontString" then
        local t=r:GetText(); if type(t)=="string" and t~="" then return t end
      end
    end
  end
end
local function ahFindButton(frame,names,depth)
  if depth>8 or not frame.GetChildren then return nil end
  for _,child in ipairs({frame:GetChildren()}) do
    local t=ahTextOf(child)
    local ot=child.GetObjectType and child:GetObjectType()
    if t and names[t:lower()] and child.Click and (ot=="Button" or ot=="CheckButton") and child:IsVisible() then return child end
    local found=ahFindButton(child,names,depth+1)
    if found then return found end
  end
  return nil
end
local function ahConsumablesButton()
  local names={ consumables=true, consumable=true }
  if AUCTION_CATEGORY_CONSUMABLES then names[AUCTION_CATEGORY_CONSUMABLES:lower()]=true end
  if GetItemClassInfo then local n=GetItemClassInfo(0); if n then names[n:lower()]=true end end
  local list=AuctionHouseFrame and AuctionHouseFrame.CategoriesList
  return (list and ahFindButton(list,names,0)) or (AuctionHouseFrame and ahFindButton(AuctionHouseFrame,names,0)) or nil
end
-- true / false when the button's selected state can be read, nil when unknown
local function ahIsSelected(btn)
  for _,k in ipairs({"SelectedTexture","selectedTexture","Selected","SelectedHighlight"}) do
    local t=btn[k]
    if type(t)=="table" and t.IsShown then return t:IsShown() and true or false end
  end
  if btn.isSelected~=nil then return btn.isSelected and true or false end
  if btn.selected~=nil and type(btn.selected)~="table" then return btn.selected and true or false end
  local list=AuctionHouseFrame and AuctionHouseFrame.CategoriesList
  if list and type(list.selectedCategoryIndex)=="number" and type(btn.categoryIndex)=="number" and not btn.subCategoryIndex then
    return list.selectedCategoryIndex==btn.categoryIndex
  end
  return nil
end

-- Blacklist: results whose item name contains one of these texts (lowercase) are hidden from the
-- results of searches started by the button. Add more texts here if you want.
local AH_BLACKLIST = { "craftsman's writ", "craftsmans writ" }
local function ahBlacklisted(r)
  local key=type(r)=="table" and r.itemKey
  if not key then return false end
  local name
  if C_AuctionHouse and C_AuctionHouse.GetItemKeyInfo then
    local ok,info=pcall(C_AuctionHouse.GetItemKeyInfo,key)
    if ok and type(info)=="table" then name=info.itemName end
  end
  if not name and key.itemID and GetItemInfo then name=GetItemInfo(key.itemID) end
  if not name then return false end
  name=name:lower():gsub("\226\128\153","'")
  for _,bad in ipairs(AH_BLACKLIST) do if name:find(bad,1,true) then return true end end
  return false
end
local function ahInstallResultFilter()
  if ahResultsWrapped or not (C_AuctionHouse and C_AuctionHouse.GetBrowseResults) then return end
  local orig=C_AuctionHouse.GetBrowseResults
  local ok=pcall(function()
    C_AuctionHouse.GetBrowseResults=function(...)
      local results=orig(...)
      if not ahFilterActive or type(results)~="table" then return results end
      local out,removed={},0
      for _,r in ipairs(results) do
        if ahBlacklisted(r) then removed=removed+1 else out[#out+1]=r end
      end
      ahRemoved=removed
      return out
    end
  end)
  if ok then ahResultsWrapped=true end
end

-- Puts the text into the search box, selects the Consumables category on the left and
-- presses Search. Returns true on success.
local function ahRunSearch(text)
  local win,kind=ahWindow()
  if kind=="new" then
    local bar=AuctionHouseFrame.SearchBar
    local box=bar.SearchBox
    if not box then return false end
    -- show the Buy tab if another tab is open
    if not bar:IsVisible() and AuctionHouseFrameTab1 then AuctionHouseFrameTab1:Click() end
    ahInstallFilter(); ahInstallResultFilter()
    ahMineUntil=GetTime()+4; ahFilterActive=true
    if box.SetMaxLetters then box:SetMaxLetters(math.max(AH_MAX_LEN,#text)) end
    box:SetText(text)
    local function clickSearch()
      if bar.SearchButton then bar.SearchButton:Click() elseif bar.StartSearch then bar:StartSearch() end
    end
    local btn=ahConsumablesButton()
    if not btn then
      -- category button not found: still limit the query itself to the Consumable item class
      print("Bossman Toppings: could not find the Consumables category button, searching the Consumable item class instead.")
      ahForce=GetTime()+2; ahForceHit=false; ahForceText=text
      clickSearch(); return true
    end
    local selected=ahIsSelected(btn)
    if selected==nil then selected=ahCategoryByUs end
    if selected then clickSearch(); return true end
    -- select the category like a click would; the click may start a search by itself
    local before=ahQueries
    btn:Click(); ahCategoryByUs=true
    if C_Timer and C_Timer.After then
      C_Timer.After(0.6,function()
        local textOK=(box:GetText()==text)
        if ahQueries>before and textOK then return end -- the category click already searched with our text
        if not textOK then box:SetText(text) end
        clickSearch()
      end)
    else
      clickSearch()
    end
    return true
  elseif kind=="old" then
    if not (BrowseName and (BrowseSearchButton or AuctionFrameBrowse_Search)) then return false end
    if AuctionFrameBrowse and not AuctionFrameBrowse:IsShown() and AuctionFrameTab1 then AuctionFrameTab1:Click() end
    if BrowseName.SetMaxLetters then BrowseName:SetMaxLetters(math.max(AH_MAX_LEN,#text)) end
    BrowseName:SetText(text)
    if BrowseSearchButton then BrowseSearchButton:Click() else AuctionFrameBrowse_Search() end
    return true
  end
  return false
end

local function ahSearch()
  local batches=ahBatches()
  if #batches==0 then print("Bossman Toppings: nothing to search for (soulbound items are skipped). Type /bt select to choose consumables."); return end
  if CanSendAuctionQuery and not CanSendAuctionQuery() then
    print("Bossman Toppings: the auction house is still busy, try again in a moment."); return
  end
  if ahNext>#batches then ahNext=1 end
  if not ahRunSearch(batches[ahNext]) then
    print("Bossman Toppings: could not find the auction house search box."); return
  end
  if #batches>1 then print("Bossman Toppings: searching batch "..ahNext.." of "..#batches.." - click again for the next one.") end
  ahNext=ahNext+1; if ahNext>#batches then ahNext=1 end
  ahUpdateLabel()
end

local function ensureAHButton()
  if ahButton then return end
  local win,kind=ahWindow()
  if not win then return end
  ahButton=tracker.FlatButton(win,"BossmanToppingsAHButton")
  ahButton:SetSize(180,30)
  -- centered under the window, lowered a bit so other addons' bars don't cover it
  -- (the Buy/Sell/Auctions tabs sit on the left)
  ahButton:SetPoint("TOP",win,"BOTTOM",0,-30)
  ahButton:SetText("Search Toppings")
  -- small icon on the left edge of the button, half overlapping it (Icon.tga in the addon folder)
  local icon=ahButton:CreateTexture(nil,"OVERLAY")
  icon:SetTexture(ICON_PATH)
  icon:SetSize(32,32)
  icon:SetPoint("CENTER",ahButton,"LEFT",0,0) -- centered on the button's left edge: right half over the button
  ahButton:SetScript("OnClick",ahSearch)
  ahButton:SetScript("OnShow",function() ahNext=1; ahUpdateLabel() end)
  ahButton:SetScript("OnEnter",function(self)
    GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
    GameTooltip:SetText("Search Toppings")
    GameTooltip:AddLine("Searches the Consumables category for the consumables you track.",1,1,1,true)
    GameTooltip:Show()
  end)
  ahButton:SetScript("OnLeave",function() GameTooltip:Hide() end)
  ahUpdateLabel()
end

local ahEvents=CreateFrame("Frame")
ahEvents:RegisterEvent("AUCTION_HOUSE_SHOW")
ahEvents:RegisterEvent("AUCTION_HOUSE_CLOSED")
ahEvents:RegisterEvent("ADDON_LOADED")
ahEvents:SetScript("OnEvent",function(_,event,arg1)
  if event=="AUCTION_HOUSE_SHOW" or event=="AUCTION_HOUSE_CLOSED" then
    ahCategoryByUs=false; ahFilterActive=false
    tracker.auctionOpen=(event=="AUCTION_HOUSE_SHOW")
    refresh()
  end
  if event=="ADDON_LOADED" and not (type(arg1)=="string" and arg1:find("^Blizzard_Auction")) then return end
  ensureAHButton()
end)
ensureAHButton() -- in case the auction UI is already loaded

SLASH_BOSSMANTOPPINGS1="/bt"
SLASH_BOSSMANTOPPINGS2="/bosstoppings"
SlashCmdList.BOSSMANTOPPINGS=function(msg)
  msg=(msg or ""):lower():match("^%s*(.-)%s*$")
  if msg=="options" then openOptions()
  elseif msg=="select" then openChooser()
  elseif msg=="show" then setDisplayHidden(false)
  elseif msg=="hide" then setDisplayHidden(true)
  elseif msg=="minimap" then setMinimapHidden(not DB.minimapHidden)
  elseif msg=="debug" then
    print("Bossman Toppings: configured="..tostring(DB.configured)..", buttons="..#buttons)
    for i,b in ipairs(buttons) do print(i, (tostring(b:GetAttribute("macrotext1")):gsub("\n"," | "))) end
    do -- weapon enchant info, as the addon sees it
      local hm,ms,ho,os_=rawWeaponEnchants()
      print("weapon enchant api:",tostring(hm),ms,tostring(ho),os_)
      for _,l in ipairs(cachedLines(16)) do print("main hand tooltip line:",l.text,tostring(l.seconds),tostring(l.class)) end
    end
    scanAuras(function(name,duration,expiration,spellID) if name and tostring(name):lower():find("oil") then print("aura:",name,spellID) end end)
    for i,b in ipairs(buttons) do
      local row=b.row
      if row and row.line2 then
        local ok,a,d,e=pcall(itemCooldown,row.item)
        print("cd",row.name,row.item,"item/spell cooldown:",ok and tostring(isSecret(a) and "secret" or a) or "error",ok and tostring(isSecret(d) and "secret" or d) or "",ok and tostring(isSecret(e) and "secret" or e) or "")
      end
    end
  else print("Bossman Toppings: /bt show | /bt hide | /bt options | /bt select | /bt minimap") end
end

SLASH_ESC1="/esc"
SlashCmdList.ESC=function(msg) SlashCmdList.BOSSMANTOPPINGS(msg) end
