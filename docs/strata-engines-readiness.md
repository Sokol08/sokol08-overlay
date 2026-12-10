# Strata: готовность Gentoo-упаковки к оптимизации под все движки и модели

Read-only дизайн-нота. Дата: 2026-12-11. Изменение файлов: **нула** (репозиторий
оверлея и git не трогались; ничего не компилировалось, `emerge/ebuild/cargo/npm` не
запускались).

Снапшоты, по которым сделаны все утверждения (якоря `файл:строка` — относительные пути
от корня снапшота):

- `HEAD` = `/tmp/opencode/qwen4/Strata-7db50583baa0cb355bcb156cd51651260c771546/`
  (pin `9999`, ENGINE_PV 0.1.78)
- `REL` = `/tmp/opencode/qwen4/Strata-0.2.29/` (тег v0.2.29 = `c9eea967…`, ENGINE_PV 0.1.77)
- фид: `/tmp/opencode/feed.json`
- оверлей (только чтение): `/home/sokol08/IdeaProjects/sokol08-overlay/sci-misc/strata/strata-0.2.29.ebuild`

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
| `control` | python-терминал/менеджер (`strata`), 0.1.78 | **да** (это и есть `${libdir}` python-часть ebuild) | уже делает; компонент-каталог `control/<ver>` | — |
| `drafters` (2 пакета) | упакованные веса драфтера DFlash2 (`…q4_0-bf16sel.pack` — sycl; `…q4_0-selq4.pack` — cuda/hip/metal) | **нет** (не cmake): это данные из HF-пина `incoai/Qwen3.8-Flash-Next-DFlash2@a22a1744e8…` (`HEAD/terminal/strata_control/drafting.py:238-241 REPO/REVISION/LICENSE`), pack делает `terminal/tools/dflash2_pack.py --q4_0` (:236附近 docstring) | данные не в tarball → остаётся фид/ручная загрузка в `~/Документы/Strata/dflash2/` (у пользователя уже лежит) | скачивание ~0.5 ГиБ (pack 522 458 112 Б, `drafting.py:236-240`), не сборка |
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
| **Qwen3.8-Flash-Next (qwen4exp_*)**, GGUF IQ3_S/UD | движок `flash_next` (дефолт) — текущая конфигурация верна; геометрия `q4_lite` нужна только для `.strata`/Q4S-паков | движок + геометрия по умолчанию; `data/qwen4-sources.json`, `data/gguf_fingerprints.json` | shape-пакет `q4_lite` (если переходим на `.strata`/Q4S) |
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
