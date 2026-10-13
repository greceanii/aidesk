# Модель данных и контракт состояний

Это логическая модель; миграции создаются в фазе 05. Не считать таблицы уже существующими.

## Основные сущности

| Сущность | Основные поля |
|---|---|
| Project | id, name, rootPath, group, favorite, sortOrder, createdAt, lastOpenedAt |
| Workspace | id, projectId, type(shared/worktree), cwd, gitCommonDir?, worktreeBranch?, availability |
| Session | id, projectId, workspaceId, title, titleSource(user/terminal/default), terminalTitle?, provider(claude/codex/shell), lifecycle, createdAt, archivedAt?, providerSessionRef?, lastOutputAt?, lastInteractionAt?, lastEventAt?, attentionSince?, attentionReadAt? |
| Run | id, sessionId, startedAt, endedAt?, exitCode?, terminationReason?, runtimeIdentity?, launchProfileRef, cols, rows, cliVersion?, providerSessionRef? (если отличается от сессии, например после fork) |
| SessionEvent | id, sessionId, runId?, sequence, type, occurredAt, receivedAt, source, confidence, taskId?, metadata |
| TaskInterval | id, sessionId, runId, startedEventId, endedEventId?, result?, duration?, reliability |
| TranscriptSegment | id, runId, index, relativePath, byteCount, firstSequence, lastSequence, formatVersion, checksum? |
| TerminalCheckpoint | id, runId, sequence, relativePath, engineVersion, compatibleFormat, cols, rows |
| ViewPreferences | projectId?, lastSessionId?, panelWidths, treeVisible, splitSessionIds?, sidebarState |
| OpenDocument | id, workspaceId, canonicalPath, encoding, baselineVersion, modifiedBufferRef?, selectedRange? |

Не хранить каждый PTY-chunk отдельной SQLite-строкой; сегментировать архив. Большие тексты файлов и полные терминальные буферы не сохранять в `ViewPreferences`. Отдельный draft storage нужен только если принято восстановление несохранённых правок.

## Три независимых состояния

1. Процесс: `notStarted / starting / running / exited / failed / interrupted / unknown`.
2. Агент: `unknown / working / waitingForInput / taskCompleted / error`.
3. UI / история: `visible / hidden / archived` и `unread / read` как отдельные признаки.

`running` не означает `working`. `taskCompleted` не означает `exited`. Архивированная сессия может иметь историю и завершённые runs; архивирование живой сессии обрабатывается явной политикой.

## События

`sessionCreated`, `runStarted`, `inputSubmitted`, `outputObserved`, `taskStarted`, `inputRequired`, `taskCompleted`, `runExited`, `runInterrupted`, `historyOpened`, `providerResumed`, `runtimeReattached`, `titleChanged`, `terminalTitleObserved`, `attentionSignal`, `attentionRead`, `cwdReported`, `workspaceUnavailable`.

Источник: `runtime / providerHook / providerStructuredEvent / terminalSignal / user / heuristic`. `terminalSignal` — последовательности OSC / BEL, полученные от движка (`CLI-INTEGRATION.md`, «Терминальные сигналы»). Надёжность: `confirmed / inferred / unknown`. Inferred события не должны притворяться точными границами задач. `outputObserved` агрегируется и не записывается каждый символ.

## Контракты

- ID стабильны; переименование проекта / сессии не меняет связь истории.
- Работа в общей папке и worktree — разные WorkspaceID. Открытый файл и diff привязаны к WorkspaceID и canonicalPath.
- Launch cwd фиксируется в Run; смена shell cwd может отслеживаться через поддержанный протокол, но не угадывается из произвольного prompt.
- Provider session ref сохраняется только если получен через проверенный механизм; это не внутренний SessionID приложения. Для Claude он генерируется приложением и передаётся `--session-id`; `--fork-session` при resume создаёт новый ref, который записывается в Run.
- Заголовок терминала (`terminalTitle`) — предложение названия; при `titleSource = user` он не меняет `title`.
- UTC ISO8601 или Unix epoch с определённой точностью в БД; timezone не приклеивать к хранимой дате как единственный источник.
- Elapsed duration не вычислять слепо из wall clock при переводе часов. Старую длительность маркировать как оценочную, если монотонное измерение не сохранилось.
- Если UI сообщает «последний вывод», использовать lastOutputAt; «последний ввод» — lastInteractionAt. Не объединять их в неясное доказательство активности агента.
- Terminal checkpoint должен иметь version guard. Replay несовместимого checkpoint не должен падать; нужен fallback к записи или сообщение об ограничении.

## SQLite и миграции

Версионированные транзакционные миграции; constraints / indexes по проекту, последней активности, sessionId+sequence. Одна координируемая очередь записи; режим WAL допустим после проверки wrapper и политики checkpoint. Бэкап учитывать как согласованный снимок с WAL, а не одиночное копирование sqlite-файла во время записи.

Тесты: новая БД; upgrade предыдущей версии; rollback неудачной миграции; восстановление после прерывания записи; orphan transcript segment reconciliation; отсутствующий файл истории; Unicode и длинные пути; чтение 1000 сессий без загрузки всех transcript.

## Удаление и квоты

Удаление записи проекта не должно автоматически удалять исходники проекта или worktree. Удаление transcript — отдельная операция с понятным диапазоном. Автоматическая ротация действует только по принятой retention policy; активная запись не удаляется. Удалённую историю нельзя обещать восстановить через provider resume.
