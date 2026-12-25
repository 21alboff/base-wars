-- Живые сценки на карточках прокачки без Studio: luau tests/cardscenes.luau
local Config = require("../src/shared/Config")
local Scenes = require("../src/shared/CardScenes")
local Skeleton = require("../src/shared/UnitSkeleton")

local failed = 0
local function check(ok, text)
	if not ok then
		failed += 1
		print("ОШИБКА: " .. text)
	end
end

local LIMIT = { arrow = 4, ball = 2, chunk = 12, flash = 4, shield = 1 } -- как в CardStage
for level, def in pairs(Config.Army.levels) do
	for _, option in ipairs(def.options) do
		for _, light in ipairs({ false, true }) do
			local name = level .. " " .. option.name
			local cast = Scenes.cast(option, light, level, Config.Army.looks)
			check(cast.plot == option.scale, name .. ": сюжет не по шкале")
			check(not light or cast.count == 1, name .. ": на слабом телефоне один наш боец")
			check(not option.add or cast.us == option.add.class, name .. ": в кадре не тот боец, которого добавляют")
			local models = Scenes.models(cast)
			check(#models >= 2 and #models <= 3, name .. ": моделей " .. #models)
			-- на карточке тот же облик, что выйдет в бой на этом уровне
			for _, m in ipairs(models) do
				local looks = Config.Army.looks[m.cls]
				check(m.look == (looks and (looks[level] or looks[#looks]) or 1) or m.cls == "Tower", name .. ": облик не по уровню")
			end
			-- камера целится между бойцами и не упирается в них
			local eye, look = Scenes.camera(cast, 0)
			check(eye[3] > 12 and eye[3] < 60 and math.abs(look[1]) < 6 and look[2] > 1.5 and look[2] < 9, name .. ": камера не там")
			local seen = {}
			for f = 0, math.floor(Scenes.LENGTH * 60) do
				local frame = Scenes.at(cast, f / 60)
				local count = {}
				check(#frame.actors == #models, name .. ": бойцы пропадают")
				for i, a in ipairs(frame.actors) do
					check(a.cls == models[i].cls and a.side == models[i].side, name .. ": порядок бойцов меняется")
					check(a.cls == "Tower" or Config.Classes[a.cls] ~= nil, name .. ": нет класса " .. a.cls)
					check(a.x == a.x and math.abs(a.x) < (cast.wide and 18 or 14), name .. ": боец далеко")
					if a.die then seen.die = a.side end
					if a.block then seen.block = true end
				end
				for _, e in ipairs(frame.fx) do
					count[e.kind] = (count[e.kind] or 0) + 1
					seen[e.kind] = true
					check(e.y > 0 and e.y < 12, name .. ": снаряд вне кадра")
				end
				for kind, n in pairs(count) do
					check(n <= (LIMIT[kind] or 0), name .. ": слишком много " .. kind)
				end
			end
			check(Scenes.at(cast, 0).show < 0.01 and Scenes.at(cast, 2).show == 1, name .. ": стык круга не спрятан")
			-- исход сценки говорит, что даёт карточка
			check(cast.plot ~= "damage" or seen.die == "foe", name .. ": враг не падает")
			check(cast.plot ~= "building" or (seen.ball and seen.chunk), name .. ": башня не страдает")
			check(cast.plot ~= "armor" or (seen.shield and seen.block and not seen.die), name .. ": щит не держит")
		end
	end
end

-- Оружие в двух руках: при гибели руки идут вместе, иначе модель растягивается
for _, kind in ipairs({ "shot", "melee", "heavy" }) do
	for i = 0, 8 do
		local p = Skeleton.pose({ kind = "Midnight_Spear", die = i / 10, dieKind = kind }, {})
		check(p.RightArm[1] == p.LeftArm[1] and p.RightArm[3] == 0 and p.LeftArm[3] == 0 and not p.RightForeArm, "двуручное оружие при гибели " .. kind)
	end
end

if failed > 0 then
	error(failed .. " проверок не прошли")
end
print("сценки на карточках работают")
