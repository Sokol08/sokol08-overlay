# Реестр инструментов

Координационный каталог root-диспетчера: переиспользуемые приёмы и инструменты,
найденные по ходу задач. Записи не удаляются молча — устаревшее помечается.

## hookshot-build (2026-12-04, линия HOOKSHOT-EBUILD)
- Назначение: CLI-обёртка пайплайна Hookshot (`nx2/make_game.py`), ставится пакетом
  `games-emulation/hookshot`; знает read-only дерево инструментов, рабочий каталог
  (`HOOKSHOT_WORK` → `OOT_WORK`) и все оптимизационные кнобы из
  `/etc/hookshot/hookshot.conf` + `hookshot.defaults`.
- Использование: `/usr/bin/hookshot-build --check --nup "<дамп>.nup"` (верификация дампа без сборки);
  `--nup … --out <папка> --language ru --jobs 15 --log <файл>` (сборка); `--update <папка>`;
  `--play [<папка>]`; запуск игры — `/usr/bin/hookshot` + `HOOKSHOT_GAME`.
- Ключевые кнобы: `HOOKSHOT_MARCH`(пусто=_native), `HOOKSHOT_CHUNK_OPT=all`,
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
  эбилд по абсолютному пути всё равно получает “effective USE” атома (portage докидывает оверлей в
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
- Ключевые кнобы: `USE=+vision` + `vision? ( hip )`; `--allow-lib` для системных HIP-библиотек;
  CPU-fallback работает только если `strata-vision` лежит РЯДОМ с `strata-vision-hip`.
- Границы: на RDNA3 (gfx1100) `strata-vision-hip` по апстримному `docs/AMD_HIP.md:420` исторически
  не запускался — проверять usage-строкой (`strata-vision-hip 2>&1 | grep -q mmproj`) и
    `ldd … | grep 'not found'` (пусто); `--help` ридеры не знают (exit 2).

## live-ebuild без git-r3: snapshot-пин (2026-12-06)
- **Снят с применения 2026-12-24** (коммит 69a0eec): `sci-misc/strata/9999` переведён на `git-r3`
  по HEAD `main` по требованию владельца («9999 не должен смотреть на конкретную версию»). Ниже —
  как работал snapshot-путь и где он всё ещё уместен (нужна воспроизводимость без клона истории).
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
  (Уточнение 2026-12-17: ожидаемое число `.py` зависит от версии — на merge 9999@7db5058 их 47,
  на v0.2.32 будет 49; считать по closure своего дерева, см. «tools-closure» в глоссарии.)
- Причина: `doins`/`doins -r` пишут в последний `insinto`. В `src_install` перед блоком staging
  `tools` стоял `insinto "/${libdir}/docs"`, и closure уехал в `docs/tools`.
- Использование: после каждого `insinto "<подкаталог>"`/`doins` явно возвращать нужное место —
  `insinto "/${libdir}"` перед `doins -r "${stage}/tools"` (так делает `::pf4public`).
- Проверка, что пакет владеет python-пакетом, а не просто «файлы на диске есть»:
  `equery f sci-misc/strata | grep -c '^/usr/lib64/strata/tools/.*[.]py$'` → 44, и
  `PYTHONPATH=/usr/lib64/strata python3 -c 'import tools.gguf_reader'`. Файлы, положенные руками,
  portage удалит при следующем unmerge — такие подстилки masquerade под рабочую установку.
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

## Инвентари дрейфа релиза: option/env/closure/-D (2026-12-24, линия STRATA-UPDATE-2)
- Назначение: считать дельту двух деревьев релизов числами, а не «на глаз». Скрипты лежат в
  scratch переиспользуемых позиций: `ses_d5a24178bffeFTg5pJ3wG9A3Tc/scratch/tools/`.
- `optscan2.py` — имя → мультимножество (файл:строка, дефолт, док) по всем `CMakeLists.txt`/`*.cmake`
  дерева; diff даёт «добавлено / удалено / дрейф дефолта» и вскрывает ЛОЖНЫЕ дрейфы (дубли `option()`
  в подпроектах glimmer/dsv41/nemochonk: главный якорь не менялся).
- `envcount2.sh` — метод B: уникальные литералы `"STRATA_*"` через `grep -o` с исключениями `tests`;
  без `-o` счёт занижает; форму чтения надо учитывать (`getenv` vs `RuntimeConfig::value`: 0 → 360
  имён в 0.2.34+), иначе дрейф выглядит как «228 удалённых».
- `check_dashd.py` (до сборки) — каждый `-DSTRATA_*` из `src_configure` всё ещё cache-переменная
  (`option()` или `set(... CACHE ...)`); `dashd_check.py` (после configure) — берёт реальные аргументы
  `cmake -C …` из лога фазы и сверяет с `CMakeCache.txt` (нормализация yes/no↔ON/OFF, значения с
  пробелами). Раскладка «26» по проходам: 19.engine + 6 vision + 1 условный (`old-cpu`).
- `closure3.sh` — tools-closure пересчитывается импортом `tools/packaging/package_terminal.py` ИЗ ДЕРЕВА
  и повтором его же формулы, а не по памяти; `livecheck.py` — ливность env-имени, форма чтения и
  наличие в `settings-register.json`.
- Граница: счётцы метод-зависимы (те же деревья: 2880/3260 против 2841/3218 при более грубых
  исключениях) — в артефакте и доке держать один базис и явно указывать метод.

## dry-run патчей: читать fuzz/offset, а не только rc (2026-12-24, STRATA-UPDATE-2)
- Симптом: `patch --dry-run` даёт rc=0 без «Hunk failed», но печатает «succeeded at 4306 (offset 1629
  lines)» / «with fuzz 2» — контекст съехал, guard-`grep` эбилда может перестать срабатывать.
- Приём: `patch -p1 -d <дерево> --dry-run -F0` + `grep -E 'succeeded at|with fuzz|offset'` по выводу;
  при любой находке — перегенерировать тела хунков по новому дереву (в шапке: якоря, чем сверялось).
- Доказательство «апстрим не починился» БЕЗ распаковки 60 МБ: `tar -xzOf <distfile> <путь-в-архиве>` —
  Читает ship-версию файла, нужную для guard-условий, которые проверяются до `eapply`.

## ловушка фазы: DISTDIR внутри фазы = зеркало только из SRC_URI (2026-12-24)
- Внутри фазы `${DISTDIR}` — зеркало `${T}/../distdir`, которое portage пересоздаёт на каждый вызов и
  наполняет ТОЛЬКО файлами из `SRC_URI`. Опциональный crates-архив, просто положенный в настоящий
  DISTDIR, фазой не виден → для офлайн-пути строка в `SRC_URI` обязательна.
- Смена live-пина делает закешированный distfile невалидным против digest нового Manifest (размер и
  хэш другие) — брать свежий архив или оверрайдить `DISTDIR` своим (жёсткие ссылки работают).
  Проверка: `strata-9999.tar.gz` старого пина (55605649 B) против Manifest нового = провал digest.
- Диагностика падающего в конце `unpack`: дорастить недостающее (vendor-дерево) и поставить маркер
  `.unpacked`, чтобы доработать `prepare`/`configure` — способ получить доказательства, НЕ лечение
  (лечение — в эбилде).

## live-ebuild на git-r3: идентичность сборки, сеть, патчи (2026-12-24, линия STRATA-LIVE)
- Механика: `inherit git-r3` + `EGIT_REPO_URI="${REPO}.git"` + `EGIT_BRANCH="main"` (проверять
  `git ls-remote --symref`, а не помнить имя ветки) + `EGIT_SUBMODULES=()` (когда `.gitmodules` нет).
  SRC_URI источника не содержит, явный `S=` не нужен (чекаут в `${WORKDIR}/${P}` = дефолтный S).
- Идентичность сборки: `strata_tree_commit() { git -C "${S}" rev-parse HEAD; }` → `BUILD.json
  "source"`, `--build-id`, Control `STRATA_COMMIT`. **`EGIT_VERSION` для этого непригоден**: он
  экспортируется только внутри unpack-фазы, а фазы — отдельные процессы bash; хелпер спрашивается
  по разу на фазу.
- `BDEPEND`: plain-строка eclass'а (`>=dev-vcs/git-1.8.2.1[curl]`) затирается нашим `BDEPEND=`,
  поэтому git перечисляется явно; **комментарий внутри `BDEPEND="…"` ломает парсинг метаданных**
  (`BDEPEND: Invalid atom (#)`, `ebuild manifest` rc=1) — комментарии к таким присваиваниям ставятся
  над ними.
- Сеть: `git-r3` сам добавляет `live` в `PROPERTIES`, и portage (`doebuild.py:241-252`) разрешает
  сеть в `unpack` по этому свойству ⇒ клон работает и без `USE=build-online` (для desktop-вендоринга
  сеть в `unpack` нужна всегда).Руки в `PROPERTIES` не нужны.
- Патчи live-дерева: `PATCH_PV` остаётся ссылкой на релиную пару, но применимость проверять
  `patch -p1 -d <клон HEAD main> --dry-run -F0` и grep по `succeeded at|with fuzz|offset`; при
  разъезде якорей — `PATCH_PV="${PV}"` + `files/strata-9999-*.patch` (механика обсуждена в эбилде).
  На 2026-12-24 пара `0.2.40` легла на `b931c306…` без fuzz/offset.
- Цикл обновления live: правка эбилда больше не нужна — `emerge -1 =sci-misc/strata-9999`.
  consequentially: у 9999 больше нет source-DISTFILE, у пакета 4 строки DIST вместо 5.

## Сверка списка целей compile с build.ninja, а не с прошлым эбилдом (2026-12-24, STRATA-BUILD-FIX)
- Симптом: `ninja: error: unknown target 'strata-load', did you mean 'strata-plan'?` в `src_compile`,
  при этом ни один исходник ещё не компилировался (т.е. это не дефект кода, а расхождение списка целей).
- Причина типа: апстрим переносит бинарники под `if(STRATA_BUILD_TESTS)` (у Strata - #6731:
  `strata-load`/`-concurrent`/`-overlap` в `engine/cmake/strata_gpu_engine.cmake:31-40`, при этом
  `strata-device` остаётся без гейта на `:23`). Эбилд с `STRATA_BUILD_TESTS=OFF` (USE=-test) не имеет
  этих целей в графе.
- Диагностика без компиляции: `grep -oE '^build (strata[-a-z0-9]*):' <BUILD_DIR>/build.ninja` +
  `grep -aE '^STRATA_BUILD_TESTS' <BUILD_DIR>/CMakeCache.txt`. Граница: `ninja -C <dir> -n <цель>`
  вне env фазы печатает «Re-running CMake…» и пересоздаёт build-файлы по кэшу - читать `build.ninja`
  безопаснее.
- Лечение: сокращать список целей в `src_compile` ДО того, что реально конфигурируется, и оборачивать
  `dobin` соответствующе (`if use test`), иначе падение переезжает в `src_install` (dobin по
  несуществующему файлу). Сверять не только `-DSTRATA_*` (это покрыто `check_dashd.py`), но и цели.

## Как читать портянку упавшего merge (2026-12-24)
- `/var/tmp/portage/<cat>/<pf>` создаётся `drwx------ portage`: сторонний пользователь не может ни
  `ls`, ни открыть `temp/build.log`, даже если сам лог `-rwxrwxrwx` (POSIX требует `x` на каждом
  каталоге пути). Проверка: `namei -l <путь>` - видно, на каком компоненте обрыв.
- Каналы чтения: `chmod o+x /var/tmp/portage/<cat>/<pf>` (файлы в `temp/` обычно доступны) либо из-под
  root `cat …/temp/build.log > /tmp/opencode/build.log && chmod 644 …`. `FEATURES=buildpkg`-логи
  (`/var/log/portage/`) не спасают: там только старые записи и режим `0640 portage`.
- Что смотреть в логе последовательно: `ninja: error:|CMake Error|error:` → блок `* ERROR … failed
  (<фаза> phase)` → `Call stack:` → «Working directory» и `S:` (там же путь к `temp/environment`).


## ebuild-фазы и Manifest без root: приватный PORTAGE_CONFIGROOT (2026-12-26, линия SOLIDCRAFT-EBUILD)
- Назначение: гонять `ebuild … manifest|setup|unpack|prepare`, когда `sudo` нельзя вводить
  (DISTDIR `/var/cache/distfiles` принадлежит группе `portage`, юзер в неё не входит), и когда
  нечего делать в системном DISTDIR.
- Использование: `mkdir -p /var/tmp/cfgroot/etc/portage/repos.conf`, в
  `/var/tmp/cfgroot/etc/portage/make.conf` — `DISTDIR=/var/tmp/sc-dist`, `PORTAGE_TMPDIR=/var/tmp/portage-sc`;
  `make.profile` — symlink на реальный; `repos.conf/gentoo.conf` = `location = /var/db/repos/gentoo`
  (без `sync-type`: значение `null` не поддерживается и печалит warning). Затем
  `PORTAGE_CONFIGROOT=/var/tmp/cfgroot ebuild <абсолютный-путь-к-эбилду> manifest`.
- Границы: категория эбилда должна быть известна из masters — на вымышленной категории
  (`dev-probe/…`) portage ругается «category is not listed in …/categories» и падает невнятным
  `KeyError: '<cpv>'` в `manifest.py:708`; env `DISTDIR=…` без CONFIGROOT не работает (settings
  берут make.conf). Дисты, скачанные в приватный DISTDIR, корневой portage не видит: перед merge
  их надо `rsync`-нуть в настоящий DISTDIR (хэши Manifest от этих же файлов, совпадут).
- см. `docs/plans/recipes/media-gfx-solidcraft-add-recipe.md`.

## Install-фаза эбилда без root и без компиляции: маркеры фаз + PORTAGE_INST_UID (2026-12-30, линия SOLIDCRAFT-EBUILD)
- Назначение: проверить `src_install` (состав `${D}`, `doins`/`dobin`-пути, QA-заметки) и поймать
  `use <flag>` вне IUSE, не пересобирая пакет 20+ минут и не имея `sudo`.
- Использование: (1) portage пропускает выполненные фазы по маркерам-файлам в `${BUILD_DIR}`
  (`.unpacked`, `.prepared`, `.configured`, `.compiled`, `.tested`) — но `ebuild … install` добирает
  **все пропущенные** фазы, поэтому сначала `touch "${BUILD_DIR}"/.compiled "${BUILD_DIR}"/.tested`,
  иначе стартует компиляция; (2) под `dobin` кладём заглушки: `cp /bin/date
  "${S}/$(cargo_target_dir)/<bin>"`, где `cargo_target_dir` - это `${CARGO_TARGET_DIR:-target}/<abi>`
  плюс `debug`/`release` (`cargo.eclass:486-490`); (3) падение `install -o 0 -g 0 … Operation not
  permitted` снимается своими `PORTAGE_INST_UID=$(id -u) PORTAGE_INST_GID=$(id -g)`
  (`ebuild-helpers/dobin:32`). После этого install даёт rc=0, «Final size of installed tree» и QA-
  список, а `${D}` разбирается `find ${D} -mindepth 2`.
- Границы: QA-вывод про заглушки врёт («Pre-stripped files found» — `/bin/date` уже stripped);
  `pkg_preinst`/`postinst` (xdg-базы) всё равно требуют root; ошибка `use <flag>` вне IUSE ловится
  только в самой фазе (`phase-helpers.sh:276`) — `setup/prepare/configure` её не показывают, а
  `repoman` на этой коробке не installed.
- см. шаг 8 в `docs/plans/recipes/media-gfx-solidcraft-add-recipe.md`.

## Офлайн-резолв графа cargo без merge: повторить cargo_src_unpack руками (2026-12-26, линия SOLIDCRAFT-EBUILD)
- Назначение: проверить, что `CRATES` в эбилде полный и что git/path-подмены попадают в граф, - без
  компиляции (секунды) и без root. Ловит отсутствующий crate, неверную версию и промах по
  подкаталогу архива.
- Использование: (1) каждый `*.crate` из DISTDIR -> `tar -x -C $VENDOR`, затем в каждый каталог
  `.cargo-checksum.json` вида `{"package": "<sha256 файла>", "files": {}}` - ровно как
  `cargo_crate_unpack`; (2) `config.toml` как `cargo_gen_config`: `[source.gentoo] directory =
  "$VENDOR"`, `[source.crates-io] replace-with = "gentoo"`, `local-registry = "/nonexistent"`,
  `[net] offline = true`; (3) `CARGO_HOME=$CH cargo metadata --offline --format-version 1`. Git-архив
  из SRC_URI (`-> <repo>-<sha>.gh.tar.gz`) `unpack` раскладывает в `${WORKDIR}/<repo>-<sha>`.
  Для git-зависимостей `[patch]` в конфиг писать только если они заданы в `[dependencies]`; если
  апстрим привёл их через `[patch.crates-io]` - см. следующий рецепт, а конфиг остаётся без patch.
- Номер-якорь этого выпуска: Cargo.lock = 939 пакетов, из них 813 реестровых (-> `CRATES`), 115
  path (`crates/*`, `solidcore/*`, `vendor/*`), 11 git (wgpu/naga 30.0.2 @ `b658cd09…`).
  Генерация CRATES: `name-version` у каждого `[[package]]` с
  `source = "registry+https://github.com/rust-lang/crates.io-index"`. После правки Cargo.toml резолв
  даёт 938 пакетов (813 реестровых + 125 path) - один git-дубль из лока исчезает.
## unbundle C-библиотек в Rust-пакетах: ZSTD_SYS_USE_PKG_CONFIG + удаление bundled .c (2026-12-26)
- Назначение: выполнить «использовать системные зависимости» там, где crate это умеет, и сделать
  это проверяемым, а не на веру.
- Использование: `export ZSTD_SYS_USE_PKG_CONFIG=1` + `app-arch/zstd:=` в RDEPEND +
  `find "${ECARGO_VENDOR}"/zstd-sys-*/ -name '*.c' -delete` (в ::gentoo - в `src_compile`, у
  solidcraft - в `src_prepare`, чтобы падать раньше). В `build.rs` zstd-sys 2.1.3 эта ветка идёт
  до компиляции bundled-кода и содержит
  `pkg_config::…probe("libzstd").expect(...)`, т.е. отсутствующая системная библиотека = падение
  сборки, а удалённые .c гарантируют, что скомпилировать её заново нечем.
- Границы: только zstd. У `ring` и `rquickjs-sys` системного маршрута нет (у rquickjs-sys
  единственный build-dep `cc`, bindgen в lock 0 раз ⇒ clang не нужен); `flate2`/`zip`/`image`
  и так pure-Rust (miniz_oxide, не zlib). ::gentoo-прецедент: `dev-python/uv` (:91,95),
  `dev-python/polars`.

## git-зависимость, приведённая через [patch.crates-io]: GIT_CRATES бессилен, править Cargo.toml (2026-12-26, линия SOLIDCRAFT-EBUILD)
- Назначение: когда апстрим берёт crate из git не в `[dependencies]`, а через
  `[patch.crates-io] wgpu = { git = "...", rev = "..." }`, обычный приём `GIT_CRATES`
  (приём `app-editors/zed`) НЕ работает, и эбилд надо писать иначе.
- Использование: (1) fetch архива репозитория по коммиту как обычной строки SRC_URI:
  `https://github.com/<owner>/<repo>/archive/<sha>.tar.gz -> <repo>-<sha>.gh.tar.gz`
  (`cargo_src_unpack` распаковывает не-.crate дисты в `${WORKDIR}`, каталог = `<repo>-<sha>`);
  (2) в `src_prepare` sed'ом заменить обе записи `[patch.crates-io]` на
  `path = "${WORKDIR}/<repo>-<sha>/<crate>"` и проверить, что `grep -c 'git = "' Cargo.toml` == 0
  (по rev проверять нельзя: путь замены содержит тот же rev).
- Почему так: cargo ищет `[patch]` по источнику самой зависимости. В конфиге eclass'а блок
  `[patch.'https://github.com/gfx-rs/wgpu']` (его даёт `GIT_CRATES`) адресует git-источник, а он
  у wgpu появляется только из результата другого patch, и цепочку crates-io -> git -> path cargo
  не разворачивает: offline-резолв падает на «unable to update
  https://github.com/gfx-rs/wgpu?rev=b658…: can't checkout from …: you are in the offline mode».
  С sed'ом тот же прогон даёт весь граф (938 пакетов: 813 реестровых + 125 path, из них 11 wgpu/naga
  из архива), а `Cargo.lock` cargo переписывает сам — поэтому `--locked/--frozen` не передаём
  (`--frozen` eclass ставит только в `cargo_src_install`, мы им не пользуемся).
- Границы: при `GIT_CRATES` eclass дополнительно печатал бы неиспользованные patch-блоки; без него
  `ECARGO_*`-конфиг чист. Правку надо дублировать на каждый git-источник манифеста.

## Имена cargo-feature'ов и план сборки — проверить без компиляции (2026-12-26, линия SOLIDCRAFT-EBUILD)
- Назначение: убедиться, что `--no-default-features --features "<список из эбилда>"` — это настоящие
  feature'ы выбранного `-p` пакета, и что под них хватает дистов, не запуская компилятор.
- Использование: в `${S}` после `ebuild … unpack prepare configure` (конфиг eclass'а уже в
  `${WORKDIR}/cargo_home/config.toml`): `cargo tree --offline -p <pkg> --no-default-features
  --features "<тот же список>"` — 2775 строк для `-p solidcraft` и 2001 для `-p solidcraft-cli`;
  с выдуманным именем cargo отвечает `error: the package 'solidcraft-cli' does not contain this
  feature: …`, т.е. метод различает. Для проверки C-части — точечные `cargo build --offline
  -p zstd-sys` (виден `-L native=/usr/lib64 -l zstd`) и `-p ring -p rquickjs-sys` (последний даёт
  `-l static=quickjs`, т.е. C собирается из crate'а).
- Границы: `cargo tree`/`metadata` не проверяют codegen и линковку; полный билд так не заменяется.

## Тяжёлый cargo-прогон на занятой RAM-коробке: cgroup-лимит + detached (2026-12-26)
- Назначение: дать сборке максимум памяти, не убив соседей (на коробке без swap при
  `MemAvailable` 1.3–4 GiB обычный `cargo build` зовёт OOM-killer по всей системе).
- Использование: `systemd-run --user --scope -p MemoryMax=3500M -p MemorySwapMax=0 cargo build
  --offline -j 2 …` — при превышении ядро убивает процессы только этого scope; чтобы прогон жил после
  окончания вызова инструмента, оборачивать в `setsid nohup … &` (обычный фоновый shell harness
  приносит scope в жертву: процесс умирает с rc=143, и это не OOM).
- Границы: `rc=143` от `systemd-run` =Scope убит (внешний timeout или cleanup shell'а), а не нехватка
  памяти; признак нехватки — `Memory journal`/`Killed` в логе сборки. Проходится только профиль dev
  (`cargo build` без `--release`): release+thin-LTO на solidcore просит больше 3.5 GiB и в лимит не
  попадает.

## Глоссарий терминов

| term | def | v | touched | status | source |
|---|---|--:|---|---|---|
| STRATA_TAG_COMMIT | В наших ebuild-ах sci-misc/strata это sha ОБЪЕКТА аннотированной метки `refs/tags/v${PV}`, а не dereferenced-коммита (`refs/tags/v${PV}^{}`): 0.2.29 = `c9eea967…` при комите `3f72fa28…`, 0.2.32 = `cacff94d…` при комите `5b5df5c…`. Used for BUILD.json «source» and STRATA_COMMIT для desktop-стейджинга.  0.2.40 = `c4420c0d…` при комите `715c2c3b…`; для live-пина берётся Dereferenced-коммит (`715c2c3b…`), а не sha метки.  0.2.44 = `4e98756a…` при комите `464a7bde…` (2026-12-27): этот deref одновременно и tip `main`, так что релизное и live-дерево пары снова совпадают | 3 | 2026-12-27 | active | ses_d5a0aa255ffe2auPYBMbwHXZ6x; ses_d4929ce06ffdyAmSpfeyO0YhWk |
| ENGINE_PV | Версия движка из `project(strata VERSION …)` в `engine/CMakeLists.txt:13` (0.2.29 → 0.1.77, 0.2.32 → 0.1.81, пин 4f07a6b1 → 0.1.83); ebuild читает её динамически в `src_prepare`, из неё имя каталога компонента `0.<ENGINE_PV>-linux-x86_64-hip-rx7900`.  0.2.40 → **0.1.92** (бейдж карточки релиза говорит 0.1.91 — расхождение, в эбилде/доках держим CMake-версию); **с 69a0eec live-эбилд не имеет пина**, ENGINE_PV live = версия HEAD `main` на момент merge (проверено 24.12: `b931c30634583e5d…` → **0.1.93**, т.е. live новее релиза).  0.2.44 → **0.1.96** (бейдж карточки «engine 0.1.96» и control-ассеты `strata-control-0.1.96-*` совпадают с CMake — дрейфа бейджа, как у 0.2.40, нет; 2026-12-27: tip main `464a7bde…` = `v0.2.44^{}` → live-ENGINE_PV РАВЕН релизному, деревья пары снова тождественны) | 3 | 2026-12-27 | active | ses_d5a0aa255ffe2auPYBMbwHXZ6x; ses_d4929ce06ffdyAmSpfeyO0YhWk |
| tools-closure (closure-число tools) | ДВА разных знаменателя — не путать: (а) union-набор, который стейджит НАШ `src_install` (`INSTALLER_TOOLS|INSTALLER_SCRIPTS|setup_tool_imports|local_imports|TOOLS_SUBSET` из `tools/packaging/package_terminal.py`, имена резолвятся в `terminal/tools/<name>.py`, плюс `chat.py`+`highlight.py` по имени): v0.2.29 — 46 имён (48 `.py`), v0.2.32 и пин 4f07a6b1 — 47 имён (49 `.py`), merge пина 7db5058 поставил 47 `.py`; (б) подмножество, которое апстримовый `package_terminal.py` кладёт в СВОЙ архив: 43 (0.2.29) → 44 (0.2.32). Дельта релиза в обоих случаях +1 модуль (`qwen4_mtp_strata_rt`). Проверка после merge: `equery f sci-misc/strata | grep -c '^/usr/lib64/strata/tools/.*[.]py$'` сверять с closure СВОЕГО дерева (скрипт из эбилда), а не с памятными числами.  наш union на 0.2.40 = 48 имён (50 `.py`), `+nemochonk_tokenizer`, `INSTALLER_TOOLS` 11→12; на установленном пине 4f07a6b1 факт = 47 `.py`.  ПОПРАВКА (2026-12-27, прямой счёт установленного merge 0.2.40 на машине: `ls` и `equery f` сходятся): факт = **48 `.py`** = 46 УНИКАЛЬНЫХ имён closure (`gguf_reader` и `strata_tokenizer` печатаются дважды — в TOOLS_SUBSET форма `.py`, в closure без суффикса, оба дают один файл) + `chat.py` + `highlight.py`; прежнее «48 имён / 50 `.py`» сосчитало дубли строк вывода. Closure 0.2.44 не изменился (`package_terminal.py` byte-identical 0.2.40 → 0.2.44) | 5 | 2026-12-27 | active | ses_d5a0aa255ffe2auPYBMbwHXZ6x; ses_d4929ce06ffdyAmSpfeyO0YhWk |
| grep-guard wmma-патча | Условие применения wmma-bf16-патча в `src_prepare`: `use hip && grep -q "typedef __bf16 hb16 __attribute__((ext_vector_type(16)));" ${S}/engine/src/prefill/wmma_gemm.cu` — если upstream починит typedef, патч становится no-op, а не reject.  на 0.2.40 guard подтверждён: в ship-версии из тарбола `typedef __bf16 hb16` сидит на `wmma_gemm.cu:508`, после `prepare` там `typedef short hb16` | 2 | 2026-12-24 | active | ses_d5a0aa255ffe2auPYBMbwHXZ6x |
| strata-desktop-${MY_PV}-crates.tar.xz | Не DIST-строка `SRC_URI`, а опциональный файл DISTDIR: `src_unpack` вендорит краиты desktop'а из него (layout `cargo_home/gentoo`), иначе тянет 526 краитов по сети (ewarn в `unpack`). Сети требует ровно фаза `unpack`.  ВАЖНО: просто положить архив в DISTDIR мало — внутри фазы DISTDIR зеркалит только `SRC_URI`, нужна строка в `SRC_URI`; и сам архив не лечит битый `Cargo.lock` | 2 | 2026-12-24 | active | ses_d5a0aa255ffe2auPYBMbwHXZ6x |
| ${ROCM_REQUIRED_USE} | Строится в `eclass/rocm.eclass` (`_rocm_set_globals`) как `|| ( amdgpu_targets_* )` по `ROCM_VERSION` установленного `dev-util/hip`; списки official/unofficial target'ов между репами различаются (у ::stuff 24, у ::gentoo 30, gfx1100 есть в обоих) — при проверке REQUIRED_USE подставляется вручную. | 1 | 2026-12-17 | active | ses_d7eb34738ffe2NLEBcC0PG3W0o |
| PORTAGE_USERNAME / PORTAGE_GRPNAME | Штатные env portage (`portage/data.py`): имя пользователя/группы portage. Позволяют гонять `ebuild <phase>` обычным юзером без chown-провала (`prepare_build_dirs.py:521`). | 1 | 2026-12-17 | active | ses_d7eb34738ffe2NLEBcC0PG3W0o |
| effective USE при `ebuild <путь>` | `ebuild` по абсолютному пути докидывает оверлей в PORTDIR_OVERLAY и берёт конфигурацию атома: `/etc/portage/package.use` сильнее глобального `USE` — переопределить USE env-переменной нельзя. | 1 | 2026-12-17 | active | ses_d7eb34738ffe2NLEBcC0PG3W0o |
| BUILD_DIR / CMAKE_USE_DIR пакета strata | `cmake_src_prepare` ставит `CMAKE_USE_DIR=${S}/engine`, `BUILD_DIR=${S}/engine_build`; CMakeCache искать именно там, а не в `${S}_build`; второй CMake-пасс (картинковый ридер) — отдельный каталог. | 1 | 2026-12-17 | active | ses_d7eb34738ffe2NLEBcC0PG3W0o |
| метод B счёта env-имён | Канонический инвентарь `STRATA_*` для дрейфа релизов: уникальные литералы `"STRATA_[A-Z0-9_]*"` в исходниках/`.cmake`/`.json`/`.sh` при исключениях `tests`/`*_test*`/`*/test/*`, извлечение `grep -o` (без `-o` счёт занижает). Базис метода B: 2880 (0.2.32) / 2926 (пин 4f07a6b1) / 3260 (0.2.40), реальных удалений 5. Счёт метод-зависим: более грубые исключения дают 2841/3218 — в доке держать один базис и называть метод. | 1 | 2026-12-24 | active | ses_d5a24178bffeFTg5pJ3wG9A3Tc |
| RuntimeConfig-форма чтения env | Способ, которым Strata 0.2.34+ читает большинство `STRATA_*`: `::strata::program::RuntimeConfig::value("STRATA_X")` + таблицы дефолтов (`engine/src/core/nv_defaults.cpp`) и `settings-register.json`, а не `getenv`. Считается отдельно от getenv-сайтов: 0 уникальных имён в 0.2.32 → 360 в 0.2.40; из-за смешения форм раньше получился ложный «−228 имён». | 1 | 2026-12-24 | active | ses_d5a24178bffeFTg5pJ3wG9A3Tc |
| lock-дрейф time-macros (v0.2.40 и пин) | `app/desktop/src-tauri/Cargo.lock` и в distfile v0.2.40, и в live-пине 715c2c3b содержит `time-macros version = "0.2.33"` с чексумой 0.2.32 (`7e689342…`) — следствие сплошного бампа версий апстримом. Строгий `cargo vendor --locked` отказывает rc=101 и `emerge` умирает в `unpack`; в обоих эбилдах retry без `--locked` (cargo даунгрейдит в `${S}`, вендорит 525 каталогов, `cargo metadata --offline --locked` потом rc=0).  v0.2.44 ПРИВЁЗ ЕГО СНОВА ВНУТРЬ ТЕГА (запись в lock :4263-4267; index.crates.io прочитан 2026-12-27: 0.2.33 не существует, чексума — от 0.2.32); retry проверен фазой `unpack` релизного эбилда: строгий вызов отказал rc=101, retry вендорил 525 крейтов, rc=0 | 2 | 2026-12-27 | active | ses_d59e84b04ffem2coBFW5LLpabf; ses_d4929ce06ffdyAmSpfeyO0YhWk |
| -fno-rtlib-add-rpath (контракт RUNPATH) | С волны 0.2.41+ апстрим гасит -rpath-вставки link-драйвера ROCm 10.x для Clang/HIP-линков: `engine/cmake/strata_gpu_engine.cmake:625-631` и `terminal/tools/vision/CMakeLists.txt:91-96`, оба gated на Clang — ровно тот $ORIGIN-only контракт, который проверяет `package_engine.py` (:263/:345, байт-identical 0.2.40→0.2.44); два наших RPATH `-D` остаются как есть. Присутствие флага перечитано в дереве 0.2.44 (2026-12-27) | 1 | 2026-12-27 | active | ses_d4929ce06ffdyAmSpfeyO0YhWk |
| staged DISTDIR внутри фазы ebuild | Внутри фазы `${DISTDIR}` — зеркало `${T}/../distdir` (`PORTAGE_TMPDIR/portage/<cat>/<pf>/distdir`), пересоздаваемое на каждый вызов и содержащее только файлы из `SRC_URI`. Опциональный артефакт (напр. `strata-desktop-<PV>-crates.tar.xz`), не помянутый в `SRC_URI`, фазой не виден. | 1 | 2026-12-24 | active | ses_d59e84b04ffem2coBFW5LLpabf |
| раскладка «26 `-DSTRATA_*`» по проходам | 26 имён из `src_configure`/`strata_vision_build` лежат в трёх местах: 19 — engine-пас (`engine_build/CMakeCache.txt`), 6 — `STRATA_VISION_*` второго CMake-паса `terminal/tools/vision` (отдельный build-каталог), 1 — `STRATA_ISA_FLOOR` только при `USE=old-cpu`. Сверять кэш по каждому пассу, иначе «недостающие» — ложняк. | 1 | 2026-12-24 | active | ses_d59e84b04ffem2coBFW5LLpabf |
| STRATA_QWEN4_ON_MAIN (removed) | Переключатель маршрута `.strata`-тиров на главный движок; СНЯТ апстримом в 0.2.34 (`terminal/strata_control/qwen4_family.py:65-67` — «retired, no code reads it»), `QWEN4_HIP_MAIN_CLASSES` (`:224-228`) содержит gfx1100 ⇒ вывод «Qwen4 не стартует, надо ставить shape-компонент q4_lite» к 0.2.40 не применять. | 1 | 2026-12-24 | active | ses_d5a24178bffeFTg5pJ3wG9A3Tc |
| AUTO_ARCHS (hipBLASLt table) | Список архитектур, для которых launcher сам включает упакованную hipBLASLt-таблицу: `terminal/strata_control/hipblaslt_tuning.py:37 = ("gfx1151","gfx1150","gfx1103")`. gfx1100 отсутствует ⇒ `STRATA_HIPBLASLT_TABLE=on` обязателен и в 0.2.40. | 1 | 2026-12-24 | active | ses_d5a24178bffeFTg5pJ3wG9A3Tc |
| RDNA23-гейт (rdna23_opt.hpp) | Runtime-guard opt-in путей RDNA2/3: `engine/include/strata/core/rdna23_opt.hpp:85-91` требует gfx1100 + multiprocessors ∈ {42,84} + VRAM 18–22 GiB + имя с «7900 XT» БЕЗ «7900 XTX» ⇒ наши 7900 XTX 24 GiB отсекаются; в 0.2.40 добавлена карта Rx7900Gre (`:94-99`) — тоже не наша. | 1 | 2026-12-24 | active | ses_d5a24178bffeFTg5pJ3wG9A3Tc |
| strata_tree_commit (sha live-дерева) | Хелпер в `strata-9999.ebuild`: `git -C ${S} rev-parse HEAD` ⇒ `${STRATA_TREE_COMMIT}`, кормит `BUILD.json "source"`, `package_engine --build-id` и Control `STRATA_COMMIT`/файл COMMIT. Нужен потому, что `EGIT_VERSION` живёт только внутри unpack-фазы (фазы — отдельные процессы), а snapshot-эпоха требует `STRATA_COMMIT`-переменной. | 1 | 2026-12-24 | active | ses_d599c0fe7ffesW4iq0ifAD34FL |
| #6731-гейт (strata-load/-concurrent/-overlap) | Перевод этих трёх тест-программ в `if(STRATA_BUILD_TESTS)` (`engine/cmake/strata_gpu_engine.cmake:31-40` в 0.2.40 и на HEAD main; в v0.2.32 они были без гейта на :28,31,35). Следствие: эбилд с `STRATA_BUILD_TESTS=OFF` обязан просить у ninja только `strata strata-device strata-plan strata-gguf strata-dequant`. | 1 | 2026-12-24 | active | ses_e0d927e2cffe77kiKigYfCq42H |
| ship-набор `/usr/bin` (USE=test) | Какие бинарники ставит пакет: без `USE=test` - `strata`, `strata-device`, `strata-plan`, `strata-gguf`, `strata-dequant`, `strata-desktop`; `strata-load`/`-concurrent`/`-overlap` - только при `USE=test` (там же и собираются). Прежние сборки (до #6731) ставили их всегда. | 1 | 2026-12-24 | active | ses_e0d927e2cffe77kiKigYfCq42H |
| маркеры фаз ebuild (`.configured`/`.prepared`) | `ebuild --force <file> <фаза>` может пропустить фазу («It appears that 'configure' has already executed … skipping»): чтобы пере-запустить, удалить маркер `<PORTAGE_TMPDIR>/<cat>/<pf>/.configured` (соответственно `.prepared`, `.unpacked`) либо саму work-директорию. | 1 | 2026-12-24 | active | ses_e0d927e2cffe77kiKigYfCq42H |
