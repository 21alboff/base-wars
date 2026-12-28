-- LocalScript "HeroAudio" -> StarterPlayerScripts.Client
-- Звуки автоатак, способностей и ультимейтов. Звук включается тем же вызовом, что и эффект (SkillShow зовёт Show.heard),
-- поэтому всегда совпадает с картинкой. Куски файлов описаны в Shared.HeroSounds, их собирает tools/sounds.
-- Пока файл класса не загружен (или id = 0), всё звучит по-старому.

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Bank = require(Shared:WaitForChild("SoundBank"))
local SoundLoader = require(Shared:WaitForChild("SoundLoader"))
local Data = require(Shared:WaitForChild("HeroSounds"))
local Show = require(script.Parent:WaitForChild("SkillShow"))
if not Bank.Enabled then
	return
end

local LOUD = 0.7 -- громкость всех звуков боя: сами куски уже сведены между собой
local OTHERS = 0.55 -- чужие герои тише своего
local NEAR, FAR = 16, 160

local me = Players.LocalPlayer
local ready = {} -- [класс] = SoundId загруженного файла
for class, file in pairs(Data.Files) do
	local id = Bank.assetId(file)
	if id then
		SoundLoader.add("Hero_" .. class, { id }, function(found)
			ready[class] = found
		end, 1)
	end
end

local last = {} -- [имя] = когда играл
local function mine(pos)
	local root = me.Character and me.Character:FindFirstChild("HumanoidRootPart")
	return root ~= nil and (root.Position - pos).Magnitude < 14
end

-- o: volume; skip — сколько секунд начала пропустить; gap — не чаще; important — ультимейт, место в микшере найдётся;
-- follow — звук едет за героем; alive — повторяемый звук держится, пока true
local function play(name, pos, o)
	o = o or {}
	local clip = Data.Clips[name]
	local id = clip and ready[clip[1]]
	local now = os.clock()
	if not id or typeof(pos) ~= "Vector3" or now - (last[name] or -9) < (o.gap or 0.06) or not Bank.audible(pos, FAR) then
		return
	end
	local skip = o.skip or 0
	local from, length = clip[2] + skip, clip[3] - skip
	local slot = Bank.claim(math.min(length, 2), o.important)
	if not slot then
		return
	end
	last[name] = now
	local holder = Instance.new("Attachment")
	holder.WorldPosition = pos
	holder.Parent = workspace.Terrain
	local s = Bank.bind(slot, Instance.new("Sound"))
	s.SoundId = id
	s.Volume = LOUD * (o.volume or 1) * (mine(pos) and 1 or OTHERS)
	s.RollOffMode = Enum.RollOffMode.InverseTapered
	s.RollOffMinDistance, s.RollOffMaxDistance = NEAR, FAR
	s.SoundGroup = SoundService:FindFirstChild("Effects")
	s.PlaybackRegionsEnabled = true
	s.PlaybackRegion = NumberRange.new(from, from + length)
	s.Parent = holder
	local held = clip.hold and o.alive
	if held then
		s.LoopRegion = NumberRange.new(clip[2] + clip.hold[1], clip[2] + clip.hold[2])
		s.Looped = true
	end
	s:Play()
	if not held then
		Debris:AddItem(holder, length + 0.5)
	end
	if held or o.follow then
		task.spawn(function()
			while holder.Parent and (not held or o.alive()) do
				local at = o.follow and o.follow()
				if typeof(at) == "Vector3" then
					holder.WorldPosition = at
				end
				task.wait(0.1)
			end
			if held and holder.Parent then
				Bank.release(s)
				TweenService:Create(s, TweenInfo.new(0.25), { Volume = 0 }):Play()
				Debris:AddItem(holder, 0.3)
			end
		end)
	end
end

local turn = {}
local function nextOf(name, count) -- варианты по кругу, чтобы удар не повторялся один в один
	turn[name] = (turn[name] or 0) % count + 1
	return name .. turn[name]
end

local function placeOf(c)
	local at = c.follow and c.follow()
	return at or c.at or c.center or c.to or c.cf and c.cf.Position or c.from
end

local ULT = { important = true }
local function ult(skip)
	return skip and { important = true, skip = skip } or ULT
end

-- [имя показа] = function(место, c). Доли секунды — сдвиги, с которыми звук собран (tools/sounds/clips.py)
local cues = {
	["mage.Q.A"] = function(at)
		play("MageBlink", at)
	end,
	["mage.Q.B"] = function(at, c)
		play("MageShield", at, { follow = c.follow })
		local untilT = os.clock() + (c.dur or 1) - 0.05
		task.spawn(function() -- щит разбивается, когда пробит или кончился
			while os.clock() < untilT and (not c.alive or c.alive()) do
				task.wait(0.05)
			end
			play("MageShieldBreak", placeOf(c))
		end)
	end,
	["mage.W.A"] = function(at)
		play("MageVortex", at)
	end,
	["mage.W.B"] = function(_, c)
		play("MageArrow", c.from)
	end,
	["mage.W.C"] = function(at, c)
		play("MageEclipse", at, { follow = c.follow })
	end,
	["mage.W.C.shot"] = function(at)
		play(nextOf("MageOrb", 2), at)
	end,
	["mage.R.A"] = function(at)
		play("MageClones", at, ULT)
	end,
	["mage.R.A.end"] = function(at)
		play("MageCloneEnd", at, { gap = 0.3 })
	end,
	["mage.R.B"] = function(at, c)
		if c.late then
			return
		end
		play("ArumagusGather", at, ult(0.15))
		for name, wait in pairs({ ArumagusGrow = 0.46, ArumagusLand = 1.05 }) do
			task.delay(wait, function()
				if not c.alive or c.alive() then
					play(name, placeOf(c), ULT)
				end
			end)
		end
	end,
	["mage.R.B.step"] = function(at)
		play(nextOf("ArumagusStep", 2), at)
	end,
	["mage.R.B.beam"] = function(_, c)
		play("ArumagusBeam", c.from(), { important = true, follow = c.from, alive = c.alive })
	end,
	["mage.R.B.nova"] = function(at)
		play("ArumagusNova", at, ULT)
	end,
	["mage.R.B.field"] = function(at)
		play("ArumagusDrain", at, ULT)
	end,
	["mage.R.B.pull"] = function(at)
		play("ArumagusBoom", at, ULT)
	end,
	["rogue.Q.A"] = function(_, c)
		play("RogueDash", c.to or placeOf(c))
	end,
	["rogue.Q.B"] = function(at)
		play("RogueSmoke", at)
	end,
	["rogue.W.A"] = function(at)
		play("RoguePoison", at)
	end,
	["rogue.W.B"] = function(at)
		play("RogueSweep", at, { skip = 0.05 })
	end,
	["rogue.W.C"] = function(at)
		play("RogueMark", at)
	end,
	["rogue.R.A"] = function(at)
		play("DanceStart", at, ult(0.2))
	end,
	["rogue.R.A.hit"] = function(at)
		play(nextOf("DanceHit", 4), at, { important = true, skip = 0.03 })
	end,
	["rogue.R.A.end"] = function(at)
		play("DanceEnd", at, ult(0.1))
	end,
	["necro.Q.A"] = function(_, c)
		play("NecroWall", c.from and c.to and (c.from + c.to) / 2 or placeOf(c))
	end,
	["necro.Q.B"] = function(at, c)
		play("NecroGrasp", at)
		task.delay(c.root or c.dur or 1.8, play, "NecroGraspEnd", at)
	end,
	["necro.W.A"] = function(at)
		play(nextOf("NecroRaise", 2), at)
	end,
	["necro.W.A.self"] = function(at)
		play("NecroRaiseCast", at)
	end,
	["necro.W.B.self"] = function(at)
		play("NecroRaiseCast", at)
	end,
	["necro.W.B"] = function(_, c)
		play(nextOf("NecroDrain", 3), c.to or placeOf(c), { skip = 0.15 })
	end,
	["necro.W.C"] = function(at)
		play("NecroArmy", at)
	end,
	["necro.R.A"] = function(at)
		play("GiantSummon", at, ult(0.2)) -- камни и кости стучат вместе с трещинами Rise
	end,
	["necro.R.A.crack"] = function(at, c)
		if (c.n or 9) <= 3 then -- шаг; остальные трещины уже слышны в GiantSummon и GiantSink
			play(nextOf("GiantStep", 2), at)
		end
	end,
	["necro.R.A.roar"] = function(at)
		play("GiantRoar", at, ULT)
	end,
	["necro.R.A.slam"] = function(at)
		play("GiantSlam", at, ULT)
	end,
	["necro.R.A.sweep"] = function(at)
		play("GiantSweep", at, ult(0.02))
	end,
	["necro.R.A.end"] = function(at)
		play("GiantSink", at, ULT)
	end,
}
-- копии мага повторяют способность следом за ним: тише
for clone, name in pairs({ ["mage.W.A.clone"] = "MageVortex", ["mage.W.B.clone"] = "MageArrow" }) do
	cues[clone] = function(_, c)
		play(name, c.center or c.from, { volume = 0.5, gap = 0.1 })
	end
end

Show.heard = function(tag, c)
	local f = cues[tag]
	if f then
		f(placeOf(c), c)
	end
end

local HITS = { mage = "MageHit", rogue = "RogueHit", necro = "NecroHit" }
local SWINGS = { rogue = { "RogueSwing", 0.06 }, necro = { "NecroSwing", 0.115 } } -- вторая цифра: столько начала взмаха прошло до показа

-- Взмах клинка; у посоха вместо него выстрел (Bank.heroCast)
Show.struck = function(class, index, cf)
	local q = SWINGS[class]
	if q and cf then
		play(q[1] .. math.clamp(index, 1, 3), cf.Position, { skip = q[2] + (index == 3 and 0.035 or 0) })
	end
end

-- Возвращают true, если звук класса есть и прежний играть не нужно
Bank.heroCast = function(from, power)
	if not ready.mage then
		return false
	end
	play("MageCast" .. (power == 3 and 3 or turn.MageCast == 1 and 2 or 1), from)
	turn.MageCast = turn.MageCast == 1 and 2 or 1
	return true
end
Bank.heroHit = function(d)
	local p = d.attacker
	local class = typeof(p) == "Instance" and p:GetAttribute("HeroClass")
	local name = HITS[class]
	if not name or not ready[class] or class == "mage" and not d.ranged and not d.skill then
		return false -- на Арене маг бьёт клинком: звук прежний
	end
	if d.skill then
		return true -- у способности свой звук, лязг клинка поверх не нужен
	end
	if (d.power or 1) >= 1.5 then
		play(name .. "3", d.position)
	else
		turn[name] = (turn[name] or 0) % 2 + 1
		play(name .. turn[name], d.position)
	end
	return true
end
