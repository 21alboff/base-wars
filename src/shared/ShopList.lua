-- Список покупок лавки гоблина (просьба ilias 27.12.2026): предмет отмечают где угодно, а когда герой у гоблина
-- и реликвий хватает, сервер покупает его сам. Список лежит в атрибуте игрока Wish: id товаров через запятую,
-- в том порядке, в каком их отметили. Меняет его только сервер (Heroes), клиент показывает.

local ShopList = {}

function ShopList.parse(text)
	local list = {}
	for id in string.gmatch(text or "", "[^,]+") do
		table.insert(list, id)
	end
	return list
end

-- Атрибут из списка: пустой список — nil
function ShopList.text(list)
	return #list > 0 and table.concat(list, ",") or nil
end

-- Что купить сейчас. Идём по порядку: раньше отмеченный забирает реликвии первым, но если на него не хватает,
-- а на следующий хватает, берём следующий. item(id) — товар, fits(item) — его можно взять.
function ShopList.next(list, shards, item, fits)
	for _, id in ipairs(list) do
		local it = item(id)
		if it and it.price <= shards and fits(it) then
			return it
		end
	end
	return nil
end

return ShopList
