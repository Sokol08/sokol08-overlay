# Реестр инструментов

Координационный каталог root-диспетчера: переиспользуемые приёмы и инструменты,
найденные по ходу задач. Записи не удаляются молча — устаревшее помечается.

## hookshot-build (2026-12-04, линия HOOKSHOT-EBUILD)
- Назначение: CLI-обёртка пайплайна Hookshot (`nx2/make_game.py`), ставится пакетом
  `games-emulation/hookshot`; знает read-only дерево инструментов, рабочий каталог
  (`HOOKSHOT_WORK` → `OOT_WORK`) и все оптимизационные knобы из
  `/etc/hookshot/hookshot.conf` + `hookshot.defaults`.
- Использование: `/usr/bin/hookshot-build --check --nup "<дамп>.nup"` (верификация дампа без сборки);
  `--nup … --out <папка> --language ru --jobs 15 --log <файл>` (сборка); `--update <папка>`;
  `--play [<папка>]`; запуск игры — `/usr/bin/hookshot` + `HOOKSHOT_GAME`.
- Ключевые knобы: `HOOKSHOT_MARCH`(пусто=_native), `HOOKSHOT_CHUNK_OPT=all`,
  `HOOKSHOT_CHUNK_LEVEL=O2`, `HOOKSHOT_CHUNK_PART_MB=6`, `HOOKSHOT_SPLIT_GIANTS=8`,
  `HOOKSHOT_LIGHT_PASSES=1`, `HOOKSHOT_HOT_LIST=1`, `HOOKSHOT_MEM_RESERVE_GB=8`
  (на этой машине обязателен: живёт ~55 GiB-процесс), `HOOKSHOT_KEEP_BUILD_FILES=1`.
- Границы: полную сборку гонять только от обычного пользователя (в его objcache) и при
  `MemAvailable ≥ ~40 GiB`; с 6–8 GiB MemoryGate оставляет один компилятор.

## ebuild пофазно вне merge (2026-12-04)
- Назначение: проверить ebuild (особенно live/git-r3) без установки и без правки системы.
- Использование: `ebuild --force "$(pwd)/hookshot-9999.ebuild" manifest`, затем
  `ebuild … setup unpack prepare configure compile`; для live-ebuild нужен
  `src_unpack() { git-r3_src_unpack; default; }`, иначе `SRC_URI` (доп. дисты) не распаковывается.
- Без прав root (2026-12-17, линия STRATA-UPDATE 0.2.32): ordinary-user'ом фазы падают на
  `chown(…/distdir, gid=250)` (`prepare_build_dirs.py:521`), потому что юзер вне группы `portage`.
  Обход штатными env, ничего в системе не меняется:
  `DISTDIR=/tmp/opencode/distfiles PORTAGE_TMPDIR=/tmp/opencode/portage-tmp PORTAGE_USERNAME=sokol08
  PORTAGE_GRPNAME=sokol08 ebuild --force "$(pwd)/…/<ebuild>" setup unpack prepare configure clean`.
  Хэши Manifest от оверрайднутого DISTDIR не зависят (portage считает их по содержимому файла).
- Подводный камень (2026-12-17): `USE=<глобально>` НЕ перебивает `/etc/portage/package.use` атома —
  эбилд по абсолютному пути всё равно получает “effective USE” атома (портage докидывает оверлей в
  PORTDIR_OVERLAY), поэтому снять `USE=desktop` через env нельзя; вместо этого — сухой
  `patch -p1 --dry-run` по файлам, которые патчит desktop-ханк, плюс проверка, что патч реально
  применился в `prepare`.
- `check_required_use(REQUIRED_USE, <включённые флаги>, iuse_match, eapi='8')` для ${ROCM_REQUIRED_USE}
  строится вручную из `eclass/rocm.eclass` по `ROCM_VERSION` установленного `dev-util/hip`
  (подробности — в записи «Проверка REQUIRED_USE без записи в /etc/portage» ниже).

## portage-клон оверлея ≠ рабочая копия (2026-12-04)
- Назначение: `emerge` читает `/var/db/repos/sokol08-overlay` (sync-type=git), а коммиты делаются
  в `~/IdeaProjects/sokol08-overlay`. После push клон надо привести: `git checkout -- . &&
  git clean -fd <новые каталоги> && ego sync sokol08-overlay`.
- Использование: перед `git push` — `SSH_ASKPASS= git push origin HEAD:master`
  (в окружении висит `ksshaskpass`, иначе git подвисает вместо отказа).

## strata: картинковый ридер в ebuild (2026-12-06, линия STRATA-OVERLAY)
- Назначение: заставить Portage-сборку Strata отдавать vision («Читать картинки»); ни наш
  `sci-ml/strata-0.2.15`, ни `::pf4public sci-misc/strata` ридер не строили, и лаунчер
  честно писал "does not ship any picture reader".
- Использование: второй отдельный CMake-пасс `cmake -S "${S}/terminal/tools/vision"` (ридер
  НЕ входит в top-level проект), цель `strata-vision`, HIP-вариант = переименованный вывод
  `strata-vision-hip`; затем кладём оба бинаря в стейдж движка и стемпим `BUILD.json`
  (`vision=gpu`, `vision_cpu`, `vision_gpu`, `vision_archs`), `package_engine.py --tree`,
  `--no-picture-reader` — только при USE=-vision. Проверка после merge: `ls` обоих бинарей в
  компоненте, `"vision"` в `BUILD.json`, `STRATA_VISION_STATUS=1 strata launch`.
- Ключевые knобы: `USE=+vision` + `vision? ( hip )`; `--allow-lib` для системных HIP-библиотек;
  CPU-fallback работает только если `strata-vision` лежит РЯДОМ с `strata-vision-hip`.
- Границы: на RDNA3 (gfx1100) `strata-vision-hip` по апстримному `docs/AMD_HIP.md:420` исторически
  не запускался — проверять usage-строкой (`strata-vision-hip 2>&1 | grep -q mmproj`) и
    `ldd … | grep 'not found'` (пусто); `--help` ридеры не знают (exit 2).

## live-ebuild без git-r3: snapshot-пин (2026-12-06)
- Назначение: `9999` для репозитория, tree которого ~50 МБ в архиве: полный клон истории при
  каждой сборке не нужен, а воспроизводимость нужна.
- Использование: `STRATA_LIVE_PIN=<sha>` + `SRC_URI="${REPO}/archive/${PIN}.tar.gz -> ${P}.tar.gz"`
  (rename gives one DISTFILE), `S="${WORKDIR}/Strata-${STRATA_LIVE_PIN}"` — GitHub именем папки
  внутри архива берёт ref из URL, т.е. полный sha, поэтому rename папку не меняет.
- Цикл обновления: `git ls-remote <repo> HEAD` → новый sha в `STRATA_LIVE_PIN` →
  `ebuild --force …/strata-9999.ebuild manifest` → коммит.
- Границы: работает, пока GitHub раздаёт `/archive/<sha>.tar.gz`; `.git` внутри нет — всё, что
  читает git (стафинг коммита), надо передавать переменной (`STRATA_COMMIT`).

## Manifest при thin-manifests = true (2026-12-06, уточнение)
- Usage: оверлей Sokol08 имеет `thin-manifests = true`, `use-manifests = strict`,
  `sign-manifests = false`, `sign-commits = false` → в `Manifest` корректно лежат ТОЛЬКО
  `DIST`-строки; отсутствие `AUX`-записей на `files/*` дефектом не является.
- Подпись: `sign-commits` был объявлен `true` при отсутствии GPG-ключа (коммиты не подписаны,
  `repoman` не установлен). С 2026-12-06 в `metadata/layout.conf` стоит `false` — декларация
  совпала с реальностью. Цена: целостность `files/*` (патчи, лаунчер) обеспечивает только git
  поверх HTTPS; вернутся к подписи можно, включив `commit.gpgsign` и задизейблив `sign-commits`.
- Проверка: `ebuild --force <ebuild> manifest && grep -c '^DIST' Manifest`; размеры/хеши сверять
  с фактическими `stat`/`sha512sum` по DISTDIR.

## ebuild: doins помнит последний insinto (2026-12-06, линия STRATA-INSTALL)
- Симптом: `strata launch` падает на `ModuleNotFoundError: No module named 'tools.gguf_reader'`,
  хотя сборка прошла, merge успешен, а в `elog` ни строки об этом блоке, ни ошибки. Каталог
  `/usr/lib64/strata/tools/` пуст, зато `…/docs/tools/` содержит ровно те же 44 файла.
  (`strata components` при этом работает: он `tools` не импортирует — обманчивый «пакет цел».)
  (Уточнение 2026-12-17: ожидаемое число `.py` зависит от версии — наmerge 9999@7db5058 их 47,
  на v0.2.32 будет 49; считать по closure своего дерева, см. «tools-closure» в глоссарии.)
- Причина: `doins`/`doins -r` пишут в последний `insinto`. В `src_install` перед блоком staging
  `tools` стоял `insinto "/${libdir}/docs"`, и closure уехал в `docs/tools`.
- Использование: после каждого `insinto "<подкаталог>"`/`doins` явно возвращать нужное место —
  `insinto "/${libdir}"` перед `doins -r "${stage}/tools"` (так делает `::pf4public`).
- Проверка, что пакет владеет python-пакетом, а не просто «файлы на диске есть»:
  `equery f sci-misc/strata | grep -c '^/usr/lib64/strata/tools/.*[.]py$'` → 44, и
  `PYTHONPATH=/usr/lib64/strata python3 -c 'import tools.gguf_reader'`. Файлы, положенные руками,
  портage удалит при следующем unmerge — такие подстилки masquerade под рабочую установку.
- Границы: приём не про strata — любой ebuild, ставящий python-пакеты рядом с `docs`/`doc`.

## Сравнение патчей дистрибутива с нашим: сухой прогон + содержательная дифф-сверка (2026-12-11, линия STRATA-PATCHES)
- Назначение: решить, брать ли патч из чужого репозитория (`::pf4public`), если свой уже есть.
  «Патч применяется» ≠ «патч делает то же самое»: первый критерий ничего не говорит о покрытии.
- Использование, по шагам:
  1. `patch -p1 --dry-run` каждым кандидатом по КАЖДОМУ нашему дереву (тарбол релиза и
     live-пин) — отсекает кандидатов, которые не ложатся (старый layout без `engine/`,
     удалённые файлы вроде `ggml/src/ggml-cuda/mma.cuh`);
  2. нормализация диффов в множество действий `(файл, «-»/«+», строка)` и сравнение множеств:
     скрипт `patchcmp.py` (`python3 patchcmp.py <наш> <кандидат>`, вывод — «только в A/B» и
     число общих действий; `git apply --check`/`diff -u` для этого непригодны — они сравнивают
     байты, а не покрытие);
  3. инвентаризация целей по дереву (`grep -rn "__bf16.*ext_vector" engine/`), чтобы видеть,
     сколько всего мест требует фикса и какие намеренно не патчатся.
- Итог по strata: `wmma-bf16-r1` ⊂ `wmma-bf16-r2` ≡ наш патч (5 ханков, 0 отличий); два патча
  сразу применить нельзя — второй отваливается как уже применённый; цели — 7 сайтов, из них
  `hip_unsloth_wmma.hpp:207` (trap-заглушка) и SYCL-копия не патчатся осознанно.
- Границы: сравнение множеств не проверяет применимость (шаг 1) и не проверяет семантику
  правки — её читает человек по якорям `файл:строка`; нормализация игнорирует номера строк и
  контекст, поэтому «равные множества» ≠ «идентичные файлы патча».

## cmp-инвентарь двух деревьев релизов (SAME/DIFF) + grep только по DIFF (2026-12-17, линия STRATA-UPDATE)
- Назначение: при выводе нового эбилда из старого понять, какие якоря (файл:строка в комментариях
  и ханках) переехали, а какие остались байт-в-байт, не читая два дерева целиком.
- Использование: распаковать оба дерева в scratch; `for f in $(список целевых файлов): cmp -s A/$f B/$f &&
  echo "SAME $f" || echo "DIFF $f"`; дальше `grep -n` интересующих якорей — ТОЛЬКО по DIFF-файлам.
  Так же проверяется, что requirements/setup-файлы не менялись (⇒ RDEPEND не трогаем).
- Границы: SAME/DIFF не говорит о семантике — номер строки всё равно перечитывается по DIFF;
  список целей должен быть именно списком якорей эбилда, иначе пропустите новый файл.

## python-скрипт пакетных правок текста с assert count==1 (2026-12-17, линия STRATA-UPDATE)
- Назначение: безопасно перезакодить десятки номерных якорей в большом ebuild (1700+ строк) без
  ручных search/replace и без риска «молча заменили не там».
- Использование: список пар (старое→новое); для каждой `assert text.count(old)==1`; заменить;
  в конце `bash -n <ebuild>`; вывод «заменено N/N» и дельты строк. Любое отклонение — падение ДО записи.
- Границы: требует уникальности подстрок; не заменяет перечитывание дерева (скрипт лишь применяет
  уже извлечённые факты).

## Проверка REQUIRED_USE без записи в /etc/portage (2026-12-11, линия STRATA-PATCHES)
- Назначение: убедиться, что новая группа USE-флагов (взаимоисключающие профили моделей) не
  ломает существующий `emerge -pv` с текущим `/etc/portage/package.use` — когда `emerge` читает
  клон оверлея (`/var/db/repos/sokol08-overlay`, отстаёт от рабочей копии), а `emerge -pv
  ./<ebuild>` бесполезен («You need to adjust repos.conf to emerge this package»).
- Использование: `python3` + `from portage.dep import check_required_use` —
  `check_required_use(REQUIRED_USE, <список ВКЛЮЧЁННЫХ флагов>, iuse_match, eapi='8')`, где
  `iuse_match` — колбэк по IUSE пакета (флаг вне IUSE → `InvalidDependString`).
  Берём `IUSE` и `REQUIRED_USE` прямо из файла ebuild, дефолты `+` — из токенов IUSE.
  Пример проверки: `{дефолт владельца: ok, profile-B: ok, оба флага группы: отказ,
  ling32+hip: отказ}`.
- Подводные камни: функция возвращает объект `_RequiredUseBranch`, а не bool — результат
  смотреть через `bool(...)`; аргумент `use` — только включённые флаги (без `+`/`-`);
  без DNF-нормализации группа проверяется корректно, а `${ROCM_REQUIRED_USE}` подставляется
  вручную из `eclass/rocm.eclass`; оператор `??` в portage этой машины ведёт себя как
  «не более одного» (ноль включённых — принимается), поэтому в ebuild нужен фолбэк значения
  (`$(usex … <другое> <дефолт>)`), иначе «ни один флаг» тихо меняет смысл сборки.

## Аудит env-флагов пакета: getenv-сайты апстрима + живое подтверждение (2026-12-11, линия ENV-STRATA)

Приём для «оставить только полезные переменные окружения»: не гадать по именам, а
проверить три факта.

1. читается ли вообще (в снапшоте той версии, что стоит, и той, что ставим — ловит
   переименования):
   `grep -rlo "STRATA_NAME" <tree>/engine <tree>/terminal | wc -l`
   и место чтения с дефолтом: `grep -rn '"STRATA_NAME"' <tree>/engine/src | head -1`
   (смотреть, сравнивается ли значение с `0`/`1` или только наличие: `getenv` без
   сравнения = «наличие включает», `=0` не выключит);
2. ставит ли его сам движок/лаунчер (тогда строка в `/etc/environment` бессмысленна):
   `grep -n 'set_default_env("' <tree>/engine/src/program/generate.cpp` и сверка
   `run-config` (`~/.local/share/strata/install/*.json`) с `tr '\0' '\n' < /proc/<pid>/environ`
   — видно реальное значение живого процесса;
3. подтверждено ли поведение в логе: `grep -ac "dense MMQ on" <log>`,
   `grep -a "hipBLASLt tuning enabled" <log>` — отсутствие ожидаемой строки = флаг не работает.

Для не-strata переменных так же проверяется, читает ли их рантайм:
`strings -a /usr/lib64/libhsa-runtime64.so.1 | grep -c '^HSA_…$'` (0 = мертво).
Доставку `/etc/environment` проверять без перелогина: `su - <user> -c 'env | grep ^STRATA_'`
(сработает, если `pam_env.so` в `/etc/pam.d/system-login`).

## cargo vendor --locked на live-пине: дрейф lock от сплошного бампа версии (2026-12-18, линия STRATA-CARGO)
- Симптом: `emerge sci-misc/strata-9999` падает в `unpack` — «vendoring the tauri crates failed»;
  в `temp/cargo-vendor.log`: `cannot update the lock file … because --locked was passed` (rc=101).
  Сеть и `network-sandbox` ни при чём (проверено: `PORTAGE_RESTRICT` содержит `network-sandbox`
  при `USE=build-online`, механика portage `doebuild.py:241-252`).
- Диагностика без прав root (лог фазы принадлежит portage:portage 0700): повторить вызов у себя
  на том же дереве — `CARGO_HOME=<scratch>/home CARGO_NET_OFFLINE=false cargo vendor --locked <dir>`
  из `app/desktop/src-tauri`; затем в КОПИИ дерева прогнать без `--locked` и
  `diff -u <shipped>/Cargo.lock <copy>/Cargo.lock` — дельта показывает точную порчу.
- Найденное: сплошная замена версии апстримом задевает сторонние записи lock (time-macros
  0.2.32 → 0.2.33 при checksum от 0.2.32). Cargo обязан переписать lock → `--locked` отказывает.
- Использование: в live-эбилде `--locked` пробовать, при отказе повторять без него (cargo чинит
  lock в ${S}); в релизных оставлять строгим. Проверка лечения — реальная фаза `unpack`
  (rc=0, «vendored 525 crate sources»), а не только `bash -n`.
- Границы: офлайн-путь через `strata-desktop-<PV>-crates.tar.xz` в DISTDIR битый lock НЕ лечит.

## Глоссарий терминов

| term | def | v | touched | status | source |
|---|---|--:|---|---|---|
| STRATA_TAG_COMMIT | В наших ebuild-ах sci-misc/strata это sha ОБЪЕКТА аннотированной метки `refs/tags/v${PV}`, а не dereferenced-коммита (`refs/tags/v${PV}^{}`): 0.2.29 = `c9eea967…` при комите `3f72fa28…`, 0.2.32 = `cacff94d…` при комите `5b5df5c…`. Used for BUILD.json «source» and STRATA_COMMIT для desktop-стейджинга. | 1 | 2026-12-17 | active | ses_d82709529ffevMC46YSKmOyiNR |
| ENGINE_PV | Версия движка из `project(strata VERSION …)` в `engine/CMakeLists.txt:13` (0.2.29 → 0.1.77, 0.2.32 → 0.1.81, пин 4f07a6b1 → 0.1.83); ebuild читает её динамически в `src_prepare`, из неё имя каталога компонента `0.<ENGINE_PV>-linux-x86_64-hip-rx7900`. | 1 | 2026-12-17 | active | ses_d82709529ffevMC46YSKmOyiNR |
| tools-closure (closure-число tools) | ДВА разных знаменателя — не путать: (а) union-набор, который стейджит НАШ `src_install` (`INSTALLER_TOOLS|INSTALLER_SCRIPTS|setup_tool_imports|local_imports|TOOLS_SUBSET` из `tools/packaging/package_terminal.py`, имена резолвятся в `terminal/tools/<name>.py`, плюс `chat.py`+`highlight.py` по имени): v0.2.29 — 46 имён (48 `.py`), v0.2.32 и пин 4f07a6b1 — 47 имён (49 `.py`), merge пина 7db5058 поставил 47 `.py`; (б) подмножество, которое апстримовый `package_terminal.py` кладёт в СВОЙ архив: 43 (0.2.29) → 44 (0.2.32). Дельта релиза в обоих случаях +1 модуль (`qwen4_mtp_strata_rt`). Проверка после merge: `equery f sci-misc/strata | grep -c '^/usr/lib64/strata/tools/.*[.]py$'` сверять с closure СВОЕГО дерева (скрипт из эбилда), а не с памятными числами. | 3 | 2026-12-18 | active | ses_e0d927e2cffe77kiKigYfCq42H |
| grep-guard wmma-патча | Условие применения wmma-bf16-патча в `src_prepare`: `use hip && grep -q "typedef __bf16 hb16 __attribute__((ext_vector_type(16)));" ${S}/engine/src/prefill/wmma_gemm.cu` — если upstream починит typedef, патч становится no-op, а не reject. | 1 | 2026-12-17 | active | ses_d82709529ffevMC46YSKmOyiNR |
| strata-desktop-${MY_PV}-crates.tar.xz | Не DIST-строка `SRC_URI`, а опциональный файл DISTDIR: `src_unpack` вендорит краиты desktop'а из него (layout `cargo_home/gentoo`), иначе тянет 526 краитов по сети (ewarn в `unpack`). Сети требует ровно фаза `unpack`. | 1 | 2026-12-17 | active | ses_d7fa881adffeyMoEiwJxhCbVf2 |
| ${ROCM_REQUIRED_USE} | Строится в `eclass/rocm.eclass` (`_rocm_set_globals`) как `|| ( amdgpu_targets_* )` по `ROCM_VERSION` установленного `dev-util/hip`; списки official/unofficial target'ов между репами различаются (у ::stuff 24, у ::gentoo 30, gfx1100 есть в обоих) — при проверке REQUIRED_USE подставляется вручную. | 1 | 2026-12-17 | active | ses_d7eb34738ffe2NLEBcC0PG3W0o |
| PORTAGE_USERNAME / PORTAGE_GRPNAME | Штатные env portage (`portage/data.py`): имя пользователя/группы portage. Позволяют гонять `ebuild <phase>` обычным юзером без chown-провала (`prepare_build_dirs.py:521`). | 1 | 2026-12-17 | active | ses_d7eb34738ffe2NLEBcC0PG3W0o |
| effective USE при `ebuild <путь>` | `ebuild` по абсолютному пути докидывает оверлей в PORTDIR_OVERLAY и берёт конфигурацию атома: `/etc/portage/package.use` сильнее глобального `USE` — переопределить USE env-переменной нельзя. | 1 | 2026-12-17 | active | ses_d7eb34738ffe2NLEBcC0PG3W0o |
| BUILD_DIR / CMAKE_USE_DIR пакета strata | `cmake_src_prepare` ставит `CMAKE_USE_DIR=${S}/engine`, `BUILD_DIR=${S}/engine_build`; CMakeCache искать именно там, а не в `${S}_build`; второй CMake-пасс (картинковый ридер) — отдельный каталог. | 1 | 2026-12-17 | active | ses_d7eb34738ffe2NLEBcC0PG3W0o |
