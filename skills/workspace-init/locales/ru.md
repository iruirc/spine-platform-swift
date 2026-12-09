## description
Создаёт новый multi-package SPM workspace через интерактивный Q&A или из готового workspace.yml.

## preflight_header
workspace-init pre-flight:

## preflight_required_yq_ok
- required: yq        ✓ (v{version})

## preflight_required_yq_missing
- required: yq        ✗ (установи: brew install yq)

## preflight_required_swift_ok
- required: swift     ✓ ({version})

## preflight_required_swift_missing
- required: swift     ✗ (установи Xcode или тулчейн Swift)

## preflight_required_swift_too_old
- required: swift     ✗ ({version} < 6.0; пакет генерируется под языковой режим Swift 6)

## preflight_optional_gh_ok
- optional: gh        ✓

## preflight_optional_gh_missing
- optional: gh        ✗ (нужен для use_gh: true)

## preflight_optional_xcodegen_ok
- optional: xcodegen  ✓

## preflight_optional_xcodegen_missing
- optional: xcodegen  ✗ (нужен для блока project:)

## qa_toolkit_lang
Язык конфига тулкита и остального диалога: [en | ru]

## qa_workspace_name
Имя workspace (формат [A-Za-z][A-Za-z0-9-]*):

## qa_project_block
Добавить блок `project` (host-приложение)?

## qa_groups
Использовать группы пакетов (разнести пакеты по поддиректориям)?

## qa_remotes
Имена top-level remote (через запятую, ≥1):

## qa_pkg_name
Имя следующего пакета (ПУСТАЯ строка — завершить добавление пакетов):

## qa_pkg_archetype
Архетип:

## qa_pkg_version
Версия (по умолчанию 0.1.0):

## qa_pkg_deps
Workspace-зависимости (мультивыбор):

## qa_pkg_git_url
Git URL для remote «{remote}»:

## qa_pkg_external_dep
Добавить внешнюю SwiftPM-зависимость? [y/N]

## qa_pkg_external_dep_url
URL внешней зависимости:

## qa_pkg_external_dep_version
Требование к версии — from, exact, branch или revision и значение (пусто = без требования):

## qa_pkg_dep_exception
«{dep}» имеет архетип {dep_archetype}; пакет-{archetype} не может зависеть от него напрямую: [allow = записать как исключение в allowed_deps | drop = убрать {dep} из deps]

## qa_defaults_platforms
Минимальные версии платформ для пакетов этого workspace: [ios 17.0 + macos 14.0 (по умолчанию) | ios 16.0 + macos 13.0 | ios 17.0 | ввести вручную]

## qa_defaults_platforms_custom
Платформы списком через запятую, например ios=17.0,macos=14.0:

## qa_defaults_tests
Фреймворк тестов этого воркспейса — его пакетов и создаваемых им приложений: [swift-testing (по умолчанию) | xctest | quick-nimble]

## qa_tasks_enabled
Создать общий корень задач в workspace (рядом с репо приложений и пакетов)? (Y/N, по умолчанию Y)

## qa_tasks_mode
Как создавать корень задач? [sibling = репо Work в корне workspace, задачи в Work/tasks (по умолчанию) | path = старая раскладка: репо задач по произвольному относительному пути, не ./Work | symlink = Work ссылается на уже существующий внешний репозиторий задач]

## qa_tasks_path
Путь к корню задач (относительно корня workspace, по умолчанию ./Tasks):

## qa_tasks_symlink_target
Цель ссылки Work (абсолютный путь или относительный от корня workspace, можно с .., например ../../<name>-Work). Цель должна уже существовать:

## qa_docs_enabled
Создать общую Docs/-папку в корне workspace (рядом с репо приложений и пакетов)? (Y/N, по умолчанию Y)

## qa_docs_mode
Как создавать Docs/? [sibling = mkdir + git init в корне workspace (по умолчанию) | path = то же, но по произвольному относительному пути | symlink = ln -s на внешнюю папку]

## qa_docs_path
Путь к Docs/ (относительно корня workspace, по умолчанию ./Docs):

## qa_docs_symlink_target
Цель symlink для Docs/ (абсолютный путь или относительный от корня workspace, можно с .., например ../../Docs):

## qa_toolkit_mode
Режим тулкита — `manual` ждёт подтверждения по ходу прогона задачи, `auto` идёт без остановок: [manual (по умолчанию) | auto]

## qa_toolkit_progress
Сколько рассказывает прогон задачи: [quiet | normal (по умолчанию) | live]

## qa_bootstrap_use_gh
Создавать GitHub-репо через gh?

## qa_bootstrap_push_after_init
Пушить initial-коммиты на remote?

## qa_bootstrap_commit_after_init
Авто-коммитить initial scaffolding?

## confirm_summary_header
Будет создано:

## confirm_prompt
Продолжить? (Y/N)

## abort_no_changes
Отменено; изменения файловой системы не выполнены.

## error_validation
Валидация workspace.yml упала; см. ошибки выше. exit 2.

## error_step_failed
ошибка на шаге {step}: {details}
для продолжения после исправления: workspace-init --resume

## report_success
Workspace готов. Дальше: открой {workspace_name}.xcworkspace

## qa_project_name
Имя project'а (используется для именования app-таргетов):

## qa_add_ios_app
Добавить iOS-приложение в этот project? (Y/N)

## qa_add_macos_app
Добавить macOS-приложение в этот project? (Y/N)

## qa_app_repo_name
Имя репо для {platform} (по умолчанию {default}):

## report_app_swift_init_pending
Будут запущены /swift-init для: {apps_csv}

## error_app_swift_init_failed
swift-init упал для {app}: {details}

## error_root_has_workspace
В {root} уже есть workspace: лежит workspace.yml, а .workspace-init.state от прерванного запуска нет. Запусти workspace-init в пустой папке (или передай --dir <path>); прерванный запуск продолжает --resume. exit 4.

## note_app_stack_reconfirm
{app}: проект уже на диске, но swift-init остановился до того, как SPINE.md его записал (сам конфиг для первого приложения, строка в ## Modules для следующих). Стек для записи: {stack}. Подтверди его или дай исправленные значения — запись будет сделана без повторного запуска swift-init.

## error_xcodegen_missing
xcodegen не найден в PATH (нужен для генерации project'а при наличии project-блока). Установка: brew install xcodegen

## qa_tasks_symlink_target_missing
Нет репозитория задач по пути {target} (считая от корня workspace). Сначала создай его или укажи другую цель:

## error_work_target_missing
Нет репозитория задач по пути {target}; создай его и запусти workspace-init --resume. Ничего не создано. exit 4.

## error_work_link_missing
Work — не ссылка на {target}: setup не закончил объявлять репозиторий задач. Запусти /setup в корне workspace, затем workspace-init --resume. exit 4.

## error_work_line_missing
В ## Paths файла SPINE.md нет строки "- Work:": setup не закончил объявлять репозиторий задач, и /Work ещё нет в .gitignore. Ничего не создано. Запусти /setup в корне workspace, затем workspace-init --resume. exit 4.
