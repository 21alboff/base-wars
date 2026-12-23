-- ModuleScript "PortalRules" -> ReplicatedStorage.Shared
-- Порталы лобби: куда сдвинуты слои картинки, рябь, искры. Только счёт, без объектов Roblox:
-- рисует src/client/LobbyPortals.client.lua, проверяет tests/portals.luau.
--
-- Портал — окно в другой мир. Картинка из трёх слоёв (tools/portals): даль, герои, рамка у самого проёма. Картинка
-- больше окна, и слои едут за взглядом игрока: даль сильно, ближнее почти нет. Поэтому откуда ни смотри, вид
-- развёрнут к игроку и имеет глубину, а сама плоскость остаётся в арке и не режет камень.
-- Все длины в стадах, начало координат — середина окна, X вправо и Y вверх для смотрящего.

local PortalRules = {}

PortalRules.W, PortalRules.H = 10.2, 17.2 -- окно; углы над полукругом закрывает камень арки
PortalRules.ART = 19.4 -- сторона квадратной картинки слоя
PortalRules.PIXELS = 50 -- точек SurfaceGui на стад
PortalRules.RIM_FRAMES, PortalRules.RIM_GRID, PortalRules.RIM_CELL, PortalRules.RIM_FPS = 16, 4, 256, 9

-- depth — насколько слой далеко (1 — небо), sway — ход собственного дыхания, стадов
PortalRules.LAYERS = {
	{ name = "far", depth = 1, sway = 0.22, period = 23, tile = { 0, 0 } },
	{ name = "mid", depth = 0.4, sway = 0.05, period = 9, tile = { 1, 0 } },
	{ name = "near", depth = 0.06, sway = 0.14, period = 6, tile = { 0, 1 } },
}

-- Что летает внутри: rise — скорость вверх (меньше нуля — падает), sway — качание
PortalRules.MOTES = {
	duel = { rise = 0.9, sway = 0.5, size = 0.34, color = { 255, 178, 92 } },
	team = { rise = 0.35, sway = 0.9, size = 0.3, color = { 255, 232, 176 } },
	bot = { rise = -0.8, sway = 1.1, size = 0.42, color = { 255, 178, 204 } },
	teambot = { rise = 0.25, sway = 1.3, size = 0.36, color = { 226, 255, 130 } },
	trials = { rise = 1.5, sway = 0.45, size = 0.36, color = { 255, 132, 48 } },
	home = { rise = -0.7, sway = 1.0, size = 0.42, color = { 255, 188, 224 } },
	tutorial = { rise = 0.5, sway = 0.8, size = 0.34, color = { 190, 255, 236 } },
}

local LOOK_X, LOOK_Y = 0.7, 0.5 -- дальше этого наклона взгляда сдвиг плавно упирается в край картинки
local MOVE_X, MOVE_Y = 4.3, 0.8

local function clamp(x, a, b)
	return math.max(a, math.min(b, x))
end

-- Насколько игрок близко: 0 — от 50 стадов и дальше, 1 — вплотную (8 стадов)
function PortalRules.nearness(dist)
	local t = clamp(1 - (dist - 8) / 42, 0, 1)
	return t * t * (3 - 2 * t)
end

-- Слой i для глаза в точке (x, y) на расстоянии dist перед окном: сдвиг середины и сторона картинки.
-- Картинка всегда закрывает окно целиком.
function PortalRules.layer(i, x, y, dist, t)
	local l = PortalRules.LAYERS[i]
	dist = math.max(dist, 3)
	-- подходишь — ближнее растёт быстрее дали
	local size = PortalRules.ART * (1 + 0.1 * PortalRules.nearness(dist) * (1 - l.depth))
	local dx = MOVE_X * l.depth * math.tanh(x / dist / LOOK_X) + l.sway * math.sin(t * 2 * math.pi / l.period)
	local dy = MOVE_Y * l.depth * math.tanh(y / dist / LOOK_Y)
	local slackX, slackY = (size - PortalRules.W) / 2, (size - PortalRules.H) / 2
	return clamp(dx, -slackX, slackX), clamp(dy, -slackY, slackY), size
end

-- Кадры света по краю: номер нынешнего, следующего и доля перехода между ними
function PortalRules.rim(t)
	local f = t * PortalRules.RIM_FPS
	local n = math.floor(f)
	return n % PortalRules.RIM_FRAMES, (n + 1) % PortalRules.RIM_FRAMES, f - n
end

-- Круг ряби k из count: поперечник и прозрачность. Вблизи рябь ярче.
function PortalRules.ring(k, count, t, near)
	local u = (t / 5.5 + (k - 1) / count) % 1
	return 1 + 21 * u ^ 0.8, 1 - (0.16 + 0.26 * near) * math.sin(math.pi * u) ^ 1.2
end

-- Искра k: место, размер и прозрачность
function PortalRules.mote(kind, k, t)
	local m = PortalRules.MOTES[kind]
	local a, b, c = (k * 0.618034) % 1, (k * 0.414214) % 1, (k * 0.732051) % 1
	local W, H = PortalRules.W, PortalRules.H
	local u = (b + t * m.rise * (0.7 + 0.6 * c) / H) % 1
	local x = (a - 0.5) * (W - 1.6) + m.sway * math.sin(t * (0.5 + 0.5 * c) + k * 2.4)
	local twinkle = 0.75 + 0.25 * math.sin(t * (1.6 + c) + k)
	return x, (u - 0.5) * H, m.size * (0.65 + 0.7 * c), 1 - math.sin(math.pi * u) ^ 0.6 * 0.9 * twinkle
end

return PortalRules
