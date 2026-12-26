# Рецепт: добавить в оверлей большой Rust-пакет с вендорными форками (Gentoo)

- Контур/повод: нужно добавить `media-gfx/solidcraft` (https://github.com/tangency-labs/solidcraft,
  параметрическая 3D-САПР, 939 пакетов в Cargo.lock) так, чтобы (а) максимально использовать
  системные библиотеки, (б) не тянуть лишнее в рантайм и (в) разложить USE-флаги по реальным
  кускам сборки, а не по named-фичам. Поисковые слова: cargo.eclass, CRATES, GIT_CRATES,
  `ZSTD_SYS_USE_PKG_CONFIG`, `[patch.crates-io]`, nfpm.yaml, dlopen-зависимости, eclass cargo
  vendor, thin-manifests, PORTAGE_CONFIGROOT.
- Статус: active (портянка добавлена 2026-12-26, `media-gfx/solidcraft/solidcraft-0.72.1.ebuild`).
  Проверено без root и без merge: fetch + Manifest всех 815 дистов и сверка их хэшей по файлам,
  фазы `setup unpack prepare configure`, офлайн-резолв всего графа (938 пакетов), `cargo tree` для
  обоих наборов feature'ов, офлайн-компиляция `zstd-sys` (доказательство системного zstd) и
  `cargo check` патченных `wgpu-types`/`naga-types`.
  Сборку начать удалось: `ebuild … compile` доходит до компиляции crate`ов `solidcore` с верными
  флагами профиля, но в cgroup с `MemoryMax=3.5G` её убивает oom-kill (на коробке `MemAvailable`
  1.3–5.7 GiB из 62, swap 0). Целиком не собрано; пик билда — линковка `solidcore` с thin-LTO.
  Этот факт записан и в шапке эбилда.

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

## Порядок утрам (когда есть root и свободная память)

1. Ночные дисты лежат в `/var/tmp/sc-dist` (462 МБ, 815 файлов). Перенести их в настоящий DISTDIR,
   чтобы не качать заново:
   `sudo rsync -a /var/tmp/sc-dist/ /var/cache/distfiles/ && sudo chown -R portage:portage /var/cache/distfiles`
   (хэши в Manifest совпадут: они посчитаны по этим же файлам).
2. `emerge -av1 media-gfx/solidcraft` (при занятой памяти — `MAKEOPTS="-j6" emerge -av1 …`).
3. `equery f media-gfx/solidcraft | grep -c '^/usr/share/icons/hicolor'` → 40 (8 размеров ×
   (1 app-иконка + 4 mimetype)); `ls /usr/share/icons/hicolor/*/mimetypes | wc -l`; затем
   `/usr/bin/solidcraft-cli commands | head` и, для GUI, `desktop-file-validate` уже пройден на дереве.
