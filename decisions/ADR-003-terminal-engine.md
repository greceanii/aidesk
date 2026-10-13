# ADR-003 — Терминальный движок и версия

Дата: 2026-10-13
Статус: accepted
Фаза: 00

## Контекст и требование

Нужен готовый встраиваемый терминал для AppKit (R02, R06), совместимый с TUI Claude Code и Codex CLI: перенос строки (Shift+Enter / Option+Enter), Option как Meta, вставка изображений, drag-and-drop пути, Unicode, alternate screen, resize; доступ приложения к сигналам OSC 0/2/7/9/99/133/777 и BEL; дешёвое состояние скрытого терминала.

## Варианты

1. **SwiftTerm 1.99.0** (MIT, Swift, AppKit `TerminalView` / `LocalProcessTerminalView`). Проверен spike-ом на Claude Code 2.1.296 и Codex 0.162.1. Версия — «preview before 2.0»: новый IO-конвейер (разбор вывода вне main thread), kitty keyboard protocol, `observeOscEvents`, OSC 133 / 7501, bracketed paste. В 1.99 переработан kitty keyboard (PR «Kitty2») и добавлен `keyboardEnhancementFlags`; без kitty protocol Shift+Enter неотличим от Enter. Линия 1.19.x в spike не проверялась.
2. **libghostty** — рабочий пример встраивания в cmux, но сборка на Zig и C API; заметно дороже интеграции. Шаг 00.13 не выполнялся: у SwiftTerm нет блокирующего дефекта.

## Решение

SwiftTerm **1.99.0**, `exact` в SwiftPM, commit `2dad6a1e516f755bed77cf9bbd09455062f54758` (2026-10-08). Переход на 2.0.x — отдельным изменением после выхода релиза (API 2.0 уже используется, миграция ожидается малой).

Как использовать (подтверждено spike):

- Сессия владеет `LocalProcessTerminalView` (процесс + состояние терминала); окно только прикрепляет / открепляет view. Скрытый view продолжает получать и разбирать вывод; renderer рисует только view в окне.
- Сигналы: `observeOscEvents` (все OSC, асинхронно), `setTerminalTitle` / `hostCurrentDirectoryUpdate` / `processTerminated` через `processDelegate`, BEL — через прокси `terminalDelegate` (обработчик BEL в SwiftTerm — default-реализация протокола, подкласс её не перекрывает). BEL в пределах 100 мс склеиваются. The same proxy denies OSC 52 (`clipboardRead` / `clipboardCopy`): `LocalProcessTerminalView` would let any terminal output read the clipboard back through the PTY or replace it. Denied requests are recorded as signals without the payload; the user's own Copy / Paste do not use these calls. OSC 5522 stays denied by the default `LocalProcessTerminalViewDelegate` implementation.
- Окружение: `TERM=xterm-256color`, `COLORTERM=truecolor`, `TERM_PROGRAM=AIDesk`. Чужое имя терминала (iTerm.app и т.п.) не подставлять: оно меняет поведение CLI неявно. Нужные эффекты включать явно — Codex: `-c tui.notification_method="osc9"`; Claude: hooks и OSC 7501.
- Клавиатура: оба CLI включают kitty protocol (Claude — flags 5, Codex — 7); Option как Meta по умолчанию. **Обязательный обход:** при нелатинской раскладке SwiftTerm кодирует Ctrl+буква кодом символа раскладки (`CSI 1089::99;5u` для Ctrl+С в русской), Codex 0.162.1 base-layout key не читает — Ctrl+C / Ctrl+V / Ctrl+J не работают. Приложение перехватывает такие нажатия и отправляет код латинской клавиши (spike `ControlKeyNormalizer`, проверен). Сообщить о проблеме в SwiftTerm / Codex — по желанию пользователя (внешняя публикация).
- Drag-and-drop файлов SwiftTerm не обрабатывает: приложение регистрирует `.fileURL` и вставляет shell-экранированные пути через `pasteText` (bracketed paste). A path with control characters is sent as `$'…'` with escapes: outside bracketed paste a raw newline would arrive as Enter.
- Вставка изображения: Claude — Ctrl+V и Cmd+V; Codex — только Ctrl+V (на Cmd+V без текста не реагирует).

Производительность (Release, M2 Pro): пустое окно ≈51 МБ RSS / 19 МБ footprint; 1 видимый + 10 скрытых PTY ≈58 МБ RSS / 37 МБ footprint, CPU приложения в простое ≤0,25% ядра; разбор скрытого burst ≈50 МБ/с. Подробно и с повторами — `validation/00-feasibility.md`, 00.12.

## Доказательства

`validation/00-feasibility.md`: 00.4–00.8, 00.12; `experiments/phase-00/` (spike, fixtures, tests).

## Затронутые контракты

`ARCHITECTURE.md` (TerminalAdapter), `CLI-INTEGRATION.md` (TERM / TERM_PROGRAM, терминальные сигналы), `STATUS.md` (engine), фаза 01 (зависимость), фаза 02 (02.5, 02.6 — нормализация Ctrl, drag-and-drop), фаза 04 (OSC 7501, OSC 9).

## Условия пересмотра

Выход SwiftTerm 2.0.x (обновление и повтор матрицы 00.7 / 00.8); регрессия perf-smoke больше 20%, связанная с движком; новый блокирующий дефект ввода или отрисовки TUI; Codex начинает читать base-layout key (обход можно убрать).
