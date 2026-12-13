-- ModuleScript "Races" -> ReplicatedStorage.Shared
-- Расы, за которые можно играть. Раса меняет только внешний вид базы и войск:
-- классы, ранги и все числа боя у всех рас одинаковые (см. Config).
-- Графику каждой расы описывает сервер в Visuals/RaceStyles.

local Races = {}

Races.Default = "Kingdom"

-- Порядок карточек на экране выбора: только утверждённые расы
Races.Order = { "Kingdom", "Midnight", "Temple", "Pirates" }

-- Готовые кандидаты на свободные места. Они полностью нарисованы, но в выбор не попадают,
-- пока их не перенесут в Races.Order. Рендеры можно смотреть через tests/preview/render.py castle@<id>.
Races.Candidates = { "Deepforge", "Sylvan", "Bone", "Tusk", "Scaled" }

-- units: как называются классы этой расы (в интерфейсе выбора), по тем же ключам, что Config.Classes
-- color: цвет карточки на экране выбора
Races.List = {
	Kingdom = {
		name = "Королевство",
		tagline = "Каменные замки, красная черепица и рыцари в стальных доспехах.",
		units = { Spear = "Пехотинцы", Cavalry = "Рыцари на конях", Archer = "Лучники", Siege = "Катапульта" },
		color = { 70, 110, 200 },
	},
	Midnight = {
		name = "Дети Полуночи",
		tagline = "Замок-лаборатория с громоотводами и тыквами. Сшитые громилы, оборотни и банши.",
		units = { Spear = "Сшитые громилы", Cavalry = "Оборотни", Archer = "Банши", Siege = "Катушка молний" },
		color = { 120, 70, 170 },
	},
	Temple = {
		name = "Орден Нефритового Лотоса",
		tagline = "Древний горный храм с пагодами и фонарями. Бронзовые роботы-монахи с нефритовым светом.",
		units = { Spear = "Стражи с глефами", Cavalry = "Всадники на стальных тиграх", Archer = "Монахи ци", Siege = "Колокол грома" },
		color = { 60, 160, 120 },
	},
	Pirates = {
		name = "Вольное Братство",
		tagline = "Пиратская крепость из корабельного дерева, мачты с парусами и пушки. Абордажники верхом на гигантских крабах.",
		units = { Spear = "Абордажники", Cavalry = "Наездники на крабах", Archer = "Мушкетёры", Siege = "Корабельная пушка" },
		color = { 40, 120, 170 },
	},
	Sylvan = {
		name = "Лесной народ",
		tagline = "Крепость из живых деревьев, крыши из листвы, наездники на оленях.",
		units = { Spear = "Стражи рощи", Cavalry = "Всадники на оленях", Archer = "Следопыты", Siege = "Древень-метатель" },
		color = { 70, 150, 80 },
	},
	Deepforge = {
		name = "Подгорные кланы",
		tagline = "Тёмный камень, медь и паровые механизмы. Коренастые бородачи на баранах.",
		units = { Spear = "Хирдманы", Cavalry = "Наездники на баранах", Archer = "Арбалетчики", Siege = "Паровая пушка" },
		color = { 190, 120, 60 },
	},
	Bone = {
		name = "Костяной легион",
		tagline = "Чёрные стены, зелёные огни и воины-скелеты, которые не знают усталости.",
		units = { Spear = "Костяные копейщики", Cavalry = "Призрачные всадники", Archer = "Мёртвые стрелки", Siege = "Костомёт" },
		color = { 120, 90, 150 },
	},
	Tusk = {
		name = "Клыкастая орда",
		tagline = "Частоколы из брёвен, черепа на кольях и тотемы. Громилы на боевых кабанах.",
		units = { Spear = "Рубаки", Cavalry = "Наездники на кабанах", Archer = "Метатели копий", Siege = "Таран-тотем" },
		color = { 160, 70, 50 },
	},
	Scaled = {
		name = "Чешуйчатые племена",
		tagline = "Ступенчатые храмы из песчаника и нефрита. Ящеры-воины верхом на ящерах.",
		units = { Spear = "Стражи храма", Cavalry = "Всадники на ящерах", Archer = "Духовые трубки", Siege = "Солнечный камнемёт" },
		color = { 40, 150, 140 },
	},
}

-- Раса доступна для игры, только если она есть в Races.Order
function Races.isValid(id)
	if type(id) ~= "string" then
		return false
	end
	for _, v in ipairs(Races.Order) do
		if v == id then
			return true
		end
	end
	return false
end

function Races.get(id)
	return Races.List[id] or Races.List[Races.Default]
end

-- Случайная раса для бота
function Races.random(rng)
	local i = rng and rng:NextInteger(1, #Races.Order) or math.random(1, #Races.Order)
	return Races.Order[i]
end

return Races
