"""Надпись при входе (src/client/ProfileUI.client.lua) на заглушках: что и когда видит игрок.

Запуск:  python3 tests/profile_note.py        (нужен luau в PATH или LUAU=...)
"""
import os, subprocess, sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
LUAU = os.environ.get("LUAU", "luau")

HEAD = """
local failed = 0
local function run(room, scenario)
	local texts, changed, finishedFn = {}, nil, nil
	local any
	any = setmetatable({}, { __index = function() return any end, __call = function() return any end })
	local Instance = { new = function()
		return setmetatable({}, { __index = function() return any end, __newindex = function(_, k, v)
			if k == "Text" then
				table.insert(texts, v)
			end
		end })
	end }
	local Vector2, UDim, UDim2, Color3, Enum, TweenInfo, script = any, any, any, any, any, any, any
	local task = { delay = function() end }
	local ProfileClient = { test = false, onChanged = function(fn) changed = fn end }
	local loaded = 0
	local function require() -- первым подключается ProfileClient, вторым MatchRewards
		loaded += 1
		return loaded == 1 and ProfileClient or { goalText = function() return "ЦЕЛЬ" end }
	end
	local attrs = {}
	local player = {
		WaitForChild = function() return any end,
		GetAttribute = function(_, k) return attrs[k] end,
		GetAttributeChangedSignal = function(_, k)
			assert(k == "IntroFinished")
			return { Connect = function(_, fn) finishedFn = fn end }
		end,
	}
	local game = { GetService = function(_, n) return n == "Players" and { LocalPlayer = player } or any end }
	local workspace = { GetAttribute = function() return room end, GetServerTimeNow = function() return 0 end }
	do
"""

TAIL = """
	end
	local function send(step, status, note)
		ProfileClient.profile, ProfileClient.status, ProfileClient.note = { tutorial = { step = step } }, status, note
		changed(ProfileClient.profile, status, note)
	end
	local function closeSlides()
		attrs.IntroFinished = true
		finishedFn()
	end
	scenario(send, closeSlides, texts)
	return table.concat(texts, " | ")
end
local function check(name, got, want)
	if got ~= want then
		failed += 1
		print(("ОШИБКА: %s: «%s» вместо «%s»"):format(name, got, want))
	end
end
check("обычный вход, один раз", run(nil, function(send)
	send(1, "ok")
	send(1, "ok")
end), "ЦЕЛЬ")
check("новичок: только после слайдов", run(nil, function(send, closeSlides, texts)
	send(0, "ok")
	send(0, "ok")
	assert(#texts == 0, "надпись под слайдами")
	closeSlides()
	send(1, "ok")
end), "ЦЕЛЬ")
check("новичок без сохранения: предупреждение тоже после слайдов", run(nil, function(send, closeSlides, texts)
	send(0, "offline", "НЕ СОХРАНИТСЯ")
	assert(#texts == 0, "надпись под слайдами")
	closeSlides()
end), "НЕ СОХРАНИТСЯ")
check("занятый профиль, потом настоящий", run(nil, function(send)
	send(0, "readonly", "ЗАНЯТ")
	send(0, "readonly", "ЗАНЯТ")
	send(1, "ok")
	send(1, "ok")
end), "ЗАНЯТ | ЦЕЛЬ")
check("занятый профиль новичка: цель после слайдов", run(nil, function(send, closeSlides, texts)
	send(0, "readonly", "ЗАНЯТ")
	send(0, "ok")
	assert(#texts == 1, "надпись под слайдами")
	closeSlides()
end), "ЗАНЯТ | ЦЕЛЬ")
check("комната матча: цели нет, предупреждение есть", run(true, function(send)
	send(0, "ok")
end) .. run(true, function(send)
	send(0, "readonly", "ЗАНЯТ")
end), "ЗАНЯТ")
if failed > 0 then
	error("надпись при входе: ошибок " .. failed)
end
print("надпись при входе в порядке")
"""


def main():
    with open(os.path.join(ROOT, "src/client/ProfileUI.client.lua"), encoding="utf-8") as f:
        source = f.read()
    path = os.path.join(ROOT, "tests", "_profile_note_bundle.luau")
    with open(path, "w", encoding="utf-8") as f:
        f.write(HEAD + source + TAIL)
    try:
        res = subprocess.run([LUAU, path], capture_output=True, text=True, cwd=ROOT)
    finally:
        os.remove(path)
    sys.stdout.write(res.stdout)
    sys.stderr.write(res.stderr)
    sys.exit(res.returncode)


if __name__ == "__main__":
    main()
