# Grand Gear (GG) для iOS

Та же игра, что в `horres3/grand-gear` (Android, Kotlin + libGDX), написанная заново на Swift. Обе платформы остаются одной игрой: одинаковые правила, числа, тексты и сохранения.

PRD этапа 1: https://horres3.atlassian.net/wiki/spaces/~5b0051704dd24c5791104e35/pages/16252929 («iOS — отдельный репозиторий на Swift (SwiftUI и SpriteKit)», APPROVED).
Дизайн-документ: https://claude.ai/artifact/EUSKWeLBEwwfBuuN33cSaJ

## Окружение
- Сборка приложения и проверка на устройстве: только Mac с Xcode и iPhone на кабеле. Путь к проекту и версию Xcode определи на месте.
- Пакет модели собирается и тестируется также на Linux (`swift test`), но совпадение с эталонами считается доказанным только после прогона на Mac и на iPhone: там другой процессор и другая математическая библиотека.
- Идентификатор приложения: `com.grandgear.gg`, отладочная сборка `com.grandgear.gg.dev` (менять нельзя). Минимальная iOS: 16.

## Что где лежит
- `Packages/GrandGearSim` — модель машины и заезда и модель экономики (`Economy`: кошелёк, склад деталей, ежедневный вход, боксы, слияние, сохранение). Чистый Swift: **никаких UIKit, SwiftUI, SpriteKit, системного времени и случайности**. `Foundation` только там, где нужны `exp` и `log`.
- `shared/grand-gear` — подмодуль git на `horres3/grand-gear`, закреплённый на коммите или теге. Из него берутся данные (`assets/`: JSON машин и баланса, тексты, звуки, шрифты) и эталоны (`sim/golden/races.json`). Файлы в подмодуле не правим: правка идёт в `horres3/grand-gear`, потом подмодуль переводится на новый коммит.
- `GrandGear/GrandGear.xcodeproj` — приложение. `GrandGear/GrandGear` — код: оболочка на SwiftUI (`MenuView`, `GarageView`, `RaceView`), состояние экономики в `Wallet`, сцена на SpriteKit (`RaceScene`, вид из кабины в `Cockpit.swift`), звук мотора (`EngineSound`). Папка `shared/grand-gear/assets` целиком входит в приложение ссылкой на папку: машины, тексты `i18n`, шрифты и вектор читаются из неё, копий в репозитории нет.
- `AVAudioFile` на iOS не читает Ogg Vorbis (проверено на симуляторе iOS 18.3), поэтому шаг сборки «Convert engine sounds» переводит `assets/sounds/engine/*.ogg` в `engine-sounds/*.caf` системной утилитой `afconvert`. Сами файлы звука остаются только в подмодуле.
- Тесты проекта: `GrandGearTests` (эталоны и тесты пакета теми же файлами из `Packages/GrandGearSim/Tests` плюс логика экрана из `GrandGear/GrandGearTests`, запускаются внутри приложения на устройстве) и `GrandGearUITests` (полный заезд на русском и английском, время на экране против эталона, снимки экрана, замер кадров).
- Команда подписи в репозиторий не попадает: создай `GrandGear/Config/Local.xcconfig` со строкой `DEVELOPMENT_TEAM = <ID команды>` (файл в `.gitignore`). Если идентификатор `com.grandgear.gg.dev` занят другой командой Apple, добавь туда же `LOCAL_BUNDLE_SUFFIX = .<суффикс>`: он дописывается только к отладочному идентификатору на этом Mac, в репозитории идентификатор остаётся прежним.

## Команды
- После клонирования: `git submodule update --init`
- Тесты модели: `swift test --package-path Packages/GrandGearSim`
- Те же тесты с оптимизацией: `swift test -c release --package-path Packages/GrandGearSim`
- Эталоны и логика экрана на iPhone: `xcodebuild test -project GrandGear/GrandGear.xcodeproj -scheme GrandGear -destination 'id=<UDID>' -allowProvisioningUpdates -only-testing:GrandGearTests`
- Проход экрана заезда на iPhone со снимками: то же с `-only-testing:GrandGearUITests -resultBundlePath <путь>.xcresult`; снимки достаёт `xcrun xcresulttool export attachments --path <путь>.xcresult --output-path <папка>`

## Модель и эталоны
- Образец поведения — модель `sim` на Kotlin в `horres3/grand-gear` (она же будет работать на сервере). Модель Swift — её точная копия. Совпадение доказывают эталоны, а не чтение кода: `GoldenRacesTests` проигрывает заезды из `sim/golden/races.json` и сравнивает каждое число бит в бит.
- Порядок изменения модели: PRD, правка `sim` на Kotlin с тестом и новой выгрузкой эталонов, перевод подмодуля на новый коммит, правка модели Swift до зелёных эталонов. Модель Swift первой не меняем.
- Арифметику переносим как написано в Kotlin: тот же порядок действий, без упрощений и перестановок. Для `max`, `min` и ограничения диапазона используем `javaMax`, `javaMin`, `coerce` из `Numbers.swift`: они повторяют поведение JVM для нулей со знаком и NaN.
- Допуск в сравнении с эталонами не вводим. Если на Mac или iPhone числа расходятся, остановись и спроси владельца (риск 1 в PRD).
- Шаг 1/120 с, `Double`, случайность только из `SeedRandom(seed)`.
- У экономики эталона в подмодуле пока нет. `EconomyKotlinTranscriptTests` сравнивает модель Swift с выпиской, которую напечатала модель Kotlin (порядок фрагментов, содержимое боксов, зоны слияния, текст сохранения). Если правила или числа экономики в `horres3/grand-gear` меняются, выписку надо напечатать заново тем же сценарием на Kotlin; сценарий лежит в описании PR, который добавил экономику.

## Правила кода
- Только Swift. Имена по-английски.
- Комментарии в коде недопустимы: ни `//`, ни `/* */`, ни `///`. Единственное исключение — обязательная первая строка `// swift-tools-version` в `Package.swift`. Смысл несут имена, типы и тесты; причину решения записывай в PRD или описание PR.
- Параметры машин и баланс — только из JSON в `shared/grand-gear/assets`, не в коде.
- Ошибка в данных — это `SimError` с понятным текстом, а не значение по умолчанию и не падение приложения.
- Каждое изменение модели сопровождай тестом.
- Сторонние библиотеки и SDK — только после согласования с владельцем. Системные фреймворки Apple согласования не требуют.
- Цвета интерфейса только из одной палитры V4 (правила в `shared/grand-gear/docs/design/README.md`). Состояния ЭБУ показывай цветом, формой и словом вместе.

## Названия
Только вымышленные названия: Kaze SX-2, Apex Ultra, Zephyr 3.7, Horizon GT-X, Vanguard V8 и моторы KX20T, J30TT, V37, R26TT, V8-49. Реальные марки, модели и коды моторов не использовать.

## Чего не делать
- Не коммить секреты: сертификаты и профили (`*.p12`, `*.cer`, `*.mobileprovision`), ключи App Store Connect (`*.p8`), `GoogleService-Info.plist`, `.env`.
- Не менять идентификатор приложения.
- Не запускать код Kotlin на iOS (RoboVM, Kotlin Multiplatform): решение владельца от 05.12.2026.

## Процесс
- Сначала документ, потом код. PRD один на фичу для обеих платформ, дочерней страницей к https://horres3.atlassian.net/wiki/spaces/~5b0051704dd24c5791104e35/pages/262361 (шаблон в `shared/grand-gear/docs/templates/prd-template.md`). Код только после статуса APPROVED.
- Перед изменением сверься с `shared/grand-gear/docs/incident-log.md`: что уже ломалось на Android, на iOS должно быть учтено сразу.
- Коммиты небольшие, по смыслу. Каждому PR описание на русском: что изменено, как проверено, что не проверено.
- Экран проверяй на iPhone на русском и английском до PR, со снимками экрана.
