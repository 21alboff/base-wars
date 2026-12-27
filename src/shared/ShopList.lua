-- Списки товаров лавки в атрибутах игрока: id через запятую, меняет их только сервер (Heroes), клиент показывает.
-- Stash — куплено вдали и лежит на своей базе (просьба ilias 27.12.2026): в слоте серое, не действует, пока герой не придёт.
-- Wish — список покупок, в нём один товар: он купится сам, как только хватит реликвий.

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

-- Сколько раз товар id есть в списке (зелий может быть два)
function ShopList.count(text, id)
	local n = 0
	for _, have in ipairs(ShopList.parse(text)) do
		n += have == id and 1 or 0
	end
	return n
end

return ShopList
