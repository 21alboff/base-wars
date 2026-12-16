-- ModuleScript "Rewards" -> ReplicatedStorage.Shared
-- Делёж наград кэмпа между героями. Чистые функции, их проверяет tests/camps.luau.

local Rewards = {}

-- Золото по доле урона. damage — список { who, dealt }. Возвращает список { who, got } в том же порядке.
-- Делится без потерь: остаток от округления вниз получает тот, кто нанёс больше всех.
function Rewards.byDamage(total, damage)
	local sum, top = 0, nil
	for i, d in ipairs(damage) do
		sum += d.dealt
		if not top or d.dealt > damage[top].dealt then
			top = i
		end
	end
	local out, given = {}, 0
	for i, d in ipairs(damage) do
		local got = sum > 0 and math.floor(total * d.dealt / sum) or 0
		out[i] = { who = d.who, got = got }
		given += got
	end
	if top and sum > 0 then
		out[top].got += total - given
	end
	return out
end

-- Поровну между n участниками, отсортированными по убыванию вклада: лишние единицы получают первые.
function Rewards.even(total, n)
	local out = {}
	if n <= 0 then
		return out
	end
	local each = math.floor(total / n)
	local extra = total - each * n
	for i = 1, n do
		out[i] = each + (i <= extra and 1 or 0)
	end
	return out
end

return Rewards
