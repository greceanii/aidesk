# Фаза 07 — Git, worktree и просмотр diff

Объём: 2–3 дня. Статус — в `../STATUS.md`. Общий порядок работы — `../START-HERE.md`.

## Цель

Несколько агентов работают в общей папке или отдельных worktree; Git и файлы всегда показывают выбранное окружение.

## Зависимости

Жёсткие: 06 (дерево и редактор согласуются с workspace).

## Вопросы пользователю до начала

1. Нужен ли commit из интерфейса AIDesk? В рабочем процессе PhpStorm открыта панель Commit (`references/phpstorm-workflow.jpg`). Предложение для MVP: только просмотр diff, коммитят агенты или пользователь в терминале; commit из UI — отдельное изменение объёма.

## Входные материалы

- [PRODUCT.md](../PRODUCT.md)
- [UX.md](../UX.md)
- [ARCHITECTURE.md](../ARCHITECTURE.md)
- [DATA-MODEL.md](../DATA-MODEL.md)
- [TESTING.md](../TESTING.md)
- [SOURCES.md](../SOURCES.md)

## Шаги

- **07.1** Обнаруживать обычный Git root, linked worktree и отсутствие Git; `.git` может быть файлом, не только папкой.
- **07.2** Machine-readable status и worktree list через безопасный argv, с NUL-separated путями там, где Git это поддерживает.
- **07.3** Связать WorkspaceID с реальным cwd, branch / common Git dir; reconcile внешних изменений без подмены сессии.
- **07.4** Attach существующего worktree и create нового по явно выбранным пользователем branch / base / path.
- **07.5** Проверять существование ветки, занятость ветки другим worktree и collision path; не force checkout / remove.
- **07.6** Staged / unstaged / untracked раздельно; загрузка diff по выбранному файлу с ограничением больших данных.
- **07.7** Rename / delete / binary / empty diff, escaped filenames и репозиторий без коммитов.
- **07.8** Согласовать заголовок, дерево, редактор, terminal launch cwd и diff при смене workspace; dirty buffers не переносить.
- **07.9** Git refresh debounced для активного окружения; не запускать status всех проектов каждую секунду.
- **07.10** Документировать, что просмотр diff не выполняет stage / commit / push; удаление worktree не входит в базовую UI-функцию. Если пользователь выбрал commit из UI — отдельный шаг с ADR.

## Проверки

- Временный repo с shared и двумя worktree: изменения / файлы различаются правильно.
- Staged / unstaged / untracked / rename / delete / binary / unborn branch fixtures.
- Create collision / branch occupied / missing Git / missing path: нет destructive fallback.
- Worktree удалён снаружи: понятный unavailable, процесс / буфер не перепривязывается молча.

## Выходные материалы

- GitService и workspace integration
- Worktree create / attach и read-only diff UI
- Git fixtures и contract tests
- `validation/07-git-worktrees.md` и handoff

## Критерии завершения

- [ ] Сессия / дерево / editor / diff показывают одно окружение.
- [ ] Create / attach безопасны и поддерживают пути с Unicode / пробелами.
- [ ] Просмотр diff не изменяет Git state.
- [ ] Сервис не создаёт постоянную нагрузку на закрытых проектах.

Связанные критерии: A12, A15, A16.

## Не входит в фазу

- Stage / commit / push / merge / deploy и force removal worktree (кроме согласованного commit из UI).
- Автоматическое разрешение конфликтов пользовательского Git.
