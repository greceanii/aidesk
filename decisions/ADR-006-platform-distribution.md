# ADR-006 — Минимальная macOS, архитектуры CPU, распространение и sandbox

Дата: 2026-10-13
Статус: proposed (предварительно по фазе 00; подтверждается в 01, канал распространения — в 12)
Фаза: 00

## Контекст и требование

Личное приложение для одного Mac: Apple M2 Pro, macOS 15.7.4. Произвольные shell, PTY, доступ к любым каталогам проектов и запуск установленных CLI. Xcode 26.3, Swift 6.2.4, SDK 26.2.

## Варианты

- Минимум macOS 14 / 15 / 26. SwiftTerm 1.99.0 требует macOS 11+, в spike использован `.macOS(.v14)`. Целевой Mac — 15.7; macOS 26 на нём не установлена.
- arm64 или universal. Intel-машин у пользователя нет; universal удваивает время сборки и тестирования.
- App Sandbox: несовместим с произвольными shell и доступом к любым проектам без security-scoped bookmarks на каждый каталог и временных исключений; запуск `~/.local/bin/claude` и `/opt/homebrew/bin/codex` из sandbox не поддерживается.

## Решение (предварительное)

- Deployment target **macOS 15.0**, только **arm64**.
- **Без App Sandbox.** Локальная сборка с ad-hoc подписью для личного использования (как spike). Hardened Runtime, Developer ID, notarization, updater — фаза 12 по выбранному каналу.
- Приложение не полагается на PATH окружения: из Finder он `/usr/bin:/bin:/usr/sbin:/sbin`, LANG отсутствует, cwd `/` (проверено настоящим запуском из Finder). Launch profile задаёт PATH, LANG и абсолютные пути CLI (`CLI-INTEGRATION.md`, 00.11).

## Доказательства

`validation/00-feasibility.md`, 00.1 и 00.11; spike `experiments/phase-00/` (macOS 14+ в Package.swift, работает на 15.7.4).

## Затронутые контракты

Фаза 01 (01.3 deployment target, схема сборки), фаза 12 (канал распространения), `STATUS.md`.

## Условия пересмотра

Появление второго Mac (Intel или старее macOS 15); требование распространять приложение другим людям; переход целевого Mac на macOS 26 с API, ради которых стоит поднять минимум.
