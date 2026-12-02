local g={}
g.rs=game:GetService("ReplicatedStorage")
g.ps=game:GetService("Players")
g.hs=game:GetService("HttpService")
g.run=game:GetService("RunService")
g.inp=game:GetService("UserInputService")
g.lp=g.ps.LocalPlayer
g.ri=g.rs:WaitForChild("RoundInfo")
g.tw=g.rs:WaitForChild("Teawork")
g.ds=require(g.tw.Client.Services.DataSync)
g.pc=require(g.tw.Client.Services.PlayerController)
g.tc=require(g.tw.Client.Services.Game.TowerController)
g.ec=require(g.tw.Client.Services.Game.EnemyController)
g.hc=require(g.tw.Client.Services.Game.HoverController)
g.ts=require(g.tw.Shared.Services.TowerSharedService)
g.td=require(g.tw.Shared.Services.ItemDatabase.Towers)
g.it=require(g.tw.Shared.Services.ItemDatabase.InventoryItems)
g.sc=require(g.tw.Shared.Modules.SharedConfig)
g.tm=require(g.tw.Shared.Modules.TimescaleUpdater)
g.bn=require(g.tw.Shared.Services.ByteNetworking)
local c={r="retro defense",lb=262144,ma=3000,pt=2.5,rpt=.75,ett=2.5,etl=6,ept=.035,epp=8,emr=.75,mes=50,arl=20,ard=.75,wli=8,rfg=3,ate=.08,afr=.12,rows=8,asi=.25,aar=1.25,apt=10,rvd=.75,rpd=.12,ver=14}
c.m=c.r.."/macros";c.l=c.r.."/logs.txt"
local s={un=false,cn={},nd={},hk={},lg={},lf=false,rc=0,rrc=-1,rp=0,rrp=-1,hc=0,mg=0,aq=false,ag=-1,af=0,ar=0,me=0,pw=0}
local u={}
local t={}
local f={}
local env = _G
if type(getgenv) == "function" then
	env = getgenv()
end
if type(env.MoonBetaCleanup) == "function" then
	pcall(env.MoonBetaCleanup)
end
t.a={
	chanceCardMode = "Random",
	bodySwapMode = "Best DPS (any)",
	nextScan = 0,
	lastTriggerByUID = {},
	lastJollyOpenAt = 0,
	bodySwapDebugWarned = false,
}
t.b={
	chancePrompts = {},
	mimicPrompts = {},
}
t.r={
	state = "IDLE",
	resultVisible = false,
	restartVoteSent = false,
	restartVoteCount = 0,
	restartAccepted = false,
	awaitingWaveReset = false,
	lastSource = "init",
}
t.w={
	dropPackets = 0,
	presentsOpened = 0,
	traitRerollsGained = 0,
	boostsGained = 0,
	lastReward = "None",
	itemGains = {},
	currencyGains = {},
	baselineReady = false,
	lastTraitRerolls = 0,
	ownedItems = {},
}
f.f1=function(toggle)
	return toggle ~= nil and toggle.value == true
end
f.f2=function(itemID)
	local ok, item = pcall(function()
		return g.it:GetItem(itemID)
	end)
	return ok and item or nil
end
f.f3=function(currencyID)
	local info = g.sc.CurrencyDisplay and g.sc.CurrencyDisplay[currencyID]
	return info
end
f.f4=function(itemID)
	local item = f.f2(itemID)
	return item ~= nil and (item.UsableType == "Boost" or item.BoostMetadata ~= nil)
end
f.f5=function(source)
	local result = {}
	if type(source) ~= "table" then
		return result
	end
	for key, value in pairs(source) do
		if type(value) == "number" then
			result[key] = value
		end
	end
	return result
end
f.f6=function(stat, value)
	if not stat then
		return
	end
	pcall(function()
		stat:Set(value)
	end)
end
f.f7=function()
	f.f6(u.rd, t.w.dropPackets)
	f.f6(u.rp, t.w.presentsOpened)
	f.f6(u.rr, t.w.traitRerollsGained)
	f.f6(u.rb, t.w.boostsGained)
end
f.f8=function(keepBaseline)
	t.w.dropPackets = 0
	t.w.presentsOpened = 0
	t.w.traitRerollsGained = 0
	t.w.boostsGained = 0
	t.w.lastReward = "None"
	table.clear(t.w.itemGains)
	table.clear(t.w.currencyGains)
	if not keepBaseline then
		t.w.baselineReady = false
		t.w.lastTraitRerolls = 0
		table.clear(t.w.ownedItems)
	end
	f.f7()
end
f.f9=function()
	if not g.ds:IsLoaded() then
		return false
	end
	t.w.lastTraitRerolls = tonumber(g.ds:GetKey("TraitRerolls")) or 0
	t.w.ownedItems = f.f5(g.ds:GetKey("OwnedItems"))
	t.w.baselineReady = true
	return true
end
f.f10=function()
	if not g.ds:IsLoaded() then
		return
	end
	local current = tonumber(g.ds:GetKey("TraitRerolls")) or 0
	if not t.w.baselineReady then
		f.f9()
		return
	end
	local delta = current - (t.w.lastTraitRerolls or current)
	t.w.lastTraitRerolls = current
	if delta > 0 then
		t.w.traitRerollsGained = t.w.traitRerollsGained + delta
		t.w.currencyGains.TraitRerolls = (t.w.currencyGains.TraitRerolls or 0) + delta
		u.log(string.format("[REWARD] +%d Trait Reroll%s (session %d)", delta, delta == 1 and "" or "s", t.w.traitRerollsGained))
		f.f7()
	end
end
f.f11=function()
	if not g.ds:IsLoaded() then
		return
	end
	local current = f.f5(g.ds:GetKey("OwnedItems"))
	if not t.w.baselineReady then
		f.f9()
		return
	end
	for itemID, amount in pairs(current) do
		local previous = tonumber(t.w.ownedItems[itemID]) or 0
		local delta = amount - previous
		if delta > 0 and f.f4(itemID) then
			t.w.boostsGained = t.w.boostsGained + delta
			t.w.itemGains[itemID] = (t.w.itemGains[itemID] or 0) + delta
			local item = f.f2(itemID)
			u.log(string.format("[REWARD] +%d %s (boosts session %d)", delta, item and item.Name or tostring(itemID), t.w.boostsGained))
		end
	end
	t.w.ownedItems = current
	f.f7()
end
f.f12=function(payload)
	if type(payload) ~= "table" then
		return "Unknown reward"
	end
	local parts = {}
	for itemID, amount in pairs(payload.Item or {}) do
		local item = f.f2(itemID)
		table.insert(parts, string.format("%s x%d", item and item.Name or tostring(itemID), tonumber(amount) or 0))
	end
	for currencyID, amount in pairs(payload.Currency or {}) do
		local info = f.f3(currencyID)
		local display = info and (info.Display or info.Name) or tostring(currencyID)
		table.insert(parts, string.format("%s x%d", display, tonumber(amount) or 0))
	end
	if #parts == 0 then
		return "Empty reward"
	end
	return table.concat(parts, ", ")
end
f.f13=function()
	u.log(string.format(
		"[REWARD] Summary: drops=%d, presents=%d, rerolls=+%d, boosts=+%d, last=%s",
		t.w.dropPackets,
		t.w.presentsOpened,
		t.w.traitRerollsGained,
		t.w.boostsGained,
		tostring(t.w.lastReward)
	))
	for itemID, amount in pairs(t.w.itemGains) do
		local item = f.f2(itemID)
		u.log(string.format("[REWARD]   %s: +%d", item and item.Name or tostring(itemID), amount))
	end
	for currencyID, amount in pairs(t.w.currencyGains) do
		local info = f.f3(currencyID)
		u.log(string.format("[REWARD]   %s: +%d", info and (info.Display or info.Name) or tostring(currencyID), amount))
	end
end
f.f14=function()
	local required = {
		isfolder = isfolder,
		makefolder = makefolder,
		isfile = isfile,
		readfile = readfile,
		writefile = writefile,
		listfiles = listfiles,
	}
	for name, value in pairs(required) do
		if type(value) ~= "function" then
			error("MoonBeta requires filesystem function: " .. name)
		end
	end
	if not isfolder(c.r) then
		makefolder(c.r)
	end
	if not isfolder(c.m) then
		makefolder(c.m)
	end
end
f.f14()
f.f15=function()
	s.lf = false
	if #s.lg == 0 then
		return
	end
	local newline = string.char(10)
	local batch = table.concat(s.lg, newline) .. newline
	table.clear(s.lg)
	local previous = ""
	local ok, content = pcall(readfile, c.l)
	if ok and type(content) == "string" then
		previous = content
		if #previous > c.lb then
			previous = string.sub(previous, -math.floor(c.lb / 2))
		end
	end
	pcall(writefile, c.l, previous .. batch)
end
u.log = function(message)
	local formatted = string.format("[%s] %s", os.date("%X"), tostring(message))
	table.insert(s.lg, formatted)
	if not s.lf then
		s.lf = true
		task.delay(0.75, f.f15)
	end
end
f.f16=function(title, content, duration)
	if not u.w then
		return
	end
	pcall(function()
		u.w:Notify({
			title = title,
			content = content,
			duration = duration or 4,
		})
	end)
end
f.f17=function(value)
	if u.st then
		pcall(function()
			u.st:Set(value)
		end)
	end
end
f.f18=function(value, decimals)
	local multiplier = 10 ^ (decimals or 3)
	return math.round(value * multiplier) / multiplier
end
f.f19=function(value, depth, seen)
	depth = depth or 0
	seen = seen or {}
	if depth > 8 then
		return nil
	end
	local valueType = typeof(value)
	if valueType == "Vector3" then
		return {
			__type = "Vector3",
			x = f.f18(value.X, 4),
			y = f.f18(value.Y, 4),
			z = f.f18(value.Z, 4),
		}
	elseif valueType == "CFrame" then
		local components = { value:GetComponents() }
		for index, component in ipairs(components) do
			components[index] = f.f18(component, 6)
		end
		return { __type = "CFrame", data = components }
	elseif valueType == "table" then
		if seen[value] then
			return nil
		end
		seen[value] = true
		local result = {}
		for key, child in pairs(value) do
			local encodedKey = key
			if type(key) ~= "string" and type(key) ~= "number" then
				encodedKey = tostring(key)
			end
			result[encodedKey] = f.f19(child, depth + 1, seen)
		end
		seen[value] = nil
		return result
	elseif valueType == "boolean" or valueType == "number" or valueType == "string" or value == nil then
		return value
	end
	return tostring(value)
end
f.f20=function(value)
	if type(value) ~= "table" then
		return value
	end
	if value.__type == "Vector3" then
		return Vector3.new(tonumber(value.x) or 0, tonumber(value.y) or 0, tonumber(value.z) or 0)
	elseif value.__type == "CFrame" then
		return CFrame.new(table.unpack(value.data or {}))
	end
	local result = {}
	for key, child in pairs(value) do
		result[key] = f.f20(child)
	end
	return result
end
f.f21=function()
	return tonumber(g.ri:GetAttribute("Wave")) or 0
end
f.f22=function()
	return g.ri:GetAttribute("Running") == true
end
t.g={
	phase = "UNKNOWN",
	gameStarted = false,
	waveActive = g.ri:GetAttribute("WaveActive") == true,
	wave = f.f21(),
	syncedWave = nil,
	waveStartedAtGameTime = nil,
	waveStartedAtServer = nil,
	localDifficultyVote = nil,
	di=0,dv=0,ds=0,dsv=nil,ri=0,rv=0,rat=0,
}
f.f23=function()
	local ok, value = pcall(workspace.GetServerTimeNow, workspace)
	if ok and type(value) == "number" then
		return value
	end
	return os.clock()
end
f.f24=function(phase)
	t.g.phase = tostring(phase or "UNKNOWN")
end
f.f25=function()
	t.g.wave = f.f21()
	t.g.waveActive = g.ri:GetAttribute("WaveActive") == true
	t.g.waveStartedAtGameTime = nil
	t.g.waveStartedAtServer = nil
	t.g.syncedWave = nil
	if t.g.waveActive then

		t.g.gameStarted = true
		f.f24("WAVE")
		return
	end
	if f.f21() > 1 then
		t.g.gameStarted = true
		f.f24("BETWEEN")
		return
	end
	t.g.gameStarted = false
	if g.ri:GetAttribute("ReadyVoteActive") == true then
		f.f24("READY")
	elseif tostring(g.ri:GetAttribute("Difficulty") or "") == "" then
		f.f24("DIFFICULTY")
	else
		f.f24("UNKNOWN")
	end
end
f.f26=function()
	local v1=t.g.phase~="DIFFICULTY"
	t.g.gameStarted=false;t.g.waveActive=false;t.g.waveStartedAtGameTime=nil;t.g.waveStartedAtServer=nil;t.g.syncedWave=nil
	if v1 then t.g.di=(t.g.di or 0)+1;t.g.localDifficultyVote=nil;t.g.dv=0;t.g.ds=0;t.g.dsv=nil end
	f.f24("DIFFICULTY")
end
f.f27=function()
	local v1=t.g.phase~="READY"
	t.g.gameStarted=false;t.g.waveActive=false;t.g.waveStartedAtGameTime=nil;t.g.waveStartedAtServer=nil;t.g.syncedWave=nil
	if v1 then t.g.ri=(t.g.ri or 0)+1;t.g.rv=0;t.g.rat=0 end
	f.f24("READY")
end
f.f28=function()
	t.g.gameStarted = true
	t.g.wave = f.f21()
	t.g.waveActive = g.ri:GetAttribute("WaveActive") == true
	if t.g.waveActive then
		t.g.syncedWave = t.g.wave
		t.g.waveStartedAtGameTime = g.tm:GetTime()
		t.g.waveStartedAtServer = f.f23()
		f.f24("WAVE")
	else
		t.g.syncedWave = nil
		t.g.waveStartedAtGameTime = nil
		t.g.waveStartedAtServer = nil
		f.f24("BETWEEN")
	end
end
f.f29=function(active)
	t.g.wave = f.f21()
	t.g.waveActive = active == true
	if t.g.waveActive then
		t.g.gameStarted = true
		t.g.syncedWave = t.g.wave
		t.g.waveStartedAtGameTime = g.tm:GetTime()
		t.g.waveStartedAtServer = f.f23()
		f.f24("WAVE")
	else
		t.g.syncedWave = nil
		t.g.waveStartedAtGameTime = nil
		t.g.waveStartedAtServer = nil
		if t.g.gameStarted then
			f.f24("BETWEEN")
		end
	end
end
f.f30=function()
	t.g.gameStarted = false
	t.g.waveActive = false
	t.g.syncedWave = nil
	t.g.waveStartedAtGameTime = nil
	t.g.waveStartedAtServer = nil
	f.f24("ENDED")
end
f.f31=function()
	if t.g.phase=="DIFFICULTY" or t.g.phase=="READY" or t.g.phase=="RESTARTING" then return false end
	if t.r and t.r.state=="RESTARTING" then return false end
	if f.f95 and (f.f95("DifficultyVote") or f.f95("ReadyButton")) then return false end
	if t.g.gameStarted then return true end
	if g.ri:GetAttribute("WaveActive")==true or f.f21()>1 then
		t.g.gameStarted=true;t.g.wave=f.f21();t.g.waveActive=g.ri:GetAttribute("WaveActive")==true
		if t.g.waveActive then f.f24("WAVE") else f.f24("BETWEEN") end
		return true
	end
	return false
end
f.f32=function()
	local currentWave = f.f21()
	if not t.g.waveActive
		or t.g.syncedWave ~= currentWave
		or type(t.g.waveStartedAtGameTime) ~= "number"
	then
		return nil
	end
	return math.max(0, g.tm:GetTime() - t.g.waveStartedAtGameTime)
end
f.f33=function(kind)
	if kind == "SelectDifficulty" then
		return { phase = "DIFFICULTY", wave = 0, waveTime = nil }
	elseif kind == "StartGame" then
		return { phase = "READY", wave = 0, waveTime = nil }
	end
	local wave = f.f21()
	local phase = t.g.phase
	local waveTime
	if phase == "WAVE" and t.g.waveActive then
		waveTime = f.f32()
	end
	return {
		phase = phase,
		wave = wave,
		waveTime = waveTime,
	}
end
f.f34=function()
	local phase = t.g.phase
	if phase == "DIFFICULTY" then
		return "Difficulty vote"
	elseif phase == "READY" then
		return "Ready / Start Game"
	elseif phase == "BETWEEN" then
		return string.format("Between waves • W%d", f.f21())
	elseif phase == "WAVE" then
		local elapsed = f.f32()
		if elapsed ~= nil then
			return string.format("Wave %d • %.2fs", f.f21(), elapsed)
		end
		return string.format("Wave %d • syncing clock", f.f21())
	elseif phase == "ENDED" then
		return "Match ended"
	end
	return "Waiting for game phase"
end
t.f={
	tab=nil,
	rows={},
	rowText={},
	mode="IDLE",
	recordName=nil,
	recordEntries={},
	runActions=nil,
	runResults={},
	currentIndex=0,
	waiting=nil,
	lastRenderKey=nil,
}
f.f35=function(value)
	return value and "ON" or "OFF"
end
f.f36=function(action)
	if type(action) ~= "table" then
		return "Unknown action"
	end
	local kind = tostring(action.kind or "Unknown")
	if kind == "PlaceTower" then
		return string.format("PLACE  %s", tostring(action.towerID or "?"))
	elseif kind == "UpgradeTower" then
		return string.format("UPGRADE  %s → Lv.%s", tostring(action.towerID or "?"), tostring(action.targetLevel or "?"))
	elseif kind == "SellTower" then
		return string.format("SELL  %s", tostring(action.towerID or "?"))
	elseif kind == "SetTargetMode" then
		return string.format("TARGET  %s → %s", tostring(action.towerID or "?"), tostring(action.targetMode or "?"))
	elseif kind == "TriggerAction" then
		local ability = action.abilityName and (" • " .. tostring(action.abilityName)) or ""
		return string.format("ABILITY  %s%s", tostring(action.towerID or "?"), ability)
	elseif kind == "ChanceSelectCard" then
		local card = action.cardName and (" • " .. tostring(action.cardName)) or ""
		return string.format("CHANCE CARD  #%s%s", tostring(action.cardIndex or "?"), card)
	elseif kind == "MimicSelectTarget" then
		return string.format("MIMIC  %s → %s", tostring(action.towerID or "Mimic"), tostring(action.targetTowerID or "?"))
	elseif kind == "SelectDifficulty" then
		return string.format("DIFFICULTY  %s", tostring(action.value or "?"))
	elseif kind == "StartGame" then
		return "START GAME / READY"
	elseif kind == "SkipWaveVote" then
		return string.format("SKIP WAVE VOTE  %s", action.value == false and "NO" or "YES")
	elseif kind == "SetAutoSkip" then
		return string.format("AUTO SKIP  %s", f.f35(action.value == true))
	elseif kind == "SetTimescale" then
		return string.format("GAME SPEED  ×%s", tostring(action.value or 1))
	end
	return kind
end
f.f37=function(action)
	if type(action) ~= "table" or action.timingLegacy == true then
		return nil
	end
	local waveTime = tonumber(action.waveTime)
	if waveTime ~= nil then
		return math.max(0, waveTime)
	end
	if type(action.condition) == "table" and action.condition.type ~= "EnemyScene" then
		local conditionTime = tonumber(action.condition.waveTime)
		if conditionTime ~= nil then
			return math.max(0, conditionTime)
		end
	end
	return nil
end
f.f38=function(action)
	if type(action) ~= "table" then
		return "?"
	end
	local phase = tostring(action.phase or "")
	local wave = tonumber(action.wave) or 0
	local waveTime = f.f37(action)
	if phase == "DIFFICULTY" then
		return "DIFFICULTY"
	elseif phase == "READY" then
		return "READY"
	elseif phase == "BETWEEN" then
		return string.format("BETWEEN W%d", wave)
	elseif phase == "WAVE" then
		if waveTime ~= nil then
			return string.format("W%d • %.2fs", wave, waveTime)
		end
		return string.format("W%d • no clock", wave)
	elseif phase == "ENDED" then
		return "ENDED"
	end
	if wave > 0 then
		if action.timingLegacy then
			return string.format("W%d • legacy", wave)
		elseif waveTime ~= nil then
			return string.format("W%d • %.2fs", wave, waveTime)
		end
		return string.format("W%d", wave)
	end
	return phase ~= "" and phase or "PRE-GAME"
end
f.f39=function(v1)
	if not v1 or s.un then return end
	t.f.tab=v1
	t.f.rows={}
	t.f.rowText={}
	u.lh=v1:CreateInput({
		name="State",
		value="Idle",
		forgetState=true,
		callback=function(v2)
			local v3=t.f.head or "Idle"
			if v2~=v3 and u.lh then task.defer(function() if u.lh then u.lh:Set(v3,true) end end) end
		end,
	})
	u.li=v1:CreateInput({
		name="Now",
		value="Waiting for recorder or runner.",
		forgetState=true,
		callback=function(v2)
			local v3=t.f.info or "Waiting for recorder or runner."
			if v2~=v3 and u.li then task.defer(function() if u.li then u.li:Set(v3,true) end end) end
		end,
	})
	for v2=1,c.rows do
		local v3=v2
		local v4
		v4=v1:CreateInput({
			name=string.format("Action %02d",v3),
			value="",
			forgetState=true,
			callback=function(v5)
				local v6=t.f.rowText[v3] or ""
				if v5~=v6 and v4 then task.defer(function() if v4 then v4:Set(v6,true) end end) end
			end,
		})
		t.f.rows[v3]=v4
	end
end
f.f40=function(v1)
	if not u.lh or not u.li then return end
	local v2=f.f34()
	local v3=table.concat({t.f.mode,tostring(t.f.currentIndex),tostring(t.f.waiting),v2,tostring(#t.f.recordEntries),tostring(t.r.state),tostring(u.rep and u.rep.value)},"|")
	if not v1 and t.f.lastRenderKey==v3 then return end
	t.f.lastRenderKey=v3
	local v4,v5
	local v6={}
	if t.f.mode=="REC" then
		v4=string.format("● RECORDING • %s",tostring(t.f.recordName or "Macro"))
		v5=string.format("%s | Captured: %d",v2,#t.f.recordEntries)
		local v7=math.max(1,#t.f.recordEntries-c.rows+1)
		for v8=1,c.rows do
			local v9=v7+v8-1
			local v10=t.f.recordEntries[v9]
			v6[v8]=v10 and string.format("● %s",v10) or ""
		end
	elseif t.f.mode=="RUN" and type(t.f.runActions)=="table" then
		local v7=#t.f.runActions
		v4=string.format("▶ REPLAY • %d/%d",math.min(t.f.currentIndex,v7),v7)
		local v8=t.f.runActions[t.f.currentIndex]
		local v9=v8 and f.f36(v8) or "Preparing..."
		v5=string.format("%s | %s%s",v2,v9,t.f.waiting and (" | "..tostring(t.f.waiting)) or "")
		local v10=math.max(1,t.f.currentIndex-2)
		if v7<=c.rows then v10=1 elseif v10+c.rows-1>v7 then v10=math.max(1,v7-c.rows+1) end
		for v11=1,c.rows do
			local v12=v10+v11-1
			local v13=t.f.runActions[v12]
			if v13 then
				local v14=t.f.runResults[v12]
				local v15=v14=="ok" and "✓" or v14=="fail" and "!" or v12==t.f.currentIndex and "▶" or v12<t.f.currentIndex and "·" or "○"
				v6[v11]=string.format("%s #%02d  %s  •  %s",v15,v12,f.f36(v13),f.f38(v13))
			else
				v6[v11]=""
			end
		end
	else
		if f.f1(u.rep) then
			local v7=t.r.state
			local v8="Watching game state"
			if v7=="RESULT" then v8="Waiting to vote Play Again"
			elseif v7=="VOTED" then v8="Play Again voted; waiting for server"
			elseif v7=="WAITING_HIDE" then v8="Restart accepted; waiting for result to close"
			elseif v7=="RESTARTING" then v8="Waiting for next difficulty/ready/game phase"
			elseif v7=="ENDED" then v8="Waiting for RoundResult"
			elseif v7=="REVIVED" then v8="Revive detected; replay suppressed"
			end
			v4="↻ AUTO REPLAY • "..v7
			v5=string.format("%s | %s",v2,v8)
		else
			v4="Idle"
			v5=string.format("%s | Waiting for recorder or runner.",v2)
		end
		for v7=1,c.rows do v6[v7]="" end
	end
	t.f.head=v4
	t.f.info=v5
	if u.lh.value~=v4 then pcall(function() u.lh:Set(v4,true) end) end
	if u.li.value~=v5 then pcall(function() u.li:Set(v5,true) end) end
	for v7=1,c.rows do
		local v8=v6[v7] or ""
		t.f.rowText[v7]=v8
		local v9=t.f.rows[v7]
		if v9 and v9.value~=v8 then pcall(function() v9:Set(v8,true) end) end
	end
end
f.f41=function(name)
	t.f.mode = "REC"
	t.f.recordName = name
	t.f.recordEntries = {}
	t.f.runActions = nil
	t.f.runResults = {}
	t.f.currentIndex = 0
	t.f.waiting = nil
	f.f40(true)
end
f.f42=function(action)
	local sequence = tonumber(action and action.sequence) or (#t.f.recordEntries + 1)
	table.insert(t.f.recordEntries, string.format(
		"#%02d  %s  •  %s",
		sequence,
		f.f36(action),
		f.f38(action)
	))
	f.f40(true)
end
f.f43=function()
	t.f.mode = "IDLE"
	t.f.waiting = nil
	f.f40(true)
end
f.f44=function(actions)
	t.f.mode = "RUN"
	t.f.runActions = actions
	t.f.runResults = {}
	t.f.currentIndex = 1
	t.f.waiting = "Preparing"
	f.f40(true)
end
f.f45=function(index)
	t.f.currentIndex = math.max(1, tonumber(index) or 1)
	t.f.waiting = nil
	f.f40(true)
end
f.f46=function(reason)
	t.f.waiting = reason
	f.f40(true)
end
f.f47=function(index, success)
	t.f.runResults[index] = success and "ok" or "fail"
	f.f40(true)
end
f.f48=function()
	t.f.mode = "IDLE"
	t.f.waiting = nil
	f.f40(true)
end
f.f49=function()
	local inGame = workspace:FindFirstChild("InGame")
	local enemyFolder = inGame and inGame:FindFirstChild("Enemies")
	if not enemyFolder then
		return {}
	end
	local scene = {}
	for _, model in ipairs(enemyFolder:GetChildren()) do
		local enemyUID = tonumber(model.Name) or model.Name
		local enemy = g.ec:GetEnemy(enemyUID)
		if enemy and enemy.Active and enemy.EnemyEntry and enemy.Path then
			local pathLength = tonumber(enemy.Path.PathLength) or 0
			local distance = tonumber(enemy.Distance) or 0
			local progress = pathLength > 0 and math.clamp(distance / pathLength, 0, 1) or 0
			local position
			local okPivot, pivot = pcall(model.GetPivot, model)
			if okPivot then
				position = f.f19(pivot.Position)
			end
			table.insert(scene, {
				enemyID = enemy.EnemyEntry.ItemID,
				pathID = enemy.Path.ID,
				progress = f.f18(progress, 4),
				position = position,
			})
		end
	end
	table.sort(scene, function(a, b)
		if a.progress ~= b.progress then
			return a.progress > b.progress
		end
		return tostring(a.enemyID) < tostring(b.enemyID)
	end)
	while #scene > c.mes do
		table.remove(scene)
	end
	return scene
end
f.f50=function(recordedScene)
	if type(recordedScene) ~= "table" then
		return false, 0
	end
	local currentScene = f.f49()
	if #recordedScene == 0 then
		return #currentScene == 0, #currentScene
	end
	local used = {}
	local matched = 0
	for _, recordedEnemy in ipairs(recordedScene) do
		local bestIndex
		local bestDifference = math.huge
		for index, currentEnemy in ipairs(currentScene) do
			if not used[index]
				and currentEnemy.enemyID == recordedEnemy.enemyID
				and (recordedEnemy.pathID == nil or currentEnemy.pathID == recordedEnemy.pathID)
			then
				local progressDifference = math.abs((tonumber(currentEnemy.progress) or 0) - (tonumber(recordedEnemy.progress) or 0))
				local positionMatches = true
				local recordedPosition = f.f20(recordedEnemy.position)
				local currentPosition = f.f20(currentEnemy.position)
				if typeof(recordedPosition) == "Vector3" and typeof(currentPosition) == "Vector3" then
					positionMatches = (recordedPosition - currentPosition).Magnitude <= c.epp
				end
				if positionMatches and progressDifference <= c.ept and progressDifference < bestDifference then
					bestDifference = progressDifference
					bestIndex = index
				end
			end
		end
		if bestIndex then
			used[bestIndex] = true
			matched = matched + 1
		end
	end
	local matchRatio = matched / math.max(1, #recordedScene)
	local countTolerance = math.max(2, math.floor(#recordedScene * 0.35))
	local countMatches = math.abs(#currentScene - #recordedScene) <= countTolerance
	return matchRatio >= c.emr and countMatches, matchRatio
end
f.f51=function()
	local ok, cash = pcall(function()
		return g.pc:GetLeaderstat("Cash")
	end)
	if ok and type(cash) == "number" then
		return math.floor(cash)
	end
	return 0
end
f.f52=function(towerID)
	if type(towerID) ~= "string" then
		return nil
	end
	if type(g.td.GetItem) == "function" then
		local ok, item = pcall(function()
			return g.td:GetItem(towerID)
		end)
		if ok and item then
			return item
		end
	end
	for _, item in pairs(g.td.Items or {}) do
		if item.ItemID == towerID then
			return item
		end
	end
	return nil
end
f.f53=function(towerID)
	if not g.ds:IsLoaded() then
		return nil
	end
	local data = g.ds:Get()
	if type(data) ~= "table" then
		return nil
	end
	for _, equipped in pairs(data.EquippedTowers or {}) do
		if equipped.ID == towerID and equipped.GUID then
			local ownedByID = data.OwnedTowers and data.OwnedTowers[towerID]
			local ownedEntry = ownedByID and ownedByID[equipped.GUID]
			if ownedEntry and type(ownedEntry.Traits) == "string" then
				return ownedEntry.Traits
			end
		end
	end
	return nil
end
f.f54=function(towerID)
	local item = f.f52(towerID)
	local firstUpgrade = item and item.Upgrades and item.Upgrades[1]
	if not firstUpgrade then
		return 0
	end
	local traitID = f.f53(towerID)
	local ok, price = pcall(function()
		return g.ts:GetTraitedPrice(firstUpgrade.Price or 0, traitID)
	end)
	return math.max(0, math.floor(ok and price or firstUpgrade.Price or 0))
end
f.f55=function(towerOrID, targetLevel, traitID)
	local towerID = towerOrID
	local boosts
	if type(towerOrID) == "table" then
		towerID = towerOrID.towerID
		traitID = towerOrID.traitID
		boosts = towerOrID.boosts
	end
	if type(towerID) ~= "string" then
		return 0
	end

	local okStats, stats = pcall(function()
		return g.ts:GetTowerStats(towerID, targetLevel, boosts, traitID)
	end)
	if okStats and type(stats) == "table" and type(stats.Price) == "number" then
		return math.max(0, math.floor(stats.Price))
	end

	local item = f.f52(towerID)
	local upgrade = item and item.Upgrades and item.Upgrades[targetLevel]
	if not upgrade then
		return 0
	end
	local ok, price = pcall(function()
		return g.ts:GetTraitedPrice(upgrade.Price or 0, traitID)
	end)
	return math.max(0, math.floor(ok and price or upgrade.Price or 0))
end
f.f56=function()
	local ok, towers = pcall(function()
		return g.tc:GetTowers()
	end)
	if ok and type(towers) == "table" then
		return towers
	end
	return {}
end
f.f57=function(uid)
	if uid == nil then
		return nil
	end
	local ok, tower = pcall(function()
		return g.tc:GetTower(uid)
	end)
	if not ok or type(tower) ~= "table" then
		return nil
	end
	return {
		uid = tower.UID or uid,
		position = tower.Position,
		towerID = tower.TowerEntry and tower.TowerEntry.ItemID,
		upgrade = tonumber(tower.Upgrade) or 1,
		playerId = tower.PlayerId,
		traitID = tower.TraitID,
		boosts = tower.Boosts,
		targetMode = tower.TargetMode,
		abilityName = tower.TowerEntry and tower.TowerEntry.ActionButton and tower.TowerEntry.ActionButton.Text or nil,
	}
end
f.f58=function(input)
	if type(input) == "table" then
		return f.f57(input.UID)
	end
	return f.f57(input)
end
f.f59=function(position)
	position = f.f20(position)
	if typeof(position) == "CFrame" then
		position = position.Position
	end
	if typeof(position) ~= "Vector3" then
		return nil
	end
	return string.format("%.3f|%.3f|%.3f", position.X, position.Y, position.Z)
end
f.f60=function(towerID, position)
	local positionKey = f.f59(position)
	if not positionKey then
		return nil
	end
	return tostring(towerID or "?") .. "@" .. positionKey
end
f.f61=function(position, towerID, excludedUIDs, allowAnyOwner)
	position = f.f20(position)
	if typeof(position) ~= "Vector3" then
		return nil
	end
	local bestTower
	local bestDistance = math.huge
	for uid, tower in pairs(f.f56()) do
		local isOwned = allowAnyOwner == true or tower.PlayerId == nil or tower.PlayerId == g.lp.UserId
		local matchesID = not towerID or (tower.TowerEntry and tower.TowerEntry.ItemID == towerID)
		local excluded = excludedUIDs and excludedUIDs[uid]
		if isOwned and matchesID and not excluded and typeof(tower.Position) == "Vector3" then
			local distance = (tower.Position - position).Magnitude
			if distance < bestDistance then
				bestDistance = distance
				bestTower = tower
			end
		end
	end
	if bestTower and bestDistance <= c.pt then
		return bestTower
	end
	return nil
end
f.f62=function(name)
	name = tostring(name or "Strategy1")
	name = name:gsub('[<>:"/%?%*|]', "_")
	name = name:gsub(string.char(92), "_")
	name = name:gsub("^%s+", ""):gsub("%s+$", "")
	if name == "" then
		name = "Strategy1"
	end
	return string.sub(name, 1, 64)
end
f.f63=function(name)
	return string.format("%s/%s.json", c.m, f.f62(name))
end
f.f64=function()
	local names = {}
	local ok, files = pcall(listfiles, c.m)
	if not ok or type(files) ~= "table" then
		return names
	end
	for _, path in ipairs(files) do
		local normalized = tostring(path):gsub(string.char(92), "/")
		local name = normalized:match("([^/]+)%.json$")
		if name then
			table.insert(names, name)
		end
	end
	table.sort(names, function(a, b)
		return string.lower(a) < string.lower(b)
	end)
	return names
end
f.f65=function()
	local names = f.f64()
	if u.md then
		u.md:Refresh(names)
	end
	if u.sel and table.find(names, u.sel) then
		if u.md then
			u.md:Set(u.sel, true)
		end
	elseif #names > 0 then
		u.sel = names[1]
		if u.md then
			u.md:Set(u.sel, true)
		end
	else
		u.sel = nil
	end
end
f.f66=function(result)
	if result == false then
		return false
	end
	if type(result) == "table" and result.Success == false then
		return false
	end
	return true
end
t.rec={
	active = false,
	macro = nil,
	nextTowerRef = 0,
	refsByTowerKey = {},
	refEntries = {},
	pendingActions = {},
	lastAutoSkipState = nil,
	lastAutoSkipAt = 0,
}
function t.rec:newTowerRef(towerID, position)
	self.nextTowerRef = self.nextTowerRef + 1
	local towerRef = "T" .. tostring(self.nextTowerRef)
	local decodedPosition = f.f20(position)
	if typeof(decodedPosition) == "CFrame" then
		decodedPosition = decodedPosition.Position
	end
	local key = f.f60(towerID, decodedPosition)
	if key then
		self.refsByTowerKey[key] = towerRef
	end
	if typeof(decodedPosition) == "Vector3" then
		table.insert(self.refEntries, {
			ref = towerRef,
			towerID = towerID,
			position = decodedPosition,
		})
	end
	return towerRef
end
function t.rec:getTowerRef(towerID, position)
	local decodedPosition = f.f20(position)
	if typeof(decodedPosition) == "CFrame" then
		decodedPosition = decodedPosition.Position
	end
	local key = f.f60(towerID, decodedPosition)
	if key and self.refsByTowerKey[key] then
		return self.refsByTowerKey[key]
	end
	if typeof(decodedPosition) ~= "Vector3" then
		return nil
	end
	local bestRef
	local bestDistance = math.huge
	for _, entry in ipairs(self.refEntries) do
		if entry.towerID == towerID and typeof(entry.position) == "Vector3" then
			local distance = (entry.position - decodedPosition).Magnitude
			if distance < bestDistance then
				bestDistance = distance
				bestRef = entry.ref
			end
		end
	end
	if bestRef and bestDistance <= c.rpt then
		return bestRef
	end
	return nil
end
function t.rec:save()
	if not self.macro or #self.macro.actions == 0 then
		return false, "No actions were recorded."
	end
	self.macro.name = f.f62(self.macro.name)
	self.macro.version = c.ver
	self.macro.recordedAt = os.time()
	self.macro.map = g.ri:GetAttribute("Map")
	self.macro.difficulty = g.ri:GetAttribute("Difficulty")
	self.macro.startedAt = nil
	local okEncode, encoded = pcall(g.hs.JSONEncode, g.hs, self.macro)
	if not okEncode then
		return false, encoded
	end
	local okWrite, writeError = pcall(writefile, f.f63(self.macro.name), encoded)
	if not okWrite then
		return false, writeError
	end
	return true
end
function t.rec:start(name)
	if s.un or self.active then
		return false
	end
	self.active = true
	self.nextTowerRef = 0
	self.lastAutoSkipState = nil
	self.lastAutoSkipAt = 0
	table.clear(self.pendingActions)
	s.rc = 0
	s.rrc = -1
	table.clear(self.refsByTowerKey)
	table.clear(self.refEntries)
	self.macro = {
		version = c.ver,
		name = f.f62(name),
		actions = {},
		startedAt = os.clock(),
		timingSource = "WaveActive+TimescaleUpdater",
		initialState = {
			autoSkip = g.lp:GetAttribute("AutoSkip") == true,
			timescale = math.clamp(tonumber(g.ri:GetAttribute("Timescale")) or 1, 1, 3),
		},
	}
	s.rc = 0
	f.f17(1)
	f.f41(self.macro.name)
	u.log("[REC] Started " .. self.macro.name)
	f.f16("Recorder", "Recording started.")
	return true
end
function t.rec:queue(action, conditionType, conditionData, scheduleOverride)
	if not self.active or not self.macro or s.un then
		return
	end
	local schedule = scheduleOverride or f.f33(action and action.kind)
	table.insert(self.pendingActions, {
		action = action,
		phase = schedule.phase,
		wave = tonumber(schedule.wave) or 0,
		waveTime = tonumber(schedule.waveTime),
		conditionType = conditionType,
		conditionData = conditionData,
	})
end
function t.rec:queueAutoSkip(value, scheduleOverride)
	value = value == true
	local now = os.clock()
	if self.lastAutoSkipState == value and now - (self.lastAutoSkipAt or 0) < 1.25 then
		return
	end
	self.lastAutoSkipState = value
	self.lastAutoSkipAt = now
	self:queue({ kind = "SetAutoSkip", value = value }, "WaveTimer", nil, scheduleOverride)
end
function t.rec:flushPending()
	if not self.active or #self.pendingActions == 0 then
		return
	end
	local pending = self.pendingActions
	self.pendingActions = {}
	local sharedEnemyScene
	for _, entry in ipairs(pending) do
		local action = entry.action
		action.phase = entry.phase
		action.wave = entry.wave
		if entry.waveTime ~= nil then
			action.waveTime = f.f18(entry.waveTime, 2)
		else
			action.waveTime = nil
		end
		if entry.conditionType == "WaveTimer" and entry.waveTime ~= nil and entry.phase == "WAVE" then
			action.condition = {
				type = "WaveTimer",
				waveTime = f.f18(entry.waveTime, 2),
			}
		elseif entry.conditionType == "EnemyScene" then
			local enemies = entry.conditionData and entry.conditionData.enemies
			if type(enemies) ~= "table" then
				sharedEnemyScene = sharedEnemyScene or f.f49()
				enemies = sharedEnemyScene
			end
			action.condition = {
				type = "EnemyScene",
				waveTime = entry.waveTime ~= nil and f.f18(entry.waveTime, 2) or nil,
				enemies = enemies,
			}
		end
		self:append(action)
	end
end
function t.rec:stop(saveRecording)
	if not self.active then
		return
	end
	self:flushPending()
	self.active = false
	f.f17(0)
	if saveRecording == false then
		f.f43()
		u.log("[REC] Cancelled.")
		return
	end
	local ok, err = self:save()
	if ok then
		f.f43()
		local actionCount = #self.macro.actions
		s.rc = actionCount
		u.log(string.format("[REC] Saved %s (%d actions)", self.macro.name, actionCount))
		f.f16("Recorder", string.format("Saved %s — %d actions", self.macro.name, actionCount))
		u.sel = self.macro.name
		f.f65()
	else
		f.f43()
		u.log("[REC] Save failed: " .. tostring(err))
		f.f16("Recorder error", tostring(err), 6)
	end
end
function t.rec:append(action)
	if not self.active or not self.macro or s.un then
		return
	end
	if #self.macro.actions >= c.ma then
		self.active = false
		local ok, err = self:save()
		if u.rec then
			u.rec:Set(false, true)
		end
		f.f17(0)
		u.log("[REC] Action limit reached: " .. tostring(err or ok))
		f.f16("Recorder stopped", "The macro reached the action limit.", 6)
		return
	end
	local fallbackSchedule = f.f33(action.kind)
	action.phase = action.phase or fallbackSchedule.phase
	if action.wave == nil then
		action.wave = tonumber(fallbackSchedule.wave) or 0
	else
		action.wave = tonumber(action.wave) or 0
	end
	if action.waveTime ~= nil then
		action.waveTime = f.f18(tonumber(action.waveTime) or 0, 2)
	end
	action.sequence = #self.macro.actions + 1
	table.insert(self.macro.actions, action)
	s.rc = #self.macro.actions
	f.f42(action)
	if action.condition and action.condition.type == "EnemyScene" then
		u.log(string.format(
			"[REC] #%d %s (%s, %d enemies)",
			action.sequence,
			f.f36(action),
			f.f38(action),
			#(action.condition.enemies or {})
		))
	else
		u.log(string.format(
			"[REC] #%d %s (%s)",
			action.sequence,
			f.f36(action),
			f.f38(action)
		))
	end
end
f.f67=function(snapshot)
	if not snapshot then
		return {}
	end
	return {
		towerID = snapshot.towerID,
		towerPos = f.f19(snapshot.position),
		towerRef = t.rec:getTowerRef(snapshot.towerID, snapshot.position),
	}
end
f.f68=function(action, snapshot)
	local locator = f.f67(snapshot)
	action.targetTowerID = locator.towerID
	action.targetTowerPos = locator.towerPos
	action.targetTowerRef = locator.towerRef
end
f.f69=function(namespaceName, actionName, input, result, capture)
	capture = capture or {}
	local towerBefore = capture.towerBefore
	local schedule = capture.schedule
	local function queue(action, conditionType, conditionData)
		t.rec:queue(action, conditionType, conditionData, schedule)
	end
	if namespaceName == "Towers" then
		if actionName == "PlaceTower" and type(input) == "table" then
			local towerRef = t.rec:newTowerRef(input.TowerID, input.Position)
			queue({
				kind = "PlaceTower",
				towerRef = towerRef,
				towerID = input.TowerID,
				towerPos = f.f19(input.Position),
				payload = f.f19({
					Position = input.Position,
					UpVector = input.UpVector,
					Rotation = input.Rotation,
					TowerID = input.TowerID,
				}),
			})
		elseif actionName == "UpgradeTower" and towerBefore then
			local action = f.f67(towerBefore)
			action.kind = "UpgradeTower"
			action.targetLevel = type(result) == "table" and tonumber(result.Level) or (towerBefore.upgrade + 1)
			queue(action)
		elseif actionName == "SellTower" and towerBefore then
			local action = f.f67(towerBefore)
			action.kind = "SellTower"
			queue(action, "WaveTimer")
		elseif actionName == "SetTargetMode" and towerBefore and type(input) == "table" then
			local action = f.f67(towerBefore)
			action.kind = "SetTargetMode"
			action.targetMode = input.TargetMode
			queue(action)
		elseif actionName == "TriggerAction" and towerBefore then
			local action = f.f67(towerBefore)
			action.kind = "TriggerAction"
			action.abilityName = towerBefore.abilityName
			queue(action, "EnemyScene", { enemies = capture.enemyScene })
		end
	elseif namespaceName == "EntitySpecial" and actionName == "HighRoller_SelectCard" and type(input) == "table" then
		local chanceBefore = capture.chanceBefore
		if chanceBefore then
			local action = f.f67(chanceBefore)
			action.kind = "ChanceSelectCard"
			action.cardIndex = math.max(1, math.floor(tonumber(input.Index) or 1))
			if type(result) == "table" then
				action.cardName = result.Name
			end
			queue(action)
		end
	elseif namespaceName == "EntitySpecial" and actionName == "Mimic_SelectTarget" and type(input) == "table" then
		local mimicBefore = capture.mimicBefore
		local targetBefore = capture.targetBefore
		if mimicBefore and targetBefore then
			local action = f.f67(mimicBefore)
			action.kind = "MimicSelectTarget"
			f.f68(action, targetBefore)
			queue(action)
		end
	elseif namespaceName == "DifficultyVote" and actionName == "Vote" and type(input) == "string" then
		queue({ kind = "SelectDifficulty", value = input })
	elseif namespaceName == "ReadyVote" and actionName == "Vote" and input == true then
		queue({ kind = "StartGame" })
	elseif namespaceName == "SkipWave" and actionName == "Vote" then
		queue({ kind = "SkipWaveVote", value = input ~= false }, "WaveTimer")
	elseif namespaceName == "SkipWave" and actionName == "ToggleAutoSkip" then
		t.rec:queueAutoSkip(input == true, schedule)
	elseif namespaceName == "Timescale" and actionName == "SetTimescale" then
		queue({ kind = "SetTimescale", value = math.clamp(tonumber(input) or 1, 1, 3) })
	end
end
f.f70=function(namespaceName, actionName, method)
	local namespace = g.bn[namespaceName]
	local endpoint = namespace and namespace[actionName]
	local original = endpoint and endpoint[method]
	if type(original) ~= "function" then
		u.log(string.format("[REC] Endpoint unavailable: %s.%s.%s", namespaceName, actionName, method))
		return
	end
	local wrapper
	wrapper = function(...)
		if not t.rec.active or s.un then
			return original(...)
		end
		local arguments = table.pack(...)
		local input = arguments[1]
		local capture = {}
		local scheduleKind
		if namespaceName == "DifficultyVote" and actionName == "Vote" then
			scheduleKind = "SelectDifficulty"
		elseif namespaceName == "ReadyVote" and actionName == "Vote" then
			scheduleKind = "StartGame"
		end

		capture.schedule = f.f33(scheduleKind)
		if namespaceName == "Towers" and actionName ~= "PlaceTower" then
			capture.towerBefore = f.f58(input)
		end
		if namespaceName == "Towers" and actionName == "TriggerAction" then
			capture.enemyScene = f.f49()
		elseif namespaceName == "EntitySpecial" and actionName == "HighRoller_SelectCard" and type(input) == "table" then
			capture.chanceBefore = f.f57(input.TowerUID)
		elseif namespaceName == "EntitySpecial" and actionName == "Mimic_SelectTarget" and type(input) == "table" then
			capture.mimicBefore = f.f57(input.MimicUID)
			capture.targetBefore = f.f57(input.TargetUID)
		end
		local results = table.pack(pcall(original, table.unpack(arguments, 1, arguments.n)))
		if not results[1] then
			error(results[2], 0)
		end
		local result = results[2]
		if method ~= "invoke" or f.f66(result) then
			local okRecord, recordError = pcall(f.f69, namespaceName, actionName, input, result, capture)
			if not okRecord then
				u.log("[REC] Capture error: " .. tostring(recordError))
			end
		end
		return table.unpack(results, 2, results.n)
	end
	endpoint[method] = wrapper
	table.insert(s.hk, {
		endpoint = endpoint,
		method = method,
		original = original,
		wrapper = wrapper,
	})
end
t.h={
	{ "Towers", "PlaceTower", "invoke" },
	{ "Towers", "UpgradeTower", "invoke" },
	{ "Towers", "SellTower", "invoke" },
	{ "Towers", "SetTargetMode", "send" },
	{ "Towers", "TriggerAction", "invoke" },
	{ "EntitySpecial", "HighRoller_SelectCard", "invoke" },
	{ "EntitySpecial", "Mimic_SelectTarget", "invoke" },
	{ "DifficultyVote", "Vote", "send" },
	{ "ReadyVote", "Vote", "send" },
	{ "SkipWave", "Vote", "send" },
	{ "SkipWave", "ToggleAutoSkip", "send" },
	{ "Timescale", "SetTimescale", "send" },
}
f.f71=function(namespaceName, actionName, method)
	local namespace = g.bn[namespaceName]
	local endpoint = namespace and namespace[actionName]
	if not endpoint then
		return false
	end
	for _, hook in ipairs(s.hk) do
		if hook.endpoint == endpoint and hook.method == method and endpoint[method] == hook.wrapper then
			return true
		end
	end
	return false
end
f.f72=function(onlyMissing)
	for _, spec in ipairs(t.h) do
		if not onlyMissing or not f.f71(spec[1], spec[2], spec[3]) then
			if onlyMissing then
				u.log(string.format("[REC] Restoring hook: %s.%s.%s", spec[1], spec[2], spec[3]))
			end
			f.f70(spec[1], spec[2], spec[3])
		end
	end
end
f.f73=function(rawAction)
	if type(rawAction) ~= "table" then
		return nil
	end
	if rawAction.kind then
		local action = table.clone(rawAction)
		action.time = tonumber(action.time or action.t) or 0
		action.wave = tonumber(action.wave) or 0
		action.waveTime = tonumber(action.waveTime)
		if action.waveTime == nil and type(action.condition) == "table" then
			action.waveTime = tonumber(action.condition.waveTime)
		end
		return action
	end
	local payload = f.f20(rawAction.data)
	local action = {
		time = tonumber(rawAction.time) or 0,
		phase = rawAction.phase,
		wave = tonumber(rawAction.wave) or 0,
		waveTime = tonumber(rawAction.waveTime),
		towerID = rawAction.towerID,
		towerPos = rawAction.towerPos,
	}
	if rawAction.ns == "Towers" and rawAction.name == "PlaceTower" then
		action.kind = "PlaceTower"
		action.payload = rawAction.data
		action.towerID = action.towerID or (type(payload) == "table" and payload.TowerID)
		action.towerPos = action.towerPos or f.f19(type(payload) == "table" and payload.Position)
	elseif rawAction.ns == "Towers" and rawAction.name == "UpgradeTower" then
		action.kind = "UpgradeTower"
		action.targetLevel = rawAction.result and rawAction.result.Level
	elseif rawAction.ns == "Towers" and rawAction.name == "SellTower" then
		action.kind = "SellTower"
	elseif rawAction.ns == "Towers" and (rawAction.name == "SetTargetMode" or rawAction.name == "ChangeTargetMode") then
		action.kind = "SetTargetMode"
		action.targetMode = type(payload) == "table" and payload.TargetMode
	elseif rawAction.ns == "Towers" and rawAction.name == "TriggerAction" then
		action.kind = "TriggerAction"
	elseif rawAction.ns == "EntitySpecial" and rawAction.name == "HighRoller_SelectCard" and type(payload) == "table" then
		action.kind = "ChanceSelectCard"
		action.cardIndex = tonumber(payload.Index)
	elseif rawAction.ns == "EntitySpecial" and rawAction.name == "Mimic_SelectTarget" then
		action.kind = "MimicSelectTarget"
	elseif rawAction.ns == "DifficultyVote" and rawAction.name == "Vote" then
		action.kind = "SelectDifficulty"
		action.value = tostring(payload or "")
	elseif rawAction.ns == "ReadyVote" and rawAction.name == "Vote" and payload ~= false then
		action.kind = "StartGame"
	elseif rawAction.ns == "SkipWave" and rawAction.name == "Vote" then
		action.kind = "SkipWaveVote"
		action.value = payload ~= false
	elseif rawAction.ns == "SkipWave" and rawAction.name == "ToggleAutoSkip" then
		action.kind = "SetAutoSkip"
		action.value = payload == true
	elseif rawAction.ns == "Timescale" and rawAction.name == "SetTimescale" then
		action.kind = "SetTimescale"
		action.value = math.clamp(tonumber(payload) or 1, 1, 3)
	else
		return nil
	end
	return action
end
f.f74=function(name)
	if not name then
		return nil, "Select a strategy first."
	end
	local path = f.f63(name)
	if not isfile(path) then
		return nil, "Macro file was not found."
	end
	local okRead, content = pcall(readfile, path)
	if not okRead then
		return nil, content
	end
	local okDecode, data = pcall(g.hs.JSONDecode, g.hs, content)
	if not okDecode then
		return nil, data
	end
	if type(data) ~= "table" or type(data.actions) ~= "table" then
		return nil, "Invalid macro format."
	end
	local normalized = {}
	local skipped = 0
	for _, rawAction in ipairs(data.actions) do
		local action = f.f73(rawAction)
		if action then
			table.insert(normalized, action)
		else
			skipped = skipped + 1
		end
	end
	table.sort(normalized, function(a, b)
		local aSequence = tonumber(a.sequence)
		local bSequence = tonumber(b.sequence)
		if aSequence and bSequence and aSequence ~= bSequence then
			return aSequence < bSequence
		end
		return (tonumber(a.time) or 0) < (tonumber(b.time) or 0)
	end)
	local macroVersion = tonumber(data.version) or 0
	for _, action in ipairs(normalized) do
		if action.kind == "SelectDifficulty" then
			action.phase = "DIFFICULTY"
			action.wave = 0
			action.waveTime = nil
		elseif action.kind == "StartGame" then
			action.phase = "READY"
			action.wave = 0
			action.waveTime = nil
		elseif macroVersion < 9 then

			action.timingLegacy = true
			action.waveTime = nil
			if type(action.condition) == "table" then
				action.condition.legacyTiming = true
			end
		end
	end
	local hasStartGame = false
	local hasDifficulty = false
	for _, action in ipairs(normalized) do
		if action.kind == "StartGame" then
			hasStartGame = true
		elseif action.kind == "SelectDifficulty" then
			hasDifficulty = true
		end
	end
	if hasDifficulty and not hasStartGame then
		local insertIndex = #normalized + 1
		for index, action in ipairs(normalized) do
			local wave = tonumber(action.wave) or 0
			if action.kind == "SetTimescale" or action.kind == "SkipWaveVote" or wave > 1 then
				insertIndex = index
				break
			end
		end
		table.insert(normalized, insertIndex, {
			kind = "StartGame",
			phase = "READY",
			wave = 0,
			migrated = true,
		})
		u.log("[RUN] Added missing StartGame to legacy macro.")
	end
	for index, action in ipairs(normalized) do
		action.sequence = index
	end
	data.actions = normalized
	if skipped > 0 then
		u.log(string.format("[RUN] Ignored %d unsupported actions.", skipped))
	end
	return data
end
t.k={
	PlaceTower = true,
	UpgradeTower = true,
	SellTower = true,
	SetTargetMode = true,
	TriggerAction = true,
	ChanceSelectCard = true,
	MimicSelectTarget = true,
	SkipWaveVote = true,
	SetAutoSkip = true,
	SetTimescale = true,
}
t.p={PlaceTower=true,UpgradeTower=true,SellTower=true,SetTargetMode=true}
t.run={
	active = false,
	generation = 0,
	currentIndex = 0,
	waitingReason = nil,
	matchSeenRunning = false,
}
function t.run:isActive(token)
	return self.active and not s.un and token == self.generation
end
function t.run:setWaiting(reason)
	if self.waitingReason == reason then
		return
	end
	self.waitingReason = reason
	f.f46(reason)
	if reason then
		u.log("[RUN] " .. reason)
	end
end
function t.run:stop(reason)
	if not self.active then
		return
	end
	self.generation = self.generation + 1
	self.active = false
	self.waitingReason = nil
	self.currentIndex = 0
	self.matchSeenRunning = false
	f.f48()
	f.f17(0)
	if u.run then
		pcall(function()
			u.run:Set(false, true)
		end)
	end
	if reason then
		u.log("[RUN] Stopped: " .. reason)
	end
end
function t.run:waitUntil(token, predicate, interval, timeout)
	local started = os.clock()
	local nextWaitLog = started + c.wli
	interval = interval or 0.1
	while self:isActive(token) do
		local ok, result = pcall(predicate)
		if ok and result then
			return true
		end
		local now = os.clock()
		if timeout and now - started >= timeout then
			return false
		end
		if self.waitingReason and now >= nextWaitLog then
			u.log("[RUN] Still " .. string.lower(self.waitingReason))
			nextWaitLog = now + c.wli
		end
		task.wait(interval)
	end
	return false
end
function t.run:waitForReplayWaveReset(token)
	if not t.r.awaitingWaveReset then
		return true
	end
	if f.f21() <= 1 then
		t.r.awaitingWaveReset = false
		return true
	end
	self:setWaiting("Waiting for replay wave reset to W1")
	local reached = self:waitUntil(token, function()
		return f.f21() <= 1
	end, 0.04, 10)
	self:setWaiting(nil)
	if reached then
		t.r.awaitingWaveReset = false
		u.log("[REPLAY] Wave reset confirmed before macro gameplay actions.")
	end
	return reached
end
function t.run:waitForGameplay(token, timeout)
	if f.f31() then
		self.matchSeenRunning = true
		return self:waitForReplayWaveReset(token)
	end
	self:setWaiting("Waiting for GAME START packet")
	local reached = self:waitUntil(token, f.f31, 0.08, timeout or 120)
	self:setWaiting(nil)
	if reached then
		self.matchSeenRunning = true
		return self:waitForReplayWaveReset(token)
	end
	return false
end
function t.run:waitForSchedule(token, context, action)
	local targetWave = tonumber(action.wave) or 0
	local targetWaveTime = f.f37(action)
	local phase = tostring(action.phase or "")
	if phase == "DIFFICULTY" or action.kind == "SelectDifficulty" then
		return self:isActive(token)
	elseif phase == "READY" or action.kind == "StartGame" then
		return self:isActive(token)
	end
	if t.k[action.kind] and not self:waitForGameplay(token, 120) then
		return false
	end
	if targetWave > 0 and f.f21() < targetWave then
		self:setWaiting(string.format("Waiting for wave %d for action #%d", targetWave, tonumber(action.sequence) or 0))
		local reached = self:waitUntil(token, function()
			return f.f21() >= targetWave
		end, 0.08)
		self:setWaiting(nil)
		if not reached then
			return false
		end
	end
	if phase == "BETWEEN" and targetWave > 0 then
		self:setWaiting(string.format("Waiting for between-wave phase W%d", targetWave))
		local reachedBetween = self:waitUntil(token, function()
			local wave = f.f21()
			return wave > targetWave or (wave == targetWave and t.g.waveActive == false and f.f31())
		end, 0.05)
		self:setWaiting(nil)
		if not reachedBetween then
			return false
		end
	elseif phase == "WAVE" and targetWave > 0 then
		self:setWaiting(string.format("Waiting for active wave %d", targetWave))
		local reachedWave = self:waitUntil(token, function()
			local wave = f.f21()
			return wave > targetWave or (wave == targetWave and t.g.waveActive == true)
		end, 0.04)
		self:setWaiting(nil)
		if not reachedWave then
			return false
		end
	end
	if phase == "WAVE" and targetWaveTime ~= nil and targetWave > 0 and action.timingLegacy ~= true then
		self:setWaiting(string.format(
			"Waiting for server clock %.2fs in wave %d",
			targetWaveTime,
			targetWave
		))
		local reachedTime = self:waitUntil(token, function()
			local wave = f.f21()
			if wave > targetWave then
				return true
			end
			if wave ~= targetWave or not t.g.waveActive then
				return false
			end
			local elapsed = f.f32()
			return elapsed ~= nil and elapsed + c.ate >= targetWaveTime
		end, 0.03)
		self:setWaiting(nil)
		if not reachedTime then
			return false
		end
	end
	return self:isActive(token)
end
function t.run:waitForEventCondition(token, action)
	local condition = action.condition
	if type(condition) ~= "table" then
		return true
	end
	local targetWave = tonumber(action.wave) or 0
	local targetWaveTime = tonumber(condition.waveTime)
	local conditionType = condition.type
	local legacyTiming = action.timingLegacy == true or condition.legacyTiming == true
	if conditionType == "EnemyScene" and u.enemy and u.enemy.value == false then
		conditionType = "WaveTimer"
	end
	if legacyTiming and conditionType == "WaveTimer" then

		return true
	end
	self:setWaiting(string.format(
		"Waiting for %s%s",
		tostring(conditionType),
		targetWave > 0 and (" in W" .. tostring(targetWave)) or ""
	))
	while self:isActive(token) do
		local currentWave = f.f21()
		if targetWave > 0 and currentWave < targetWave then
			task.wait(0.08)
			continue
		elseif targetWave > 0 and currentWave > targetWave then
			self:setWaiting(nil)
			return false, "Required event wave already passed"
		end
		if conditionType == "WaveTimer" then
			if targetWaveTime == nil then
				self:setWaiting(nil)
				return true
			end
			local elapsed = f.f32()
			if elapsed ~= nil and elapsed >= targetWaveTime then
				self:setWaiting(nil)
				return true
			end
		elseif conditionType == "EnemyScene" then
			local matches, ratio = f.f50(condition.enemies)
			if matches then
				self:setWaiting(nil)
				u.log(string.format("[RUN] Enemy scene matched (%.0f%%)", ratio * 100))
				return true
			end


			if not legacyTiming and targetWaveTime ~= nil then
				local elapsed = f.f32()
				if elapsed ~= nil and elapsed > targetWaveTime + c.etl then
					self:setWaiting(nil)
					return false, "Enemy scene window expired"
				end
			end
		else
			self:setWaiting(nil)
			return true
		end
		task.wait(0.06)
	end
	self:setWaiting(nil)
	return false, "Cancelled"
end
function t.run:waitForCash(token, amount)
	amount = math.max(0, math.floor(tonumber(amount) or 0))
	if amount == 0 or f.f51() >= amount then
		return true
	end
	self:setWaiting(string.format("Waiting for $%d (current $%d)", amount, f.f51()))
	local reached = self:waitUntil(token, function()
		return f.f51() >= amount
	end, 0.2)
	self:setWaiting(nil)
	return reached
end
function t.run:invoke(endpoint, input, token, attempts)
	local lastError = "Rejected"
	attempts = math.max(1, math.floor(tonumber(attempts) or 3))
	for attempt = 1, attempts do
		if not self:isActive(token) then
			return false, "Cancelled"
		end
		local ok, result = pcall(endpoint.invoke, input)
		if ok and f.f66(result) then
			return true, result
		end
		if ok and type(result) == "table" then
			lastError = tostring(result.FailReason or result.Error or "Rejected")
		elseif ok then
			lastError = "Rejected"
		else
			lastError = tostring(result)
		end
		if attempt < attempts then
			task.wait(math.min(c.ard * attempt, 1.5))
		end
	end
	return false, lastError
end
function t.run:sendUntil(token, sender, predicate, description, maxAttempts)
	maxAttempts = math.max(1, math.floor(tonumber(maxAttempts) or c.arl))
	local lastError
	self:setWaiting(description)
	for _ = 1, maxAttempts do
		if not self:isActive(token) then
			self:setWaiting(nil)
			return false, "Cancelled"
		end
		local okPredicate, already = pcall(predicate)
		if okPredicate and already then
			self:setWaiting(nil)
			return true
		end
		local okSend, sendError = pcall(sender)
		if not okSend then
			lastError = tostring(sendError)
		end
		local confirmed = self:waitUntil(token, predicate, 0.1, c.ard)
		if confirmed then
			self:setWaiting(nil)
			return true
		end
	end
	self:setWaiting(nil)
	return false, lastError or (description .. " was not confirmed")
end
function t.run:waitForNewTower(token, towerID, position, beforeUIDs)
	local placed
	self:waitUntil(token, function()
		placed = f.f61(position, towerID, beforeUIDs)
		return placed ~= nil
	end, 0.1, 8)
	return placed
end
function t.run:getTargetByLocator(towerRef, towerID, towerPos, context, token, allowAnyOwner)
	if towerRef then
		local uid = context.towerRefs[towerRef]
		local snapshot = uid and f.f57(uid)
		if snapshot then
			return snapshot
		end
		context.towerRefs[towerRef] = nil
	end
	local position = f.f20(towerPos)
	if typeof(position) == "CFrame" then
		position = position.Position
	end
	if typeof(position) ~= "Vector3" then
		return nil
	end
	local key = f.f60(towerID, position)
	local keyCache = allowAnyOwner == true and context.anyTowerKeys or context.towerKeys
	if key then
		local cachedUID = keyCache[key]
		local cached = cachedUID and f.f57(cachedUID)
		local ownerAllowed = cached and (allowAnyOwner == true or cached.playerId == nil or cached.playerId == g.lp.UserId)
		if cached and ownerAllowed and (not towerID or cached.towerID == towerID) then
			if towerRef then
				context.towerRefs[towerRef] = cached.uid
			end
			return cached
		end
		keyCache[key] = nil
	end
	local found
	self:waitUntil(token, function()
		found = f.f61(position, towerID, nil, allowAnyOwner == true)
		return found ~= nil
	end, 0.12, 7)
	if not found then
		return nil
	end
	if towerRef then
		context.towerRefs[towerRef] = found.UID
	end
	if key then
		keyCache[key] = found.UID
	end
	return f.f57(found.UID)
end
function t.run:getTarget(action, context, token)
	return self:getTargetByLocator(action.towerRef, action.towerID, action.towerPos, context, token)
end
function t.run:setAutoSkipState(token, desired, maxAttempts)
	desired = desired == true
	return self:sendUntil(token, function()
		g.bn.SkipWave.ToggleAutoSkip.send(desired)
	end, function()
		return g.lp:GetAttribute("AutoSkip") == desired
	end, "Waiting for Auto Skip confirmation", maxAttempts or 5)
end
function t.run:setTimescaleState(token, desired, maxAttempts)
	desired = math.clamp(math.floor(tonumber(desired) or 1), 1, 3)
	return self:sendUntil(token, function()
		g.bn.Timescale.SetTimescale.send(desired)
	end, function()
		return tonumber(g.ri:GetAttribute("Timescale")) == desired
	end, "Waiting for timescale x" .. tostring(desired), maxAttempts or 5)
end
function t.run:applyInitialState(token, context)
	if context.initialStateApplied then
		return
	end
	context.initialStateApplied = true
	local initialState = context.initialState
	if type(initialState) ~= "table" then
		return
	end
	if initialState.autoSkip ~= nil then
		local ok, err = self:setAutoSkipState(token, initialState.autoSkip == true, 4)
		if not ok and self:isActive(token) then
			u.log("[RUN] Initial Auto Skip was not applied: " .. tostring(err))
		end
	end
	if initialState.timescale ~= nil and self:isActive(token) then
		local ok, err = self:setTimescaleState(token, initialState.timescale, 4)
		if not ok and self:isActive(token) then
			u.log("[RUN] Initial timescale was not applied: " .. tostring(err))
		end
	end
end
function t.run:waitForTowerActionReady(token, uid, timeout)
	local function ready()
		local ok, cooldownEnd = pcall(function()
			return g.tc:GetActionCooldownEnd(uid)
		end)
		if not ok or cooldownEnd == nil then
			return true
		end
		return tonumber(cooldownEnd) == nil or cooldownEnd <= g.tm:GetTime() + 0.02
	end
	if ready() then
		return true
	end
	self:setWaiting("Waiting for tower ability cooldown")
	local reached = self:waitUntil(token, ready, 0.04, timeout or 30)
	self:setWaiting(nil)
	return reached
end
function t.run:waitForAbilityPrompt(token, promptMap, uid, label)
	if promptMap[uid] ~= nil then
		return true
	end
	self:setWaiting("Waiting for " .. tostring(label) .. " server prompt")
	local reached = self:waitUntil(token, function()
		return promptMap[uid] ~= nil
	end, 0.03, c.apt)
	self:setWaiting(nil)
	return reached
end
function t.run:executeAction(action, token, context)
	local v0=tostring(action.phase or "")=="READY" and t.p[action.kind]==true
	if t.k[action.kind] and not v0 then
		if not self:waitForGameplay(token,120) then return false,"Gameplay did not start" end
		self:applyInitialState(token,context)
	end
	if not self:waitForSchedule(token, context, action) then
		return false, "Cancelled"
	end
	local conditionOk, conditionError = self:waitForEventCondition(token, action)
	if not conditionOk then
		return false, conditionError
	end
	if action.kind == "SelectDifficulty" then
		if type(action.value)~="string" or action.value=="" then return false,"Missing difficulty" end
		local v1=tostring(g.ri:GetAttribute("Difficulty") or "")
		if t.g.phase~="DIFFICULTY" then
			if t.g.phase=="READY" or f.f31() then
				if v1=="" or v1==action.value then return true,"Difficulty phase passed" end
				return false,"Replay started with difficulty "..v1
			end
			self:setWaiting("Waiting for difficulty vote phase")
			local v2=self:waitUntil(token,function() return t.g.phase=="DIFFICULTY" or t.g.phase=="READY" or f.f31() end,.08,45)
			self:setWaiting(nil)
			if not v2 then return false,"Difficulty phase was not available" end
			if t.g.phase~="DIFFICULTY" then
				v1=tostring(g.ri:GetAttribute("Difficulty") or "")
				if v1=="" or v1==action.value then return true,"Difficulty phase passed" end
				return false,"Replay started with difficulty "..v1
			end
		end
		if t.g.dv==t.g.di and t.g.localDifficultyVote==action.value then return true,"Already voted this cycle" end
		local v2,v3=self:sendUntil(token,function()
			t.g.ds=t.g.di;t.g.dsv=action.value
			g.bn.DifficultyVote.Vote.send(action.value)
		end,function()
			if t.g.dv==t.g.di and t.g.localDifficultyVote==action.value then return true end
			return t.g.ds==t.g.di and t.g.dsv==action.value and (t.g.phase=="READY" or f.f31())
		end,"Waiting for difficulty "..action.value,c.arl)
		return v2,v2 and nil or (v3 or "Difficulty vote was not confirmed")
	elseif action.kind == "StartGame" then
		if f.f31() then t.run.matchSeenRunning=true return true,"Game already started" end
		if t.g.phase~="READY" then
			self:setWaiting("Waiting for READY phase")
			local v1=self:waitUntil(token,function() return t.g.phase=="READY" or f.f31() end,.08,60)
			self:setWaiting(nil)
			if not v1 then return false,"Ready phase was not available" end
		end
		if f.f31() then t.run.matchSeenRunning=true return true,"Game already started" end
		if t.g.ri>0 and t.g.rv==t.g.ri then return true,"Already voted ready this cycle" end
		local v1,v2=self:sendUntil(token,function()
			t.g.rv=t.g.ri;t.g.rat=os.clock()
			g.bn.ReadyVote.Vote.send(true)
		end,function()
			if f.f31() then return true end
			return t.g.rv==t.g.ri and os.clock()-t.g.rat>.08 and g.lp:GetAttribute("Ready")==true
		end,"Waiting for Ready confirmation",c.arl)
		if f.f31() then t.run.matchSeenRunning=true end
		if not v1 and t.g.rv==t.g.ri then return true,"Ready vote sent" end
		return v1,v1 and nil or (v2 or "Start Game was not confirmed")
	elseif action.kind == "PlaceTower" then
		local payload = f.f20(action.payload)
		if type(payload) ~= "table" then
			payload = {}
		end
		payload.TowerID = payload.TowerID or action.towerID
		payload.Position = payload.Position or f.f20(action.towerPos)
		payload.UpVector = payload.UpVector or Vector3.new(0, 1, 0)
		payload.Rotation = math.clamp(math.floor(tonumber(payload.Rotation) or 0), 0, 65535)
		if type(payload.TowerID) ~= "string" or typeof(payload.Position) ~= "Vector3" then
			return false, "Invalid placement data"
		end
		local existing = f.f61(payload.Position, payload.TowerID)
		if existing then
			if action.towerRef then
				context.towerRefs[action.towerRef] = existing.UID
			end
			local existingKey = f.f60(payload.TowerID, payload.Position)
			if existingKey then
				context.towerKeys[existingKey] = existing.UID
			end
			return true, "Already placed"
		end
		if not self:waitForCash(token, f.f54(payload.TowerID)) then
			return false, "Cancelled"
		end
		local beforeUIDs = {}
		for uid in pairs(f.f56()) do
			beforeUIDs[uid] = true
		end
		local ok, result = self:invoke(g.bn.Towers.PlaceTower, payload, token, 4)
		if not ok then
			return false, result
		end
		local placed = self:waitForNewTower(token, payload.TowerID, payload.Position, beforeUIDs)
		if not placed then
			placed = f.f61(payload.Position, payload.TowerID)
		end
		if not placed then
			return false, "Tower replication timed out"
		end
		if action.towerRef then
			context.towerRefs[action.towerRef] = placed.UID
		end
		local key = f.f60(payload.TowerID, payload.Position)
		if key then
			context.towerKeys[key] = placed.UID
		end
		return true
	elseif action.kind == "SkipWaveVote" then
		g.bn.SkipWave.Vote.send(action.value ~= false)
		return true
	elseif action.kind == "SetAutoSkip" then
		return self:setAutoSkipState(token, action.value == true, 5)
	elseif action.kind == "SetTimescale" then
		return self:setTimescaleState(token, action.value, 5)
	end
	local target = self:getTarget(action, context, token)
	if not target then
		if action.kind == "SellTower" then
			return true, "Already sold"
		end
		return false, "Tower was not found"
	end
	if action.kind == "UpgradeTower" then
		local targetLevel = tonumber(action.targetLevel) or (target.upgrade + 1)
		while target.upgrade < targetLevel do
			local nextLevel = target.upgrade + 1
			local cost = f.f55(target, nextLevel)
			if not self:waitForCash(token, cost) then
				return false, "Cancelled"
			end
			local ok, result = self:invoke(g.bn.Towers.UpgradeTower, target.uid, token, 4)
			if not ok then
				return false, result
			end
			local replicated = self:waitUntil(token, function()
				local updated = f.f57(target.uid)
				return updated and updated.upgrade >= nextLevel
			end, 0.1, 5)
			target = f.f57(target.uid) or target
			if not replicated or target.upgrade < nextLevel then
				return false, "Upgrade replication timed out"
			end
		end
		return true
	elseif action.kind == "SellTower" then
		local soldUID = target.uid
		local ok, result = self:invoke(g.bn.Towers.SellTower, soldUID, token, 3)
		if not ok then
			return false, result
		end
		local removed = self:waitUntil(token, function()
			return f.f57(soldUID) == nil
		end, 0.1, 5)
		if not removed then
			return false, "Sell replication timed out"
		end
		if action.towerRef then
			context.towerRefs[action.towerRef] = nil
		end
		local key = f.f60(action.towerID, action.towerPos)
		if key then
			context.towerKeys[key] = nil
		end
		return true
	elseif action.kind == "SetTargetMode" then
		if type(action.targetMode) ~= "string" then
			return false, "Missing target mode"
		end
		if target.targetMode == action.targetMode then
			return true, "Already set"
		end
		return self:sendUntil(token, function()
			g.bn.Towers.SetTargetMode.send({ UID = target.uid, TargetMode = action.targetMode })
		end, function()
			local updated = f.f57(target.uid)
			return updated and updated.targetMode == action.targetMode
		end, "Waiting for target mode " .. action.targetMode, 5)
	elseif action.kind == "TriggerAction" then
		if not self:waitForTowerActionReady(token, target.uid, 30) then
			return false, "Ability cooldown did not become ready"
		end
		if target.towerID == "HighRoller" then
			t.b.chancePrompts[target.uid] = nil
		elseif target.towerID == "Mimic" then
			t.b.mimicPrompts[target.uid] = nil
		end
		return self:invoke(g.bn.Towers.TriggerAction, target.uid, token, 4)
	elseif action.kind == "ChanceSelectCard" then
		if target.towerID ~= "HighRoller" then
			return false, "Recorded Chance card target is not Chance"
		end
		if not self:waitForAbilityPrompt(token, t.b.chancePrompts, target.uid, "Chance cards") then
			return false, "Chance card prompt did not arrive"
		end
		t.b.chancePrompts[target.uid] = nil
		local ok, result = self:invoke(g.bn.EntitySpecial.HighRoller_SelectCard, {
			Index = math.max(1, math.floor(tonumber(action.cardIndex) or 1)),
			TowerUID = target.uid,
		}, token, 4)
		if ok and type(result) == "table" and action.cardName and result.Name and result.Name ~= action.cardName then
			u.log(string.format("[RUN] Chance card changed by RNG: recorded %s, replay got %s", tostring(action.cardName), tostring(result.Name)))
		end
		return ok, result
	elseif action.kind == "MimicSelectTarget" then
		if not self:waitForAbilityPrompt(token, t.b.mimicPrompts, target.uid, "Body Swap selection") then
			return false, "Body Swap selection prompt did not arrive"
		end
		local targetTower = self:getTargetByLocator(
			action.targetTowerRef,
			action.targetTowerID,
			action.targetTowerPos,
			context,
			token,
			true
		)
		if not targetTower then
			return false, "Mimic target tower was not found"
		end
		local selectionCallback = u.hov and u.hov()
		if not selectionCallback then
			return false, "Body Swap game selection callback is unavailable"
		end
		t.b.mimicPrompts[target.uid] = nil
		local callbackOk, callbackError = pcall(selectionCallback, targetTower.uid)
		if not callbackOk then
			return false, "Body Swap callback failed: " .. tostring(callbackError)
		end

		local playerGui = g.lp:FindFirstChildOfClass("PlayerGui")
		local closed = self:waitUntil(token, function()
			local selectionGui = playerGui and playerGui:FindFirstChild("MimicSelection")
			return selectionGui == nil or selectionGui.Enabled == false
		end, 0.05, 6)
		if not closed then
			return false, "Body Swap selection UI did not close"
		end
		return true
	end
	return false, "Unsupported action: " .. tostring(action.kind)
end
function t.run:run_macro(macroData)
	if self.active or s.un then
		return
	end
	if t.rec.active then
		f.f16("Runner", "Stop recording before running a macro.")
		if u.run then
			u.run:Set(false, true)
		end
		return
	end
	if type(macroData) ~= "table" or type(macroData.actions) ~= "table" or #macroData.actions == 0 then
		f.f16("Runner", "This strategy has no supported actions.")
		if u.run then
			u.run:Set(false, true)
		end
		return
	end
	local macroMap = type(macroData.map) == "string" and macroData.map or nil
	local currentMap = g.ri:GetAttribute("Map")
	if u.map and u.map.value ~= false and macroMap and type(currentMap) == "string" and currentMap ~= "" and macroMap ~= currentMap then
		local message = string.format("Macro map is %s, current map is %s.", macroMap, currentMap)
		u.log("[RUN] " .. message)
		f.f16("Runner map mismatch", message, 7)
		if u.run then
			u.run:Set(false, true)
		end
		return
	end
	self.generation = self.generation + 1
	local token = self.generation
	self.active = true
	self.currentIndex = 0
	self.waitingReason = nil
	self.matchSeenRunning = f.f31()
	f.f17(2)
	s.rp = 0
	s.rrp = -1
	f.f44(macroData.actions)
	u.log(string.format("[RUN] Started %s (%d actions)", macroData.name or u.sel or "Macro", #macroData.actions))
	f.f16("Runner", "Strategy started.")
	task.spawn(function()
		local threadOk, threadError = xpcall(function()
			local context = {
				towerRefs = {},
				towerKeys = {},
				anyTowerKeys = {},
				initialState = macroData.initialState,
				initialStateApplied = false,
			}
			for index, action in ipairs(macroData.actions) do
				self.currentIndex = index
				f.f45(index)
				if not self:isActive(token) then
					return
				end
				local callOk, actionOk, actionResult = pcall(self.executeAction, self, action, token, context)
				if not callOk then
					f.f47(index, false)
					u.log(string.format("[RUN] #%d crashed: %s", index, tostring(actionOk)))
					if not u.stop or u.stop.value ~= false then
						self:stop("Action crashed")
						return
					end
				elseif not actionOk then
					f.f47(index, false)
					u.log(string.format("[RUN] #%d failed: %s", index, tostring(actionResult)))
					if not u.stop or u.stop.value ~= false then
						self:stop("Action failed")
						return
					end
				else
					f.f47(index, true)
					u.log(string.format("[RUN] #%d %s", index, f.f36(action)))
				end
				s.rp = index
				task.wait(0.03)
			end
			if token ~= self.generation then
				return
			end
			self.active = false
			self.waitingReason = nil
			self.currentIndex = 0
			f.f48()
			f.f17(0)
			if u.run then
				pcall(function()
					u.run:Set(false, true)
				end)
			end
			u.log("[RUN] Finished.")
			if f.f1(u.rep) then f.f90("PLAYING","macro finished") end
			f.f16("Runner","Strategy finished.")
		end, function(err)
			return tostring(err)
		end)
		if not threadOk then
			u.log("[RUN] Worker crashed: " .. tostring(threadError))
			if self:isActive(token) then
				self:stop("Runner worker crashed")
			end
		end
	end)
end
f.f75=function()
	local macroData, err = f.f74(u.sel)
	if not macroData then
		u.log("[RUN] Load failed: " .. tostring(err))
		f.f16("Runner error", tostring(err), 6)
		if u.run then
			u.run:Set(false, true)
		end
		return false
	end
	t.run:run_macro(macroData)
	return t.run.active
end
f.f76=function()
	local inGame = workspace:FindFirstChild("InGame")
	local enemies = inGame and inGame:FindFirstChild("Enemies")
	return enemies ~= nil and #enemies:GetChildren() > 0
end
f.f77=function(tower)
	return tower ~= nil and (tower.PlayerId == nil or tower.PlayerId == g.lp.UserId)
end
f.f78=function(tower)
	return tower and tower.TowerEntry and tower.TowerEntry.ItemID or nil
end
f.f79=function(tower)
	if not tower or not t.g.gameStarted or not t.g.waveActive then
		return false
	end
	if g.ri:GetAttribute("ReadyVoteActive") == true then
		return false
	end
	local ok, cooldownEnd = pcall(function()
		return g.tc:GetActionCooldownEnd(tower.UID)
	end)
	if not ok or cooldownEnd == nil then
		return true
	end
	return tonumber(cooldownEnd) == nil or cooldownEnd <= g.tm:GetTime() + 0.02
end
f.f80=function(tower, label)
	local uid = tower and tower.UID
	if not uid then
		return false
	end
	local now = os.clock()
	if now - (t.a.lastTriggerByUID[uid] or 0) < c.aar then
		return false
	end
	t.a.lastTriggerByUID[uid] = now
	local ok, result = pcall(function()
		return g.bn.Towers.TriggerAction.invoke(uid)
	end)
	if ok and f.f66(result) then
		u.log(string.format("[AUTO] %s triggered on UID %s", tostring(label), tostring(uid)))
		return true
	end
	local reason = ok and (type(result) == "table" and (result.FailReason or result.Error) or "Rejected") or result
	u.log(string.format("[AUTO] %s rejected on UID %s: %s", tostring(label), tostring(uid), tostring(reason)))
	return false
end
f.f81=function(tower)
	if tower and tower.TraitID == "ExtraCard" then
		return 4
	end
	return 3
end
f.f82=function(tower)
	local count = f.f81(tower)
	local mode = t.a.chanceCardMode
	if mode == "First" then
		return 1
	elseif mode == "Last" then
		return count
	end
	return math.random(1, count)
end
f.f83=function(towerUID)
	if t.rec.active or t.run.active or not f.f1(u.chance) then
		return
	end
	local tower = f.f57(towerUID)
	local liveTower = g.tc:GetTower(towerUID)
	if not tower or not liveTower or tower.towerID ~= "HighRoller" then
		return
	end
	local index = f.f82(liveTower)
	local ok, result = pcall(function()
		return g.bn.EntitySpecial.HighRoller_SelectCard.invoke({Index = index, TowerUID = towerUID})
	end)
	if ok then
		t.b.chancePrompts[towerUID] = nil
		local cardName = type(result) == "table" and result.Name or nil
		u.log(string.format("[AUTO] Chance UID %s picked card #%d%s", tostring(towerUID), index, cardName and (" — " .. tostring(cardName)) or ""))
	else
		u.log(string.format("[AUTO] Chance card select failed for UID %s: %s", tostring(towerUID), tostring(result)))
	end
end
f.f84=function(tower)
	local stats = tower and tower.TowerStats or nil
	if type(stats) ~= "table" then
		return 0
	end
	local damage = tonumber(stats.Damage) or 0
	local cooldown = tonumber(stats.Cooldown) or 0
	if cooldown > 0 then
		return damage / cooldown
	end
	return damage
end
f.f85=function(mimicUID)
	local best
	local bestScore = -math.huge
	local mode = t.a.bodySwapMode
	for uid, tower in pairs(f.f56()) do
		if uid ~= mimicUID and tower and not tower.MimicOriginal and tower.TowerEntry and tower.TowerEntry.CanBeMimiced == true then
			local allowed = true
			if mode == "Best DPS (mine)" and not f.f77(tower) then
				allowed = false
			end
			if allowed then
				local dps = f.f84(tower)
				local upgrade = tonumber(tower.Upgrade) or 1
				local score
				if mode == "Highest upgrade" then
					score = upgrade * 1000000 + dps
				else
					score = dps * 1000 + upgrade
				end
				if score > bestScore then
					bestScore = score
					best = tower
				end
			end
		end
	end
	return best
end
f.f86=function()
	return (debug and type(debug.getupvalue) == "function")
		or type(getupvalue) == "function"
		or type(getupvalues) == "function"
end
u.hov = function()
	if type(getupvalues) == "function" then
		local ok, values = pcall(getupvalues, g.hc.SetSelectionCallback)
		if ok and type(values) == "table" then
			for _, value in pairs(values) do
				if type(value) == "function" then
					return value
				end
			end
		end
	end
	local getter = nil
	if debug and type(debug.getupvalue) == "function" then
		getter = debug.getupvalue
	elseif type(getupvalue) == "function" then
		getter = getupvalue
	end
	if not getter then
		return nil
	end
	for index = 1, 6 do
		local packed = table.pack(pcall(getter, g.hc.SetSelectionCallback, index))
		if packed[1] then
			for resultIndex = 2, packed.n do
				if type(packed[resultIndex]) == "function" then
					return packed[resultIndex]
				end
			end
		end
	end
	return nil
end
f.f87=function(mimicUID)
	if t.rec.active or t.run.active or not f.f1(u.mimic) then
		return
	end
	local mimic = g.tc:GetTower(mimicUID)
	if not mimic or not f.f77(mimic) or f.f78(mimic) ~= "Mimic" then
		return
	end
	local target = f.f85(mimicUID)
	if not target then
		u.log("[AUTO] Body Swap has no valid target.")
		return
	end

	local selectionCallback = u.hov()
	if not selectionCallback then
		u.log("[AUTO] Body Swap selection callback unavailable; leaving selection manual.")
		return
	end
	local ok, err = pcall(selectionCallback, target.UID)
	if ok then
		t.b.mimicPrompts[mimicUID] = nil
		u.log(string.format("[AUTO] Body Swap UID %s selected %s UID %s", tostring(mimicUID), tostring(f.f78(target) or "tower"), tostring(target.UID)))
	else
		u.log("[AUTO] Body Swap target callback failed: " .. tostring(err))
	end
end
f.f88=function()
	if s.un or t.rec.active or t.run.active or not t.g.gameStarted or not t.g.waveActive then
		return
	end
	local now = os.clock()
	if now < t.a.nextScan then
		return
	end
	t.a.nextScan = now + c.asi
	if not f.f76() then
		return
	end
	local autoChance = f.f1(u.chance)
	local autoBodySwap = f.f1(u.mimic)
	if not autoChance and not autoBodySwap then
		return
	end
	if autoBodySwap and not f.f86() then
		if not t.a.bodySwapDebugWarned then
			t.a.bodySwapDebugWarned = true
			u.log("[AUTO] Body Swap needs getupvalue/debug.getupvalue so the game UI can close correctly.")
		end
		autoBodySwap = false
	end
	for _, tower in pairs(f.f56()) do
		if f.f77(tower) and f.f79(tower) then
			local itemID = f.f78(tower)
			if autoChance and itemID == "HighRoller" then
				f.f80(tower, "Chance / Deal Cards")
			elseif autoBodySwap and itemID == "Mimic" and not tower.MimicOriginal then
				f.f80(tower, "Body Swap")
			end
		end
	end
end
f.f89=function()
	if s.un then
		return
	end
	s.un = true
	if t.rec.active then
		t.rec:stop(false)
	end
	t.run:stop("Unloaded")
	for _, connection in ipairs(s.cn) do
		pcall(function()
			connection:Disconnect()
		end)
	end
	table.clear(s.cn)
	for _, disconnect in ipairs(s.nd) do
		pcall(disconnect)
	end
	table.clear(s.nd)
	for _, hook in ipairs(s.hk) do
		if hook.endpoint[hook.method] == hook.wrapper then
			hook.endpoint[hook.method] = hook.original
		end
	end
	table.clear(s.hk)
	if u.w and not u.w.unloaded then pcall(function() u.w:Unload() end) end
	f.f15()
	if env.MoonBetaCleanup == f.f89 then
		env.MoonBetaCleanup = nil
	end
end
env.MoonBetaCleanup = f.f89
f.f72()
do
local v1, v2 = pcall(function()
	return loadstring(game:HttpGet("https://sirius.menu/gen2"))()
end)
if not v1 then
	f.f89()
	error("Moon: UI load failed: " .. tostring(v2))
end
local v3 = v2
u.w = v3:CreateWindow({
	name = "Moon",
	subtitle = "Beta v15",
	icon = 124218764552179,
	showName = "Moon",
	theme = "cobalt",
	configuration = {
		autoSave = true,
		autoLoad = true,
		fileName = "MoonBeta",
		customFolder = c.r,
	},
})
u.w:CreateTag({ text = "discord.gg/moonhub", color = Color3.fromRGB(91, 135, 255) })
local v4 = u.w:CreateTab({ name = "Macro", icon = 124218764552179 })
local v5 = u.w:CreateTab({ name = "Automation", icon = 7734053495 })
local v6 = u.w:CreateTab({ name = "Settings", icon = 7734053495 })
local v16 = u.w:CreateTab({ name = "Action Log", icon = 7734053495 })
f.f39(v16)
f.f40(true)
v4:CreateSection({ name = "Recorder" })
u.mi = v4:CreateInput({
	name = "Macro name",
	description = "The strategy is saved as a JSON file when recording stops.",
	value = "Strategy1",
	placeholder = "Strategy1",
	flag = "MacroName",
})
local v7 = v4:CreateGroup()
u.rec = v7:CreateToggle({
	name = "Record",
	description = "Capture tower actions, ability casts, Chance cards, Body Swap targets, skip votes, and timescale changes.",
	value = false,
	flag = "RecordMacro",
	forgetState = true,
	callback = function(value)
		if value then
			if t.run.active then
				f.f16("Recorder", "Stop the runner first.")
				u.rec:Set(false, true)
				return
			end
			t.rec:start(u.mi and u.mi.value or "Strategy1")
		else
			t.rec:stop(true)
		end
	end,
})
v7:CreateButton({
	name = "Save now",
	callback = function()
		if not t.rec.active then
			f.f16("Recorder", "Recording is not active.")
			return
		end
		u.rec:Set(false)
	end,
})
u.ra = v7:CreateStat({
	name = "Recorded actions",
	description = "Every captured macro action increases this number by one.",
	value = 0,
	suffix = " actions",
	compact = true,
	display = "value",
	changeMode = "absolute",
	numberEasing = false,
})
v4:CreateSection({ name = "Runner" })
local v8 = f.f64()
u.sel = v8[1]
u.md = v4:CreateDropdown({
	name = "Strategy",
	description = "Choose the saved macro to run.",
	options = v8,
	value = u.sel,
	placeholder = "Select a macro",
	flag = "SelectedMacro",
	callback = function(value)
		u.sel = value
	end,
})
local v9 = v4:CreateGroup()
u.run = v9:CreateToggle({
	name = "Run macro",
	description = "Replays every action in recorded order and timing.",
	value = false,
	flag = "RunMacro",
	forgetState = true,
	callback = function(v1)
		if v1 then
			if f.f1(u.rep) then s.ag=s.mg end
			f.f75()
		else
			t.run:stop("Stopped from UI")
		end
	end,
})
v9:CreateButton({ name = "Refresh", callback = f.f65 })
u.ps = v9:CreateStat({
	name = "Progress",
	value = 0,
	compact = true,
	display = "value",
	changeMode = "absolute",
	numberEasing = false,
})
local v10 = v4:CreateGroup()
u.rep = v10:CreateToggle({
	name = "Auto replay",
	description = "Vote Play Again and run the selected macro on the next valid game phase.",
	value = false,
	flag = "AutoRestart",
	callback = function(v1)
		if v1 then
			task.defer(function()
				if f.f98 then f.f98("toggle") end
			end)
		end
	end,
})
u.stop = v10:CreateToggle({
	name = "Stop on error",
	description = "Stop instead of skipping an action that fails.",
	value = true,
	flag = "StopOnError",
})
u.map = v10:CreateToggle({
	name = "Strict map check",
	description = "Block a macro when its saved map does not match the current map.",
	value = true,
	flag = "StrictMapCheck",
})
u.enemy = v10:CreateToggle({
	name = "Enemy sync",
	description = "Use recorded enemy scenes for tower abilities. Disable to fall back to wave timing.",
	value = true,
	flag = "EnemySync",
})
u.st = v10:CreateStat({
	name = "Status",
	value = 0,
	prefix = "",
	suffix = "",
	compact = true,
	display = "value",
	numberEasing = false,
})
v5:CreateSection({ name = "Auto farm" })
local v11 = v5:CreateGroup()
u.jolly = v11:CreateToggle({
	name = "Auto Jolly presents",
	description = "Open Jolly Elf gifts as soon as the server spawns a present.",
	value = false,
	flag = "AutoJollyPresents",
})
u.chance = v11:CreateToggle({
	name = "Auto Chance",
	description = "Use Deal Cards when Chance's real action cooldown is ready and auto-pick a dealt card.",
	value = false,
	flag = "AutoChanceAbility",
})
u.mimic = v11:CreateToggle({
	name = "Auto Body Swap",
	description = "Use Body Swap when ready and let the game's own selection callback choose a target.",
	value = false,
	flag = "AutoBodySwapAbility",
})
u.collect = v11:CreateToggle({
	name = "Auto collect drops",
	description = "Immediately acknowledge/log server-granted boss drops. The game has no separate client Pickup remote.",
	value = true,
	flag = "AutoCollectDrops",
})
u.card = v5:CreateDropdown({
	name = "Chance card",
	description = "Which card slot to pick when Deal Cards opens. ExtraCard trait automatically adds slot 4.",
	options = { "Random", "First", "Last" },
	value = "Random",
	flag = "ChanceCardMode",
	callback = function(value)
		t.a.chanceCardMode = value or "Random"
	end,
})
u.target = v5:CreateDropdown({
	name = "Body Swap target",
	description = "How Moon chooses the tower copied by Body Swap.",
	options = { "Best DPS (any)", "Best DPS (mine)", "Highest upgrade" },
	value = "Best DPS (any)",
	flag = "BodySwapTargetMode",
	callback = function(value)
		t.a.bodySwapMode = value or "Best DPS (any)"
	end,
})
v5:CreateSection({ name = "Reward tracker" })
local v12 = v5:CreateGroup()
u.rd = v12:CreateStat({
	name = "Reward drops",
	value = 0,
	suffix = " drops",
	compact = true,
	display = "value",
	numberEasing = false,
})
u.rp = v12:CreateStat({
	name = "Jolly presents",
	value = 0,
	suffix = " opened",
	compact = true,
	display = "value",
	numberEasing = false,
})
u.rr = v12:CreateStat({
	name = "Trait rerolls gained",
	value = 0,
	prefix = "+",
	compact = true,
	display = "value",
	numberEasing = false,
})
u.rb = v12:CreateStat({
	name = "Boosts gained",
	value = 0,
	prefix = "+",
	compact = true,
	display = "value",
	numberEasing = false,
})
local v13 = v5:CreateGroup()
v13:CreateButton({
	name = "Reward summary",
	callback = f.f13,
})
v13:CreateButton({
	name = "Reset tracker",
	callback = function()
		f.f8(true)
		u.w:Toast({ title = "Reward tracker reset" })
	end,
})
v6:CreateSection({ name = "Interface" })
v6:CreateDropdown({
	name = "Theme",
	options = { "default", "cobalt", "ember", "amethyst", "frost", "rose" },
	value = "cobalt",
	flag = "Theme",
	callback = function(value)
		u.w:ChangeTheme(value)
	end,
})
v6:CreateKeybind({
	name = "Toggle menu",
	value = Enum.KeyCode.RightShift,
	flag = "MenuKeybind",
	callback = function()
		u.w:ToggleHide()
	end,
})
local v14 = v6:CreateGroup()
v14:CreateButton({
	name = "Clear log",
	callback = function()
		table.clear(s.lg)
		pcall(writefile, c.l, "Logs cleared" .. string.char(10))
		u.w:Toast({ title = "Log cleared" })
	end,
})
v14:CreateButton({
	name = "Unload Moon",
	callback = function()
		f.f89()
	end,
})
end
f.f90=function(state, source)
	state = tostring(state or "IDLE")
	source = tostring(source or "unknown")
	if t.r.state ~= state or t.r.lastSource ~= source then
		t.r.state = state
		t.r.lastSource = source
		u.log(string.format("[REPLAY] %s ← %s (cycle %d)", state, source, s.mg))
	end
end
f.f91=function(source)
	if t.r.state == "ENDED" or t.r.state == "VOTED" or t.r.state == "RESULT" or t.r.state == "WAITING_HIDE" then
		t.r.restartAccepted = true
		t.r.awaitingWaveReset = f.f21() > 1
		f.f90("RESTARTING", source)
	end
	if t.r.restartAccepted and f.f21() <= 1 then
		t.r.awaitingWaveReset = false
	end
end
f.f92=function(source, delaySeconds)
	if s.un or s.aq or t.run.active or t.rec.active then
		return
	end
	if not (u.rep and u.rep.value) then
		return
	end
	if s.ag == s.mg then
		return
	end

	if (t.r.state == "ENDED" or t.r.state == "VOTED" or t.r.state == "RESULT" or t.r.state == "WAITING_HIDE")
		and not t.r.restartAccepted
	then
		return
	end
	s.aq = true
	local generation = s.mg
	task.delay(delaySeconds or c.rpd, function()
		s.aq = false
		if s.un or generation ~= s.mg or t.run.active or t.rec.active then
			return
		end
		if not (u.rep and u.rep.value) or s.ag == generation then
			return
		end
		if not u.sel then
			f.f16("Auto replay", "Select a strategy first.")
			return
		end
		u.log("[AUTO] Starting macro from " .. tostring(source or "game state"))
		if u.run then pcall(function() u.run:Set(true,true) end) end
		local v1=f.f75()
		if v1 then
			s.ag=generation
			f.f90("MACRO_RUNNING",source or "game state")
		else
			if u.run then pcall(function() u.run:Set(false,true) end) end
			s.ag=-1
			u.log("[AUTO] Macro start failed; cycle remains retryable.")
		end
	end)
end
f.f93=function(endpoint, callback)
	if not endpoint or type(endpoint.listen) ~= "function" then
		return
	end
	local ok, disconnect = pcall(endpoint.listen, callback)
	if ok and type(disconnect) == "function" then
		table.insert(s.nd, disconnect)
	elseif not ok then
		u.log("[INIT] Packet listener failed: " .. tostring(disconnect))
	end
end
f.f93(g.bn.EntitySpecial and g.bn.EntitySpecial.Elf_SpawnPresent, function(payload)
	if type(payload) == "table" then
		t.w.lastReward = "Jolly present: " .. tostring(payload.RewardInfo or "unknown")
	end
	if t.rec.active or not f.f1(u.jolly) then
		return
	end
	local now = os.clock()
	if now - t.a.lastJollyOpenAt < 0.4 then
		return
	end
	t.a.lastJollyOpenAt = now
	task.delay(0.08, function()
		if s.un or t.rec.active or not f.f1(u.jolly) then
			return
		end
		local ok, err = pcall(function()
			g.bn.EntitySpecial.Elf_OpenGift.send()
		end)
		if ok then
			t.w.presentsOpened = t.w.presentsOpened + 1
			f.f7()
			u.log("[AUTO] Jolly Elf present opened" .. (type(payload) == "table" and payload.RewardInfo and (" — " .. tostring(payload.RewardInfo)) or ""))
		else
			u.log("[AUTO] Jolly Elf present open failed: " .. tostring(err))
		end
	end)
end)
f.f93(g.bn.EntitySpecial and g.bn.EntitySpecial.HighRoller_DealCards, function(towerUID)
	t.b.chancePrompts[towerUID] = { at = os.clock(), gameTime = g.tm:GetTime() }
	u.log(string.format("[ABILITY] Chance cards ready for UID %s", tostring(towerUID)))
	if t.rec.active or t.run.active or not f.f1(u.chance) then
		return
	end
	task.delay(0.05, function()
		if not s.un and not t.run.active then
			f.f83(towerUID)
		end
	end)
end)
f.f93(g.bn.EntitySpecial and g.bn.EntitySpecial.Mimic_EnterSelection, function(mimicUID)
	t.b.mimicPrompts[mimicUID] = { at = os.clock(), gameTime = g.tm:GetTime() }
	u.log(string.format("[ABILITY] Body Swap selection ready for UID %s", tostring(mimicUID)))
	if t.rec.active or t.run.active or not f.f1(u.mimic) then
		return
	end
	task.defer(function()
		if not s.un and not t.run.active then
			f.f87(mimicUID)
		end
	end)
end)
f.f93(g.bn.Drops and g.bn.Drops.Drop, function(payload)
	t.w.dropPackets = t.w.dropPackets + 1
	t.w.lastReward = f.f12(payload)
	f.f7()
	if f.f1(u.collect) then

		u.log("[COLLECT] " .. t.w.lastReward)
	else
		u.log("[DROP] " .. t.w.lastReward)
	end
end)
task.spawn(function()
	local ok = pcall(function()
		g.ds:WaitForLoad()
	end)
	if not ok or s.un then
		return
	end
	f.f9()
	local rerollSignal = g.ds:GetKeyUpdateSignal("TraitRerolls")
	if rerollSignal then
		local connection = rerollSignal:Connect(f.f10)
		table.insert(s.cn, connection)
	end
	local ownedItemsSignal = g.ds:GetKeyUpdateSignal("OwnedItems")
	if ownedItemsSignal then
		local connection = ownedItemsSignal:Connect(f.f11)
		table.insert(s.cn, connection)
	end
end)
f.f25()
f.f94=function(source)
	local v1=os.clock()
	if t.r.state=="ENDED" or t.r.state=="RESULT" or t.r.state=="VOTED" or t.r.state=="WAITING_HIDE" or t.r.state=="RESTARTING" then return end
	if v1-s.me<1 then return end
	s.me=v1;s.mg=s.mg+1;s.aq=false
	t.r.restartVoteSent=false;t.r.restartVoteCount=0;t.r.restartAccepted=false;t.r.awaitingWaveReset=false
	f.f90("ENDED",source or "game end")
	f.f30();table.clear(t.a.lastTriggerByUID);table.clear(t.b.chancePrompts);table.clear(t.b.mimicPrompts);t.a.nextScan=0
	if t.run.active then t.run:stop("Match ended") else t.run.matchSeenRunning=false end
end
f.f95=function(v1)
	local v2=g.lp:FindFirstChildOfClass("PlayerGui")
	local v3=v2 and v2:FindFirstChild("GameUI")
	local v4=v3 and v3:FindFirstChild(v1,true)
	if not v4 then return false end
	while v4 and v4~=v2 do
		if v4:IsA("ScreenGui") and not v4.Enabled then return false end
		if v4:IsA("GuiObject") and not v4.Visible then return false end
		v4=v4.Parent
	end
	return true
end
f.f96=function(v1)
	if s.un or not f.f1(u.rep) or t.rec.active or t.run.active or t.r.restartVoteSent or t.r.restartAccepted then return end
	if not t.r.resultVisible and not f.f95("RoundResult") then return end
	task.delay(c.rvd,function()
		if s.un or not f.f1(u.rep) or t.rec.active or t.run.active or t.r.restartVoteSent or t.r.restartAccepted then return end
		if not t.r.resultVisible and not f.f95("RoundResult") then return end
		local v2,v3=pcall(function() g.bn.RoundResult.VoteForRestart.send(true) end)
		if v2 then
			t.r.restartVoteSent=true
			f.f90("VOTED",v1 or "RoundResult")
			u.log("[AUTO] Play Again vote sent.")
		else
			u.log("[AUTO] Restart vote failed: "..tostring(v3))
		end
	end)
end
f.f97=function(v1)
	t.r.resultVisible=false;t.r.restartAccepted=true;t.r.awaitingWaveReset=f.f21()>1
	t.g.gameStarted=false;t.g.waveActive=false;t.g.syncedWave=nil;t.g.waveStartedAtGameTime=nil;t.g.waveStartedAtServer=nil
	t.g.localDifficultyVote=nil;t.g.dv=0;t.g.ds=0;t.g.dsv=nil;t.g.rv=0;t.g.rat=0
	f.f24("RESTARTING");f.f90("RESTARTING",v1 or "result hidden")
end
f.f98=function(v1)
	if s.un or not f.f1(u.rep) or t.rec.active or t.run.active then return end
	local v2=f.f95("RoundResult")
	if v2 then
		t.r.resultVisible=true
		f.f94("RoundResult snapshot")
		f.f90("RESULT",v1 or "snapshot")
		f.f96(v1 or "snapshot")
		return
	elseif t.r.resultVisible and (t.r.restartVoteSent or t.r.state=="RESULT" or t.r.state=="VOTED" or t.r.state=="WAITING_HIDE") then
		f.f97("RoundResult hidden snapshot")
	end
	local v3=f.f21()
	local v4=g.ri:GetAttribute("WaveActive")==true
	local v5=g.ri:GetAttribute("ReadyVoteActive")==true
	local v6=tostring(g.ri:GetAttribute("Difficulty") or "")
	if f.f95("DifficultyVote") then
		f.f91("difficulty snapshot");f.f26();f.f92(v1 or "difficulty snapshot",c.rpd);return
	end
	if f.f95("ReadyButton") or v5 then
		f.f91("ready snapshot");f.f27();f.f92(v1 or "ready snapshot",c.rpd);return
	end
	if t.r.state=="RESTARTING" then
		if v3<=1 then t.r.awaitingWaveReset=false end
		return
	end
	if v4 or v3>1 then
		t.g.gameStarted=true;t.g.wave=v3;t.g.waveActive=v4
		if v4 then f.f24("WAVE") else f.f24("BETWEEN") end
		return
	end
	if v6=="" then f.f26();f.f92(v1 or "difficulty snapshot",c.rpd);return end
	if t.g.gameStarted and v3<=1 then f.f92(v1 or "game snapshot",.05) end
end
f.f93(g.bn.RoundResult and g.bn.RoundResult.Show,function()
	t.r.resultVisible=true
	f.f94("RoundResult.Show")
	f.f90("RESULT","RoundResult.Show")
	f.f96("RoundResult.Show")
end)
f.f93(g.bn.RoundResult and g.bn.RoundResult.RestartVoteUpdated, function(count)
	t.r.restartVoteCount = tonumber(count) or 0
	u.log(string.format("[REPLAY] Restart votes %d/%d", t.r.restartVoteCount, #g.ps:GetPlayers()))
	if t.r.restartVoteSent and t.r.restartVoteCount >= #g.ps:GetPlayers() then
		f.f90("WAITING_HIDE", "all restart votes")
	end
end)
f.f93(g.bn.RoundResult and g.bn.RoundResult.Hide, function(payload)
	t.r.resultVisible = false
	local revived = type(payload) == "table" and payload.Revived == true
	if revived then
		s.ag = s.mg
		t.r.restartAccepted = false
		t.r.awaitingWaveReset = false
		f.f90("REVIVED", "RoundResult.Hide")
		u.log("[REPLAY] RoundResult hidden because of revive; auto replay suppressed for this cycle.")
		return
	end
	if t.r.state=="ENDED" or t.r.state=="RESULT" or t.r.state=="VOTED" or t.r.state=="WAITING_HIDE" then
		f.f97("RoundResult.Hide")
		u.log("[REPLAY] Server accepted Play Again.")
	end
end)
f.f93(g.bn.DifficultyVote and g.bn.DifficultyVote.Prompt, function()
	f.f91("difficulty prompt")
	f.f26()
	f.f92("difficulty prompt", c.rpd)
end)
f.f93(g.bn.DifficultyVote and g.bn.DifficultyVote.PlayerVoted, function(payload)
	if type(payload)=="table" and payload.Player==g.lp then t.g.localDifficultyVote=payload.Difficulty;t.g.dv=t.g.di end
end)
f.f93(g.bn.Gameplay and g.bn.Gameplay.StartReadyUpPeriod, function()
	f.f91("ready-up prompt")
	f.f27()
	f.f92("ready-up prompt", c.rpd)
end)
f.f93(g.bn.ReadyVote and g.bn.ReadyVote.Show, function()
	f.f91("ready vote")
	f.f27()
	f.f92("ready vote", c.rpd)
end)
f.f93(g.bn.Gameplay and g.bn.Gameplay.GameStarted, function()
	f.f91("Gameplay.GameStarted")
	f.f28()
	t.run.matchSeenRunning = true
	f.f90("PLAYING", "Gameplay.GameStarted")
	u.log("[CLOCK] Gameplay started from Gameplay.GameStarted.")

	f.f92("game started fallback", 0.05)
end)
f.f93(g.bn.Gameplay and g.bn.Gameplay.GameEnded, function()
	f.f94("Gameplay.GameEnded")
end)
f.f93(g.bn.Towers and g.bn.Towers.DestroyAllTowers, function()
	u.log("[REPLAY] Server cleared all towers.")
end)
t.g.wave = f.f21()
table.insert(s.cn, g.ri:GetAttributeChangedSignal("Wave"):Connect(function()
	local wave = f.f21()
	local previousWave = s.pw
	s.pw = wave
	t.g.wave = wave
	if wave < previousWave and wave <= 1 then
		f.f91("wave reset")
		t.r.awaitingWaveReset = false
		u.log(string.format("[REPLAY] Wave reset %d → %d", previousWave, wave))
	end

	if t.g.gameStarted and t.g.waveActive then
		t.g.syncedWave = wave
		t.g.waveStartedAtGameTime = g.tm:GetTime()
		t.g.waveStartedAtServer = f.f23()
		f.f24("WAVE")
	end
end))
table.insert(s.cn, g.ri:GetAttributeChangedSignal("WaveActive"):Connect(function()
	f.f29(g.ri:GetAttribute("WaveActive") == true)
end))
table.insert(s.cn, g.ri:GetAttributeChangedSignal("ReadyVoteActive"):Connect(function()
	if g.ri:GetAttribute("ReadyVoteActive") == true and t.r.state ~= "ENDED" and t.r.state ~= "RESULT" and t.r.state ~= "VOTED" and t.r.state ~= "WAITING_HIDE" and t.r.state ~= "RESTARTING" then
		f.f27()
	end
end))
table.insert(s.cn, g.lp:GetAttributeChangedSignal("AutoSkip"):Connect(function()
	if t.rec.active then
		t.rec:queueAutoSkip(g.lp:GetAttribute("AutoSkip") == true)
	end
end))
table.insert(s.cn, g.run.Heartbeat:Connect(function()
	if s.un then
		return
	end
	local feedNow = os.clock()
	if feedNow>=s.af then s.af=feedNow+c.afr;f.f40(false) end
	if feedNow>=s.ar then s.ar=feedNow+.25;f.f98("poll") end
	f.f88()
	if t.rec.active then
		local now = os.clock()
		if now >= s.hc then
			s.hc = now + 1
			f.f72(true)
		end
		t.rec:flushPending()
	end
	if u.ra and s.rrc~=s.rc and pcall(function() u.ra:Set(s.rc) end) then s.rrc=s.rc end
	if u.ps and s.rrp~=s.rp and pcall(function() u.ps:Set(s.rp) end) then s.rrp=s.rp end
end))
table.insert(s.cn, g.ri:GetAttributeChangedSignal("Running"):Connect(function()
	if f.f22() then
		return
	end
	local generation = s.mg
	task.delay(c.rfg, function()
		if s.un or generation ~= s.mg or f.f22() then
			return
		end
		if t.r.state ~= "ENDED" and t.r.state ~= "RESULT" and t.r.state ~= "VOTED" and t.r.state ~= "WAITING_HIDE" and t.r.state ~= "RESTARTING" then
			if t.g.gameStarted or t.run.matchSeenRunning or f.f21() > 1 then
				f.f94("Running=false fallback")
			end
		end
	end)
end))
f.f65()
task.defer(function() if f.f98 then f.f98("initial") end end)
f.f17(0)
f.f16("Moon Beta","v14 loaded.")
u.log("[INIT] Moon Beta v14 loaded.")
