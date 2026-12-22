-- ModuleScript "HomeLife" -> StarterPlayerScripts.Client
-- Живность и погода локаций своей базы: у каждой расы свой модуль <Раса>Life. Зовёт HomeWorld.client.lua.
-- Модуль возвращает функцию start(world) -> stop, где world = { model, origin, land, lite }, или false.
return {
	Kingdom = require(script:WaitForChild("KingdomLife")),
	Midnight = require(script:WaitForChild("MidnightLife")),
	Temple = require(script:WaitForChild("TempleLife")),
	Pirates = require(script:WaitForChild("PiratesLife")),
}
