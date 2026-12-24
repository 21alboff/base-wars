# Удаление данных игрока по запросу

Если игрок просит Roblox удалить свой аккаунт, Roblox присылает владельцу игры сообщение со списком игр, где надо стереть его данные. Это обязанность владельца. Roblox умеет делать это сам, если один раз настроить два шаблона. Настройку делает владелец игры после публикации.

## Что игра хранит об игроке

| Хранилище | Тип | Ключ | Что внутри |
|---|---|---|---|
| `PlayerProfile_v1` | обычное | `p_{UserId}` | весь прогресс: печати, награды, замок, статистика, настройки |
| `TopPvpWins_v1` | упорядоченное (ordered) | `{UserId}` | число побед для статуи лучшего игрока |

Имена заданы в `src/server/Profiles/init.lua` (`STORE_NAME`, `keyFor`) и `src/shared/TopRules.lua` (`STORE`). Появилось новое хранилище или сменилось имя — допишите строку сюда и шаблон в настройках.

## Настроить один раз

1. Откройте игру в [Creator Dashboard](https://create.roblox.com/dashboard/creations).
2. Слева выберите Configurations → Data stores manager, вкладка RTBF Deletion.
3. Нажмите Create Template и создайте два шаблона:

| Type | Data Store | Key Pattern | Scope |
|---|---|---|---|
| Standard Key | `PlayerProfile_v1` | `p_{UserId}` | `global` |
| Ordered Key | `TopPvpWins_v1` | `{UserId}` | `global` |

`{UserId}` пишется именно так, с большими U и I. Перед Create сверьте пример, который показывает окно, с настоящими ключами в списке.

Сообщения от Roblox будут приходить и дальше. После запроса проверьте, что ключей этого игрока нет: на удаление уходит до 30 дней.

## Стереть вручную

В Data stores manager найдите ключ игрока в обоих хранилищах и выберите Action → Mark for Deletion. Игрок в это время не должен быть в игре, иначе сервер запишет данные снова. Удаление происходит не сразу, и до этого его можно отменить.

Источники: [автоматическое удаление](https://create.roblox.com/docs/cloud-services/data-stores/right-to-be-forgotten), [Data Stores Manager](https://create.roblox.com/docs/cloud-services/data-stores/data-stores-manager). Проверено по документации 24 декабря 2026, в самой панели ещё нет.
