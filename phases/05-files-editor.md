# Фаза 05 — Дерево, поиск файлов, просмотр и простой редактор

Статус берётся из `../STATUS.md`, а не из этого шаблона. Оценка: 2–3 рабочих дня.

## Цель

Закрыть частую навигацию по структуре и редкое ручное редактирование без расходов полноценной IDE.

## Зависимости и начало

Начинать после DONE: 04-persistence-history. Прочитать соответствующие отчёты в handoffs/.

Обязательны `../AGENTS.md`, `../START-HERE.md`, `../STATUS.md`, `../PRODUCT.md`, `../decisions/INDEX.md`. При продолжении сначала прочитай `../handoffs/05-files-editor.md`, если он существует, и проверь его соответствие реальному коду.

## Входные материалы

- [UX.md](../UX.md)
- [PRODUCT.md](../PRODUCT.md)
- [ARCHITECTURE.md](../ARCHITECTURE.md)
- [DATA-MODEL.md](../DATA-MODEL.md)
- [TESTING.md](../TESTING.md)

## Пошаговая работа

1. Сделать lazy tree выбранного WorkspaceID; canonical path и заголовок согласовать с активной сессией.
2. Добавить раскрытие папок, поиск путей/имён, generated exclusions и обработку symlinks без циклов.
3. Открывать текст readonly; отдельное действие включает NSTextView editing.
4. Привязать document buffer к WorkspaceID+canonicalPath, сохранить encoding/line endings и baseline версии файла.
5. Добавить atomic save и внешний conflict flow; не перезаписывать изменённый снаружи файл молча.
6. При смене session/worktree держать dirty buffer связанным с исходником, предлагать понятные действия.
7. Большие/бинарные файлы открывать ограниченно либо с объяснением; не читать всё на UI-потоке.
8. Watcher только выбранного workspace и открытых документов; coalescing событий без сканирования всех проектов.
9. Добавить Cmd-P для файлов, Cmd-S только редактору, возврат к терминалу и вставку @path в terminal input без отправки.
10. Реализовать missing/deleted/denied file state и cancel без потери исходного файла.

## Проверки

- Readonly→edit→save и повторное чтение с диска; исходная encoding/CRLF сохранена.
- Внешняя правка во время dirty buffer: conflict и нет silent overwrite.
- Разные файлы с одинаковым relative path в shared/worktree не смешиваются.
- Large/binary/symlink/generated tree, watcher storm и отсутствие загрузки всех проектов.

Не подменять NOT_RUN статусом PASS. Точные команды зависят от фактической схемы/среды и сохраняются в протоколе. Работать с тестовыми путями, не пользовательскими production-проектами.

## Выходные материалы

- FileWorkspace, tree и NSTextView adapter
- File fixtures и тесты безопасного сохранения
- Документированные ограничения редактора
- validation/05-files-editor.md и handoff

## Критерии завершения

- [ ] Дерево/файл соответствуют выбранному окружению.
- [ ] Редактирование включается явно, сохранение и конфликт проверены.
- [ ] Нет потери dirty data при переключении.
- [ ] Поиск/дерево lazy, нет IDE-подобной фоновой индексации.
- [ ] Обновлены STATUS, handoff, validation, затронутые ADR/контракты и строки ACCEPTANCE.

Связанные критерии: A12–A14.

## Не входит в фазу

- LSP, PHP autocomplete, debugger, refactoring engine.
- Прямое исполнение команды при простом добавлении пути в input.

## Передача следующей сессии

Сохрани `handoffs/05-files-editor.md` по TEMPLATE с фактическим revision/dirty files, командами, PASS/FAIL/NOT_RUN и первым следующим действием. Если работа частичная — статус IN_PROGRESS. Не начинай следующую фазу автоматически. Готовое задание: `prompts/05-files-editor.txt`.

