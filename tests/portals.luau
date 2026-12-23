-- Порталы лобби: слои закрывают окно, глубина и развёрнутость к игроку, рябь, искры. Запуск: luau tests/portals.luau
-- Сам клиентский скрипт проверяет python3 tests/preview/render.py portals
local R = require("../src/shared/PortalRules")
local Art = require("../src/shared/PortalArt")

-- откуда ни смотри и что ни делай, картинка закрывает всё окно
for x = -80, 80, 4 do
	for y = -8, 40, 4 do
		for _, dist in ipairs({ 0, 1, 4, 8, 20, 60, 170 }) do
			for t = 0, 30, 3.7 do
				for i = 1, 3 do
					local dx, dy, size = R.layer(i, x, y, dist, t)
					assert(size / 2 - math.abs(dx) >= R.W / 2 - 1e-6 and size / 2 - math.abs(dy) >= R.H / 2 - 1e-6, "видна дыра у слоя " .. i)
				end
			end
		end
	end
end
-- даль едет за взглядом сильнее героев, герои сильнее рамки, и всё в сторону игрока
for _, x in ipairs({ 3, 9, 25 }) do
	local far, mid, near = R.layer(1, x, 0, 20, 0), R.layer(2, x, 0, 20, 0), R.layer(3, x, 0, 20, 0)
	assert(far > mid and mid > near and near > 0, "глубина слоёв")
	assert(math.abs(R.layer(1, -x, 0, 20, 0) + far) < 1e-9, "слева и справа по-разному")
end
-- без рывков: шаг игрока за кадр двигает картинку плавно
for i = 1, 3 do
	for x = -30, 30, 0.4 do
		assert(math.abs(R.layer(i, x + 0.4, 0, 12, 1) - R.layer(i, x, 0, 12, 1)) < 0.3, "слой прыгнул")
	end
end
assert(R.nearness(8) == 1 and R.nearness(60) == 0)
for t = 0, 40, 0.13 do
	local a, b, mix = R.rim(t)
	assert(a >= 0 and a < R.RIM_FRAMES and b == (a + 1) % R.RIM_FRAMES and mix >= 0 and mix < 1, "кадры края")
	for k = 1, 2 do
		local size, alpha = R.ring(k, 2, t, 1)
		assert(size >= 1 and size <= 22 and alpha >= 0.5 and alpha <= 1, "рябь")
	end
	for kind in pairs(R.MOTES) do
		for k = 1, 12 do
			local x, y, size, alpha = R.mote(kind, k, t)
			assert(math.abs(x) < R.W / 2 + 0.6 and math.abs(y) <= R.H / 2 and size > 0 and alpha >= 0 and alpha <= 1, "искра " .. kind)
		end
	end
end
-- у каждого портала своя картинка
local seen = {}
for scene in pairs(R.MOTES) do
	for _, key in ipairs({ "far", "mid", "near", "lite" }) do
		local id = Art.Scenes[scene][key]
		assert(id and not seen[id], "картинка " .. scene .. " " .. key)
		seen[id] = true
	end
end
print("порталы: 7 картинок, слои всегда закрывают окно")
