-- ModuleScript "HeroClones" -> ReplicatedStorage.Shared
-- Где стоят копии мага («Призыв копий»). Сервер бьёт из этих мест (Heroes.Skills), клиент рисует там тела (CloneShow):
-- расчёт общий, чтобы удар шёл оттуда, где копию видно.

local HeroClones = {}

-- place — { вправо, назад } от героя в стадах (Config.HeroClasses.mage.R.A.places); look — куда смотрит герой.
-- Копия не встаёт за стену или закрытые ворота: Sight.reach останавливает её перед преградой.
function HeroClones.spot(Sight, position, look, place, ignore, side)
	look = Vector3.new(look.X, 0, look.Z)
	look = look.Magnitude > 0.01 and look.Unit or Vector3.zAxis
	local right = Vector3.new(-look.Z, 0, look.X)
	return Sight.reach(position, position + right * place[1] - look * place[2], ignore, side, 1)
end

return HeroClones
