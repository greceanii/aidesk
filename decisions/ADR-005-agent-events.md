# ADR-005 — Источники событий Claude / Codex и привязка к сессии

Дата: 2026-10-13
Статус: proposed (предварительно по фазе 00; финал — фаза 04, шаг 04.2)
Фаза: 00

## Контекст и требование

Главная боль пользователя — понять, какой агент ждёт ответа. Статус нельзя выводить из тишины или ключевых слов (`AGENTS.md`, п. 8). Нужны подтверждённые события, привязанные к конкретной сессии и запуску, без изменения глобальной конфигурации CLI (п. 12).

## Варианты

1. Hooks на один запуск + локальный unix-socket (provider hooks).
2. Терминальные сигналы из движка (OSC 7501 / 9 / 0/2, BEL).
3. Чтение приватных transcript-файлов CLI — отклонено (не API).
4. Глобальная установка hooks (как делают Superset и `cmux hooks setup`) — отклонено правилом 12.

## Решение (предварительное)

Использовать 1 и 2 вместе, с меткой надёжности.

**Привязка.** Каждый Run получает в окружении PTY `AIDESK_SESSION_ID`, `AIDESK_RUN_ID`, `AIDESK_EVENTS_SOCKET`, `AIDESK_HOOK`. Hook-команда (`AIDeskHook <provider> <event>`, часть bundle) читает JSON со stdin, добавляет эти ID, отправляет одну строку в socket (0600, `FD_CLOEXEC`), ничего не пишет в stdout, всегда выходит с 0. Приложение принимает событие, только если пара SessionID / RunID существует и Run жив. Payload хранится в виде сводки без текста промптов и ответов.

**Claude Code 2.1.296.** `claude --session-id <uuid> --settings <файл приложения>`; файл содержит hooks SessionStart, UserPromptSubmit, Notification, PermissionRequest, Stop, StopFailure, SessionEnd с командой `"$AIDESK_HOOK" claude <Event>`. Hooks из `--settings` **добавляются** к пользовательским (проверено debug-логом), пользовательские hooks не отключаются. Наблюдаемая последовательность: PermissionRequest ≈ при показе диалога, Notification `permission_prompt` ≈6 с спустя, Notification `idle_prompt` через 60 с простоя, Stop в конце хода.

**Codex CLI 0.162.1.** `-c hooks.<Event>=[{hooks=[{type="command",command=…,timeout=3}]}]` для SessionStart, UserPromptSubmit, PermissionRequest, Stop, SessionEnd, Interrupt. Доверие — тоже на один запуск: Codex читает `hooks.state` и из session flags; приложение получает ключ и `currentHash` каждого своего hook у самого Codex (`codex app-server` → `hooks/list`, ≈0,4 с, можно кэшировать по версии Codex и тексту hooks) и передаёт `-c 'hooks.state={"<ключ>"={trusted_hash="…"}}'` одной inline-таблицей (ключ содержит точку). Без `--dangerously-bypass-hook-trust` и без записи в `~/.codex`. SessionStart приходит на первом ходе, а не при запуске TUI. Идентификатор сессии Codex берётся из `session_id` SessionStart (UUIDv7, сравнивать целиком).

**Терминальные сигналы** (источник `terminalSignal`):

| Сигнал | Значение | Надёжность |
|---|---|---|
| Claude OSC 7501 `state=working / blocked:kind=permission / done / idle / clear` | машинный статус программы | высокая для Claude, но любой процесс может вывести OSC 7501 |
| Codex OSC 9 при `-c tui.notification_method="osc9"` | конец хода / запрос внимания (текст = ответ агента — не хранить) | `terminalSignal`, тип уточнять по hook |
| BEL | запрос внимания (Codex по умолчанию в конце хода) | `inferred` |
| OSC 0/2 | предложение имени (Claude — тема задачи без `-n`; Codex — «<тема> \| <каталог>» и спиннер во время работы) | для названия, не для статуса |

**Отказ.** Если hooks не пришли (CLI обновился, hook не доверен, socket недоступен) — статус `unknown`, терминал работает. Неизвестная пара SessionID / RunID — событие отвергается и пишется в диагностику.

## Доказательства

`validation/00-feasibility.md`, 00.8–00.10: две одновременные сессии каждого CLI, 18/18 событий принято с правильными ID; resume обоих CLI; checksum глобальных конфигов до и после совпали. `experiments/phase-00/scripts/codex_hooks.py`, `fixtures/claude-hooks.json`.

## Затронутые контракты

`CLI-INTEGRATION.md` (возможности CLI, привязка, терминальные сигналы), `ARCHITECTURE.md` (AgentAdapters), фаза 04 (04.1–04.6, 04.10), фаза 02 (02.4 — переменные окружения).

## Условия пересмотра

Новая версия Claude / Codex меняет hooks, формат trust или OSC 7501; финальное решение фазы 04; пользователь не включает hooks (тогда только терминальные сигналы и unknown).
