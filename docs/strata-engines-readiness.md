# Strata: готовность Gentoo-упаковки к оптимизации под все движки и модели

Read-only дизайн-нота. Дата: 2026-12-11. Изменение файлов: **нула** (репозиторий
оверлея и git не трогались; ничего не компилировалось, `emerge/ebuild/cargo/npm` не
запускались).

> **Дополнение от 2026-12-24 (STRATA-UPDATE-2, позиция D).** Разделы 0–(г) и «Что изменилось
> 0.2.28 → 0.2.29 → HEAD» — снимок 2026-12-11 по снапшотам `0.2.29` и HEAD `7db50583…`
> (`ENGINE_PV` 0.1.77/0.1.78); они не переписываются. Актуальный статус пакета и движка —
> **раздел (д)**; там же список «не проверено/не доказано» и разбор cargo/vendor на 0.2.40 и на
> прежнем пине. В том дополнении изменён один файл — этот док; пакет, `/etc`, git-индекс не трогались,
> `emerge`/`ebuild`/`cargo` не запускались.
>
> **[live-ebuild] Позиция F того же дня (коммит `69a0eec`): `9999` больше не live-пин.** Это `git-r3`
> по HEAD ветки `main`, пина и source-DISTFILE у него нет — актуальное в **(д.8)**. Строки (д), где
> упомянут «пин `715c2c3b…`» или `strata-9999.tar.gz`, помечены **[live-ebuild]** и оставлены как
> история снимка D; в этом дополнении изменён только этот док.

Снапшоты, по которым сделаны утверждения разделов 0–(г) (якоря `файл:строка` — относительные пути
от корня снапшота):

- `HEAD` = `/tmp/opencode/qwen4/Strata-7db50583baa0cb355bcb156cd51651260c771546/`
  (**бывший** пин live-`9999` **на 2026-12-11**, ENGINE_PV 0.1.78; с `69a0eec` пина нет — (д.8))
- `REL` = `/tmp/opencode/qwen4/Strata-0.2.29/` (тег v0.2.29 = `c9eea967…`, ENGINE_PV 0.1.77)
- фид: `/tmp/opencode/feed.json`
- оверлей (только чтение): `/home/sokol08/IdeaProjects/sokol08-overlay/sci-misc/strata/strata-0.2.29.ebuild`

Снапшоты дополнения от 2026-12-24 (раздел (д); durable, новые не распаковывались):

- `T40` = `.opencode/taskflow/ses_d5eb88f78ffeJRgJs5pe8zV57A/scratch/wave2/trees/Strata-0.2.40/`
  (тег v0.2.40 = `c4420c0d…`, за меткой коммит `715c2c3b…`, ENGINE_PV **0.1.92**; тот же sha был пином
  `9999` до `69a0eec` и больше к `9999` отношения не имеет — (д.8))
- `PIN` = `.opencode/taskflow/ses_d7d4b3cf8ffe1FeUw5eb63OS4R/scratch/trees/Strata-4f07a6b1/`
  (бывший live-пин, ENGINE_PV 0.1.83) и `…/scratch/trees/Strata-0.2.32/` (ENGINE_PV 0.1.81).
  **Чистка 2026-12-24**: тяжёлые распаковки (`trees/`, `distfiles/`, cargo-кэш) удалены по
  решению владельца; ярлыки `T40`/`PIN`/`REL32` остаются именами замеров — сами замеры
  (`facts/`, `raw/`, `logs/`) на месте, а дерево `0.2.40` восстановимо из
  `~/.cache/strata-distfiles/strata-0.2.40.tar.gz`
- **[live-ebuild]** дерево live-замера в оверлей не распаковано: это клон HEAD `main` позиции E в её
  `scratch/` (`phases.log`, `logs/cargo-vendor*.log`, `clone-main.log`) плюс raw-`engine/CMakeLists.txt`
  HEAD `main` (curl, 2026-12-24). Локального дерева `main` нет ⇒ якорей «файл:строка в live-дереве»
  эти документы не держат, только ссылку на замер
- эбилды оверлея (рабочее дерево, незакоммиченные правки позиции B):
  `sci-misc/strata/strata-0.2.40.ebuild`, `sci-misc/strata/strata-9999.ebuild`,
  `sci-misc/strata/files/strata-0.2.40-{disable-updater,wmma-bf16}.patch`

---

## 0. TL;DR (12 строк)

1. Движок **одной веткой CMake** покрывает все классы фида: `engine` и `shape_engines`
   — это один и тот же код,different только `-DSTRATA_GEOMETRY=<shape>` и аргумент
   `--shape` упаковщика (`HEAD/tools/packaging/shape_build.sh:1-12`).
2. Shape-движки в фиде реально есть под HIP: формы `q4_lite` (7 hip-пакетов), `hy4` (8),
   `inkling2` (8), `ling32` (2) — из 54 пакетов `shape_engines` (разбор `feed.json`).
3. `dsv41` **паковать не надо**: движок DeepSeek-V4.1-Flash выведен из Strata после
   0.2.13 (`HEAD/terminal/strata_control/retired.py:1-6`), в фиде он «заморожен» и
   переносится как есть (`HEAD/tools/packaging/feed_tool.py:290-302`).
4. `hy4`/`inkling2`/`ling32` — **отдельные opt-in cmake-проекты** того же дерева:
   `-DSTRATA_BUILD_HY4=ON` (`HEAD/engine/CMakeLists.txt:1042`),
   `-DSTRATA_BUILD_LING32=ON` (:1035), `-DSTRATA_BUILD_INKLING2=ON` (:1113),
   `-DSTRATA_BUILD_HY4_FLASH=ON` (CUDA-only, :804). Все по умолчанию **OFF**.
5. Таблицы hipBLASLt для **нашей карты лежат в tarball**: `terminal/tools/hip/gfx1100-hipblaslt-100500.txt`
   (+ версии 100401/100202/100200/100100). Ebuild уже stage-ит их в компонент
   (`strata-0.2.29.ebuild:1258` → `tools/packaging/stage_tuning.py`).
6. Но на **gfx1100 движок таблицу по «auto» не берёт**: `AUTO_USES_TABLE=False`
   (`HEAD/terminal/strata_control/hipblaslt_tuning.py:34`), `AUTO_ARCHS=("gfx1151","gfx1150","gfx1103")`
   (:37), отказ в `resolve()` (:253). Это и есть причина `prefill gemm: Lt fallback;
   solution 1036 rejects actual T=10925 …` в нашем логе.
7. Включается **без пересборки**: `"hipblaslt_table": true` в run-config или
   `STRATA_HIPBLASLT_TABLE=on` (`hipblaslt_tuning.py:34 SWITCH`, :160-174); на стороне
   движка `on` = «любая карта, у которой есть таблица» (`engine/src/prefill/gemm.cu:289-299`),
   таблица ищется рядом с бинарником в `<каталог движка>/tuning/` (`gemm.cu:265-280`).
8. **DFlash2 на HIP/gfx1100 собирается и работает**: макро `STRATA_HAVE_DFLASH2=1`
   ставится и для CUDA, и для HIP (`HEAD/engine/cmake/strata_gpu_engine.cmake:12-13`),
   HIP в списке бэкендов (`terminal/strata_control/drafting.py:53`).
9. Но gfx1100 **не в списке измеренных**: `_TESTED={("cuda","sm_120"),("cuda","sm_121"),
   ("hip","gfx1151"),("hip","gfx1201"),("sycl","arc_a")}` (:112), и `("hip","gfx1100")`
   попадает в `hardware_support()` в ветку `Support(True, "untested", LINE_UNTESTED)`
   (:213-232) — т.е. **не тихо откатывается**, а честно «can run, not tested».
   `--draft-fallback none` при этом остаётся жёстким: неудача драфтера = неудача запуска.
10. Дефолт Auto-драфтера для `("hip","iq3_s")` = `SetDefault("dflash2", True, None, "gfx1151")`
    (`drafting.py:422`): четвёртое поле — `where` (класс карты, где мерили, :390-400),
    поэтому на gfx1100 ожидаемо «dflash2 без tuned-упаковки/conf» — **надо подтвердить
    `strata doctor`**, я это не проверял прогоном.
11. Fused int8 prompt-ядра (`STRATA_PF_FUSED`) в HIP-сборке — **opt-in по умолчанию выкл**
    (`engine/src/prefill/prefill.cpp:353`: «on by default in a CUDA build, opt-in
    (STRATA_PF_FUSED=1) in a HIP build»), часть подвариантов — CUDA-only
    (`terminal/tests/prefill/own_only_switches_test.cpp:25-30`; `src/qwen35/q36_engine.cu:2003`
    — для q36-движка на HIP это gfx12-only).
12. Тюнинг-тулинг (`calibrate/quantscope/make_profile/strata_bench/iq_pack/mtp_pack/dflash2_pack`)
    в поставку **не кладётся** (closure `tools` = 46 .py), а bench-корпус
    `terminal/bench/prompts` **уже кладётся** в `/usr/lib64/strata/bench`
    (`strata-0.2.29.ebuild:935-936`) → замерщику не хватает только драйвера
    `terminal/tools/strata_bench.py` и `strata bench run` CLI.
13. **[2026-12-27]** Актуальный релиз эбилдов — `sci-misc/strata-0.2.44`; номерные якоря пунктов
    4 и 11 этого TL;DR устарели (перечитаны в разделе 11 `docs/strata-switch.md`), текущее
    состояние готовности — в **(е)**.

---

## (а) Класс компонента фида → что это → собирается ли из tarball → как упаковать → цена

| Класс фида | Что это | Собирается из нашего tarball? (конкретный выключатель) | Как упаковать в ebuild | Цена |
|---|---|---|---|---|
| `engine` (14 пакетов) | основной движок, геометрия по умолчанию `flash_next` | **да** — `-DSTRATA_ENABLE_HIP=ON`; геометрия не задаётся (`HEAD/engine/cmake/strata_geometry.cmake:12` `set(STRATA_GEOMETRY "flash_next")`) | уже сделано: `package_engine.py --out ${D}/${libdir}/components/engine` (`strata-0.2.29.ebuild:1296`), `dostrip -x` (:1305) | сборка движка (у нас уже идёт); пак 1.0–2.3 ГиБ |
| `shape_engines` (54 пакета) | тот же движок, скомпилированный под **одну геометрию** модели (`q4_lite`, `hy4`, `inkling2`, `ling32`) | **да**: `SHAPE=<geometry> tools/packaging/build_hip_linux.sh` → `-DSTRATA_GEOMETRY=<SHAPE>` + `package_engine.py --shape <shape>` (`HEAD/tools/packaging/shape_build.sh:1-12`, `shape_setup()` :13-22), проверка `strata --geometry` печатает SHAPE (`shape_check`, :12, :23+) | доп. цикл сборки: второй (и далее) `cmake --build` в отдельном build-каталоге, `--out ${D}/${libdir}/components/shapes/<shape>/engine` — рантайм ждёт ровно `<components>/shapes/<shape>/engine/<ver>-<plat>-<backend>[-<variant>]/` (`HEAD/terminal/strata_control/shape_engine.py:10`) | +полная сборка за форму, ~330 МБ на пакет (данные рута); время = сопоставимо с основным HIP-движком (не измерено) |
| ↳ `q4_lite` | геометрия Qwen4-35B-A3B (Q4S-роут экспертов, `.strata` v-layout v6, MTP.strata) | **да**, опция `option(STRATA_Q4S … ON)` действует только при `STRATA_GEOMETRY=q4_lite` + CUDA/HIP (`HEAD/engine/cmake/strata_geometry.cmake:76-83`) | как обычный движок + `--shape q4_lite` | то же |
| ↳ `hy4` | Tencent Hy4-Flash 220B-A12B `.strata` (CUDA или HIP) | **да**, `option(STRATA_BUILD_HY4 … OFF)` (`HEAD/engine/CMakeLists.txt:1042-1045`), поддерево `engine/src/hy4flash/run`; `STRATA_BUILD_HY4_FLASH` (:804) — только CUDA-сборка GGUF-варианта | USE=`hy4` → доп. `-DSTRATA_BUILD_HY4=ON` в shape-цикле | +сборка shape-пакета |
| ↳ `inkling2` | Inkling-2-Mini `.strata v1.1` looped-MoE, отдельный бинарь (CMake-компонент `inkling2`) | **да**, `option(STRATA_BUILD_INKLING2 … OFF)` (`HEAD/engine/CMakeLists.txt:1112-1117`) | USE=`inkling` → `-DSTRATA_BUILD_INKLING2=ON` | +сборка |
| ↳ `ling32` | inclusionAI Ling-3.2-Air `.strata v1.1` (CUDA, Mode A) | **да** в дереве движка при `-DSTRATA_BUILD_LING32=ON`, либо отдельным проектом `cmake -S engine/src/ling32` (`HEAD/engine/CMakeLists.txt:1032-1038`); под HIP в фиде есть 2 пакета | USE=`ling32`; HIP-путь требует проверки (`LING32_CUDA=ON` в документации опции) | +сборка; HIP-статус не проверялся |
| `dsv41` (5 пакетов) | ** retired ** движок DeepSeek-V4.1-Flash (Strata ≤ 0.2.13) | не собирается нашим ebuild и не должен: модели этого семейства «отказываются до старта» (`HEAD/terminal/strata_control/retired.py:4-6`), `ENGINE_NAMES=("strata-dsv41","strata-dsv41.exe")` (:20) | **ничего**: в фиде член переносится замороженным (`tools/packaging/feed_tool.py:290-310`) | 0 |
| `control` | python-терминал/менеджер (`strata`), 0.1.78 **[0.2.40]**: активный Control на машине — `control/0.1.92` (`components/control/active.json`), версия Control из дерева не выводится (см. (д.1)) | **да** (это и есть `${libdir}` python-часть ebuild) | уже делает; компонент-каталог `control/<ver>` | — |
| `drafters` (2 пакета) | упакованные веса драфтера DFlash2 (`…q4_0-bf16sel.pack` — sycl; `…q4_0-selq4.pack` — cuda/hip/metal) | **нет** (не cmake): это данные из HF-пина `incoai/Qwen3.8-Flash-Next-DFlash2@a22a1744e8…` (`HEAD/terminal/strata_control/drafting.py:238-241 REPO/REVISION/LICENSE`), pack делает `terminal/tools/dflash2_pack.py --q4_0` (docstring рядом с `:236`) | данные не в tarball → остаётся фид/ручная загрузка в `~/Документы/Strata/dflash2/` (у пользователя уже лежит) | скачивание ~0.5 ГиБ (pack 522 458 112 Б, `drafting.py:236-240`), не сборка |
| vision (не класс фида, а часть компонента) | `strata-vision`, `strata-vision-hip` | **да**, отдельный CMake-проект `terminal/tools/vision` (`strata-0.2.29.ebuild:664,678`) | уже делает (USE=vision), `BUILD.json: vision_archs` (:1244-1248) | уже платим |

Механика каталогов/манифестов (общая для `engine` и `shapes`):

- манифест `engine-component.json`, **schema 2** (`HEAD/terminal/strata_control/engine_component.py:16-22`):
  `schema_version, id, name, version, archs, min_driver, build_id, entrypoint,
  files[{path,sha256,bytes}], signature:null`; `READABLE_SCHEMAS=(1,2)` (:56);
  обязательность `build_id` для schema ≥ 2 (:342).
- проверка: файл каждого вида существует с заявленным размером, SHA-256 сходится
  (`verify(full=True)`, :31); подпись — только хук `verify_signature()` (:22).
  → **компонент, поставленный пакетом, проходит ту же проверку**, что и скачанный из
  фида: хеши берутся из манифеста пакета, а не из фида (фид описывает архив).
- shape-компонент отличается `id=strata-<shape>` и полем `"shape"`; scan основного
  движка их путает не (`shape_engine.py:10-13`), а `read_manifest()` **отказывается**
  от shape-манифеста в каталоге основного движка (`engine_component.py:333,338`).
- каталог компонентов: `STRATA_COMPONENTS_DIR` → иначе
  `$XDG_DATA_HOME/strata/components` (`engine_component.py:179-189`). Ebuild
  **намеренно не экспортирует** `STRATA_COMPONENTS_DIR` (`strata-0.2.29.ebuild:21,1447`),
  системный компонент под `/usr/$(get_libdir)/strata/components` подхватывается
  механизмом запуска/`.cache`-офферов (`engine_component.py:192 engine_dir`, :218-254).
- **что будет, если shape-движок поставить пакетом, а не скачать из фида**: запуск
  работает (exe-ссылка вида `"exe": "component:strata-q4-lite"`, `shape_engine.py:13-14`,
  перед стартом идёт полный `verify`), но:
  (1) `strata update` такие пакеты не обновляет и может показать «в фиде нет новее»
  (:51-52 `not_in_feed` / `kept`), (2) при несовпадении версии/`build_id` с ожиданиями
  Control выдаёт `needs_newer_words()` (:159) вместо докачки, (3) фид-механизм
  «скачать пропавший shape-движок при установке модели» (`shape_engine.py:15-16`) не
  находит того, что уже стоит из пакета, и не должен этого делать — но это требует
  проверки на конкретной версии Control.
  Для `dsv41` — ничего ставить не надо: модель отвергается до старта (`retired.py`).

---

## (б) Семейство модели → нужные данные/тулинг → что есть в пакете → чего нет

| Семейство / артефакт | Нужные данные и тулинг | В пакете (0.2.29 / HEAD) | Чего нет |
|---|---|---|---|
| **Qwen3.8-Flash-Next (qwen4exp_*)**, GGUF IQ3_S/UD | движок `flash_next` (дефолт) — текущая конфигурация верна; геометрия `q4_lite` нужна только для `.strata`/Q4S-паков | движок + геометрия по умолчанию; `data/qwen4-sources.json`, `data/gguf_fingerprints.json` | shape-пакет `q4_lite` — **[0.2.40]** для маршрута больше не нужен: `STRATA_QWEN4_ON_MAIN` снят в 0.2.34, `.strata`-тиры на HIP идут на main-движок (см. (д.3)); в сторе есть feed-компонент `shapes/q4_lite/engine/0.1.76-…` |
| **GSQ-RCO**-паки (ISTA-DASLab Qwen4-35B-A3B GGUF, IQ1_M и др.) | движок с поддержкой типов IQ: тесты наshape `q4_lite` (`HEAD/engine/CMakeLists.txt:958-959` «GSQ-RCO … n_embd 2048, expert FF 512»), инструмент разбивки `tools/qwen4_split_gguf.py --iq1s-as-iq1m` (`HEAD/engine/CMakeLists.txt:959`) | только тесты в дереве; `data/quant_quality/v1/*` в пакете есть | `tools/qwen4_split_gguf.py` и `terminal/tools/iq_pack.py` (вне closure) |
| **MTP** (дефолтный драфтер) | `data/draft_vocab*.bin` (6 файлов) + движок | `draft_vocab{,_arabic,_cyrillic,_en,_fr,_latin}.bin` ставятся; живой запуск использует `draft_vocab_cyrillic.bin` из `control/0.1.75.2/data/` | — |
| **DFlash2** | pack весом-пином (`drafting.py:238-241`), tuned-таблицы `data/dflash2-tuned/` (`drafting.py:333 TUNED_LICENCE_FOLDER`), `terminal/tools/dflash2_pack.py`, `tools/dflash2/*` | `data/dflash2-tuned/` кладётся, **но там только `LICENSE` и `NOTICE.md`** — самой таблицы тюнинга в поставке нет; `dflash2_pack.py` вне closure | таблица tuned-параметров (апстрим её не включил в tarball) + `dflash2_pack.py`; сам pack — из фида/HF |
| **expert cache / expert-profile** | `data/expert-profile.bin`; `-coder`, `-sycl` — профили под другие workload/бэкенды; генератор `terminal/tools/make_profile.py` (ранжирует все 24 576 пар (layer, expert), `--expert-cache auto` заполняет VRAM-слоты по этому порядку) | все 3 профиля ставятся (`HEAD/terminal/data/{expert-profile.bin,expert-profile-coder.bin,expert-profile-sycl.bin}`) | `make_profile.py` (и trace-тулинг) вне closure → пользователь не может построить профиль под свой workload |
| **hy4 / inkling / ling32** (model-families фида) | shape-движок + `data/{hy4,inkling,ling32}-sources.json`, `ling32-ranks.json` (ставятся) | данные есть, движков нет | `-DSTRATA_BUILD_HY4/INKLING2/LING32` в цикле сборки |
| **vision** | `strata-vision`, `strata-vision-hip`, `BUILD.json: vision_archs=[gfx1100]` | есть | — |
| **speed-projection** | `data/experimental-speed-projection/*` (ставится) | ставится | потребитель в `terminal/strata_control/*.py` не найден моим grep (0 совпадений) — вероятно app/serve-слой; **не подтверждено** |
| **bench** | `terminal/bench/{prompts,requests,build.json,MANIFEST.sha256}` | `prompts` ставятся в `${libdir}/bench` (`strata-0.2.29.ebuild:935-936`) | драйвер `terminal/tools/strata_bench.py`, `terminal/bench/requests` (в grep-е не подтверждено) |

---

## (в) Предложения по ebuild (пометка: «безопасно без пересборки» / «требует сборки»)

1. **hipBLASLt-таблица на gfx1100 — включить (безопасно без пересборки).**
   Таблица уже ставится (`strata-0.2.29.ebuild:1258` + `stage_tuning.py` → `tuning/gfx1100-hipblaslt-100500.txt`).
   Не хватает только opt-in, потому что `AUTO_ARCHS` не включает gfx1100
   (`hipblaslt_tuning.py:34,37,253`). Варианты, по возрастанию навязчивости:
   (a) рекомендация в `elog`: `"hipblaslt_table": true` в run-config
   (`hipblaslt_tuning.py:169`); (b) строка `STRATA_HIPBLASLT_TABLE=on` в
   `/etc/env.d/…` для `strata`-обёртки (движок трактует `on` как «любая карта с
   таблицей», `engine/src/prefill/gemm.cu:299`); (c) патч `AUTO_ARCHS += gfx1100` —
   **не** делать: это правка апстрима, решение померить сначала (см. (г)).
   Проверка соответствия версии таблицы: `hipblaslt_version` в `BUILD.json` (100500) и
   `header_ok()/table_name()` (`hipblaslt_tuning.py:42,48,81`).
2. **USE=shape-engines (требует сборки).** Новый флаг, cycle по формам
   `q4_lite` (+ `hy4`, `inkling2`, `ling32` по флагу): отдельный build-каталог,
   `-DSTRATA_GEOMETRY=<shape>` (для `q4_lite` доп. `-DSTRATA_Q4S=ON` уже ON по умолчанию,
   `strata_geometry.cmake:76`) и `--shape <shape>` у `package_engine.py`
   (`package_engine.py:173-195`), `--out ${D}/${libdir}/components/shapes/<shape>/engine`.
   Для `hy4/inkling2/ling32` — доп. `-DSTRATA_BUILD_HY4=ON` (CMakeLists:1042),
   `-DSTRATA_BUILD_INKLING2=ON` (:1113), `-DSTRATA_BUILD_LING32=ON` (:1035).
   Имена каталогов/манифестов диктует рантайм: `shapes/<shape>/engine/<ver>-<plat>-<backend>[-<variant>]`
   (`shape_engine.py:10`), `id=strata-<shape>` + `"shape"` в манифесте.
3. **USE=tuning (безопасно без пересборки).** Расширить closure `tools` (сейчас 46 .py)
   именами по списку: `calibrate, quantscope, make_profile, strata_bench, iq_pack,
   mtp_pack, dflash2_pack` (все в `HEAD/terminal/tools/`) — импорт-безопасно
   (самостоятельные CLI), не двигает closure-вычисление (`package_terminal.py`, см.
   комментарий `strata-0.2.29.ebuild:24-27`). Плюс поставить `terminal/bench/requests`
   рядом с уже поставляемым `prompts`.
4. **Отдельный блок tuning-скриптов (безопасно).** Альтернатива (3): поставить их в
   `${libdir}/strata/tools-tuning/` **вне** closure, чтобы не расширять рантайм-граф,
   и дать `elog`-путь. Это дешевле по рискам, но `make_profile.py` тогда не виден
   `strata`-команде.
5. **dflash2-tuned таблица (безопасно, но требует источника).** В tarball нет самой
   таблицы (`HEAD/terminal/data/dflash2-tuned/` = LICENSE+NOTICE). Вариант: держать
   табличный файл как local file/GENTOO-патч с явной пометкой источника — либо не
   делать вовсе (тогда `SET_DEFAULTS.tuned` на gfx1100 просто не применяется).
6. **`dsv41` — не вводить (безопасно).** Ничего не добавлять; при желании — `ewarn`
   о том, что DeepSeek-семейство retired (`retired.py:4-6`).
7. **STRATA_PF_FUSED (замерить до включения).** HIP-сборка: опция off по умолчанию
   (`prefill.cpp:353`); включать через env или run-config стоит только после A/B на
   gfx1100 (см. (г)) — часть подвариантов `STRATA_PF_FUSED_*` CUDA-only
   (`own_only_switches_test.cpp:25-35`).

---

## (г) План замеров на gfx1100 (команды — только для владельца; я ничего не запускал)

Порядок: базовая точка → таблица hipBLASLt → fused-путь → DFlash2-спек.

1. **Базовая точка (текущая конфигурация, без изменений).**
   ```
   strata bench run --profile <имя профиля запуска> --suite standard-v1 --repeat 3 --condition baseline
   ```
   CLI: `HEAD/terminal/strata_cli/cli.py:336-349` (`bench run`, `--profile|--url`,
   `--suite standard-v1|serving-smoke|parallel-mixed-v1|…`, `--concurrency`,
   `--repeat`, `--condition`), протокол: `docs/BENCHMARK_PROTOCOL.md`. Корпус уже
   поставлен в `/usr/lib64/strata/bench/prompts` (`strata-0.2.29.ebuild:935-936`).
   Альтернатива «как реально используется» (HTTP-API, 3 прогона, медианы, отчёт-файл):
   ```
   python3 /usr/lib64/strata/tools-tuning/strata_bench.py --url http://127.0.0.1:<порт>
   ```
   (сценарии chat / 4K / 16K / agent-сессия; `--clients N`, `--long 32K`) —
   `HEAD/terminal/tools/strata_bench.py:1-18`. Сейчас этого файла в поставке нет,
   поэтому нужен шаг (в)(3) или invocation прямо из исходников.
2. **Таблица hipBLASLt.** Тот же корпус, `--condition table-on`, после установки
   `"hipblaslt_table": true` (или `STRATA_HIPBLASLT_TABLE=on`). Строки лога для сверки:
   - было: `prefill gemm: Lt fallback; solution 1036 rejects actual T=10925 N=… beta=0`
     → якорь `HEAD/engine/src/prefill/gemm.cu:459` (варианты: «no calibration for
     dtype» :416, «solution %d unavailable» :434, «kernel '%s'» :446);
   - стало: этих строк быть не должно (таблица взята), сравнивать
     `prompt … tokens = … ms (… tok/s)` из нашего лога (`strata-iq3_s.log`) с baseline.
   Ожидаемый порядок эффекта у апстрима: на Strix Halo «340 против 690 tok/s» при
   отсутствии таблицы (`gemm.cu:265-267`) — верхняя оценка, для gfx1100 не измерена.
3. **Fused int8 prompt-путь.** `--condition fused` при `STRATA_PF_FUSED=1`
   (значение пользователя приоритетнее правил сборки: `engine/src/program/generate.cpp:13669-13675`,
   `engine/src/prefill/prefill.cpp:353`). Строка лога-маркер из нашего журнала:
   `prompt experts on the fused int8 kernels (STRATA_PF_FUSED=1, #136)`.
4. **Expert-cache hit rate.** Сравнить `decode expert cache hit rate: 87.8%`,
   `expert tiers: … files 0 blobs 16238.4 MB read`, `file tier I/O: OS read 83579 MB
   (363 major faults)` между прогонами; рычаги — `--expert-cache auto`
   + ранжирование профиля (`terminal/tools/make_profile.py:1-12`: профиль ранжирует все
   24 576 пар, `auto` заполняет слоты по порядку; `--reorder`/`--no-base` для своего
   workload).
5. **DFlash2 / spec.** Сравнить `decode 66.9 tok/s` при `--draft dflash2` и при
   `--draft mtp`; параметр PCIe-политики `pcie_frac 0.25` читается движком из cost-файла
   (`engine/src/spec/draft_policy.cpp:292`, печать `pcie %.3f` :426-427). Для gfx1100
   статус — **untested** (не «slower»), поэтому `--spec`/`--draft-conf` крутить только
   с этой строкой в заголовке отчёта: `DFlash2 has not been tested on your graphics
   card yet` (`drafting.py:100-101,232`).
6. **После замера** — решение по пункту (в)(1c): если таблица стабильно выигрывает,
   фиксировать opt-in в env.d (не патчем `AUTO_ARCHS`).

---

## Что изменилось 0.2.28 → 0.2.29 → HEAD по движкам/моделям

> **[0.2.40]** раздел описывает сравнение 2026-12-11 (0.2.28/0.2.29/HEAD `7db50583…`,
> `ENGINE_PV` 0.1.75.0/0.1.77/0.1.78). Актуальная лестница версий (0.2.32 → 0.1.81, прежний пин
> `4f07a6b1` → 0.1.83, `0.2.40` (и прежний пин `715c2c3b…`) → **0.1.92**) и дельта cmake-опций
> 52 → 63 — в **(д.1)** и **(д.2)**. У `9999` с `69a0eec` версии в этой лестнице нет: live ≠
> фиксированная версия, см. **(д.8)**.

- **0.2.28 → 0.2.29** (по заголовку ebuild, т.к. снапшота 0.2.28 я не читал):
  `ENGINE_PV 0.1.75.0 → 0.1.77` (каталог компонента `0.1.77-linux-x86_64-hip-rx7900`);
  closure `tools` 42 → 44 имени, +`chat.py`,`highlight.py` = 46 .py
  (`strata-0.2.29.ebuild:24-27`); `requirements.txt` — только сдвиг pip-пинов (:28-30).
- **интерфейс сборки движка не менялся**: набор `option(STRATA_BUILD_*)` в
  `engine/CMakeLists.txt` в REL и HEAD **идентичен**
  (`CONVERSATION_TESTS, HY4, HY4_FLASH, INKLING, INKLING2, LING32, SPLIT, TESTS`),
  механизм shape-движков (`tools/packaging/shape_build.sh`) присутствует в **обоих**
  снапшотах, опция `STRATA_Q4S` — тоже. То есть shape-engines не «новая HEAD-фича»:
  они доступны уже в 0.2.29.
- **HEAD (0.1.78) против REL (0.1.77)**: различий в cmake-выключателях движков не
  обнаружено (grep по обоим снапшотам); отличия по моделям/данным я не сверял
  построчно (дорого), поэтому раздел (б) описан по HEAD.
- **не проверялось (честно)**: `quant_quality/v1` и `experimental-speed-projection` —
  потребители в `terminal/strata_control/*.py` grep-ом не найдены; реальная цена
  shape-сборки (время); применение `SetDefault.tuned` на gfx1100 (нужен `strata doctor`);
  поведение `strata update` с пакетным shape-движом на конкретной версии Control.

---

## (д) Статус под `sci-misc/strata-0.2.40` (live-эбилд — в (д.8), merge-падение — в (д.9)) (дополнение 2026-12-24)

Все якоря раздела перечитаны из `T40`/`PIN`/`REL32` (пути в шапке) и из рабочего дерева оверлея.
Числа, которых нет в этих файлах, в раздел не попали. Развёрнутый разбор env-переключателей,
A/B-кандидатов и стоп-листа — `docs/strata-switch.md`, раздел 10.

> **[live-ebuild]** (позиция F, тот же день): с `69a0eec` `9999` — не «live-пин `715c2c3b…`», а
> **`git-r3` по HEAD `main`**: пина нет, source-DISTFILE нет, `ENGINE_PV` перечитывается из клона.
> Все места (д.1)–(д.7), где речь про пин или `strata-9999.tar.gz`, помечены и не переписываются;
> актуальное — **(д.8)**.

### (д.1) Версии: что является источником истины

| релиз/пин | `ENGINE_PV` (из `engine/CMakeLists.txt:13 project(strata VERSION …)`) |
|---|---|
| `0.2.28` | 0.1.75.0 |
| `0.2.29` | 0.1.77 |
| `0.2.32` | 0.1.81 |
| прежний пин `4f07a6b1` (бывший live) | 0.1.83 |
| **`0.2.40`** (тот же sha был пином `9999` до `69a0eec`) | **0.1.92** — это дерево тега `v0.2.40` |
| **[live-ebuild]** `9999` = HEAD `main`, пина нет | **не фиксирована.** На замере 2026-12-24 (`git ls-remote` → `b931c306…`) это **0.1.93**: raw-`engine/CMakeLists.txt:13 project(strata VERSION 0.1.93 …)` HEAD `main` (curl, 2026-12-24). Источник истины сборки — `sed` по клону в `src_prepare` (`strata-9999.ebuild:1110`), а не запись эбилда; отдельной строчки в дереве оверлея для live нет (локального дерева `main` нет) — см. (д.8) |

- Карточка релиза v0.2.40 содержит бейдж «eng **0.1.91** / ctl 0.1.92» — расходимся сознательно:
  упаковки смотрят в `project(… VERSION …)`, а имя каталога компонента
  `0.<ENGINE_PV>-linux-x86_64-hip-rx7900` эбилд берёт из того же места
  (`strata-0.2.40.ebuild:1002`, `:1342-1346`; шапка с примечанием о расхождении — `:23`).
- Подпроект inkling не синхронен с движком: `engine/src/inkling2/CMakeLists.txt:5` = `0.1.83`
  (в 0.2.32 было `0.1.81`) — это версия бинаря `strata-inkling`, не движка.
- **Control**: отдельного top-level-каталога/`CMakeLists` в дереве нет ⇒ версия Control из дерева не
  выводится. Факт машины (чтение): `~/.local/share/strata/components/control/{0.1.75.2, 0.1.92}`,
  `active.json` → **0.1.92**. Поэтому в таблицах (а)/(б) строки «control … 0.1.78» и
  `control/0.1.75.2/data/` — история снимка 2026-12-11.
- Установлено сейчас (чтение): `sci-misc/strata-9999`, компонент
  `/usr/lib64/strata/components/engine/0.1.83-linux-x86_64-hip-rx7900/` с
  `"source": "gentoo sci-misc/strata v9999 4f07a6b1821d"` ⇒ на диске сборка прежнего пина;
  `BUILD.json` уже несёт `vision/vision_cpu/vision_gpu/vision_archs: [gfx1100]` и
  `hipblaslt_version: 100500`, `engine-component.json` schema 2 c `files[]` = 7, ридеры
  `strata-vision`/`strata-vision-hip` на месте. Эбилд при этом **[live-ebuild]** уже без пина вовсе:
  live на `git-r3` по HEAD `main` (`strata-9999.ebuild:322-324`), sha следующего merge измеряется
  самим клоном (`strata_tree_commit` `:536-543`), а не называется эбилдом; `PATCH_PV="0.2.40"` — `:279`.
  Прежний якорь пина (`:286`) после `69a0eec` не существует.

### (д.2) CMake-лицо сборки: 63 `option(STRATA_*)` и те же 26 `-D`

- Инвентарь `option(STRATA_*)` по всему дереву: **52 (0.2.32) → 63 (0.2.40)**, удалённых 0;
  11 новых — Metal/CUDA/чужие подпроекты или другой arch (`STRATA_BUILD_DSV41` `engine/CMakeLists.txt:1443`,
  `STRATA_BUILD_NEMOCHONK{,_PACK}` `:1419/:1376`, `STRATA_BUILD_GLIMMER`/`_MUSE_GLIMMER`
  `:1433/:1429`, `STRATA_CPU_OPT_ZNVER3` `:171`, `STRATA_HIP_PP890_GFX1103`
  `engine/cmake/backends/hip.cmake:52`, `STRATA_BUILD_DS4_METAL` `engine/metal/CMakeLists.txt:303`,
  `STRATA_ENABLE_METAL` `engine/src/glimmer/CMakeLists.txt:49`, `STRATA_ENABLE_MOE_PROVIDER`
  `engine/cmake/backends/cuda.cmake:355`, `STRATA_GLIMMER_AVX2` `engine/src/glimmer/CMakeLists.txt:223`).
  **В эбилд не добавлено ни одного нового `-D`** — ни одна из них не касается gfx1100/нашего USE.
- Наших `-DSTRATA_*` — **26, живы все**, раскладка: **19** в engine-пассе
  (`strata-0.2.40.ebuild:630-711`; сверка с `engine_build/CMakeCache.txt` позиции C: 0 отсутствующих
  имён, 0 расхождений значения), **6** `STRATA_VISION_*` во втором CMake-пассе
  `terminal/tools/vision` (`ebuild:812-845`; `vision/CMakeLists.txt:26-30`), **1**
  `STRATA_ISA_FLOOR` только при `USE=old-cpu` (`ebuild:737`; `vision/CMakeLists.txt:53`).
  Утверждение раздела (в)2 про «USE=shape-engines + цикл shape-сборок» не реализовано: shape-цикла
  в эбилде нет, `--shape` не передаётся.
- `STRATA_HIP_WAVE32_KERNELS`: дефолт **OFF**, якорь `engine/cmake/hip_backend.cmake:145`
  (в 0.2.32 — `:117`), формулировка та же, «NOT yet proven bitwise equal on every card» — `:144`;
  **A/B на gfx1100 по-прежнему не сделан и бит-экзактность не доказана** ⇒ в план сборки только как
  отдельный USE + поштучный замер (см. (д.2) выше и (д.7) п.6).

### (д.3) Линия `q4_lite` / Qwen4-35B-A3B: прежний вывод больше не активен

- `STRATA_QWEN4_ON_MAIN` **снят в 0.2.34**: `terminal/strata_control/qwen4_family.py:65-67` — имя
  осталось как маркер («RETIRED (0.2.34): no code reads it any more»), docstring `:242` и
  `main_route_default()` `:231` (не читает fit/RAM/класс карты). В `engine/**` 0.2.40 совпадений 0.
- `QWEN4_HIP_MAIN_CLASSES` `:224-228`, класс `gfx11` `:226` включает `gfx1100` ⇒ `.strata`-тиры на
  HIP идут на main-движок.
- Следствие для строк (б) про `q4_lite` (графа «чего нет»):
  **отказ Qwen4 из-за отсутствия shape-компонента к 0.2.40 не выводится**. Что остаётся верным:
  наш эбилд ставит один компонент `engine` и каталогов `components/shapes/…` не создаёт;
  `USE=model-q4lite` по-прежнему даёт `-DSTRATA_GEOMETRY=q4_lite` (`strata-0.2.40.ebuild:703`) —
  это выбор геометрии компиляции, а не маршрута, и он оставлен владельцем.
- Факт машины, которого раньше не было в этих документах: в сторе **есть** feed-компонент
  `~/.local/share/strata/components/shapes/q4_lite/engine/0.1.76-linux-x86_64-hip-rx7900/`
  (`id strata-q4-lite`, `shape q4_lite`, `files[]` = 592) — он скачан из фида, пакетом не поставлен.

### (д.4) Cargo/vendor: distfile релиза и HEAD `main` несут битый `Cargo.lock`

- В `T40/app/desktop/src-tauri/Cargo.lock`: `time-macros` **0.2.33** с чексуммой
  `7e689342…` — т.е. версия от 0.2.33 с чексуммой 0.2.32 (`:4264-4267`); `[[package]]` = **526**,
  `strata-desktop 0.2.40` (`:3627-3628`). **[live-ebuild]** Тот же дефект жив и на HEAD `main`: на
  live-клоне `b931c306…` `cargo vendor --locked` дал rc=101 (`…ses_d599c0fe7ffesW4iq0ifAD34FL/scratch/logs/cargo-vendor.log`),
  повтор без `--locked` вендорил **525** каталогов (`…/scratch/phases.log:140-142`) — см. (д.8).
- Замер позиции C (фазы `setup/unpack/prepare/configure`, без compile): `cargo vendor --locked` →
  **rc=101** (`cannot update the lock file … because --locked was passed`). На пине сработал
  фолбэк: ewarn + повтор без `--locked` → cargo даунгрейдит `time-macros` до 0.2.32 и вендорит
  **525** каталогов (526 пакетов минус сам workspace), порог `>100` пройден, `unpack` rc=0; после
  этого `cargo metadata --offline --locked` в дереве пина → rc=0.
- Сейчас путь **одинаков в обоих эбилдах**: попытка `--locked`, при отказе ewarn + повтор без него —
  `strata-0.2.40.ebuild:926-942` (порог «вендорилось >100 каталогов» `:943-946`); у `9999` после
  `69a0eec` якоря сдвинулись: `--locked` `:1041`, ewarn об отказе `:1045-1046`, повтор `:1047-1054`,
  порог `>100` `:1056-1059`, `einfo` `:1060` (прежние `:954-970` не существуют). Раньше (замер C)
  в релизном эбилде фолбэка не было и `unpack`
  падал — это было единственное место, где `=sci-misc/strata-0.2.40` при `USE=… desktop` не
  применялось.
- **Офлайн-путь требует строки в `SRC_URI`**: ветка «готовый архив» ищет
  `${DISTDIR}/strata-desktop-${MY_PV}-crates.tar.xz` (`strata-0.2.40.ebuild:879-884`), но внутри
  фазы `DISTDIR` — зеркало `${T}/../distdir`, пересобираемое из `SRC_URI` (замер позиции C: архив,
  положенный только во внешний `DISTDIR`, к следующему вызовом фазы исчезал и печаталось
  `no strata-desktop-0.2.40-crates.tar.xz in DISTDIR`). Без строки в `SRC_URI` фаза архив не видит.

### (д.5)closure и учитываемые счётчики

- Closure `tools` (union имён `src_install` + `chat.py`/`highlight.py`): в 0.2.29 было 46 `.py`
  (раздел (а)/(в)); по замеру позиции B **0.2.32 = 47 имён / 49 `.py`, 0.2.40 = 48 имён / 50 `.py`**
  (новое имя — `nemochonk_tokenizer`; `ARCHIVE_UNION` 44 → 45). На установленной сейчас сборке от
  прежнего пина `4f07a6b1` факт: `equery f sci-misc/strata | grep -c '^/usr/lib64/strata/tools/.*[.]py$'` = **47**.
  Ожидание «50» для 0.2.40 на merged-дереве **не проверено** (нужен merge). Пометка к этому `equery f`:
  это **Observation до `c7c5114`**, счётчик считает только `tools/*.py` и к составу `/usr/bin` отношения
  не имеет — сам состав `/usr/bin` после фикса меняется, см. (д.9).
- Дистрибутивы **[live-ebuild]**: `sci-misc/strata/Manifest` — **4 DIST-строки**
  (`0.2.28/0.2.29/0.2.32/0.2.40`), `AUX` нет (`thin-manifests = true`); прунинга эбилдов не было —
  эбилдов по-прежнему пять, просто у `9999` source-DISTFILE нет, дерево приносит `git-r3` ((д.8);
  `ebuild --force … manifest` rc=0 — позиция E). Исторична строка снимка D про «5 DIST-строк,
  включая `9999`» и независимая сверка digest'ов `strata-0.2.40.tar.gz` (60 942 747 Б) и
  `strata-9999.tar.gz` (60 975 999 Б), которую позиция C делала, когда тот архив ещё был DIST.
  Закешированный `strata-9999.tar.gz` (DISTDIR и `~/.cache/strata-distfiles/`) **осиротел**: Manifest
  его не знает, фаза не ищет. Размер осиротевшего кэша на этой машине (чтение `ls -l` 2026-12-24:
  55 605 649 Б) историческому числу позиции C не равен — расхождение зафиксировано и в счётчики не идёт.

### (д.6) Якоря этого документа, которые сдвинулись к 0.2.40 (перечитаны)

| якорь в тексте (0.2.29/HEAD) | 0.2.40 |
|---|---|
| `hipblaslt_tuning.py:34,37,253` | номера **те же**; `SWITCH` — `:29`; движковый сайт `engine/src/prefill/gemm.cu:543`, лог «hipBLASLt tuning enabled» — `gemm.cu:652` |
| `gemm.cu:289-299` / `:265-280` (opt-in и поиск таблицы) | в 0.2.40 адрес опроса переключателя — `gemm.cu:543`; строка логов — `:652` (старые адреса относятся к 0.1.77) |
| `prefill.cpp:353` (`STRATA_PF_FUSED`: CUDA by default, HIP opt-in) | `prefill.cpp:428` (тот же комментарий), код — `:437` |
| `option(STRATA_BUILD_HY4/INKLING2/LING32)` `:1042/:1113/:1035` | `:1298` / `:1369` / `:1291`; `STRATA_BUILD_HY4_FLASH` `:804` → `:1060`; `STRATA_BUILD_INKLING` `:1368`; inkling HIP-подпроект `src/inkling2/CMakeLists.txt:243` |
| `option(STRATA_Q4S … ON)` `strata_geometry.cmake:76-83`, `STRATA_GEOMETRY` `:11/12` | файл **байт-идентичен** 0.2.32→0.2.40: `STRATA_GEOMETRY` `:11`, `STRATA_Q4S` `:76` |
| `kernels.cu:3115` (bf16 WMMA-сайт) | `engine/src/prefill/kernels.cu:4309` (патчится наш `strata-0.2.40-wmma-bf16.patch`); остальные сайты — `wmma_gemm.cu:89,508`, `hip_unsloth_wmma.hpp:172,189` (`:207` — trap-заглушка, не патчится осознанно) |
| `strata-0.2.29.ebuild:1258/1296/935-936` (стейдж tuning, package_engine, bench) | у текущего эбилда: стейдж tuning/стейдж компонента и `package_engine.py --out …/components/engine` — `strata-0.2.40.ebuild` (`strata_engine_component()`, блок `:1339-1520`) |

Якоря, которые к 0.2.40 **не перечитывались** и требуют проверки перед переиспользованием:
`drafting.py`, `retired.py`, `shape_engine.py`, `engine_component.py`, `vision_reader.py`,
`feed_tool.py`, `package_terminal.py`/`package_engine.py` (кроме фактов позиции C),
`terminal/tools/*.py`, `docs/AMD_HIP.md` (кроме цитат в `docs/strata-switch.md` 5.4 и 10.6:
абзац про RDNA3 Pictures теперь `:471`).

### (д.7) Не проверено / не доказано (явно)

1. **Compile и merge**: ни одной сборки 0.2.40/9999 не было; `bf16`-патч и wave32 в бою не
   проверялись; переход `9999 → 0.2.40` требует явного unmerge (тот же набор файлов).
2. **RUNPATH-гард** упаковщика (`package_engine.py`, блоки RUNPATH) — не проверялся;
   в configure аргументы на месте (`CMAKE_BUILD_WITH_INSTALL_RPATH=ON`, `CMAKE_INSTALL_RPATH=$ORIGIN`
   — замер позиции C), но итоговый бинарь не смотрелся.
3. **SONAME-список `SYSTEM-LIBS.txt`** внутри компонента 0.2.40 — не читался; слоты ROCm
   (`libamdhip64`, `librocblas`, `libhipblaslt`) не сверялись.
4. **Счётчик `tools/*.py` в `${libdir}/tools`** (ожидание 50) — только после merge.
5. **`vision_archs`/`vision*` в `BUILD.json` 0.2.40** — не проверено (у установленного 0.1.83 есть;
   у 0.2.40 — нет данных).
6. **A/B-замеры и бит-экзактность wave32 на gfx1100** — не измерялись ни разу; все кандидаты —
   находки по коду.
7. **Поведение при другом USE-профиле** фазами не покрыто: прогнан только профиль владельца. Остальное
   покрыто матрицей `REQUIRED_USE` через `portage.dep.check_required_use` (16 кейсов, 0 расхождений):
   `model-flashnext`+`model-q4lite` → отказ, `ling32`+`hip` → отказ, `cuda`+`vision`,
   `cuda`+`hip`, `desktop` без `build-online`, `tui` без `python`, `hip` без `amdgpu_targets_*` →
   отказ; профиль владельца, `hip` без desktop, `ling32+cuda`, CPU-профиль без `vision` → валидны.
8. **Версия Control** (0.1.92 из карточки релиза) из дерева не подтверждается; «движок 0.1.91» из
   карточки расходится с `CMakeLists` (0.1.92) и не объяснён.
9. **`HSA_USERPTR_FOR_PAGED_MEM`**: в HSA-runtime ROCm 10.2 строк переменной нет
   (`/usr/lib64/libhsa-runtime64.so.1.21.0` — 0 совпадений, `HSA_ENABLE_SDMA` — 5), при этом апстрим
   продолжает её советовать (`docs/AMD_HIP.md:421,435,439`) — применимость к другим сборкам ROCm не изучалась.
10. **[live-ebuild] live-фазы проверены только до configure**: `ebuild --force … manifest` rc=0 и
    `clean`/`setup`/`unpack`/`prepare`/`configure` rc=0 на клоне HEAD `main` `b931c306…`; `src_compile`
    и `src_install` не исполнялись ⇒ стейджинг `BUILD.json`/`--build-id`/файла `COMMIT` не доказан
    исполнением, live-путь при `USE=-desktop`/без `build-online` не прогонялся, рантайм и A/B — нет.
    Логи: `.opencode/taskflow/ses_d599c0fe7ffesW4iq0ifAD34FL/scratch/phases.log`.
11. **[live-ebuild] воспроизводимость live недоказуема по построению**: пина и source-DISTFILE нет,
    поэтому `Manifest` о собранном дереве не говорит ничего; след merge — только sha из
    `BUILD.json`/`COMMIT`/`--build-id` и журнала сборки (`strata_tree_commit` `:536-543`).
12. **Повторный merge/compile после фикса списка целей не выполнен.** Merge 0.2.40 на этой карте
    падал в `src_compile` (2026-12-24) ещё до первой HIP-компиляции:
    `ninja: error: unknown target 'strata-load'` — эбилд требовал цели, которые upstream #6731 спрятал
    под `if(STRATA_BUILD_TESTS)` (разбор и якоря — (д.9)). Лечение закоммичено (`c7c5114`), но ни
    один merge/compile после него не запускался ⇒ фикс **не подтверждён сборкой**; к пункту 1 это же
    уточнение: попытка compile была, и она упала, а не «ни одной попытки не было».

### (д.8) live-эбилд: `git-r3` вместо пина (дополнение 2026-12-24, позиция F)

Источники: `sci-misc/strata/strata-9999.ebuild` (после `69a0eec`, +238/−144), `sci-misc/strata/Manifest`
(4 DIST-строки), логи live-фаз позиции E
(`.opencode/taskflow/ses_d599c0fe7ffesW4iq0ifAD34FL/scratch/`: `phases.log`, `logs/cargo-vendor{,-nolock}.log`,
`clone-main.log`) и raw-`engine/CMakeLists.txt` HEAD `main` (curl, 2026-12-24). Развёрнутая таблица с
каждым якорем — `docs/strata-switch.md`, 10.12. Якоря прежнего снимка D (`strata-9999.ebuild:286`,
`:257`, `:954-970`, `:348/:356/:375`) после правки не существуют.

1. **Механика.** `inherit … git-r3 …` (`:344`); `EGIT_REPO_URI="${REPO}.git"` (`:322`),
   `EGIT_BRANCH="main"` (`:323`), `EGIT_SUBMODULES=()` (`:324`); `src_unpack` (`:945`) зовёт
   `git-r3_src_unpack` (`:951`), затем `cargo_src_unpack` (`:952`). Явного `S=` нет: чекаут идёт
   в `${WORKDIR}/${P}` (`:369-370`).
2. **Пина нет вообще.** Нет ни `EGIT_COMMIT`, ни `EGIT_TAG`, ни переменной пина (бывший
   `STRATA_LIVE_PIN` удалён без следа), escape-hatch сознательно не сделан — правило в `:309-311`.
   Значит «пин `715c2c3b…`» из (д.1)/(д.4)/(д.5) — история.
3. **DIST: 4 строки.** `SRC_URI` содержит только `${CARGO_CRATE_URIS}` (`:366-368`) ⇒ у `9999` нет
   source-DISTFILE; осиротевший кэш `strata-9999.tar.gz` (DISTDIR, `~/.cache/strata-distfiles/`) — см. (д.5).
4. **Идентичность измеряется, а не называется.** `strata_tree_commit()` = `git -C "${S}" rev-parse HEAD`
   (`:536-543`) кормит `BUILD.json "source"` (`:1509`, `:1581`), `--build-id` (`:1620`) и Control-`COMMIT`
   (`:1290-1291`) ⇒ след дерева = sha там и в логе merge. `EGIT_VERSION` для этого непригоден: он живёт
   только внутри unpack-фазы, а фазы — отдельные процессы bash.
5. **Версия live.** `ENGINE_PV` перечитывается из клона (`src_prepare` `:1110-1113`,
   `src_install` `:1454-1458`) и равна версии HEAD `main`: на замере 2026-12-24 — **0.1.93**
   (raw `engine/CMakeLists.txt:13 project(strata VERSION 0.1.93 LANGUAGES CXX)`), против **0.1.92**
   в `0.2.40`. Имя каталога компонента `0.<ENGINE_PV>-linux-x86_64-hip-rx7900` поэтому у live
   тоже не фиксировано.
6. **HEAD ≠ `v0.2.40`.** `git ls-remote --symref` → `ref: refs/heads/main`,
   `b931c30634583e5db46bb8ef95433b13d588c249` (2026-12-24); HEAD `main` впереди тега `v0.2.40`
   (`715c2c3b1d19d4b87b1a930e20a3286d25765d11`) ⇒ формулировка «`9999` и `0.2.40` собирают одно и то же
   дерево» снята (шапка эбилда `:50-58`).
7. **Обновление.** Для live больше не нужно ни правки эбилда, ни `ebuild manifest`: достаточно
   `emerge -1 =sci-misc/strata-9999`. Релиз обновляется по-прежнему — новый эбилд + patience-проверки.
   Цена названа прямо: live не воспроизводим, битый `main` роняет emerge; пример — `Cargo.lock` с
   `time-macros 0.2.33`/чексуммой 0.2.32 жив и на HEAD, поэтому повтор вендоринга без `--locked`
   сохранён и в `9999` ((д.4)).
8. **Сеть.** `git-r3` сам добавляет `live` в `PROPERTIES`, а portage по этому свойству открывает сеть
   в `unpack` ⇒ **клону сеть нужна всегда**, а не только при `USE=build-online`; `build-online` по-прежнему
   нужен для npm-шага `src_compile` и вендоринга краитов. `RESTRICT` (`:419`) и `PROPERTIES` руками не
   правились; `mirror` для `9999` инертен (комментарий `:406-418`).
9. **Патчи.** `PATCH_PV="0.2.40"` (`:279`): прежняя пара `files/strata-0.2.40-{disable-updater,wmma-bf16}.patch`
   легла на клон HEAD `main` `b931c306…` — `patch -p1 --dry-run -F0` rc=0, без fuzz/offset (замер
   зафиксирован в `:266-270`); новых `files/strata-9999-*.patch` не создавалось. Правило на разъезд
   якорей (`PATCH_PV="${PV}"` + файл под именем `9999`) зафиксировано в `:272-276`; fuzz не ослабляется.
10. **BDEPEND.** `dev-vcs/git[curl]` назван явно (`:494`): `BDEPEND=` (`:493`) затирает простую строку
    eclass'а `>=dev-vcs/git-1.8.2.1[curl]`.

**Не проверено** для live — пункты (д.7) 1–6 и 10–11 (compile/merge-слой, RUNPATH-гард,
`SYSTEM-LIBS.txt`, счётчик `tools/*.py` = 50, `vision_archs` в `BUILD.json`, live-путь при
`USE=-desktop`/без `build-online`, рантайм и A/B). Проверено rc=0: `manifest` и
`clean`/`setup`/`unpack`/`prepare`/`configure` на live-клоне; `CMakeCache.txt`:
`CMAKE_HIP_ARCHITECTURES=gfx1100`, `STRATA_ENABLE_HIP=yes`, `STRATA_ENABLE_CUDA=no`.
Дополнение позиции G (2026-12-24): к этому списку — пункт (д.7) 12, merge/compile после `c7c5114`
не повторялся (и на `9999`, и на `0.2.40`: гейт #6731 сидит и на HEAD `main`, см. (д.9)).

### (д.9) Падение merge 0.2.40: цели compile против гейта тест-программ (#6731) (дополнение 2026-12-24, позиция G)

Краткая версия; полный разбор с якорями и статусом — `docs/strata-switch.md`, **10.13**. Правка — только
этот док: пакет, `/etc`, git-индекс не трогались, `emerge`/фазы/компиляция не запускались.

1. **Симптом.** Merge 2026-12-24 при профиле владельца (`test` в `USE` нет, gfx1100, ROCm 10.2) упал в
   `src_compile` **до первой компиляции HIP-исходника**:
   `ninja: error: unknown target 'strata-load', did you mean 'strata-plan'?` —
   `/var/tmp/portage/sci-misc/strata-0.2.40/temp/build.log:1385` (команда с полным списком целей — `:1383`,
   строка отказа portage «failed (compile phase)» — `:1387`).
2. **Причина — список целей эбилда.** Upstream #6731: `strata-load`/`strata-concurrent`/`strata-overlap`
   объявлены под `if(STRATA_BUILD_TESTS)` — в дереве `0.2.40` гейт `engine/cmake/strata_gpu_engine.cmake:31`,
   сами `add_executable` `:32`, `:35`, `:39`; `strata-device` вне гейта (`:23`), поэтому он в списке и
   выжил. Наш эбилд при `USE=-test` даёт `-DSTRATA_BUILD_TESTS=no` (`build.log:94`, эхо `:125`) ⇒ таких
   целей в build-графе нет. В теге `v0.2.32` те три были **без гейта** (`:28`, `:31`, `:35`) — поэтому
   эбилд `0.2.32` их собирал; на HEAD `main` гейт тот же (`:31`, `:32`, `:35`, `:39`) ⇒ `9999` упал бы
   идентично.
3. **Доказательство без компиляции.** В `build.ninja` корректно сконфигурированного дерева
   (`STRATA_BUILD_TESTS:BOOL=no`) объявлены `strata`, `strata-dequant`, `strata-device`, `strata-gguf`,
   `strata-plan` (+ `strata-inkling`, `strata-q36`, `strata-q36ref`, `strata-topo`) и ни одной из тройки;
   приём — `grep -oE '^build (strata[-a-z0-9]*):' build.ninja`. Честная граница: `${PF}` закрыт от
   стороннего читателя (нужен `chmod o+x`), поэтому `build.ninja` позицией G не перечитывался — этот
   список целей зафиксирован ранее, в сообщении `c7c5114`. `ninja -C <dir> -n <цель>` вне env фазы
   молча делает «Re-running CMake…» и портит кэш — диагностика чтением `build.ninja` безопаснее.
4. **Лечение — `c7c5114`** (только два эбилда): `strata-0.2.40.ebuild:1064` — `targets+=( strata strata-device )`
   в hip-ветке `USE=-test` (обоснование `:1045-1063`), `dobin` тройки обёрнут в `if use test; then`
   (`:1093`, `:1098-1100`); `strata-9999.ebuild:1167` и `:1196`/`:1201-1203`. При `USE=test` тройка
   собирается и ставится по-прежнему (`strata-0.2.40.ebuild:1034`).
5. **Следствие для списка «что ставится».** Пакет без `USE=test` **не** ставит `/usr/bin/strata-load`,
   `/usr/bin/strata-concurrent`, `/usr/bin/strata-overlap`. Наблюдение **до** фикса (2026-12-24, сборка
   прежнего пина): `equery f sci-misc/strata | grep '^/usr/bin/strata'` перечисляет `strata`,
   `strata-concurrent`, `strata-dequant`, `strata-desktop`, `strata-device`, `strata-gguf`, `strata-load`,
   `strata-overlap`, `strata-plan`. Состав `/usr/bin` в этом документе раньше не описывался — теперь
   ожидание после merge формулируется явно: **без** этой тройки (при `USE=test` — с ней).
6. **Статус.** Фикс закоммичен, причина и лечение известны; повторный merge/compile на этой карте на
   момент написания (д.9) **не выполнялся** — см. (д.7) п.12.

### (е) Статус под `sci-misc/strata-0.2.44` (дополнение 2026-12-27, волна STRATA-UPDATE-3)

Краткая версия для готовности движков; полный разбор якорей и фаз — `docs/strata-switch.md`,
**раздел 11**. Правки: файлы пакета (`strata-0.2.44.ebuild`, два `files/strata-0.2.44-*.patch`,
`strata-9999.ebuild`) + доки; `/etc` не трогался; **full-emerge/compile не запускался** — только
фазы (11.5 switch.md), этого по рецепту достаточно для commit; подтверждение сборки — за владельцем.

1. **Версии.** `v0.2.44` = аннотированный объект `4e98756a…` (опубликован 2026-12-25),
   `v0.2.44^{}` = `464a7bde…` и **одновременно tip `main`** на 2026-12-27: релизное и live-дерево
   снова одно и то же (снимки (д)... про «live новее релиза» — только история 0.2.40-эры).
   `ENGINE_PV` = **0.1.96** (`engine/CMakeLists.txt:13`), каталог компонента
   `0.1.96-linux-x86_64-hip-rx7900`; бейдж тела релиза («engine 0.1.96») с CMake-версией СОГЛАСЕН
   — дрейфа бейджа, зафиксированного в (д.1) для 0.2.40, нет. Control-ассеты `strata-control-0.1.96-*`.
2. **Инвентари не сдвинулись.** `option(STRATA_*)`: 53 уникальных имени под engine/ — список
   идентичен 0.2.40 (diff пуст); все 26 наших `-D` живы, новых нет; `IUSE`/`REQUIRED_USE`/`RDEPEND`
   те же (все 5 `terminal/requirements*.txt` byte-identical). `engine/CMakeLists.txt` = 2 хунка к
   0.2.40 (версия `:13` + тест-цели `:252-263`): якоря ниже `:251` прежние, выше +12
   (SPLIT `:1295`, LING32 `:1303`, HY4 `:1310`, INKLING `:1380-1381`, HY4_FLASH `:1071-1075`;
   probe-цели `:327`/`:330`/`:1045`) — пункты 4/11 TL;DR и (д.6) держим как **[0.2.40]** снимки.
3. **Гейт #6731 (цели compile) переносится без изменений.** Гейт в
   `engine/cmake/strata_gpu_engine.cmake` byte-identical (область `:31-44` в 0.2.44 против `:31-40`
   в 0.2.40), фикс `c7c5114` из (д.9)/10.13 уже вшит в 0.2.44-эбилд (hip-ветка `USE=-test`:
   `targets+=( strata strata-device )`, `dobin` тройки под `if use test`). Ожидание состава
   `/usr/bin` после merge — то же, что сформулировано в (д.9) п.5.
4. **Патчи.** Все 5 патчаемых файлов byte-identical 0.2.40 → 0.2.44 ⇒ тела ханков не менялись:
   новые копии `files/strata-0.2.44-{disable-updater,wmma-bf16}.patch`, `patch -p1 --dry-run -F0`
   rc=0 без fuzz/offset (повторно подтверждено фазой `prepare`: оба «Applying» — ok). grep-guard
   wmma стреляет (`wmma_gemm.cu:508`), апстрим bf16-typedef НЕ починил; все 7 HIP bf16-сайтов живы,
   новых нет. `PATCH_PV="0.2.44"` у 9999.
5. **Closure/счёт tools — поправка.** `package_terminal.py` byte-identical, closure тот же
   (INSTALLER_TOOLS 12, PAYLOAD 10, TOOLS_SUBSET 3), но прямой счёт установленного merge 0.2.40 на
   этой машине: **48 `.py`** в `/usr/lib64/strata/tools` = 46 уникальных имён (две пары дублей
   печатаемого списка: `gguf_reader`, `strata_tokenizer` в двух формах имён) + `chat.py` +
   `highlight.py`. Прежнее «48 unique / 50 .py» (шапка 0.2.40, реестр) считало дубли строк —
   исправлено в 0.2.44-шапке, `pkg_postinst` и реестре (строка «tools-closure»).
6. **Cargo.lock.** Те же 526 пакетов, tauri 2.12.4; отличается от 0.2.40 одной строкой (версия
   shell-записи `:3628`). Битый `time-macros` (`:4263-4267`, 0.2.33 не существует в индексе)
   приехал ВНУТРЬ ТЕГА ⇒ retry `src_unpack` без `--locked` обязателен и подтверждён фазой `unpack`
   (отказ rc=101 → retry → 525 каталогов, rc=0) — развивает (д.4).
7. **RUNPATH-контракт теперь держит и апстрим.** С волны 0.2.41: `-fno-rtlib-add-rpath` для
   Clang/HIP-линков (`strata_gpu_engine.cmake:625-631`, `terminal/tools/vision/CMakeLists.txt:91-96`)
   гасит -rpath-вставки link-драйвера ROCm 10 — тот самый $ORIGIN-only, который проверяет
   `package_engine.py` (байт-identical, отказы `:263`/`:345`). Наши два RPATH `-D` остаются.
8. **Не проверено / не доказано (явно):** full build и merge 0.2.44 на gfx1100 не выполнялись
   (фикс `c7c5114` по-прежнему сборкой не подтверждён — повторяет (д.7)); vision-пас
   конфигурируется в `src_compile` (`strata_vision_build cpu/hip`) и в фазовый набор входа не
   входил; RDNA3-карта у апстрима по-прежнему не упомянута в прогоне GPU-ридера
   (`docs/AMD_HIP.md:471-472` в 0.2.44, текст тот же, что был `:437-438` в 0.2.40).
