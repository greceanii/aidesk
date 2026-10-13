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
| Производительность | Release + Instruments / signposts | P-A…P-G из PERFORMANCE.md |
| Реальный workflow | Ограниченные ручные smoke / день beta | Claude / Codex на целевом Mac |

Swift Testing — для обычной логики; UI-автоматизация остаётся на XCTest / XCUIAutomation. Команды фактической схемы фиксируются фазой 01. Источник: https://developer.apple.com/documentation/xcode/testing .

## Обязательные fixtures

- Echo / interactive input, multiline paste, Unicode / emoji, resize reporting.
- ANSI cursor movement, alternate-screen TUI, большой вывод, длинная строка.
- Silent process, process waiting for input, process spawning child / grandchild, exit с разными кодами.
- Управляемые start / stop / input-required events для adapter tests.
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

## Жизненный цикл и отказы

- Закрытие окна, explicit Quit, отмена Quit, kill UI, sleep/wake, системный restart — отдельные сценарии.
- Различать ожидание восстановления истории, provider resume и живого runtime reattach.
- Disk full / write denied, missing transcript segment, interrupted migration, runtime timeout.
- Удаление worktree снаружи во время открытой сессии; никакого recreate / destructive repair автоматически.
- Повреждённый checkpoint → понятный fallback, не crash loop.
- Отказ / отсутствие event adapter → unknown и работающий terminal.

## Требуемые проверки по фазам

Каждая фаза содержит конкретный набор. Полный 4–8-часовой soak нужен в фазах 08 / 10, а не после каждой косметической правки. Реальные provider smoke повторять при изменениях runtime / engine / adapter или обновлении CLI.

## Доказательства

Каждая проверка имеет ID, команду / ручные шаги, ожидаемый и фактический результат, среду, дату и PASS / FAIL / NOT_RUN. Логи без секретов. Упавший тест не заменять скриншотом. Нельзя считать сборку доказательством корректного terminal lifecycle.

Код тестов — в будущем репозитории `app/`. Результаты и отчёты — в `validation/`. Минимальные реальные build/test команды и схема — в `app/docs/BUILD.md` и STATUS.md после фазы 01.
