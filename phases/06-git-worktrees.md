# Фаза 06 — Git, worktree и просмотр diff

Статус берётся из `../STATUS.md`, а не из этого шаблона. Оценка: 2–3 рабочих дня.

## Цель

Несколько агентов работают в общей папке или отдельных worktree; Git и файлы всегда показывают выбранное окружение.

## Зависимости и начало

Начинать после DONE: 05-files-editor. Прочитать соответствующие отчёты в handoffs/.

Обязательны `../AGENTS.md`, `../START-HERE.md`, `../STATUS.md`, `../PRODUCT.md`, `../decisions/INDEX.md`. При продолжении сначала прочитай `../handoffs/06-git-worktrees.md`, если он существует, и проверь его соответствие реальному коду.

## Входные материалы

- [PRODUCT.md](../PRODUCT.md)
- [UX.md](../UX.md)
- [ARCHITECTURE.md](../ARCHITECTURE.md)
- [DATA-MODEL.md](../DATA-MODEL.md)
- [TESTING.md](../TESTING.md)
- [SOURCES.md](../SOURCES.md)

## Пошаговая работа

1. Обнаруживать обычный Git root, linked worktree и отсутствие Git; .git может быть файлом, не только папкой.
2. Реализовать machine-readable status и worktree list через безопасный argv, с поддержкой NUL-separated путей там, где предусмотрено Git.
3. Связать WorkspaceID с реальным cwd, branch/common Git dir; reconcile внешние изменения без подмены сессии.
4. Добавить attach существующего worktree и create нового по явно выбранным пользователем branch/base/path.
5. Проверять существование ветки, занятость ветки другим worktree и collision path; не force checkout/remove.
6. Показать staged/unstaged/untracked раздельно; загрузка diff по выбранному файлу и с ограничением больших данных.
7. Обработать rename/delete/binary/empty diff, escaped filenames и репозиторий без коммитов.
8. Согласовать заголовок, дерево, редактор, terminal launch cwd и diff при смене workspace; dirty buffers не переносить.
9. Git refresh debounced для активного окружения; не запускать status всех проектов каждую секунду.
10. Документировать, что view diff не выполняет stage/commit/push; удаление worktree не входит в базовую UI-функцию.

## Проверки

- Временный repo с shared и двумя worktree: изменения/файлы различаются правильно.
- Staged/unstaged/untracked/rename/delete/binary/unborn branch fixtures.
- Create collision/branch occupied/missing Git/missing path: нет destructive fallback.
- Worktree удалён снаружи: понятный unavailable, процесс/буфер не перепривязывается молча.

Не подменять NOT_RUN статусом PASS. Точные команды зависят от фактической схемы/среды и сохраняются в протоколе. Работать с тестовыми путями, не пользовательскими production-проектами.

## Выходные материалы

- GitService и workspace integration
- Worktree create/attach и read-only diff UI
- Git fixtures и contract tests
- validation/06-git-worktrees.md и handoff

## Критерии завершения

- [ ] Сессия/дерево/editor/diff показывают одно окружение.
- [ ] Create/attach безопасны и поддерживают пути с Unicode/пробелами.
- [ ] Просмотр diff не изменяет Git state.
- [ ] Сервис не создаёт постоянную нагрузку на закрытых проектах.
- [ ] Обновлены STATUS, handoff, validation, затронутые ADR/контракты и строки ACCEPTANCE.

Связанные критерии: A12, A15–A16.

## Не входит в фазу

- Stage/commit/push/merge/deploy и force removal worktree.
- Автоматическое разрешение конфликтов пользовательского Git.

## Передача следующей сессии

Сохрани `handoffs/06-git-worktrees.md` по TEMPLATE с фактическим revision/dirty files, командами, PASS/FAIL/NOT_RUN и первым следующим действием. Если работа частичная — статус IN_PROGRESS. Не начинай следующую фазу автоматически. Готовое задание: `prompts/06-git-worktrees.txt`.

