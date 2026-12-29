# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

# SolidCraft (https://github.com/tangency-labs/solidcraft): параметрическая 3D-САПР на чистом
# Rust - собственное B-rep-ядро solidcore (порт NVIDIA SMLib), egui/wgpu для окна, headless-CLI
# и MCP-сервер для агентов. Здесь он собран ИЗ ИСХОДНИКОВ целиком: ни одного предсобранного
# бинарника апстрима (у релиза есть AppImage/deb/rpm/flatpak/snap - их не трогаем).
#
# ВЫПУСК. v0.72.1: refs/tags/v0.72.1 - лёгкий тег на коммите
# 485a1cbcce1cd29e85eff33975c5bfc7fcb1c2d9 (git ls-remote, 2026-12-26; то же значение
# target_commitish у самого релиза, т.е. архив тега и архив релиза - одно дерево). Архив GitHub:
# 333 949 649 байт, sha256 577c9d86a6ba960c72b331baacec6fc41c072443be6f0ad5db30a7a3fbfbd2cd,
# корень solidcraft-0.72.1/, 24 521 запись, 818 MiB на диске (solidcore 335M, crates 219M,
# docs 109M, assets 92M, tests 36M, vendor 16M). 334 МБ ради одного пакета - дорого, но
# альтернативы нет: vendor/ (правки egui/winit) и solidcore/ (в архиве уже распакован) - это часть
# исходников, а не подгружаемые зависимости.
#
# ДЕРЕВО И ПОЧЕМУ ЗДЕСЬ НЕТ dev-rust/*. [workspace] members = crates/*, crates/kernel/services,
# apps/*, xtask; exclude = solidcore, vendor (Cargo.toml:5-7). solidcore/ подключён path-
# зависимостями (Cargo.toml:126-183), vendor/ - через [patch.crates-io] (Cargo.toml:549): egui
# целиком с правками SolidCraft (:556-568), winit 0.30 (:570, "Deliver trackpad pinch and rotation
# gestures on Wayland (zwp_pointer_gestures_v1), which winit 0.30 never binds"), gerber-types,
# gerber_parser и occt-capi. Поэтому системными пакетами эти crates не заменяются: у апстрима их
# patch-версий нет, а апстримные не подходят коду, написанному под правки. (Для протокола:
# ATTRIBUTION.md:1341 называет vendor/egui "egui 0.37.0", Cargo.lock говорит 0.38.1 - дрейф
# апстримского текста, доверять надо локу.) CRATES ниже = ровно реестровые пакеты Cargo.lock этого
# выпуска: 813 из 939, ещё 115 path- (workspace + solidcore + vendor) и 11 git- (wgpu/naga, см.
# абзац "wgpu/naga из git" ниже).
# Цена этого - ~450 МБ дистов, из которых 113 имён (windows_*, objc2*, core-*, security-framework,
# js-sys/wasm*, redox, ntapi, schannel...) на Linux никогда не компилируются. Выкинуть их из CRATES
# нельзя: cargo при offline-резолве обязан видеть все записи лока, иначе граф не сходится. Проверка
# соответствия CRATES локаку (она пройдена 2026-12-26: пустые оба диффа):
#   diff <(список CRATES из эбилда) <(name-version c source = "registry+" из Cargo.lock тега)
# и то же для 11 git-имён лока против каталогов архива wgpu, на которые их переводит src_prepare.
#
# СИСТЕМНЫЕ ЗАВИСИМОСТИ - что линкуется, а что грузится только в рантайме. Апстрим говорит это
# прямо (packaging/linux/nfpm.yaml:23-25): "The binaries link only glibc and libgcc_s directly.
# Windowing (X11/Wayland, xkbcommon) and the GPU (Vulkan, EGL/GL) are loaded at runtime with
# dlopen, so they aren't ELF NEEDED entries". Отсюда RDEPEND gui? ниже == deb-список того же
# nfpm.yaml (:28-39) и rpm-список (:47-57), переведённый в атомы Portage:
#   libwayland-client0   -> dev-libs/wayland         (wayland-sys собирается через dlib = dlopen)
#   libxkbcommon0, -x11  -> x11-libs/libxkbcommon[X] (libxkbcommon-x11.so.0 даёт именно USE=X)
#   libX11, libX11-xcb   -> x11-libs/libX11
#   libxcb               -> x11-libs/libxcb          (x11rb говорит по XCBB-протоколу на Rust + libloading)
#   libXcursor, libXi    -> x11-libs/libXcursor, x11-libs/libXi
#   libvulkan1 | libegl1 -> || ( media-libs/vulkan-loader media-libs/libglvnd )
# C-код, который собирается вместе с пакетом (BDEPEND: только virtual/pkgconfig):
#   rquickjs-sys 0.15.0 - QuickJS-NG из исходников crate'а; в локе у него один билд-деп "cc", а
#     bindgen встречается 0 раз, т.е. clang/libclang для сборки НЕ нужен;
#   ring 0.17.14 - свой C/ассемблер (криптография rustls); системной замены у него нет;
#   zstd-sys 2.1.3+zstd.1.5.7 - ЗАМЕНЕНА системной: ZSTD_SYS_USE_PKG_CONFIG=1 (src_compile) +
#     app-arch/zstd:= в RDEPEND + удаление C-источников из vendored zstd-sys в src_prepare.
#     Удаление - не косметика, а доказательство: попытайся crate собрать свой zstd, сборка упала бы
#     там же, а не тихо прилинковала 1.5.7 в наш бинарник (на прогоне 2026-12-26 cargo выдал
#     "-L native=/usr/lib64 -l zstd"). Тот же приём в ::gentoo у dev-python/uv
#     (uv-0.14.0.ebuild:91,95) и dev-python/polars (:105).
# Чего пакет НЕ тянет (grep по Cargo.lock этого выпуска, 0 совпадений по каждому имени):
# openssl-sys, libz-sys (flate2 и zip работают на miniz_oxide), bzip2-sys, lzma-sys, expat-sys,
# freetype, harfbuzz, fontconfig, libpng, curl-sys, gtk-sys, bindgen, sqlite, onnxruntime, tracy,
# jemalloc, mimalloc. Текст рендерит pure-rust-стек (ttf-parser, fontdb без fontconfig-бэкенда,
# harfrust, resvg, tiny-skia), TLS - rustls + ring, упаковка - zip/flate2/ruzstd на Rust.
# sci-libs/opencascade зависимостью НЕ является: второй геометрический корень (OCCT) апстрим
# держит как measurement-only (crates/kernel/Cargo.toml:51 backend-occt, example под
# required-features на :37) и не включает ни в один релиз, ни в один CI-джоб. Его мост
# vendor/occt-capi/capi/CMakeLists.txt:7 делает find_package(OpenCASCADE REQUIRED CONFIG), т.е.
# он собрался бы против нашей sci-libs/opencascade - но пришлось бы править три манифеста и
# vendor/occt-capi/build.rs (он ждёт OCCT_CAPI_LIB_DIR или скачивает исходники OCCT сам), а кода
# для этого флага нет (см. "Чего нет в USE" ниже).
#
# USE-ФЛАГИ. Каждый флаг здесь включает или выключает кусок сборки, а не -D:
#   +gui             десктоп (-p solidcraft: eframe/egui/winit/wgpu/naga/accesskit/rfd/keyring)
#                    или только headless (-p solidcraft-cli). С -gui не собирается весь egui/wgpu-
#                    стек - самый большой переключатель после solidcore.
#   +raytrace        feature raytrace-cpu (apps/solidcraft/Cargo.toml:23 -> solidcraft-render):
#                    CPU-рейтрейсинг рендера. Апстрим держит его в default обоих корней (:11, :31).
#   +render-library  feature bundled-render-library: "Optional authored texture/HDR bytes"
#                    (crates/engine/Cargo.toml:38) - встроенная библиотека текстур/HDR для Render.
#                    Реестр команд и метаданные остаются и без неё.
#   +cadir           feature cadir цепочкой solidcraft-io/cadir -> cadmpeg/cadir ->
#                    dep:solidcore-cadir (crates/io/Cargo.toml:22, crates/cadmpeg/Cargo.toml:12,
#                    :33 - "this crate is solidcore-cadir's one caller"). Выключение не убирает
#                    cadmpeg-крайты (они нужны и для mesh/preview-импорта STEP/IGES), оно снимает
#                    с компиляции именно solidcore-cadir - по cargo tree -q на -p solidcraft-cli
#                    это 1509 узлов с флагом против 1504 без. Держим включённым: иначе точных
#                    форм FreeCAD/Rhino/OpenUSD/IGES нет, а апстрим включает их по умолчанию.
#   +mesh-convert    feature mesh-convert: Convert Mesh Standard/Repair (crates/engine/Cargo.toml:34).
#   usage-stats      анонимная статистика (docs/privacy.md): счётчик команд + сетевой код +
#                    эндпоинт, всё вырезается целиком (crates/ui-egui/Cargo.toml:44-47 - "Without it
#                    none of the counting, the notice, the network code or the endpoint is compiled
#                    in"). По умолчанию ВЫКЛЮЧЕНО, хотя апстрим держит её в default приложения
#                    (apps/solidcraft/Cargo.toml:11): установка из пакетного менеджера не должна никуда
#                    стучаться. Включается одной галочкой; в рантайме её можно перебить и без пересборки
#                    (DO_NOT_TRACK=1 / SOLIDCRAFT_NO_TELEMETRY=1, docs/privacy.md:119).
#   test             src_test (lib-тесты headless-пакета, см. src_test).
# Чего флагом нет - и почему это правильно, а не лень:
#   plugins (wasmtime + cranelift) выключить нельзя, не трогая манифесты: оба корня просят
#     features = ["plugins"] безусловной зависимостью (apps/solidcraft/Cargo.toml:73,
#     apps/solidcraft-cli/Cargo.toml:72; crates/engine/Cargo.toml:29 plugins = ["dep:craft-plugin-wasm"]).
#     Проверено на графе 2026-12-26: cargo tree -q -p solidcraft-cli --no-default-features
#     --features "profile,solidcore" (без единой лишней feature) всё равно содержит
#     craft-plugin-wasm и wasmtime. Это самый дорогой после solidcore кусок сборки, но честный флаг
#     = sed по манифестам + проверка, что ui-egui/mcp не теряют команды plugins. На этой коробке
#     такой путь не собран, поэтому нет флага-обещания; экономия реальная, и она описана здесь,
#     чтобы следующий, кто захочет её, начал с этих строк.
#   wayland / x11: eframe собирается с feature "wayland" И "x11" безусловно
#     (apps/solidcraft/Cargo.toml:86), а библиотеки и так только dlopen. Флаг менял бы только
#     RDEPEND, не меняя бинарник: с -x11 X11-бэкенд остался бы собран. Мёртвый флаг - не делаем.
#   solidcore: геометрический корень. Без него остаётся kernel-stub-сборка (feature kernel-stub в
#     apps/solidcraft/Cargo.toml:39-41), в которой нечего моделировать.
#   profile (dhat-профилировщик) - включён всегда, как у апстрима (apps/solidcraft/Cargo.toml:28,
#     apps/solidcraft-cli/Cargo.toml:47): крошечный crate, а выключить - значит обещать --profile и
#     не дать его.
#   backend-occt: см. абзац про OpenCASCADE.
#   doc: не вводим. В ::gentoo profiles/use.desc:69 doc = "Add extra documentation (API, Javadoc)",
#     а здесь ставятся обычные тексты самого релиза - 11 файлов, ~630 KB, никакой сборки docs не
#     нужно; флаг, который ничего не экономит, только плодит лишние USE-расширения. 109 MiB каталога
#     docs/ из дерева не ставятся ни с каким флагом. (Первая же попытка gated'нуть это `use doc`
#     уронила install 2026-12-29: doc в IUSE не был.)
#   web/wasm (apps/solidcraft-web: trunk + wasm32-unknown-unknown + профиль web-release),
#     apps/solidcraft-quicklook (macOS Quick Look) и apps/ui-kit-gallery - вне Linux-пакета;
#     python/-клиент (pure python, но его _download.py тянет бинарники solidcraft.io) требует своего
#     патча и отложен в dev-python/solidcraft.
#
# СБОРКА. Rust: [workspace.package] rust-version = "1.98" (Cargo.toml:12) - это RUST_MIN_VER;
# rust-toolchain.toml называет 1.99.1, но это rustup-пайн CI, нам он не нужен (проверь cargo, а не
# rustup: --version). resolver = "3" (Cargo.toml:2) и edition 2024 требуют свежий cargo. Профиль
# release: opt-level 3, lto = "thin", codegen-units 16, debug = line-tables-only
# (Cargo.toml:433-439); line-tables мы выключаем так же, как апстрим (packaging/linux/package.sh:
# 53-55: "Measured on a clean 16-vCPU build of the app and the CLI: 14m20s with them, 12m41s
# without, and 2.3 GB instead of 0.6 GB for the unstripped app the linker writes"); USE=debug у
# eclass'а означает другое - cargo build без --release, т.е. [profile.dev] этого выпуска
# (Cargo.toml:388-390: opt-level 1, debug = line-tables-only, зависимости opt-level 2) с полным
# debuginfo для gdb. Время и пик памяти по замерам того же скрипта: ~13 минут на 16 vCPU на оба
# бинарника, пик - линковка solidcore с thin-LTO, поэтому на занятой RAM-коробке (LLM в памяти)
# снижай MAKEOPTS до -j4..-j8, а не оставляй -j14. Сеть на сборке не нужна вовсе: все crate'ы лежат в
# DISTDIR, поэтому network-sandbox не мешает сборке и его не приходится снимать (сравнить с
# sci-misc/strata, где npm заставляет RESTRICT "build-online? ( network-sandbox )").
# --locked мы НЕ передаём: src_prepare меняет
# [patch.crates-io] wgpu/naga с git на path, и cargo обязан переписать Cargo.lock в ${S} - с
# --locked резолв упал бы ("the lock file needs to be updated, but --locked prevents it").
# Две команды build вместо одной апстримской (package.sh:61 строит оба пакета разом):
# у корней разные наборы default-features, а --no-default-features действует на все выбранные -p
# пакеты, и usage-stats у solidcraft-cli нет вовсе - в одном вызове cargo ответил бы "none of the
# selected packages contains these features".
# Как обновлять CRATES на следующий выпуск: имя-версия каждого пакета из Cargo.lock, у которого
# source = "registry+https://github.com/rust-lang/crates.io-index" (тот же разбор, что делает
# dev-util/cargo-gen-config); wgpu/naga при этом остаются руками: их rev и подкаталоги архива
# фиксированы WGPU_REV + src_prepare ниже.
#
# wgpu/naga из git. wgpu и naga 30.0.2 апстрим берёт не из реестра, а из git на rev
# b658cd09d1bbf66c65bd7cdcbd74647982ed9930 (Cargo.toml:550-554: "wgpu 30.0.2 opens an empty Vulkan
# descriptor pool, which crashes older Intel drivers (#10670). Use wgpu's v30 backport
# (gfx-rs/wgpu#10985) until the next 30.x release"). Мы берём один архив этого репозитория по
# коммиту (SRC_URI, распаковывается в ${WORKDIR}/wgpu-<rev>) и в src_prepare переписываем обе
# строчки апстримского [patch.crates-io] на path-зависимости внутри архива.
# GIT_CRATES здесь НЕ подходит - это проверено офлайн-резолвом, а не на вкус: cargo_gen_config
# выдаёт для него [patch.'https://github.com/gfx-rs/wgpu'] = { path = ... }, но cargo ищет patch
# по источнику зависимости, а git-источник у wgpu появляется только из самого [patch.crates-io],
# и цепочку crates-io -> git -> path cargo не разворачивает. Резолв тогда падает на
# "unable to update https://github.com/gfx-rs/wgpu?rev=b658...: can't checkout from
# 'https://github.com/gfx-rs/wgpu': you are in the offline mode" (прогон 2026-12-26). С sed'ом тот
# же прогон даёт 938 пакетов графа, 813 реестровых + 125 path, из них 11 - wgpu/naga из архива.
# Каталог под каждый crate - из дерева gfx-rs/wgpu на этом rev: naga, naga-types, wgpu, wgpu-core,
# wgpu-hal, wgpu-naga-bridge, wgpu-types и
# wgpu-core/platform-deps/{windows-linux-android,apple,wasm,emscripten} (их path'ы - Cargo.toml:
# 107-110 того же rev); в Cargo.lock этого выпуска они 11 git-записей, после sed'а становятся
# path-записями (остальные девять приходят как path-зависимости внутри архива сами).
#
# ЛИЦЕНЗИИ. Код: MIT ИЛИ Apache-2.0 на выбор - поэтому в LICENSE группа || ( MIT Apache-2.0 ), а не
# два обязательных имени. В дерево и в
# бинарник входят CC0-1.0 (23 строки ATTRIBUTION.md) и шрифты SIL OFL 1.1: IBM Plex Sans/Mono -
# интерфейс (ATTRIBUTION.md:82-83), Liberation Sans - текст в эскизах (:845), подмножества Noto CJK
# и BIZ UDGothic (:85-87); из vendored egui - Ubuntu-Light (UbuntuFontLicense-1.0) и Hack
# (BitstreamVera + MIT) с NotoEmoji/egui-icons (OFL), тексты лицензий лежат в
# vendor/egui/crates/epaint_default_fonts/fonts/{UFL.txt,Hack-Regular.txt,OFL.txt}. Отдельно идёт
# брендовая SolidCraft-Brand (копия LICENSE-BRAND в licenses/ этого оверлея; SPDX-идентификатор
# апстрима - LicenseRef-SolidCraft-Brand, LICENSE-BRAND:8): она покрывает имя, логотип, иконку
# приложения и те SVG-иконки интерфейса, у которых строка в ATTRIBUTION.md называет эту лицензию
# (LICENSE-BRAND:11-15), т.е. ровно то, что ставится сюда в /usr/share/icons и
# /usr/share/applications. Пункт 2a ("Read, build, run and modify the Brand Material as part of
# SolidCraft itself, including your own builds") разрешает такую установку; правом использовать
# логотип как товарный знак она не наделяет (:24-25, ссылка на Apache-2.0 §6).
#
# УСТАНОВКА повторяет FHS-стаджинг апстрима (packaging/linux/package.sh:83-108), кроме одного:
# /usr/bin/solidcraft-cli у нас НАСТОЯЩИЙ CLI, а не запускающий приложение стаб. Апстрим в deb/rpm
# ставит solidcraft-cli-bundle (:84), который exec'ит "solidcraft --cli", - чтобы в одном пакете
# жил один экземпляр движка (apps/solidcraft-cli/src/bundle_stub.rs). Для Portage это хуже: стаб
# бесполезен при USE=-gui и падает, если приложение не установлено, а настоящий CLI апстрим и то
# отдаёт отдельно (:112). Плюс индекс символов SolidCraft.sym.gz (:94) нам не нужен: есть
# FEATURES=splitdebug.
#
# ЧТО ЗДЕСЬ ПРОВЕРЕНО И ЧТО НЕТ (2026-12-26, без root: PORTAGE_CONFIGROOT=/var/tmp/cfgroot со
# своим DISTDIR/PORTAGE_TMPDIR, рецепт в docs/plans/recipes/media-gfx-solidcraft-add-recipe.md).
# Проверено: SRC_URI и Manifest - 815 дистов (тарбол выпуска 333 949 649 B, архив wgpu, 813 .crate),
# все скачаны, BLAKE2B/SHA512 пересчитаны по самим файлам - 0 расхождений; фазы setup, unpack,
# prepare и configure проходят (корень ${S} верен, 813 каталогов в ECARGO_VENDOR, архив wgpu
# распакован в ${WORKDIR}/wgpu-<rev>, sed по [patch.crates-io] отработал, 42 .c у zstd-sys удалены);
# весь граф разрешается без сети: 938 пакетов = 813 реестровых + 125 path, cargo tree для обоих
# наборов feature' (--no-default-features --features <то, что передаёт solidcraft_features>) сходится,
# с заведомо неверным именем флага cargo падает - т.е. имена feature'ов настоящие; компиляция
# zstd-sys офлайн даёт "-L native=/usr/lib64 -l zstd" при удалённых C-источниках (системный zstd
# доказан), cargo check для wgpu-types и naga-types проходит (path-замена wgpu компилируется);
# .desktop проходят desktop-file-validate, metainfo и mime-xml - xmllint.
# ПРОВЕРЕНО СБОРКОЙ (2026-12-29, настоящий emerge на этой коробке): компиляция запрошенного набора
# проходит целиком - "Finished `release` profile [optimized] target(s) in 21m 10s" и "Source
# compiled". Упало только в install: "USE Flag 'doc' not in IUSE" из-за `use doc` (cargo.eclass:61
# дописывает в IUSE сам debug, поэтому `use debug` не падал, а doc eclass не даёт). Исправлено
# 2026-12-30: doc-условия нет вовсе, маленький набор текстов ставится всегда (комментарий в
# src_install). После правки фаза install прогнана локально на заглушках-ELF в ${S}/target/release
# (для прогона install без root: маркеры фаз .compiled/.tested в ${BUILD_DIR}, и свои
# PORTAGE_INST_UID/PORTAGE_INST_GID, иначе dobin/doins делают chown root и падают). ${D} вышла как
# задумано: /usr/bin/{solidcraft,solidcraft-cli}, 40 иконок hicolor = 8 размеров x (1 app +
# 4 mimetype), 2 .desktop (desktop-file-validate OK), mime/packages-xml и metainfo с подставленной
# датой (xmllint OK), 11 файлов в /usr/share/doc. Единственный QA Notice той прогонки - "Pre-stripped
# files found" на самих заглушках: у [profile.release] этого выпуска strip нет, поэтому на настоящих
# бинарниках его не будет.
# НЕ ПРОВЕРЕНО: src_test (под USE=test), USE=debug и реальный запуск GUI-бинарника в сессии.
# Как перепроверить: emerge --resume - portage находит маркеры фаз в старом WORKDIR и начинает сразу
# с install; если WORKDIR убрали, полная сборка снова ~21 мин (на занятой памяти - MAKEOPTS="-j4").
# При первом же emerge будет и предсказуемая QA-строка eclass'а "QA Notice: This package uses a
# very large number of CRATES" - на 813 crate'ах она появляется всегда (порог 300), crate-tarball
# для неё требует своего диста на зеркалах, поэтому оставлены отдельные .crate.
EAPI=8

# [workspace.package] rust-version = "1.98" (Cargo.toml:12). rust-toolchain.toml пинит 1.99.1 для
# rustup в CI; наш cargo берётся из dev-lang/rust, поэтому floor тут - rust-version, не toolchain.
RUST_MIN_VER="1.98.0"

# reverse-DNS id: desktop-, mime-, metainfo- и icon-имена (packaging/env.sh:44)
MY_APP_ID="io.tangencylabs.solidcraft"

# wgpu/naga 30.0.2 по rev из [patch.crates-io] (Cargo.toml:553-554). Архив GitHub по коммиту
# распаковывается в ${WORKDIR}/wgpu-<rev>; на него указывают path-замены в src_prepare (header
# "wgpu/naga из git"). Distfile называется так же, как его назвал бы GIT_CRATES, - имя уже стоит
# в Manifest, менять его без пересчёта хэшей нельзя.
WGPU_REV="b658cd09d1bbf66c65bd7cdcbd74647982ed9930"
WGPU_SRC_URI="https://github.com/gfx-rs/wgpu/archive/${WGPU_REV}.tar.gz -> wgpu-${WGPU_REV}.gh.tar.gz"

# 813 реестровых пакетов Cargo.lock выпуска v0.72.1 (name-version) - см. header "ДЕРЕВО".
CRATES="
	accesskit-0.25.2
	accesskit_atspi_common-0.21.1
	accesskit_consumer-0.39.2
	accesskit_ios-0.2.2
	accesskit_macos-0.27.2
	accesskit_unix-0.24.1
	accesskit_windows-0.35.2
	accesskit_winit-0.34.2
	addr2line-0.26.1
	addr2line-0.27.1
	adler2-2.0.1
	aead-0.5.2
	aes-0.8.4
	aes-gcm-0.10.3
	aes-kw-0.2.1
	ahash-0.8.12
	aho-corasick-1.1.5
	allocator-api2-0.2.21
	ambient-authority-0.0.2
	android-activity-0.6.1
	android-properties-0.2.2
	android_system_properties-0.1.6
	anyhow-1.0.104
	arbitrary-1.5.0
	arboard-3.7.0
	argon2-0.5.3
	arrayref-0.3.9
	arrayvec-0.7.8
	as-raw-xcb-connection-1.0.1
	ash-0.38.0+1.3.281
	async-broadcast-0.7.2
	async-channel-2.5.0
	async-executor-1.14.1
	async-fs-2.2.0
	async-io-2.6.0
	async-lock-3.4.2
	async-process-2.5.0
	async-recursion-1.2.0
	async-signal-0.2.14
	async-task-4.7.1
	async-trait-0.1.92
	atomic-waker-1.1.2
	atspi-0.29.0
	atspi-common-0.13.0
	atspi-proxies-0.13.0
	autocfg-1.5.1
	backtrace-0.3.77
	base16ct-0.2.0
	base64-0.22.1
	base64-0.23.1
	base64ct-1.8.3
	bit-set-0.10.0
	bit-vec-0.9.1
	bitfields-1.0.3
	bitfields-impl-1.0.3
	bitflags-1.3.2
	bitflags-2.13.2
	bitvec-1.1.1
	blake2-0.10.6
	block-buffer-0.10.4
	block-buffer-0.12.1
	block-padding-0.3.3
	block2-0.5.1
	block2-0.6.2
	blocking-1.7.0
	blowfish-0.9.1
	buffer-redux-1.1.0
	bumpalo-3.20.3
	bytecount-0.6.9
	bytemuck-1.25.2
	bytemuck_derive-1.12.1
	byteorder-1.5.0
	byteorder-lite-0.1.0
	bytes-1.12.1
	cadmpeg-codec-creo-0.7.3
	cadmpeg-codec-freecad-0.7.3
	cadmpeg-codec-iges-0.7.3
	cadmpeg-codec-rhino-0.7.3
	cadmpeg-codec-step-0.7.3
	cadmpeg-codec-usd-0.7.3
	cadmpeg-container-0.7.3
	cadmpeg-core-0.7.3
	cadmpeg-derive-0.7.3
	cadmpeg-ir-0.7.3
	cadmpeg-measure-0.7.3
	cadmpeg-registry-0.7.3
	cadmpeg-tessellate-0.7.3
	calloop-0.13.0
	calloop-0.14.5
	calloop-wayland-source-0.3.0
	calloop-wayland-source-0.4.1
	camellia-0.1.0
	cap-primitives-4.0.3
	cap-std-4.0.3
	cast5-0.11.1
	castaway-0.2.4
	cavalier_contours-0.9.0
	cbc-0.1.2
	cc-1.6.0
	cfb-mode-0.8.2
	cfg-if-1.0.5
	cfg_aliases-0.2.2
	cgl-0.3.2
	chacha20-0.10.2
	chardetng-0.1.17
	chrono-0.4.45
	ciborium-0.2.2
	ciborium-io-0.2.2
	ciborium-ll-0.2.2
	cipher-0.4.4
	clipboard-win-5.5.0
	cmac-0.7.2
	cobs-0.3.0
	codespan-reporting-0.13.1
	color-0.3.3
	color_quant-1.1.0
	combine-4.6.8
	compact_str-0.10.0
	concurrent-queue-2.5.0
	const-oid-0.10.2
	const-oid-0.9.6
	const-random-0.1.20
	const-random-macro-0.1.18
	convert_case-0.10.0
	core-foundation-0.10.1
	core-foundation-0.9.4
	core-foundation-sys-0.8.7
	core-graphics-0.23.2
	core-graphics-types-0.1.3
	core_detect-1.0.0
	coset-0.4.2
	cow-utils-0.1.3
	cpp_demangle-0.5.1
	cpufeatures-0.2.17
	cpufeatures-0.3.1
	cranelift-assembler-x64-0.135.12
	cranelift-assembler-x64-meta-0.135.12
	cranelift-bforest-0.135.12
	cranelift-bitset-0.135.12
	cranelift-codegen-0.135.12
	cranelift-codegen-meta-0.135.12
	cranelift-codegen-shared-0.135.12
	cranelift-control-0.135.12
	cranelift-entity-0.135.12
	cranelift-frontend-0.135.12
	cranelift-isle-0.135.12
	cranelift-native-0.135.12
	cranelift-srcgen-0.135.12
	crc24-0.1.6
	crc32fast-1.5.2
	crossbeam-channel-0.5.17
	crossbeam-deque-0.8.8
	crossbeam-epoch-0.9.21
	crossbeam-utils-0.8.23
	crunchy-0.2.4
	crypto-bigint-0.5.5
	crypto-common-0.1.7
	crypto-common-0.2.2
	ctr-0.9.2
	cursor-icon-1.2.0
	curve25519-dalek-4.1.3
	curve25519-dalek-derive-0.1.1
	cx448-0.1.1
	darling-0.20.11
	darling_core-0.20.11
	darling_macro-0.20.11
	data-url-0.3.2
	dbl-0.3.2
	dbus-0.9.12
	dbus-secret-service-4.1.0
	der-0.7.10
	derive_builder-0.20.2
	derive_builder_core-0.20.2
	derive_builder_macro-0.20.2
	derive_more-2.1.1
	derive_more-impl-2.1.1
	des-0.8.1
	dhat-0.3.3
	digest-0.10.7
	digest-0.11.3
	directories-next-2.0.0
	dirs-sys-next-0.1.2
	dispatch-0.2.0
	dispatch2-0.3.1
	displaydoc-0.2.7
	dlib-0.5.3
	doctest-file-1.1.1
	document-features-0.2.12
	downcast-rs-1.2.1
	dpi-0.1.2
	dsa-0.6.3
	dyn-clone-1.0.20
	eax-0.5.0
	ecdsa-0.16.9
	ed25519-2.2.3
	ed25519-dalek-2.2.0
	either-1.19.0
	elliptic-curve-0.13.8
	embedded-io-0.4.0
	embedded-io-0.6.1
	encoding_rs-0.8.42
	endi-1.1.1
	enumflags2-0.7.12
	enumflags2_derive-0.7.12
	enumn-0.1.14
	equivalent-1.0.2
	errno-0.3.14
	error-code-3.4.0
	euclid-0.22.14
	event-listener-5.4.2
	event-listener-strategy-0.5.4
	fastrand-2.5.0
	fax-0.2.7
	fdeflate-0.3.7
	fearless_simd-1.3.0
	fearless_simd_macros-0.1.0
	ff-0.13.1
	fiat-crypto-0.2.9
	find-msvc-tools-0.1.14
	fixedbitset-0.5.7
	flate2-1.1.10
	float-cmp-0.9.0
	fnv-1.0.7
	foldhash-0.1.5
	foldhash-0.2.0
	font-types-0.12.7
	fontdb-0.24.0
	foreign-types-0.5.0
	foreign-types-macros-0.2.4
	foreign-types-shared-0.3.1
	form_urlencoded-1.2.3
	fs-set-times-0.20.3
	funty-2.0.0
	futures-0.3.34
	futures-channel-0.3.34
	futures-core-0.3.34
	futures-io-0.3.34
	futures-lite-2.6.1
	futures-macro-0.3.34
	futures-sink-0.3.34
	futures-task-0.3.34
	futures-util-0.3.34
	generic-array-0.14.7
	gethostname-1.1.0
	getrandom-0.2.17
	getrandom-0.3.4
	getrandom-0.4.3
	ghash-0.5.1
	gif-0.14.2
	gimli-0.33.0
	gimli-0.34.0
	gl_generator-0.14.0
	glifo-0.5.0
	glow-0.17.0
	gltf-1.4.1
	gltf-derive-1.4.1
	gltf-json-1.4.1
	glutin-0.32.3
	glutin-winit-0.5.0
	glutin_egl_sys-0.7.1
	glutin_glx_sys-0.6.1
	glutin_wgl_sys-0.6.1
	gpu-allocator-0.28.0
	group-0.13.0
	guillotiere-0.7.0
	half-2.7.1
	harfrust-0.12.0
	harfrust-0.15.0
	hashbrown-0.15.5
	hashbrown-0.16.1
	hashbrown-0.17.1
	heck-0.5.0
	hermit-abi-0.5.3
	hex-0.4.3
	hidapi-2.6.7
	hkdf-0.12.4
	hmac-0.12.1
	http-1.5.0
	httparse-1.10.1
	hybrid-array-0.4.15
	iana-time-zone-0.1.65
	iana-time-zone-haiku-0.1.2
	icu_collections-2.4.0
	icu_locale_core-2.4.0
	icu_locale_fallback-2.4.0
	icu_locale_fallback_data-2.4.0
	icu_normalizer-2.4.0
	icu_normalizer_data-2.4.0
	icu_properties-2.4.0
	icu_properties_data-2.4.0
	icu_provider-2.4.0
	icu_segmenter-2.4.0
	icu_segmenter_data-2.4.0
	id-arena-2.3.0
	idea-0.5.1
	ident_case-1.0.1
	idna-1.1.0
	idna_adapter-1.2.2
	image-0.25.10
	image-webp-0.2.4
	imagesize-0.15.0
	indexmap-2.14.2
	inflections-1.1.1
	inout-0.1.4
	interprocess-2.4.8
	io-extras-0.19.0
	io-lifetimes-2.0.4
	io-lifetimes-3.0.1
	ipnet-2.12.2
	itertools-0.14.0
	itertools-0.15.0
	itoa-1.0.18
	jni-0.22.4
	jni-macros-0.22.4
	jni-sys-0.3.1
	jni-sys-0.4.1
	jni-sys-macros-0.4.1
	jobserver-0.1.35
	js-sys-0.3.106
	k256-0.13.4
	keccak-0.1.6
	keyboard-types-0.8.3
	keyring-3.6.3
	khronos-egl-6.0.0
	khronos_api-3.1.0
	kurbo-0.13.1
	lazy_static-1.5.1
	leb128fmt-0.1.0
	libc-0.2.190
	libdbus-sys-0.2.7
	libloading-0.8.9
	libm-0.2.16
	libredox-0.1.25
	linebender_resource_handle-0.1.1
	linux-raw-sys-0.12.1
	linux-raw-sys-0.4.15
	litemap-0.8.3
	litrs-1.0.0
	lock_api-0.4.14
	log-0.4.35
	mach2-0.6.0
	maybe-owned-0.3.4
	md-5-0.10.6
	memchr-2.8.3
	memfd-0.6.6
	memmap2-0.9.11
	memoffset-0.9.1
	minisign-verify-0.3.0
	miniz_oxide-0.8.9
	miniz_oxide-0.9.1
	mintex-0.1.4
	moxcms-0.8.1
	muda-0.21.2
	multiversion_no_op-1.0.0
	ndk-0.9.0
	ndk-context-0.1.1
	ndk-sys-0.6.0+11769913
	nix-0.29.0
	nix-0.31.3
	no-std-compat-0.4.1
	nohash-hasher-0.2.0
	nom-8.0.0
	nonmax-0.5.5
	ntapi-0.4.3
	num-0.4.3
	num-bigint-0.4.8
	num-bigint-0.5.1
	num-bigint-dig-0.8.6
	num-complex-0.4.6
	num-integer-0.1.47
	num-iter-0.1.46
	num-rational-0.4.2
	num-traits-0.2.19
	num_enum-0.7.6
	num_enum_derive-0.7.6
	objc-sys-0.3.5
	objc2-0.5.3
	objc2-0.6.5
	objc2-app-kit-0.2.2
	objc2-app-kit-0.3.2
	objc2-cloud-kit-0.2.2
	objc2-contacts-0.2.2
	objc2-core-data-0.2.2
	objc2-core-foundation-0.3.2
	objc2-core-graphics-0.3.2
	objc2-core-image-0.2.2
	objc2-core-location-0.2.2
	objc2-encode-4.1.0
	objc2-foundation-0.2.2
	objc2-foundation-0.3.2
	objc2-io-kit-0.3.2
	objc2-io-surface-0.3.2
	objc2-link-presentation-0.2.2
	objc2-metal-0.2.2
	objc2-metal-0.3.2
	objc2-quartz-core-0.2.2
	objc2-quartz-core-0.3.2
	objc2-quick-look-thumbnailing-0.3.2
	objc2-quick-look-ui-0.3.2
	objc2-symbols-0.2.2
	objc2-ui-kit-0.2.2
	objc2-ui-kit-0.3.2
	objc2-uniform-type-identifiers-0.2.2
	objc2-user-notifications-0.2.2
	object-0.39.1
	object-0.40.0
	ocb3-0.1.0
	once_cell-1.21.4
	opaque-debug-0.3.1
	openssl-probe-0.2.1
	orbclient-0.3.55
	ordered-float-5.5.0
	ordered-stream-0.2.0
	os_pipe-1.2.3
	oxc_allocator-0.161.0
	oxc_ast-0.161.0
	oxc_ast_macros-0.161.0
	oxc_ast_visit-0.161.0
	oxc_data_structures-0.161.0
	oxc_diagnostics-0.161.0
	oxc_ecmascript-0.161.0
	oxc_estree-0.161.0
	oxc_index-5.0.1
	oxc_parser-0.161.0
	oxc_regular_expression-0.161.0
	oxc_span-0.161.0
	oxc_str-0.161.0
	oxc_syntax-0.161.0
	p256-0.13.2
	p384-0.13.1
	p521-0.13.3
	parking-2.2.1
	parking_lot-0.12.5
	parking_lot_core-0.9.12
	password-hash-0.5.0
	pdf-writer-0.15.0
	pem-rfc7468-0.7.0
	peniko-0.6.1
	percent-encoding-2.3.2
	petgraph-0.8.3
	pgp-0.21.1
	phf-0.14.0
	phf_generator-0.14.0
	phf_macros-0.14.0
	phf_shared-0.14.0
	pico-args-0.5.0
	pin-project-1.1.13
	pin-project-internal-1.1.13
	pin-project-lite-0.2.19
	piper-0.2.5
	pkcs1-0.7.5
	pkcs8-0.10.2
	pkg-config-0.3.34
	plain-0.2.3
	png-0.18.1
	polling-3.11.0
	pollster-0.4.0
	pollster-1.0.1
	polycool-0.4.0
	polyval-0.6.2
	portable-atomic-1.15.0
	portable-atomic-util-0.2.8
	postcard-1.1.3
	potential_utf-0.1.6
	ppv-lite86-0.2.21
	presser-0.3.1
	primeorder-0.13.6
	proc-macro-crate-3.5.0
	proc-macro2-1.0.107
	profiling-1.0.18
	proptest-1.12.0
	pulley-interpreter-48.0.12
	pulley-macros-48.0.12
	pxfm-0.1.30
	quick-error-2.0.1
	quick-xml-0.41.0
	quote-1.0.47
	r-efi-5.3.0
	r-efi-6.0.0
	radium-0.7.0
	rand-0.10.3
	rand-0.8.8
	rand_chacha-0.3.1
	rand_core-0.10.1
	rand_core-0.6.4
	rand_xorshift-0.5.0
	range-alloc-0.1.5
	raw-window-handle-0.6.2
	raw-window-metal-1.1.0
	rayon-1.12.0
	rayon-core-1.13.0
	read-fonts-0.41.0
	read-fonts-0.46.0
	recvmsg-1.0.0
	redox_syscall-0.4.1
	redox_syscall-0.5.18
	redox_syscall-0.9.4
	redox_users-0.4.6
	ref-cast-1.0.27
	ref-cast-impl-1.0.27
	regalloc2-0.15.2
	regex-1.13.1
	regex-automata-0.4.18
	regex-syntax-0.8.11
	relative-path-2.1.0
	renderdoc-sys-1.1.0
	replace_with-0.1.8
	resvg-0.50.0
	rfc6979-0.4.0
	rfd-0.17.2
	rgb-0.8.53
	rhai-1.27.0
	rhai_codegen-3.3.0
	ring-0.17.14
	ripemd-0.1.3
	robust-1.2.0
	ron-0.12.3
	roxmltree-0.21.1
	rquickjs-0.15.0
	rquickjs-core-0.15.0
	rquickjs-sys-0.15.0
	rsa-0.9.10
	rustc-demangle-0.1.28
	rustc-hash-1.1.0
	rustc-hash-2.1.3
	rustc_version-0.4.1
	rustix-0.38.44
	rustix-1.1.6
	rustix-linux-procfs-0.1.1
	rustls-0.23.46
	rustls-native-certs-0.8.5
	rustls-pki-types-1.15.1
	rustls-platform-verifier-0.7.1
	rustls-platform-verifier-android-0.2.0
	rustls-webpki-0.103.16
	rustversion-1.0.23
	ruzstd-0.9.1
	ryu-1.0.23
	same-file-1.0.6
	schannel-0.1.29
	schemars-1.2.3
	schemars_derive-1.2.3
	scoped-tls-1.0.1
	scopeguard-1.2.0
	sec1-0.7.3
	secret-service-4.0.0
	security-framework-2.11.1
	security-framework-3.7.0
	security-framework-sys-2.17.0
	self_cell-1.3.0
	semver-1.0.28
	send_wrapper-0.6.0
	seq-macro-0.3.6
	serde-1.0.230
	serde_bytes-0.11.19
	serde_core-1.0.230
	serde_derive-1.0.230
	serde_derive_internals-0.30.0
	serde_json-1.0.157
	serde_path_to_error-0.1.20
	serde_repr-0.1.21
	serde_spanned-1.1.2
	serdect-0.2.0
	serdect-0.3.0
	sha1-0.10.7
	sha1-0.11.0
	sha1-checked-0.10.0
	sha2-0.10.9
	sha2-0.11.1
	sha3-0.10.9
	shlex-2.0.1
	signal-hook-0.4.5
	signal-hook-registry-1.4.8
	signature-2.2.0
	simd-adler32-0.3.10
	simd_cesu8-1.2.0
	simdutf8-0.1.5
	simplecss-0.2.2
	siphasher-1.0.4
	skrifa-0.49.0
	slab-0.4.12
	slotmap-1.1.1
	smallvec-1.16.2
	smartstring-1.0.1
	smawk-0.3.3
	smed-client-0.2.1
	smithay-client-toolkit-0.19.2
	smithay-client-toolkit-0.20.0
	smithay-clipboard-0.7.3
	smol_str-0.2.2
	snafu-0.9.2
	snafu-derive-0.9.2
	spade-2.15.1
	spin-0.5.2
	spin-0.9.9
	spirv-0.4.0+sdk-1.4.341.0
	spki-0.7.3
	stable_deref_trait-1.2.1
	static_aabb2d_index-2.1.0
	static_assertions-1.1.0
	strict-num-0.1.1
	strsim-0.11.1
	subtle-2.6.1
	svgtypes-0.16.2
	syn-2.0.119
	syn-3.0.6
	synstructure-0.13.2
	synstructure-0.14.0
	sys-locale-0.3.2
	sysinfo-0.40.1
	tap-1.0.1
	target-lexicon-0.13.5
	tempfile-3.27.0
	termcolor-1.4.1
	textwrap-0.16.4
	thin-vec-0.2.21
	thiserror-1.0.69
	thiserror-2.0.21
	thiserror-impl-1.0.69
	thiserror-impl-2.0.21
	thousands-0.2.0
	tiff-0.11.3
	tiny-keccak-2.0.2
	tiny-skia-0.12.0
	tiny-skia-path-0.12.0
	tinystr-0.8.5
	tinyvec-1.13.3
	tokio-1.54.1
	toml-0.9.12+spec-1.1.0
	toml-1.1.8+spec-1.1.0
	toml_datetime-0.7.5+spec-1.1.0
	toml_datetime-1.1.2+spec-1.1.0
	toml_edit-0.25.15+spec-1.1.0
	toml_parser-1.1.5+spec-1.1.0
	toml_writer-1.1.3+spec-1.1.0
	tracing-0.1.44
	tracing-attributes-0.1.31
	tracing-core-0.1.36
	trash-5.2.9
	tree_magic_mini-3.2.2
	ttf-parser-0.25.1
	twofish-0.7.1
	twox-hash-2.1.5
	type-map-0.5.1
	typed-path-0.13.0
	typeid-1.0.3
	typenum-1.20.1
	uds_windows-1.2.1
	unarray-0.1.4
	unicode-bidi-0.3.18
	unicode-general-category-1.1.0
	unicode-id-start-1.5.0
	unicode-ident-1.0.26
	unicode-normalization-0.1.26
	unicode-properties-0.1.5
	unicode-segmentation-1.13.3
	unicode-width-0.2.2
	unicode-xid-0.2.6
	universal-hash-0.5.1
	untrusted-0.9.0
	ureq-3.4.2
	ureq-proto-0.6.4
	url-2.5.9
	urlencoding-2.1.3
	usvg-0.50.0
	utf8-zero-0.8.1
	utf8_iter-1.0.4
	uuid-1.27.0
	vello_common-0.4.0
	vello_cpu-0.4.0
	version_check-0.9.5
	walkdir-2.5.0
	wasi-0.11.1+wasi-snapshot-preview1
	wasip2-1.0.4+wasi-0.2.12
	wasm-bindgen-0.2.129
	wasm-bindgen-futures-0.4.79
	wasm-bindgen-macro-0.2.129
	wasm-bindgen-macro-support-0.2.129
	wasm-bindgen-shared-0.2.129
	wasm-encoder-0.254.2
	wasm-encoder-0.263.0
	wasm-metadata-0.254.2
	wasmparser-0.254.2
	wasmparser-0.263.0
	wasmprinter-0.254.2
	wasmtime-48.0.12
	wasmtime-environ-48.0.12
	wasmtime-internal-cache-48.0.12
	wasmtime-internal-component-macro-48.0.12
	wasmtime-internal-component-util-48.0.12
	wasmtime-internal-core-48.0.12
	wasmtime-internal-cranelift-48.0.12
	wasmtime-internal-fiber-48.0.12
	wasmtime-internal-jit-debug-48.0.12
	wasmtime-internal-jit-icache-coherence-48.0.12
	wasmtime-internal-unwinder-48.0.12
	wasmtime-internal-versioned-export-macros-48.0.12
	wasmtime-internal-winch-48.0.12
	wasmtime-internal-wit-bindgen-48.0.12
	wast-263.0.0
	wat-1.263.0
	wayland-backend-0.3.17
	wayland-client-0.31.15
	wayland-csd-frame-0.3.0
	wayland-cursor-0.31.14
	wayland-protocols-0.32.13
	wayland-protocols-experimental-20250721.0.1
	wayland-protocols-misc-0.3.12
	wayland-protocols-plasma-0.3.12
	wayland-protocols-wlr-0.3.12
	wayland-scanner-0.31.11
	wayland-sys-0.31.11
	web-sys-0.3.106
	web-time-1.1.0
	webbrowser-1.2.4
	webpki-root-certs-1.0.10
	weezl-0.1.12
	widestring-1.2.1
	winapi-0.3.9
	winapi-i686-pc-windows-gnu-0.4.0
	winapi-util-0.1.11
	winapi-x86_64-pc-windows-gnu-0.4.0
	winch-codegen-48.0.12
	windows-0.62.2
	windows-collections-0.3.2
	windows-core-0.62.2
	windows-future-0.3.2
	windows-implement-0.60.2
	windows-interface-0.59.3
	windows-link-0.2.1
	windows-numerics-0.3.1
	windows-result-0.4.1
	windows-strings-0.5.1
	windows-sys-0.52.0
	windows-sys-0.59.0
	windows-sys-0.60.2
	windows-sys-0.61.2
	windows-targets-0.52.6
	windows-targets-0.53.5
	windows-threading-0.2.1
	windows_aarch64_gnullvm-0.52.6
	windows_aarch64_gnullvm-0.53.1
	windows_aarch64_msvc-0.52.6
	windows_aarch64_msvc-0.53.1
	windows_i686_gnu-0.52.6
	windows_i686_gnu-0.53.1
	windows_i686_gnullvm-0.52.6
	windows_i686_gnullvm-0.53.1
	windows_i686_msvc-0.52.6
	windows_i686_msvc-0.53.1
	windows_x86_64_gnu-0.52.6
	windows_x86_64_gnu-0.53.1
	windows_x86_64_gnullvm-0.52.6
	windows_x86_64_gnullvm-0.53.1
	windows_x86_64_msvc-0.52.6
	windows_x86_64_msvc-0.53.1
	winnow-0.7.15
	winnow-1.0.4
	winreg-0.56.0
	winx-0.36.4
	wit-bindgen-0.57.1
	wit-component-0.254.2
	wit-parser-0.254.2
	wl-clipboard-rs-0.9.5
	writeable-0.6.4
	wyz-0.5.1
	x11-dl-2.21.0
	x11rb-0.13.2
	x11rb-protocol-0.13.2
	x25519-dalek-2.0.1
	xcursor-0.3.11
	xdg-home-1.3.0
	xkbcommon-dl-0.4.2
	xkeysym-0.2.1
	xml-rs-0.8.29
	xmlparser-0.13.6
	yoke-0.8.4
	yoke-derive-0.8.4
	zbus-4.4.0
	zbus-5.19.0
	zbus-lockstep-0.5.2
	zbus-lockstep-macros-0.5.2
	zbus_macros-4.4.0
	zbus_macros-5.19.0
	zbus_names-3.0.0
	zbus_names-4.3.4
	zbus_xml-5.2.1
	zcheapstr-1.1.0
	zerocopy-0.8.61
	zerocopy-derive-0.8.61
	zerofrom-0.1.8
	zerofrom-derive-0.1.7
	zeroize-1.9.1
	zeroize_derive-1.5.0
	zerotrie-0.2.5
	zerovec-0.11.9
	zerovec-derive-0.11.7
	zip-9.1.3
	zlib-rs-0.6.8
	zmij-1.0.23
	zmij_ecma-1.0.23
	zopfli-0.8.3
	zstd-0.13.5
	zstd-safe-7.4.1
	zstd-sys-2.1.3+zstd.1.5.7
	zune-core-0.5.3
	zune-jpeg-0.5.15
	zvariant-4.2.0
	zvariant-5.15.0
	zvariant_derive-4.2.0
	zvariant_derive-5.15.0
	zvariant_utils-2.1.0
	zvariant_utils-4.2.0
"

inherit cargo optfeature xdg   # optfeature - eclass, а не eutils: его надо наследовать явно

SRC_URI="
	https://github.com/tangency-labs/solidcraft/archive/refs/tags/v${PV}.tar.gz -> ${P}.tar.gz
	${WGPU_SRC_URI}
	${CARGO_CRATE_URIS}
"
# корень архива GitHub = <repo>-<tag>, проверено на самом distfile (tar tzf | head -1)
S="${WORKDIR}/solidcraft-${PV}"

DESCRIPTION="Parametric 3D CAD: constraint-solver sketcher, feature timeline, assemblies, sheet metal, drawings; headless CLI and MCP server"
HOMEPAGE="https://solidcraft.io/ https://docs.solidcraft.io/ https://github.com/tangency-labs/solidcraft"

LICENSE="|| ( MIT Apache-2.0 ) CC0-1.0 OFL-1.1 BitstreamVera UbuntuFontLicense-1.0 SolidCraft-Brand"
SLOT="0"
# ~amd64, как остальные пакеты здесь: собрана одна коробка, и stable KEYWORDS тут ничего бы не
# подтверждали (сравнить с sci-misc/strata).
KEYWORDS="~amd64"

IUSE="+cadir +gui +mesh-convert +raytrace +render-library test usage-stats"

# usage-stats - feature только приложения (apps/solidcraft/Cargo.toml:17): с USE=-gui её некому
# включать, и флаг стал бы пустым. mirror - потому что SRC_URI это архив GitHub, его нечем
# отзеркалить (тот же RESTRICT, что у sci-misc/strata); сети на сборке не нужно вовсе, поэтому
# network-sandbox здесь не мешает: за сборку нечего тянуть из сети.
REQUIRED_USE="usage-stats? ( gui )"

RESTRICT="mirror !test? ( test )"

# Что под gui? - dlopen-список апстрима (nfpm.yaml:28-39), а не ELF NEEDED: см. header
# "СИСТЕМНЫЕ ЗАВИСИМОСТИ". Vulkan или EGL/GL выбирает wgpu в рантайме, поэтому группа ||.
# app-misc/ca-certificates: rustls-platform-verifier и rustls-native-certs читают системное
# хранилище сертификатов (через openssl-probe), без него не проходят ни проверка обновлений, ни
# установка плагина по адресу, ни agent-chat.
# app-arch/zstd:= - та самая подмена zstd-sys (ZSTD_SYS_USE_PKG_CONFIG в src_compile).
RDEPEND="
	app-arch/zstd:=
	app-misc/ca-certificates
	gui? (
		dev-libs/wayland
		x11-libs/libX11
		x11-libs/libXcursor
		x11-libs/libXi
		x11-libs/libxkbcommon[X]
		x11-libs/libxcb
		|| ( media-libs/vulkan-loader media-libs/libglvnd )
	)
"
DEPEND="${RDEPEND}"

# pkg-config нужен как crate (wayland-sys, zstd-sys). Компилятор C для QuickJS и ring берётся из
# системы (у rquickjs-sys единственный билд-деп cc, bindgen в локе 0 раз), отдельного BDEPEND на
# gcc не требуется: его даёт dev-lang/rust из RUST_DEPEND.
BDEPEND="
	virtual/pkgconfig
"

DOCS=( README.md NOTICE )

src_prepare() {
	default

	# wgpu/naga из git -> path-зависимости внутри распакованного архива (header "wgpu/naga из git").
	# GIT_CRATES/[patch] от eclass'а тут не помогает: cargo ищет patch по источнику зависимости, а
	# git-источник у wgpu появляется только из самого [patch.crates-io], и цепочку
	# crates-io -> git -> path он не разворачивает (проверено офлайн-резолвом 2026-12-26).
	local wgpu_dir="${WORKDIR}/wgpu-${WGPU_REV}"
	[[ -f ${wgpu_dir}/wgpu/Cargo.toml && -f ${wgpu_dir}/naga/Cargo.toml ]] ||
		die "нет ${wgpu_dir}/{wgpu,naga}/Cargo.toml - архив wgpu не распаковался в ожидаемый каталог?"
	local name
	for name in wgpu naga; do
		sed -E -i \
			-e "s|^${name} = \{ git = \"https://github.com/gfx-rs/wgpu\", rev = \"[^\"]*\" \}$|${name} = { path = \"${wgpu_dir}/${name}\" }|" \
			Cargo.toml || die
	done
	# Правка обязана была сработать: если апстрим в следующем выпуске поменяет форму записи, молча
	# собрать wgpu из git (т.е. из сети, которой в sandbox нет) - худший вариант. Считаем все
	# git-источники корневой манифеста: в этом выпуске их ровно два (проверено по Cargo.toml тега),
	# поэтому ноль после правки означает "других git-зависимий не появилось". Rev в файле остаётся -
	# он входит в путь замены, поэтому по нему проверять нельзя.
	if [[ $(grep -c 'git = "' Cargo.toml) -ne 0 ]]; then
		ewarn "остались git-источники в Cargo.toml:"
		grep -n 'git = "' Cargo.toml >&2
		die "[patch.crates-io]: wgpu/naga не переписаны на path, либо у апстрима появилась ещё одна git-зависимость"
	fi
	einfo "wgpu/naga переписаны на path-зависимости в ${wgpu_dir}"

	# zstd линкуется системный (header "СИСТЕМНЫЕ ЗАВИСИМОСТИ"): удаляем из vendored zstd-sys его
	# C-источники, чтобы подмена была проверимой, а не на веру. Тогда у build.rs остаётся одна
	# ветка, способная дать символы zstd: ветка pkg_config(), которую выбирает env-переменная
	# ZSTD_SYS_USE_PKG_CONFIG (build.rs:509-513, сама переменная выставляется в src_compile);
	# попытка собрать bundled zstd 1.5.7 превращается в ошибку компиляции. Тот же приём в ::gentoo
	# у dev-python/uv (:91, 95) и dev-python/polars.
	local zsys n_c
	for zsys in "${ECARGO_VENDOR}"/zstd-sys-*/; do
		[[ -d ${zsys} ]] || die "zstd-sys не найден в ${ECARGO_VENDOR}: CRATES разошёлся с Cargo.lock?"
	done
	n_c=$(find "${ECARGO_VENDOR}"/zstd-sys-*/ -name '*.c' | wc -l)
	[[ ${n_c} -gt 0 ]] || die "в ${ECARGO_VENDOR}/zstd-sys-* нет .c - у crate изменилась структура?"
	find "${ECARGO_VENDOR}"/zstd-sys-*/ -name '*.c' -delete || die
	einfo "zstd-sys: ${n_c} bundled-файлов .c удалено, zstd берётся из app-arch/zstd"
}

# Feature'ы вместо default-наборов обоих корней (apps/solidcraft/Cargo.toml:11 против
# apps/solidcraft-cli/Cargo.toml:31). solidcore и profile не переключаются (header "USE-ФЛАГИ").
# Второй аргумент: cli или app - usage-stats есть только у приложения.
solidcraft_features() {
	local feats=( solidcore profile )
	if use cadir; then
		feats+=( cadir )
	fi
	if use mesh-convert; then
		feats+=( mesh-convert )
	fi
	if use raytrace; then
		feats+=( raytrace-cpu )
	fi
	if use render-library; then
		feats+=( bundled-render-library )
	fi
	# usage-stats - feature только у apps/solidcraft (Cargo.toml:17); у solidcraft-cli её нет
	# (:31-53), и cargo ответил бы "none of the selected packages contains these features".
	if [[ ${1} == app ]] && use usage-stats; then
		feats+=( usage-stats )
	fi
	local IFS=,
	echo "${feats[*]}"
}

src_compile() {
	# Профиль выбирает eclass: USE=-debug -> cargo build --release (Cargo.toml:433-439: opt-level 3,
	# thin LTO, line tables), USE=debug -> cargo build без --release, т.е. [profile.dev] этого
	# выпуска (opt-level 1, line tables, deps opt-level 2) - с ним estrip/splitdebug дают полный
	# debuginfo для gdb. Линейные таблицы release-профиля выключаем, как апстрим (package.sh:53-55:
	# "14m20s with them, 12m41s without, and 2.3 GB instead of 0.6 GB for the unstripped app"), но
	# только когда профиль действительно release: на dev-профиль эта переменная не действует.
	if ! use debug; then
		export CARGO_PROFILE_RELEASE_DEBUG=false
	fi

	# zstd линкуется системный (header "СИСТЕМНЫЕ ЗАВИСИМОСТИ"); C-источники vendored zstd-sys
	# удалены в src_prepare, поэтому без этой переменной сборка упадёт там же, а не тихо
	# прилинкует bundled zstd 1.5.7. Ветка pkg_config в build.rs выбирается по
	# ZSTD_SYS_USE_PKG_CONFIG (build.rs:509-513).
	export ZSTD_SYS_USE_PKG_CONFIG=1

	# Headless: движок, команды, MCP-сервер. Строится всегда: /usr/bin/solidcraft-cli нужен и при
	# USE=gui (header "УСТАНОВКА").
	cargo_src_compile --no-default-features --features "$(solidcraft_features cli)" \
		-p solidcraft-cli --bin solidcraft-cli

	if use gui; then
		# Приложение: eframe/egui/winit/wgpu поверх того же движка.
		cargo_src_compile --no-default-features --features "$(solidcraft_features app)" \
			-p solidcraft --bin solidcraft
	fi
}

src_test() {
	# Только lib-тесты headless-пакета, и то под USE=test. Остальное не запускается сознательно:
	# интеграционные бинарники solidcraft-cli (apps/solidcraft-cli/Cargo.toml:105-115 - action_matrix,
	# naming_corpus, integration) это CI-прогоны по whole corpora, а тесты приложения и ui-egui
	# держат несколько состояний экрана на стеке и требуют окна; сам апстрим поднимает для них
	# RUST_MIN_STACK до 8 MiB (xtask/src/test.rs:175 TEST_STACK и [env] в .cargo/config.toml выпуска)
	# и гоняет всё через cargo-nextest (.config/nextest.toml). Стек cargo подхватывает и здесь.
	cargo_src_test --no-default-features --features "$(solidcraft_features cli)" \
		-p solidcraft-cli --lib
}

src_install() {
	if use gui; then
		dobin "$(cargo_target_dir)/solidcraft"
	fi
	dobin "$(cargo_target_dir)/solidcraft-cli"

	if use gui; then
		local size
		for size in 16 24 32 48 64 128 256 512; do
			# иконки берутся из уже экспортированных hicolor-экспортов: make_icons в package.sh:102-109
			# копирует то же самое, но генерирует запуском CLI - нам запускать бинарник не нужно
			insinto "/usr/share/icons/hicolor/${size}x${size}/apps"
			doins "assets/icons/app/linux/exports/hicolor/${size}x${size}/apps/${MY_APP_ID}.png" || die
			# иконки типов файлов: имена, которые называет mime-файл (Part/Assembly/Drawing/Template)
			insinto "/usr/share/icons/hicolor/${size}x${size}/mimetypes"
			doins "assets/icons/documents/linux/exports/hicolor/${size}x${size}/mimetypes/"*.png || die
		done

		insinto /usr/share/mime/packages
		doins "assets/platforms/linux/${MY_APP_ID}.mime.xml" || die

		insinto /usr/share/applications
		doins "assets/platforms/linux/${MY_APP_ID}.desktop" || die
		# ссылки solidcraft:// - отдельный скрытый entry, чтобы видимый открывал файлы как раньше
		doins "assets/platforms/linux/${MY_APP_ID}.workshop-links.desktop" || die

		# metainfo: подстановка @VERSION@/@DATE@ - ровно как package.sh:100-101
		sed -e "s/@VERSION@/${PV}/g" -e "s|@DATE@|$(date -u +%Y-%m-%d)|" \
			"assets/platforms/linux/${MY_APP_ID}.metainfo.xml.in" \
			> "${T}/${MY_APP_ID}.metainfo.xml" || die
		insinto /usr/share/metainfo
		doins "${T}/${MY_APP_ID}.metainfo.xml" || die
	fi

	# Флага doc нет: файлов всего ~630 KB (ATTRIBUTION.md 364 KB, docs/mcp.md 148 KB), и это тексты
	# самого релиза, а не "extra documentation (API, Javadoc)", как doc описан в ::gentoo
	# profiles/use.desc:69. Ставим всё, кроме docs/: этот каталог в дереве весит 109 MiB
	# (book-источники со скриншотами) и не ставится вовсе - остальное читается на docs.solidcraft.io.
	# ATTRIBUTION.md рядом с лицензиями, потому что это список атрибутов CC0- и шрифтов-файлов,
	# которые в /usr/share/doc и в бинарник входят (header "ЛИЦЕНЗИИ").
	einstalldocs
	dodoc LICENSE-MIT LICENSE-APACHE LICENSE-BRAND THIRD-PARTY-LICENSES.txt
	dodoc ATTRIBUTION.md CONTRIBUTING.md docs/building.md docs/mcp.md docs/privacy.md
}

pkg_preinst() {
	xdg_pkg_preinst
}

pkg_postinst() {
	xdg_pkg_postinst

	elog "media-gfx/solidcraft-${PV}:"
	if use gui; then
		elog "  /usr/bin/solidcraft     - приложение (+ .desktop, иконки, mime, metainfo)"
	fi
	elog "  /usr/bin/solidcraft-cli - headless: реестр команд, скрипты команд, экспорт,"
	elog "                            snapshot/render, MCP-сервер"
	elog "      solidcraft-cli commands   # что умеет движок"
	elog "      solidcraft-cli mcp        # MCP для агента (docs/mcp.md)"

	if use gui; then
		elog ""
		elog "Окно рисуется через wgpu: Vulkan или EGL/GL выбираются в рантайме, а графическая"
		elog "библиотека грузится dlopen (header 'СИСТЕМНЫЕ ЗАВИСИМОСТИ'), так что отсутствие"
		elog "OpenGL-стека - не ошибка сборки, а ошибка запуска. Vulkan-драйвер апстрим советует,"
		elog "но не требует: mesa (RADV/ANV) или драйвер производителя дают libvulkan.so.1."
		if use usage-stats; then
			ewarn "USE=usage-stats: в сборке есть счётчик команд и отправка анонимной статистики"
			ewarn "(docs/privacy.md). Без флага этого кода нет вовсе; в рантайме флаг перебивается"
			ewarn "DO_NOT_TRACK=1 или SOLIDCRAFT_NO_TELEMETRY=1."
		fi
	fi

	elog ""
	elog "Приложение проверяет обновления (docs/updates.md: rustls, при старте и раз в день)."
	elog "Feed'а о PORTAGE-сборке у апстрима нет, так что обновление - только пересборка здесь."
	elog "Выключить: Preferences > General > Updates или SOLIDCRAFT_UPDATE_CHECK=0."
	elog ""
	elog "Плагин-рантайм (WebAssembly поверх wasmtime) собирается всегда: выключить его нельзя,"
	elog "не правя манифесты (header, пункт про plugins)."

	elog ""
	if has_version "app-crypt/seahorse"; then
		elog "Ключи API agent-chat уходят в Secret Service (keyring: async-secret-service через"
		elog "D-Bus); seahorse здесь есть, так что демон отвечает."
	else
		elog "Ключи API agent-chat уходят в Secret Service (D-Bus). Демона Secret Service не найдено,"
		elog "поэтому ключи не переживут перезапуск: нужен app-crypt/seahorse или другой клиент"
		elog "org.freedesktop.secrets."
	fi
	optfeature "Vulkan-драйвер рендера (RADV/ANV)" media-libs/mesa
	optfeature "портал диалогов файлов на Wayland (rfd говорит с org.freedesktop.portal.FileChooser)" \
		sys-apps/xdg-desktop-portal
}

pkg_postrm() {
	xdg_pkg_postrm
}
