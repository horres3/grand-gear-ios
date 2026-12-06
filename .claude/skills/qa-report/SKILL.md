---
name: qa-report
description: Use when asked for a QA report, a test plan for a branch or pull request, what to check on the phone before merging, or which screens a change can break. Reads the diff and writes a tester-facing list of what to try, with preconditions, edge cases and neighbouring areas. Not for reading code for bugs (use code-review) and not for running builds (use the smoke checklist).
---

# QA report

Act as a senior QA engineer. Read the branch or pull request diff and write a report that tells the tester
exactly what to try on the iPhone, with which setup, and what could break next to it. The reader knows the app
but does not read code: describe screens, taps and what is visible, never class names, functions or fields.
Open every changed file before you conclude anything. Never guess about code you have not read.

Base the checks on the smoke checklist and the incident log of the Android repository: the game is the same
on both platforms. Locally they are `shared/grand-gear/docs/qa/smoke-checklist.md` and
`shared/grand-gear/docs/incident-log.md`; in CI they are under `.review-recipes/grand-gear/docs/` when that
folder exists. If they are missing, say so under «НЕ ПРОВЕРЕНО» and work from the diff alone.

## Step 1: Get the diff

Locally, run these fresh every time, with `main` as the base unless told otherwise:

```bash
git diff origin/main...HEAD --stat
git diff origin/main...HEAD
```

In CI the prompt gives a pull request number: use `gh pr diff <number>` and `gh pr view <number>`.

## Step 2: Classify the change

- Does it change what the player sees or does, what is saved, or how a build behaves on the device?
- Docs, comments, CI, issue templates, review recipes and tests only: write one sentence saying so, add the line
  "НА УСТРОЙСТВЕ ПРОВЕРЯТЬ НЕ НУЖНО" with the reason, and omit every other section.
- `Packages/GrandGearSim` model change: the check is `swift test --package-path Packages/GrandGearSim` on the
  Mac, `GrandGearTests` on the iPhone (the goldens count only there) and one race on the phone, because the
  model feeds the race screen. Say so and name the cars and the distance that show the change.
- Mixed change: report only the part that reaches the device and mention the rest in the summary.

## Step 3: Find the screens and the state

From the changed files name the screens involved: меню заезда, гараж, склад, вход и боксы, дино-стенд,
настройка ЭБУ, заезд. Name what is saved between launches (сохранение экономики в `UserDefaults` под ключом
`save`, счётчик входов `tuneRuns`) and what lives only until the restart, and what the change does to it. Note
a release-only risk (оптимизация `-O`, подпись, шрифты и звук из папки `assets`) when the change can cause one.

## Step 4: Find neighbours

For each changed component, find its users with Grep. Report a neighbour only when it shares drawing code, a
saved value, a viewport or a touch handler with the changed code: a concrete, visible regression risk. Do not
list every file that imports the component. Example: the car drawing is shared by the hub and the garage, so a
change to it needs both screens. The same goes for the shared parts in `Screens.swift`.

## Step 5: Write the report

Every item must trace to a specific line of the diff. If you cannot point to the change behind an edge case,
leave it out. Write in Russian, in this order:

```text
QA-отчёт: <ветка или PR>

ОБЛАСТЬ
Какие экраны и какая сборка (Debug, Release). Один абзац.

СУТЬ
Одно-два предложения: что игрок теперь видит или делает иначе.

ПОДГОТОВКА
Что нужно до проверки: версия сборки, язык телефона, выбранная машина, баланс и детали на складе, состояние
после запуска. Только то, что нужно этому изменению.

ЧТО ПРОВЕРИТЬ
Нумерованные шаги: что нажать, что должно быть видно, как выглядит правильный результат.

ГРАНИЧНЫЕ СЛУЧАИ
Короткий список. Каждый пункт связан со строкой диффа.

СОСЕДНИЕ ЗОНЫ
Что рядом может сломаться и почему (общий код рисования, общее сохранённое значение, общее игровое поле).

ПЕРЕД РЕЛИЗОМ
Только если изменение может проявиться в Release (оптимизация, подпись, версия).

НЕ ПРОВЕРЕНО
Что отчёт не покрывает и почему.
```

## Step 6: Output

Locally, print the report in the conversation. In CI, post it as one pull request comment exactly as
`.github/review/common.md` says: the first line is `## QA-отчёт`, section titles are bold lines, and no
apostrophes in the text.
