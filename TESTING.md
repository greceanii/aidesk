# Стратегия тестирования

## Уровни

| Уровень | Инструмент / подход | Примеры |
|---|---|---|
| Домен | Swift Testing или XCTest | State machine, сортировка, даты, unknown, фильтры |
| Хранилище | Временная SQLite и реальные migrations | Upgrade, crash tail, поиск, индексы |
| Runtime | Детерминированные дочерние fixture-процессы в PTY | Ввод, resize, exit, descendants, output flood |
| UI | XCTest / XCUIAutomation | Проект → popup → дальняя вкладка, focus, file save |
| Терминал | Engine tests + наши интеграционные replay / fixtures | ANSI, alternate screen, Unicode, selection |
| Git / файлы | Временные репозитории и каталоги | Worktree, diff, внешние изменения, атомарная запись |
| Производительность | Release + Instruments / signposts | perf-smoke P-S на каждой фазе с 02; P-A…P-G из PERFORMANCE.md |
| События агентов | Эмулятор hooks и терминальных сигналов, два одновременных Run | Привязка к сессии, duplicate / stale / out-of-order, отказ транспорта |
| Качество кода | `swift format lint`, Swift 6 strict concurrency, сборка без новых предупреждений | Каждая фаза с 01; самопроверка diff фазы |
| Реальный workflow | Ограниченные ручные smoke / день beta | Claude / Codex на целевом Mac |

Swift Testing — для обычной логики; UI-автоматизация остаётся на XCTest / XCUIAutomation. Команды фактической схемы фиксируются фазой 01. Источник: https://developer.apple.com/documentation/xcode/testing .

## Обязательные fixtures

- Echo / interactive input, multiline paste, Unicode / emoji, resize reporting.
- ANSI cursor movement, alternate-screen TUI, большой вывод, длинная строка.
- Silent process, process waiting for input, process spawning child / grandchild, exit с разными кодами.
- Управляемые start / stop / input-required events для adapter tests; эмулятор hook-команды с заданными `AIDESK_SESSION_ID` / `AIDESK_RUN_ID`.
- Процесс, выводящий OSC 0/2 (заголовок), OSC 9 / 99 / 777 (уведомление), BEL, OSC 7 и OSC 133; тот же escape-код внутри обычного текста файла.
- Ввод Shift+Enter / Option+Enter / Option как Meta: fixture, печатающий полученные байты, для проверки keyboard protocol.
- Путь с пробелами / кириллицей, отсутствующий cwd, CLI not found.
- Git repo с staged / unstaged / untracked / rename / deletion / binary / nested worktree.
- Файлы UTF-8 / CRLF / неизвестная encoding, большой файл, symlink, внешняя правка / удаление.

Fixtures не требуют реальной модели, API-ключей, сети или доступа к пользовательским исходникам. Тесты имеют таймаут и гарантированно убирают только собственные процессы / каталоги.

## UI-регрессии

1. 24 сессии → одна строка вкладок → popup показывает все → поиск → выбрать №20 → вкладка видима и терминал правильный.
2. Фильтры popup не закрывают окно; Escape / outside click закрывают; фокус возвращается.
3. Проект A / сессия X → проект B → A → X восстановлена, процесс не перезапущен.
4. Split двух сессий → ввод во вторую → output только во второй → закрыть split без остановки процессов.
5. Открыть файл → readonly → edit → save → внешняя правка → conflict flow без потери исходника.
6. Общая папка / worktree → дерево, редактор, diff и заголовок согласованы.
7. Полные даты доступны, timezone change / DST не портят сохранённые timestamps.
8. Скрытая сессия другого проекта запрашивает ввод → бейдж вкладки и проекта, уведомление macOS, Cmd+Shift+U открывает именно её; после показа она «прочитана».
9. Cmd+W на вкладке с живым процессом → вкладка скрыта, процесс работает, сессия доступна в «Все N».

## Жизненный цикл и отказы

- Закрытие окна, explicit Quit, отмена Quit, kill UI, sleep/wake, системный restart — отдельные сценарии.
- Различать ожидание восстановления истории, provider resume и живого runtime reattach.
- Disk full / write denied, missing transcript segment, interrupted migration, runtime timeout.
- Удаление worktree снаружи во время открытой сессии; никакого recreate / destructive repair автоматически.
- Повреждённый checkpoint → понятный fallback, не crash loop.
- Отказ / отсутствие event adapter → unknown и работающий terminal.

## Требуемые проверки по фазам

Каждая фаза содержит конкретный набор. С фазы 02 каждая фаза в конце прогоняет perf-smoke (`PERFORMANCE.md`, P-S). Полный 4–8-часовой soak нужен в фазах 09 / 11, а не после каждой косметической правки. Реальные provider smoke повторять при изменениях runtime / engine / adapter или обновлении CLI.

## Доказательства

Каждая проверка имеет ID, команду / ручные шаги, ожидаемый и фактический результат, среду, дату и PASS / FAIL / NOT_RUN. Логи без секретов. Упавший тест не заменять скриншотом. Нельзя считать сборку доказательством корректного terminal lifecycle.

Код тестов — в `app/` (подкаталог этого репозитория). Результаты и отчёты — в `validation/`. Минимальные реальные build/test команды и схема — в `app/docs/BUILD.md` и STATUS.md после фазы 01.
