# Рецепт: добавить в оверлей большой Rust-пакет с вендорными форками (Gentoo)

- Контур/повод: нужно добавить `media-gfx/solidcraft` (https://github.com/tangency-labs/solidcraft,
  параметрическая 3D-САПР, 939 пакетов в Cargo.lock) так, чтобы (а) максимально использовать
  системные библиотеки, (б) не тянуть лишнее в рантайм и (в) разложить USE-флаги по реальным
  кускам сборки, а не по named-фичам. Поисковые слова: cargo.eclass, CRATES, GIT_CRATES,
  `ZSTD_SYS_USE_PKG_CONFIG`, `[patch.crates-io]`, nfpm.yaml, dlopen-зависимости, eclass cargo
  vendor, thin-manifests, PORTAGE_CONFIGROOT.
- Статус: active, **собрано и установлено** (портянка добавлена 2026-12-26, первая успешная сборка
  2026-12-29: `Finished 'release' profile [optimized] target(s) in 21m 10s`).
  Проверено без root и без merge: fetch + Manifest всех 815 дистов и сверка их хэшей по файлам,
  фазы `setup unpack prepare configure`, офлайн-резолв всего графа (938 пакетов), `cargo tree` для
  обоих наборов feature'ов, офлайн-компиляция `zstd-sys` (доказательство системного zstd) и
  `cargo check` патченных `wgpu-types`/`naga-types`.
  Первый `emerge` дошёл до конца компиляции и упал в install на `USE Flag 'doc' not in IUSE` —
  эбилд вызывал `use doc`, а `doc` в IUSE не был (`debug` не падал, потому что его дописывает
  `cargo.eclass:61`). Исправлено 2026-12-30: gating'а docs нет, маленький набор текстов ставится
  всегда; фаза install после этого прогнана локально (см. шаг 8) и даёт ровно ожидаемый `${D}`.

## Что сработало (по шагам)

1. **Читать дерево апстрима до эбилда**, а не только README. Ключевые файлы этого проекта:
   `Cargo.toml` (`[patch.crates-io]` — чем вендорится egui/winit и почему нет dev-rust/*),
   `apps/*/Cargo.toml` (что вообще переключается feature'ами), `packaging/linux/nfpm.yaml`
   (готовый список runtime-библиотек: `libvulkan1 | libegl1`, `libxkbcommon0`, …),
   `packaging/linux/package.sh` (что ставится в FHS + замеры времени/размера), `ATTRIBUTION.md`
   ( licenses шрифтов и бренд-материалов). Все якоря вида `файл:строка` в шапке эбилда — из
   распакованного тарбола этого же релиза.
2. **Системные зависимости**: смотреть не на список crate'ов, а на ELF-реальность. Апстрим сам
   говорит (nfpm.yaml:23-25), что бинарники линкуют только glibc/libgcc_s, а X11/Wayland/Vulkan
   грузятся dlopen → это RDEPEND, а не DEPEND, и USE-флаги для них были бы ложью (оба бэкенда
   окна компилируются безусловно, `apps/solidcraft/Cargo.toml:86`).
   Единственная C-зависимость из crate'ов, которую апстрим умеет брать из системы, — zstd:
   `ZSTD_SYS_USE_PKG_CONFIG=1` (см. build.rs zstd-sys: ветка `pkg_config()` с `expect(...)` —
   если системной библиотеки нет, сборка падает, а не собирает bundled-копию) плюс
   `find "${ECARGO_VENDOR}"/zstd-sys-*/ -name '*.c' -delete` как доказательство. Тот же приём в
   ::gentoo у `dev-python/uv` (:91,95) и `dev-python/polars`.
   Остальное C/ассемблерное (`quickjs-sys`, `ring`) — системной замены нет; проверено grep'ом по
   Cargo.lock: нет openssl/zlib/bzip2/lzma/expat/freetype/harfbuzz/fontconfig/gtk/bindgen.
3. **CRATES (813) генерить из Cargo.lock, а не руками**: это `name-version` у всех
   `[[package]]`, у которых `source = "registry+https://github.com/rust-lang/crates.io-index"`.
   Путь-пакеты (workspace + `solidcore/` + `vendor/`) и git-пакеты в CRATES не пишутся.
4. **git-зависимости**: обычный приём `GIT_CRATES` (как в `app-editors/zed`) здесь НЕ сработал, и
   это выяснилось прогоном, а не на глаз. Апстрим приводит wgpu/naga из git через
   `[patch.crates-io] wgpu = { git = …, rev = b658cd09… }`, а cargo ищет записи `[patch]` по
   источнику самой зависимости: цепочку crates-io -> git -> path он не разворачивает, и
   offline-резолв падает на «can't checkout from 'https://github.com/gfx-rs/wgpu': you are in the
   offline mode». Сделали руками: та же строка SRC_URI, которую генерировал бы eclass
   (`https://github.com/<owner>/<repo>/archive/<sha>.tar.gz -> <repo>-<sha>.gh.tar.gz`), плюс в
   `src_prepare` sed двух записей `[patch.crates-io]` на
   `path = "${WORKDIR}/wgpu-<rev>/{wgpu,naga}"` и проверка `grep -c 'git = "' Cargo.toml` == 0
   (по rev проверять нельзя: путь замены содержит тот же rev). Остальные 9 пакетов wgpu приходят
   как path-зависимости внутри архива сами, а каталоги под platform-deps'ы
   (`wgpu-core/platform-deps/{windows-linux-android,apple,wasm,emscripten}`) надо подсмотреть в
   дереве того же rev. После правки cargo сам переписывает `Cargo.lock` (11 git-записей становятся
   path), поэтому `--locked`/`--frozen` не передаём; `--frozen` eclass ставит только в
   `cargo_src_install`, которым мы не пользуемся (dobin вместо `cargo_src_install`).
5. **fetch/Manifest/фазы без root** (важно, если `sudo` нет, а DISTDIR принадлежит группе
   `portage`): свой `PORTAGE_CONFIGROOT` с `make.conf`, где `DISTDIR=` и `PORTAGE_TMPDIR=`
   указывают на каталоги пользователя + `repos.conf` с реальным `gentoo`, и затем
   `PORTAGE_CONFIGROOT=/var/tmp/cfgroot ebuild <ebuild> manifest`. Категория эбилда при этом
   обязана быть известной (из masters), иначе portage падает с `KeyError: <cpv>` в
   `manifest.py` — на ложной категории это неочевидно. Тот же CONFIGROOT потом годится для
   `ebuild … setup unpack prepare` (рецепт sci-misc-strata описывает ту же идею через
   `PORTAGE_USERNAME/PORTAGE_GRPNAME`).
6. **Проверка офлайн-графа без компиляции** (ловит 90% ошибок CRATES/patch'ей). Два уровня:
   (а) быстрый прогон руками — распаковать `.crate`'ы как `cargo_crate_unpack` (tar в vendor-dir +
   `.cargo-checksum.json` с `package`-хэшем и пустым `files`), написать `config.toml` как
   `cargo_gen_config` (`[source.gentoo] directory`, `replace-with`, `local-registry = "/nonexistent"`,
   `[net] offline = true`) и запустить `cargo metadata --offline`. Именно так и нашёлся промах
   `GIT_CRATES`: прогон падал на «can't checkout from … offline mode». Скрипты этого прогона —
   `/var/tmp/scwork/offline-check.sh` и `offline2.sh` (одноразовые, в оверлей не кладутся);
   (б) честный прогон теми же фазами portage: `ebuild … setup unpack prepare configure`, после чего
   в `${WORKDIR}/cargo_home/config.toml` уже лежит конфиг eclass'а, и там же можно запустить
   `cargo tree --offline -p solidcraft --no-default-features --features <наш список>` — это заодно
   проверяет, что имена feature'ов из `solidcraft_features()` настоящие (с выдуманным именем cargo
   падает), и `cargo build --offline -p zstd-sys`, чтобы увидеть `-l zstd` из `/usr/lib64`.
7. ** лицензии**: у проекта отдельная бренд-лицензия (`LICENSE-BRAND`, SPDX
   `LicenseRef-SolidCraft-Brand`) — её положили файлом в `licenses/` оверлея как
   `SolidCraft-Brand`, потому что эбилд ставит иконки и `.desktop` из бренд-материалов.
   Шрифты в бинарнике дают OFL-1.1/UbuntuFontLicense-1.0/BitstreamVera; сверяться надо с
   `ATTRIBUTION.md`, а не с README.
8. **Прогон install-фазы без root и без пересборки** (так ловятся `use <flag>` вне IUSE, кривые
   пути `doins`/`dobin` и состав `${D}`). Три части:
   (а) `ebuild <ebuild> install` добирает **все пропущенные предыдущие фазы**, т.е. молча начинает
   получасовую компиляцию. Лечится фиктивными маркерами фаз: portage помнит выполненные фазы файлами
   в `${BUILD_DIR}` — `.unpacked`, `.prepared`, `.configured`, `.compiled`, `.tested` (отсюда и
   сообщение «It appears that 'compile' has already executed… Remove '…/.compiled' to force»).
   `touch ${BUILD_DIR}/.compiled ${BUILD_DIR}/.tested` — и `ebuild … install` идёт сразу в install;
   (б) подложить под `dobin` заглушки: кладём в `${S}/$(cargo_target_dir)` копии любого ELF
   (`cp /bin/date solidcraft solidcraft-cli`), чтобы `dobin`/QA/`estrip` прошли как на настоящих
   бинарниках. Путь считает eclass: `${CARGO_TARGET_DIR:-target}/<abi>/<usex debug debug release>`
   (`cargo.eclass:486-490`), т.е. без `CARGO_TARGET_DIR` это `${S}/target/release`;
   (в) без root `dobin`/`doins` падают на `install -o 0 -g 0 … Operation not permitted` (`dobin`
   подставляет `${PORTAGE_INST_UID:-0}`/`${PORTAGE_INST_GID:-0}`, `ebuild-helpers/dobin:32`).
   Задаём свои: `PORTAGE_INST_UID=$(id -u) PORTAGE_INST_GID=$(id -g)`. Тогда install заканчивается
   rc=0, печатает «Final size of installed tree» и QA-заметки, а `${D}` разбирается руками:
   `find ${D} -mindepth 2` → `/usr/bin/{solidcraft,solidcraft-cli}`, 40 иконок hicolor, 2 `.desktop`,
   mime-xml, metainfo, 11 файлов в `/usr/share/doc`. Единственный QA Notice на заглушках —
   «Pre-stripped files found» (`/bin/date` уже stripped); на настоящих бинарниках его не будет, т.к.
   у `[profile.release]` этого выпуска `strip` не задан (`Cargo.toml:433-439`).
   Побочный выход: `use <flag>` вне IUSE portage ловит только в самой фазе (`phase-helpers.sh:276`),
   поэтому `ebuild … setup/prepare/configure` такой ошибки не покажут, а `repoman` на этой коробке
   не installed.

## Чего сознательно НЕ делали (и почему это не «забыли»)

- `USE=plugins` (wasmtime+cranelift): feature включена безусловной зависимостью в обоих корнях
  (`apps/solidcraft/Cargo.toml:73`, `apps/solidcraft-cli/Cargo.toml:72`). Флаг = sed по манифестам
  + проверка, что ui-egui/mcp не теряют команды; не собрано — флага нет.
- `USE=wayland`/`x11`: меняли бы только RDEPEND, бинарник остался бы тем же.
- `USE=occt` (второй геометрический корень против нашей `sci-libs/opencascade`): у апстрима
  `backend-occt` — measurement-only, не входит ни в один релизный build; править надо три
  манифеста и `vendor/occt-capi/build.rs`.
- live-ebuild 9999: при 334 МБ исходников и 813 дистах за live-версией надо следить как за
  sci-misc/strata, здесь её нет намеренно (релизы выходят часто, тег = коммит релиза).
- `dev-python/solidcraft` (python-клиент из `python/`): `python/_download.py` тянет бинарники с
  solidcraft.io, нужен патч — отложено.
- `USE=doc`: под `doc` в `::gentoo profiles/use.desc:69` понимается «extra documentation (API,
  Javadoc)», а здесь ставятся обычные тексты релиза — 11 файлов, ~630 KB, ничего собирать не нужно.
  Первая попытка gated'нуть их `if use doc` стоила падения install (`doc` не был в IUSE); теперь
  doc-условия нет вовсе, а `docs/` на 109 MiB (book-источники со скриншотами) не ставится ни с каким
  флагом.

## Что делать после падения install (проверено 2026-12-29/30)

1. Компиляция уже сделана и лежит в `${PORTAGE_TMPDIR}/media-gfx/solidcraft-0.72.1/work` (6.0 GiB) —
   portage помнит выполненные фазы по маркерам в `${BUILD_DIR}`, поэтому `sudo emerge --resume`
   начинает сразу с install (~секунды). Если WORKDIR убрали — полная сборка снова ~21 мин.
2. Правка эбилда (`use doc` убран) на хэши дистов не влияет: Manifest пересоздавать не нужно.
3. После успешного merge проверить: `equery f media-gfx/solidcraft | grep -c '^/usr/share/icons/hicolor'`
   → 40, `ls /usr/share/doc/media-gfx/solidcraft-0.72.1` → 11 файлов,
   `/usr/bin/solidcraft-cli commands | head` (работает и с `USE=-gui`), `solidcraft-cli mcp` для
   агента, и запуск GUI.
4. Ночные дисты всё ещё лежат в `/var/tmp/sc-dist` (462 МБ, 815 файлов); в настоящий DISTDIR их
   можно не переносить, если emerge запускается с `DISTDIR=/var/tmp/sc-dist`.
