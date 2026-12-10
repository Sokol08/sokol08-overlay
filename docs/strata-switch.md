# Strata: переход с ::pf4public на наш `sci-misc/strata` и включение vision

Runbook для одной машины: **RX 7900 XTX (gfx1100, 24 ГБ), ROCm 10.2 под `/usr`, профиль znver4**.
Цель — чтобы картинки («Read pictures») перестали быть выключенными, а движок собирался из
нашего оверлея (`github.com/Sokol08/sokol08-overlay`) вместо `::pf4public`.

> **ВАЖНО: кто что выполняет.** Агент (подзадача документации/сверок) **не запускал и не запускает**
> `emerge` (в том числе `-p`/`--pretend`), `emaint`, `ebuild`, любые компиляции и git write-операции
> (`add`/`commit`/`push`). Все команды ниже выполняет **владелец машины** сам, после ревью.
> Единственные изменения в файлах, сделанные агентом в этом наборе правок: создан этот файл и
> **удалён каталог `sci-ml/strata`** (`rm -rf`, без git-операций) — строки `D sci-ml/strata/...`
> в `git status` коммитит владелец. Файлы `/etc/portage/**` агентом **не изменялись**: блоки из
> раздела 3 предназначены для ручной вставки.

Замеры состояния системы, цитируемые ниже, получены **только чтением** 2026-12-06.

Содержание: 1. диагноз · 2. доставка ebuild в portage · 3. `/etc/portage` · 4. конкуренция с
`::pf4public` · 5. проверка vision · 6. замер скорости до/после · 7. откат · 8. известные
непроверенные вещи · 9. источники.

---

## 1. Почему vision сейчас не работает

Состояние сегодня (только чтение):

| Проверка | Факт |
|---|---|
| `equery which sci-misc/strata` | `/var/db/repos/pf4public/sci-misc/strata/strata-9999.ebuild` — виден (и установлен) атом из `::pf4public` |
| `equery list -p sci-misc/strata`, `portageq best_visible / sci-misc/strata` | `sci-misc/strata-9999` |
| `USE` в `/etc/portage/package.use/90-llm:14` | `sci-misc/strata hip tui desktop build-online` — **флага `vision` нет, и в ebuild `::pf4public` такого флага нет** |
| `/usr/lib64/strata/components/engine/0.1.75.0-linux-x86_64-hip/BUILD.json` | **33 байта**: `{"hipblaslt_version": 100500}` |
| `…/engine-component.json` того же каталога | 1031 байт, `schema_version 2`, `files[]` = **5** записей |
| `find /usr/lib64/strata /usr/lib/strata-desktop -name 'strata-vision*'` | **пусто** — читателей картинок нет вообще |

Как это читает рантайм (установленный python, file:line):

- `strata_control/vision_reader.py:88` `find()` ищет файлы читателей **непосредственно в папке
  движка** (`CPU_READER = "strata-vision"`, `GPU_READER = "strata-vision-hip"`, `:28-31`);
  `PATH` и подкаталоги не используются.
- `vision_reader.py:119` `choose(folder, asked, …, gpu_arch=…, archs=…)` берёт `archs` из
  **`BUILD.json → vision_archs`**, при их отсутствии — из `engine-component.json → archs`
  (док-стринг `:122-123`). Если файла/арха нет — читателя нет: `:152`
  `"the GPU picture reader has no code for your card"` и `:132/:139/:147`
  `"this engine has no picture reader: pictures off"`.
- У установленного компонента в `BUILD.json` ключей `vision*` нет вообще → `choose()` даёт `none` →
  **«pictures off»**. Это и есть причина.

Эталон, показывающий, как должно выглядеть:
`~/.local/share/strata/components/engine/0.1.73-linux-x86_64-hip-rx7900/` (1,1 ГБ, подписан, активен):

```
BUILD.json                337 Б   vision: "gpu", vision_cpu: "strata-vision",
                                  vision_gpu: "strata-vision-hip",
                                  vision_archs: [gfx1100, gfx1101, gfx1102],
                                  archs: […], variant: "rx7900", portable: true,
                                  hipblaslt_version: 100200
engine-component.json  130 873 Б (files[] = 594 записи)
strata-vision            548 848 Б  (CPU-ридер)
strata-vision-hip      1 174 504 Б  (GPU-ридер)
```

Наш `sci-misc/strata-0.2.28` строит **оба** ридера и кладёт их в компонент
(`strata-0.2.28.ebuild:614` `strata_vision_build()`, `:1146-1148` — `cp … strata-vision`,
`cp … strata-vision-hip`), а `BUILD.json` помечает ключами `vision / vision_cpu / vision_gpu /
vision_archs` (`:1151-1158`). Сам диагноз описан в шапке ebuild (`:66-81`).

---

## 2. Как ebuild попадает в portage (почему копия `IdeaProjects` «не видна»)

Portage **не читает** рабочую копию `/home/sokol08/IdeaProjects/sokol08-overlay`. Читается клон,
описанный в `/etc/portage/repos.conf/eselect-repo.conf:127-130`:

```
[sokol08-overlay]
location = /var/db/repos/sokol08-overlay
sync-type = git
sync-uri  = https://github.com/Sokol08/sokol08-overlay
```
(`preferred =` нигде не настроен — `grep -rn preferred /etc/portage/repos.conf/` пуст.)

Факт на сегодня: `ls /var/db/repos/sokol08-overlay/sci-misc/strata/` → **«Нет такого файла или
каталога»**, при этом в клоне **ещё есть** `sci-ml/strata` (старый 0.2.15). То есть клон отстаёт от
рабочей копии ровно на наши правки.

**Штатный путь (рекомендуется).**

```sh
# 1. коммит и пуш — делает ВЛАДЕЛЕЦ после ревью (агент git-операций не выполнял)
cd /home/sokol08/IdeaProjects/sokol08-overlay
git status --porcelain          # ожидаются: D sci-ml/strata/…, ?? docs/, ?? sci-misc/
git add -A && git commit -m "strata: sci-misc/strata 0.2.28+9999 (+vision); drop sci-ml/strata"
git push

# 2. синхронизация клона
emaint sync --repo sokol08-overlay        # или: ego sync
```

**Черновой путь (без пуша), только чтобы посмотреть:**

```sh
mkdir -p /var/db/repos/sokol08-overlay/sci-misc/strata
cp -a /home/sokol08/IdeaProjects/sokol08-overlay/sci-misc/strata/. \
      /var/db/repos/sokol08-overlay/sci-misc/strata/
```
> ⚠️ Следующая синхронизация (`emaint sync`/`ego sync` — это git-клон) **затрёт** скопированное,
> потому что эти файлы не закоммичены. Не оставляйте так надолго и ничего там не редактируйте.

**Проверка без сборки и без `emerge`:**

```sh
equery which sci-misc/strata               # чей ebuild выигрывает (путь к репо)
equery list -p sci-misc/strata             # какие версии вообще видны
portageq best_visible / sci-misc/strata    # что будет установлено по атому
portageq match / sci-misc/strata           # что уже стоит
ls -la /var/db/repos/sokol08-overlay/sci-misc/strata/   # 0.2.28/9999 + Manifest в клоне
```
После синхронизации ожидаем в `equery list -p` строки `sci-misc/strata-0.2.28` и
`sci-misc/strata-9999` из `sokol08-overlay`, а `equery which` должен показать наш путь
(см. раздел 4 про «9999 против 9999»).

---

## 3. Готовые блоки `/etc/portage` (вставляет владелец; агент их не трогал)

Текущее содержимое по `strata` (проверено чтением):

```
/etc/portage/package.use/90-llm:14            sci-misc/strata hip tui desktop build-online
/etc/portage/package.use/90-llm:16            sci-ml/strata tui -vision
/etc/portage/package.accept_keywords/ml:4     sci-misc/strata **
/etc/portage/package.env/00_all:17            sci-misc/strata nolto.conf
```

### 3.1 `package.use/90-llm`

Фактический `IUSE` нашего ebuild (`strata-0.2.28.ebuild:188`):

```
build-online cuda desktop hip old-cpu +python test tui +vision
```

`+python` и `+vision` **включены по умолчанию**, поэтому текущей строки формально достаточно;
явное `vision` — страховка от случайного `-vision` в другом файле:

```
# :14 — было
sci-misc/strata hip tui desktop build-online
# :14 — стало (vision и так по умолчанию: +vision, ebuild:188)
sci-misc/strata hip tui desktop build-online vision
```
Флаги `desktop` и `build-online` нужны вместе (`REQUIRED_USE: desktop? ( build-online )`,
`e:196-202`), а `vision? ( hip )` — значит `hip` обязателен, если нужен vision.

**Удалить строку 16** `sci-ml/strata tui -vision`: пакет удалён из оверлея. Как об этом сообщит
portage и чем это опасно:
- фактическое состояние сегодня (проверено): `portageq match / sci-ml/strata` → **пусто**
  (пакет не установлен), `grep -c sci-ml/strata /var/lib/portage/world` → **0**. Значит строка 16
  сейчас **инертна**: `package.use`-строка по несуществующему атому portage мол игнорирует, никакой
  ошибки она не вызывает. Удалять её надо не из-за текущей поломки, а потому что она ссылается на
  несуществующий пакет и обещает `-vision`, которого в 0.2.28 уже не нужно (тут `+vision` по default);
- реальная опасность возникает, как только атом всплывёт в запросе: `emerge -av sci-ml/strata`
  (или `-C`, или возврат в `@world` из старой резервной копии) → **«There are no ebuilds to satisfy
  "sci-ml/strata"»**, и весь emerge прерывается;
- если бы `sci-ml/strata` оказался в `/var/lib/portage/world`, после удаления ebuild он стал бы
  «висяком»: `emerge --depclean` его не тронет (он в world), а обновление спотыкается.
  `pkg_pretend` нашего ebuild заранее это подсказывает (`:1350-1355`):
  `emerge -C sci-ml/strata  # and drop the 'sci-ml/strata tui -vision' line in package.use/90-llm`.

### 3.2 `package.accept_keywords/ml`

Наш ebuild имеет `KEYWORDS="~amd64"` (`:169`), поэтому для релиза достаточно точной записи:

```
=sci-misc/strata-0.2.28 ~amd64
```
Live-версия `9999` требует `**` (или `=sci-misc/strata-9999 **`). Текущая широкая
`sci-misc/strata **` работает и для `0.2.28`, и для `9999`, но она же открывает и live-версию из
`::pf4public`; сужение означает, что `9999` ставится только по явному атому.

### 3.3 `package.env/00_all`

Оставить как есть (работает и для `0.2.28`, и для `9999`):

```
sci-misc/strata nolto.conf
```
Зачем: в профиле машины стоят `-flto` и `-Werror`-ные флаги, а HIP-TU (устройствоный код) на них
падает; `/etc/portage/env/nolto.conf` выставляет
`COMMON_FLAGS="-march=znver4 -O3 -pipe -fno-lto"` и `USE="$USE -lto"`. Дополнительно **сам ebuild**
фильтрует `-Werror*` и `-flto*` при компиляции HIP-фрагментов (`:395-412`), так что после перехода
`nolto.conf` остаётся полезной страховкой для C++-части, а не единственным щитом.

---

## 4. Конкуренция с `::pf4public` (оба репозитория дают `sci-misc/strata`)

Что **не** работает: маски «по репозиторию» в `package.mask` — маска по атому не различает
репозитории, «замаскировать всё из `::pf4public`» нельзя. В `profiles/package.mask` нашего оверлея
strata-записей нет вообще (только `=games-emulation/hookshot-9999`), в `profiles/package.use.mask`
— тоже.

Что решает:

1. **PV побеждает сам**: `0.2.28` новее любых `0.2.x` из `::pf4public`, так что для релизной ветки
   ничего делать не нужно.
2. **9999-vs-9999 — неопределённость**: у нас теперь тоже есть `strata-9999.ebuild` (85 060 Б).
   При равном PV выбор делает порядок репозиториев (`/etc/portage/repos.conf` + `preferred`),
   а не «какой пакет правильнее».
3. `preferred = true` в секции `[sokol08-overlay]` — наш оверлей побеждает при равных версиях.
   > ⚠️ **Побочный эффект:** это меняет выбор **по всему оверлею** — все наши атомы станут
   > главнее одноимённых из `::pf4public`, `parona-overlay` и т.д. Если нужна только Strata —
   > не использовать.
4. **Точный атом с репозиторием** (рекомендуемый механизм):
   `=sci-misc/strata-0.2.28::sokol08-overlay` или `=sci-misc/strata-9999::sokol08-overlay`.
5. **Пакетная маска** `>=sci-misc/strata-9999` (в `package.mask` или в `profiles/package.mask`) —
   минус: блокирует **обе** live-версии, включая нашу.

### 4.1 Рекомендуемый порядок (выполняет владелец)

```sh
# a) убедиться, что наш репозиторий виден и что выбирается он
equery which sci-misc/strata        # после sync должен показать /var/db/repos/sokol08-overlay/…
# b) удалить старую pf4public-сборку — ОБЯЗАТЕЛЬНО до merge
emerge -C sci-misc/strata
# c) поставить нашу; точный атом снимает вопрос «чья 9999»
emerge -av '=sci-misc/strata-0.2.28::sokol08-overlay'
#    (или '=sci-misc/strata-9999::sokol08-overlay', если нужна live-ветка)
```

Почему именно unmerge перед merge: наш пакет **владеет теми же файлами**, что и pf4public-сборка.
Фактический замер на машине: `qlist sci-misc/strata | wc -l` = **1409** записей
(`/usr/bin/strata` — 2, `/usr/lib64/strata/**` — 631, `/usr/lib/strata-desktop/**` — 773).
`pkg_pretend` ebuild говорит «its installed 9999 owns 1501» (`:1342-1345`) — расхождение цифры
отмечено в разделе 8; суть та же: **merge без unmerge даёт коллизии файлов**
(«existing file … will not be overwritten»).

### 4.2 Три предупреждения к этому шагу

- **`FEATURES="preserve-libs"`** (он у нас включён: `/etc/portage/make.conf:45`, там же `buildpkg`):
  при `emerge -C` старые `.so` могут законсервироваться и потом подменяться/мешать. Проверить:
  `emerge -av @preserved-rebuild` (или `revdep-rebuild`).
- **`--depclean` только после merge**: `emerge --depclean` **до** установки нового пакета снесёт
  python-замыкание terminal-компонентов и зависимости desktop-оболочки. Штатно:
  `emerge -av …`, затем `emerge --depclean -a`.
- **Висячий симлинк в сторе**: `~/.local/share/strata/components/engine/0.1.75.0-linux-x86_64-hip`
  указывает на `/usr/lib64/strata/components/engine/0.1.75.0-linux-x86_64-hip` (проверено: сейчас
  **живой**). После `emerge -C` цель исчезнет → ссылка повиснет и **заблокирует** нашу ссылку с тем
  же именем (ситуацию разбирает наш лаунчер: `files/strata-launcher.in:86-98`, сообщение на `:91`).
  Что делать:
  ```sh
  find ~/.local/share/strata/components/engine -maxdepth 1 -xtype l -delete   # ebuild:1347
  # либо ничего: обычный запуск strata сам перелинкует (launcher.in:91-93)
  ```
  Имя каталога движка у нас **то же** (`0.1.75.0-linux-x86_64-hip`; версия берётся из
  `engine/CMakeLists.txt`, `ebuild:778-781`), поэтому после merge ссылка снова укажет на
  существующую папку — теперь на нашу.

### 4.3 Чего НЕ удалять

- `~/.local/share/strata/components/engine/0.1.73-linux-x86_64-hip-rx7900/` — **1,1 ГБ, подписан,
  активен**: единственный ридер картинок, который сегодня гарантированно работает (там же
  `hipblaslt_version 100200` и `tuning/gfx1100-hipblaslt-100200.txt`). Не удалять, не править его
  `BUILD.json`, не перемещать.
- `~/.local/share/strata/components/control/0.1.74.4/` (+ `active.json`) — Control-компонент.
- data-каталог `~/Документы/Strata` (модели, `Models/`, `packs/`, `dflash2/`, `run-*.sh`,
  `strata-*.json`) и `~/.local/share/strata/{install,logs}` — ран-конфиги и журнал.

---

## 5. Как проверить, что vision заработал

Команды — от **своего пользователя** (не root: лаунчер отказывается запускаться из-под root,
`strata-launcher.in:32-36`, исключение `STRATA_ALLOW_ROOT=1`).

### 5.1 Что лежит в компоненте

```sh
E=$(ls -d /usr/lib64/strata/components/engine/*/ | tail -n1); echo "$E"
cat "$E/BUILD.json"
ls -la "$E"
```
Ожидание после merge (`ebuild:1453-1463`, `:1151-1158`):

```json
{ "version": "0.1.75.0", "variant": …, "archs": ["gfx1100", …],
  "vision": "cpu|gpu", "vision_cpu": "strata-vision", "vision_gpu": "strata-vision-hip",
  "vision_archs": ["gfx1100", "gfx1101", "gfx1102"], "hipblaslt_version": 100500 }
```
и в `ls -la "$E"` — файлы `strata-vision` и `strata-vision-hip`.
Сегодня там (pf4public) — `BUILD.json` 33 Б без ключей `vision*` и **ни одного** `strata-vision*`.

Ридеры `--help` **не понимают** (`unknown argument --help`, exit 2) — подсказка старого
`pkg_postinst` была неверна. Живой ридер проверяется usage-строкой и резолвом SONAME:
```sh
"$E"strata-vision 2>&1 | grep -q mmproj && echo "CPU reader alive"
"$E"strata-vision-hip 2>&1 | grep -q mmproj && echo "GPU reader alive"
ldd "$E"strata-vision-hip | grep "not found"      # пусто: ROCm 10.2 берётся из системы
```
Читать картинки он начнёт только когда рядом с GGUF лежит mmproj/picture-файл: для Qwen3.8
он уже скачан (`~/Документы/Strata/Models/mmproj-Qwen3.8-Flash-Next-BF16.gguf`), у IQ3_S — пока нет.

### 5.1.1 Python-пакет `tools/` — без него `strata launch` падает

`strata_control/gguf_preflight.py:15` зовёт `from tools.gguf_reader import ...`; пакет `tools`
ставит ebuild (closure из `tools/packaging/package_terminal.py`, 44 файла). Реальный merge
2026-12-06 споткнулся именно об это: `doins` продолжает использовать последний `insinto`,
а перед блоком стоял `insinto "/${libdir}/docs"` → все 44 файла уехали в
`/usr/lib64/strata/docs/tools/`, а `/usr/lib64/strata/tools/` остался пустым → `strata launch`
падал с `ModuleNotFoundError: No module named 'tools.gguf_reader'` (`strata components` жив:
он `tools` не трогает). Фикс — `insinto "/${libdir}"` перед блоком. Проверка после merge:
```sh
equery f sci-misc/strata | grep -c '^/usr/lib64/strata/tools/.*[.]py$'   # 0.2.28 — 44, 0.2.29 — 46
PYTHONPATH=/usr/lib64/strata python3 -c 'import tools.gguf_reader, tools.strata_tokenizer' && echo 'tools OK'
STRATA_VISION_STATUS=1 strata launch          # без traceback: engine + readers + BUILD.json
```

### 5.1.2 Движки и модели: что даёт пакет и чего не хватает для тюнинга

Раздел написан по дереву `v0.2.29` и фиду `sequence 154` (чтение, 2026-12-10; ничего не
собиралось и не ставилось).

**Что ставит наш ebuild** — один класс компонентов, `engine`:
движок `0.<ENGINE_PV>-linux-x86_64-hip-rx7900` (`ENGINE_PV` — версия CMake-проекта
`engine/CMakeLists.txt`, не `${PV}`: 0.1.75.0 в 0.2.28, **0.1.77 в 0.2.29**, 0.1.78 на
HEAD `7db50583…`), плюс `data/` с тюнинговыми таблицами релиза, плюс python-пакет `tools`
(см. 5.1.1). SONAME ROCm (`libamdhip64`, `librocblas`, `libhipblaslt`) не бандлятся —
`SYSTEM-LIBS.txt` в компоненте говорит «бери из системы».

**Что рантайм добирает из фида** (наш пакет этого не ставит и не собирает):

| класс фида | у `sequence 154` | как относится к нам |
|---|---|---|
| `control` | 2 пакета (linux, windows), версия 0.1.78 | ставится терминалом из фида, не ebuild-ом |
| `shape_engines` | 54 пакета, отдельный `build_id 4da72cca05cc` | hip-семейство накрывает gfx1100-1103 + gfx1150; это НЕ наш компонент |
| `dsv41` | 5 пакетов | замороженное DeepSeek-семейство (`feed_tool.py --carry-dsv41`) |
| `drafters` | 2 пака | DFlash2 `q4_0-bf16sel` (только sycl) и `q4_0-selq4` (hip-бэкенд); данные, не движки |
| `engine` | 14 пакетов | cuda 12.9/13.0, hip+rocm для gfx1151 / gfx1030-32 / gfx1100-1102 / gfx1200-01, sycl, metal — наш ebuild собирает этот класс сам, одной сборкой под gfx1100 |

**Чего в нашей поставке не хватает для тюнинга под qwen4** (проверено чтением, без сборки):

- `data/dflash2-tuned/` у нас содержит **только `LICENSE` и `NOTICE.md`** — самих тюнинговых
  таблиц DFlash2 в пакете нет (`ls /usr/lib64/strata/data/dflash2-tuned`, 2 файла). Тюнинг
  DFlash2 приходит только из фида, поэтому «улучшить draft под qwen4» вне фида невозможно.
- Границу «тюнинговый инструмент установлен / не установлен» задаёт сам `package_terminal.py`,
  а не наш список. Из `terminal/tools/{calibrate,quantscope,make_profile,strata_bench,iq_pack,
  mtp_pack,dflash2_pack}.py` в closure `tools` 0.2.29 есть все, **кроме `make_profile`**
  (посчитано чтением `INSTALLER_TOOLS`/`INSTALLER_SCRIPTS`/`setup_tool_imports`/`local_imports`/
  `TOOLS_SUBSET`). ⚠️ Это поправка к более раннему выводу «тюнинг-скрипты не входят в closure».
- Картинки (vision) на RDNA3 апстрим по-прежнему не считает рабочими: `docs/AMD_HIP.md` —
  ридер держит ~1.4 ГиБ VRAM и «has not run on an RDNA3 card (gfx1100-gfx1102)», а строка
  `Pictures` таблицы оставляет CPU-ридер при <24 ГиБ VRAM и при неудачном старте GPU-ридера.
  Под `USE=vision` компонент собирается, но в приложении Compact/Balanced/Ultra на AMD выключены.

**Проверка, что ридеры на месте** — это НЕ `--help` (ридеры отвечают
`unknown argument --help`, exit 2; см. 5.1):

```sh
V=$(equery f sci-misc/strata | grep '/strata-vision' | head -1)
"$V" 2>&1 | grep -q mmproj && echo 'vision reader жив'   # подпись аргументов, не подсказка
ldd "$V" | grep -c 'not found'                           # должно быть 0: ROCm из системы
equery f sci-misc/strata | grep -c '^/usr/lib64/strata/tools/.*[.]py$'   # 0.2.29 — 46
```

### 5.2 Манифест компонента (`engine-component.json`, `schema_version 2`)

Control перепроверяет хеши файлов при каждом старте (`ebuild:1432-1433`), поэтому новые ридеры
должны быть **вписаны в `files[]`**:

```sh
python3 -c 'import json,sys;p=sys.argv[1];d=json.load(open(p));\
print("schema:",d["schema_version"],"files:",len(d["files"]));\
print("keys[0]:",sorted(d["files"][0])[:8]);\
print("vision:",[f for f in d["files"] if "vision" in json.dumps(f)][:6])' "$E/engine-component.json"
```
Сравнение («до»): pf4public-компонент — `files: 5`, vision-записей нет; golden 0.1.73 — `files: 594`.

### 5.3 Диагност лаунчера и логи

```sh
STRATA_VISION_STATUS=1 strata launch   # ничего не запускает: печатает по каждому.packaged-движку,
                                       # какие ридеры и архитектуры в нём (launcher.in:104-117),
                                       # попутно чинит висячую ссылку в сторе (:86-98)
strata components ; strata doctor      # штатная проверка компонента (ebuild:1438)
L=$(ls -t ~/.local/share/strata/logs/desktop-*.log | head -1); echo "$L"
grep -inE 'vision_reader|vision|picture|mtmd|no room|ctx retry|reader' "$L" | tail -30
```
Что искать:
- `vision_reader=gpu|cpu|off` — строка INFO движка о выбранном читателе (`serve/inkling_kind.py:475`);
- `this engine has no picture reader: pictures off` (`vision_reader.py:132`) — ридеров нет в папке;
- `the GPU picture reader has no code for your card (gfx1100)` (`:152`) — карта не перечислена в
  `BUILD.json.vision_archs`;
- `the GPU picture reader did not start …; pictures are read on the CPU` — автоматический
  CPU-fallback (`ebuild:1468-1470`);
- `no room`, `ctx retry` — нехватка VRAM и повтор попытки с контекстом
  (тесты `serve/test_vision_no_room.py`, `serve/test_vision_ctx_retry.py`).

В трёх самых свежих логах (2026-12-05) этих паттернов **нет**: картинки там просто не включались.

Поведение UI в 0.2.28 (`pkg_postinst:1466-1467`): `mmproj`-файл модели **скачивается вместе с GGUF**
всегда; переключатель **«Read pictures»** решает, используются ли картинки. GGUF-паки Unsloth UD
картинки читают (апстримский тест `serve/test_qwen4_gguf_vision.py:3-4` описывает штатный случай
«GGUF UD-Q4_K_XL … секция vision осталась»).

### 5.4 CPU-fallback и рецепт, если GPU-ридер падает

Апстримское предупреждение, ровно по ожидаемому адресу `docs/AMD_HIP.md:420`:
> `- **Pictures:** the card's reader (strata-vision-hip) keeps about 1.4 GiB of VRAM. It has not run
> on an RDNA3 card …`

при этом правило выбора таково, что **на 24 ГБ по умолчанию берётся GPU-ридер**:
`vision_reader.py:38` `GPU_MIN_VRAM_GB = 23.5`, `:46-55` —
`return "cpu" if 0 < vram < GPU_MIN_VRAM_GB else "gpu"`. RX 7900 XTX → `gpu`, то есть по умолчанию
мы попадаем ровно в непроверенную апстримом ветку.

Явный перевод на CPU-ридер (три легальных способа, выбрать один):

1. **Ран-конфиг модели:** `"vision": { "gpu": false, … }` — прямо так советует `pkg_postinst`
   (`:1473-1474`: «force the CPU reader (run-config `vision.gpu false` / the app's device choice)»).
2. **Флаг аргументов движка:** `--vision-reader cpu` (константа `INKLING_READER_FLAG`,
   `vision_reader.py:73`; помощники `:282` и `:291`; Control сам записывает его в аргументы —
   `strata_control/pictures.py:491`).
3. **Шаг Pictures в настройке/приложении:** `--vision cpu` (апстрим, `docs/AMD_HIP.md:107`:
   «`--vision gpu` / `--vision cpu` switch it. If the GPU reader cannot start, the CPU reader is
   used»).

Как это сочетается с `BUILD.json.vision`: `vision` в `BUILD.json` — **запись сборки** («что
закладывалось по умолчанию»: `cpu` или `gpu`), а не переключатель рантайма; решает
`choose()` по `vision_cpu`/`vision_gpu` + `vision_archs` + запросу пользователя
(`vision_reader.py:119-153`), авто-fallback описан полем `cpu_exe` (`:111`), а включение/выключение
GPU-ридера по ситуации с VRAM делает `serve/server.py:9645 apply_vision_defaults()`.
Проверить дефолт для своей карты, не запуская модель:

```sh
PYTHONPATH=/usr/lib64/strata python3 -c 'from strata_control import vision_reader as v;\
print("GPU_MIN_VRAM_GB:", v.GPU_MIN_VRAM_GB, "default@24GB:", v.default_mode(24.0), "@16GB:", v.default_mode(16.0))'
```

---

## 6. Замер скорости «до/после» (инструкции; агент ничего не замерял)

Условия постоянства: **тот же GGUF-пак, та же карта, тот же `--max-context`, тот же режим
контекста**; ≥3 повтора, медиана. На машине сейчас лежат
`~/Документы/Strata/Models/IQ3_S/Qwen3.8-Flash-Next-GSQ-RCO-IQ3_S-0000{1,2}-of-00002.gguf`,
паки `~/Документы/Strata/packs/{iq3_s,qwen36-ud-q4_k_xl}` и готовые скрипты запуска
`~/Документы/Strata/run-*.sh`. ⚠️ Пака с точным именем `qwen3.8-flash-next-unsloth-ud` в
`~/Документы/Strata` **не найдено** — берите тот же UD-пак, на котором снимали baseline, и
зафиксируйте его имя в таблице.

Что фиксировать: **ttft** (время до первого токена) и **t/s** генерации — оба печатаются в журнале
(`serve/server.py:3657`, `:3661`, формат `… t/s`); есть эталонный промпт
`/usr/lib64/strata/bench/prompts/standard-v1` и бенч-модуль `strata_control/benchmarking.py`.

```sh
L=$(ls -t ~/.local/share/strata/logs/*.log | head -1)
grep -inE 'ttft|[0-9.]+ ?t/s|prompt (eval|process)' "$L" | tail -20
```

hipBLASLt-таблица (главный кандидат на ускорение prompt-пути):

```sh
STRATA_HIPBLASLT_TABLE=on strata launch <конфиг>    # либо в ран-конфиге:  "hipblaslt_table": true
```
Логика (`strata_control/hipblaslt_tuning.py`): переключатель `SWITCH = "STRATA_HIPBLASLT_TABLE"`
(`:29`), значения `on|auto|off`, приоритет env → ран-конфиг (`:161-169`); при `auto` таблица
применяется только для `AUTO_ARCHS = ("gfx1151", "gfx1150", "gfx1103")` (`:37`, правило `:253`) —
**на gfx1100 только по явному `on`/`true`**. Строка BUILD.json `hipblaslt_version` должна совпасть
с версией в таблице (`:18`: таблица другой версии не используется). Файл уже лежит в компоненте:
`/usr/lib64/strata/components/engine/0.1.75.0-linux-x86_64-hip/tuning/gfx1100-hipblaslt-100500.txt`
(заголовок `STRATA_HIPBLASLT_TUNING_V1 gfx1100 100500`); у golden 0.1.73 — файл на `100200`.
Путь к таблице в окружение движка (`STRATA_HIPBLASLT_TUNING`) вживляется автоматически:
`strata_control/setup_config.py:449-451`.

**Ожидания от нашей сборки (пометить: «ожидание, не замерено»):**
- нативный код вместо AVX2-базелина: `-DSTRATA_PORTABLE=OFF` (`ebuild:522`), `-DSTRATA_Q6K_EXPERTS=ON`
  (`:498`), профиль `-march=znver4 -O3` — ожидаемо быстрее на dense/CPU-expert ветках;
- один HIP-target из `AMDGPU_TARGETS` (у машины сейчас `make.conf:42` → `AMDGPU_TARGETS="gfx1100"`,
  ebuild пересекает его с wave32-списком проекта, `:365-386`) вместо fat-набора;
- отсутствие LTO в HIP-TU (фильтр `-flto*`/`-Werror*`, `:395-412`) и `-O3` device-кода вместо `-O2`,
  который CMake дописывает после флагов eclass (`:440-448`). ⚠️ Формулировка постановки «-O2 на
  HIP-TU» **неточна**: ebuild добивается, чтобы побеждал `-O3`;
- влияние hipBLASLt-таблицы на gfx1100: по заметке ebuild «the measured prompt gain on this family
  is large» (`:1449-1450`) — **на этой машине не измерено**.

Таблица для заполнения (минимум одна строка «до» и одна «после»):

| Сборка | hipBLASLt table | vision | ttft, мс | t/s | лог |
|---|---|---|---|---|---|
| pf4public 9999 (`-vision`) | off / on | off | … | … | `desktop-…log` |
| sokol08 0.2.28 (`+vision`) | off | cpu | … | … | … |
| sokol08 0.2.28 (`+vision`) | on | cpu | … | … | … |

---

## 7. Откат (вернуться на `::pf4public`)

```sh
emerge -C sci-misc/strata          # снять НАШУ сборку
emerge -av sci-misc/strata         # equery/portageq покажут pf4public 9999
```
Вернуть конфиги:
- `package.use/90-llm:14` → `sci-misc/strata hip tui desktop build-online` (без `vision`: во
  `::pf4public` такого флага в `IUSE` нет, и portage сообщит о неизвестном USE-флаге);
- `package.accept_keywords/ml` → широкая `sci-misc/strata **`;
- `package.env/00_all` → оставить `sci-misc/strata nolto.conf` (полезно и для pf4public);
- если маскировали live-версию (`>=sci-misc/strata-9999`) — снять маску;
- если ставили точный атом — вернуть в world обычный атом `sci-misc/strata`.

Со стором компонентов: после unmerge нашей сборки каталог
`/usr/lib64/strata/components/engine/0.1.75.0-linux-x86_64-hip` исчезнет, а ссылка в
`~/.local/share/strata/components/engine/` повиснет — почистить
`find ~/.local/share/strata/components/engine -maxdepth 1 -xtype l -delete`; при следующем запуске
`strata` лаунчер перелинкует сам (`strata-launcher.in:86-98`). **Не трогать** golden-каталог
`0.1.73-…-rx7900`, `control/0.1.74.4` и `~/Документы/Strata` (см. 4.3).

Если правки уже закоммичены — откат делает владелец: `git revert` коммита с `sci-misc/` и удалением
`sci-ml/strata` (или новый коммит, возвращающий `sci-ml/strata`).

---

## 8. Известные непроверенные вещи (кто проверяет и первой командой)

| # | Что непроверено | Кто проверяет | Первая команда (только владелец) |
|---|---|---|---|
| 1 | **ПРОВЕРЕНО 2026-12-06**: `9999` собрана (`-j3`, ~70 мин) и поставлена из `::sokol08-overlay` (`qlist` = 1512); `0.2.28` на этой машине не собиралась | владелец `0.2.28` | `emerge -av '=sci-misc/strata-0.2.28::sokol08-overlay' -p` |
| 2 | **СБОРАНО**: `strata-vision` (596 КБ) и `strata-vision-hip` (879 КБ) лежат в компоненте, `BUILD.json` несёт `vision`/`vision_cpu`/`vision_gpu`/`vision_archs`; сами картинки не открывались | владелец | открыть картинку в приложении |
| 3 | **crates-дист для 0.2.28 отсутствует (404)** → `USE=desktop` требует сетевого `npm install` + `cargo vendor --locked` (526 крейтов): `RESTRICT="mirror build-online? ( network-sandbox ) !test? ( test )"` (`:204-207`, шапка «CRATES ARE NOT OFFLINE-READY») | владелец | merge **с сетью**; оффлайн-сборка desktop невозможна |
| 4 | ~~Manifest неполон~~ **НОРМА**: `metadata/layout.conf` имеет `thin-manifests = true` → в `sci-misc/strata/Manifest` корректно лежат только DIST-строки (2), `AUX` не ожидается | владелец | `grep -o '^[A-Z]*' sci-misc/strata/Manifest \| sort \| uniq -c` (только `DIST`) |
| 5 | **Компонент не самодостаточен**: SONAME ROCm берутся из системы (`libamdhip64.so.7`, `librocblas.so.5`, `libhipblas.so.3`, `libhipblaslt.so.1`; `ebuild:83-92`, список — в `SYSTEM-LIBS.txt` внутри компонента), при смене слота ROCm нужна пересборка (`:1442-1444`) | владелец при обновлении ROCm | `equery list -p dev-util/hip sci-libs/hipBLASLt` |
| 6 | **Цифра владения файлами**: в ebuild «owns 1501», факт после merge из `::sokol08-overlay` — **1512** | владелец/ревью | `qlist sci-misc/strata \| wc -l` |
| 7 | **Ускорение hipBLASLt на gfx1100** не измерено; автоматом на gfx1100 таблица не включается | владелец | замер из раздела 6: ≥3 повтора с `STRATA_HIPBLASLT_TABLE=on` и без |
| 8 | **GPU-ридер на RDNA3 апстримом не запускался** (`docs/AMD_HIP.md:420`), а дефолт рантайма на 24 ГБ — GPU-ридер | владелец | проверка из 5.1; при отказе — рецепт 5.4 |
| 9 | **ПРОВЕРЕНО**: после sync клона (`fa0b693`) `sci-ml/strata` из клона исчез | владелец | `ls /var/db/repos/sokol08-overlay/sci-ml/strata 2>&1` |

---

## 9. Источники (перечитано/проверено чтением 2026-12-06)

Перечитано заново под релиз 0.2.29 (2026-12-10, только чтение): дерево тега `v0.2.29`
(`c9eea967…`), снапшот HEAD `7db50583…`, `tools/packaging/package_terminal.py`,
`engine/cmake/*.cmake` (список `option()`), `terminal/requirements.txt`, `docs/AMD_HIP.md`
(строка `Pictures` и абзац про RDNA3), локальный фид `sequence 154`. Компиляции и установки
не было; раздел 5.1.2 — результат этой проверки.

- `sci-misc/strata/strata-0.2.28.ebuild`: `:66-81` (диагноз vision, `GPU_MIN_VRAM_GB = 23.5`,
  warning про RDNA3), `:83-92` (системные SONAME, ничего не бандлится), `:96-105` (строки
  `package.use`, «sci-ml-line must go»), `:132` EAPI=8, `:169` `KEYWORDS="~amd64"`, `:176-179`
  SRC_URI (tarball по тегу + крейты), `:185-188` (LICENSE/SLOT/IUSE), `:196-202` REQUIRED_USE,
  `:207` RESTRICT, `:304` `PATCHES`, `:300-301` (неиспользуемый ggml-wmma-патч не подключается),
  `:395-412` (фильтр `-Werror*`/`-flto*`), `:440-448` (`-O3` device-кода), `:498`, `:522`
  (`Q6K_EXPERTS`, `PORTABLE=OFF`), `:614`, `:659-666` (сборка ридеров), `:740-785` (`src_prepare`,
  guard wmma-патча под `use hip`), `:778-781` (версия движка `0.1.75.0`), `:1011-1013`
  (подстановка плейсхолдеров лаунчера), `:1146-1158` (ридеры в компоненте и ключи `BUILD.json`),
  `:1338-1367` (`pkg_pretend`: коллизии, `sci-ml/strata`, висячая ссылка), `:1369-1395`
  (`pkg_setup`: `HSA_AMD_SVM`, targets, vision-`einfo`), `:1405-1494` (`pkg_postinst`: layout,
  schema 2, hipBLASLt opt-in на gfx1100, vision-проверки, force CPU), `:1496-1500` (`pkg_postrm`).
- `sci-misc/strata/files/strata-launcher.in`: `:22-29` (ридер выбирает компонент, не лаунчер),
  `:32-36` (отказ от root), `:44-49` (старый `/etc/env.d/90strata`), `:51` (пер-user стор),
  `:62-68` (`XDG_DOCUMENTS_DIR`), `:86-98` (починка висячих ссылок), `:104-117`
  (`STRATA_VISION_STATUS=1`), `:120` (`exec @TARGET@`).
- `sci-misc/strata/metadata.xml`: `:31-72` (все 9 USE-флагов), `:8-25` (отличия от `::pf4public`).
- Рантайм (установленный, только чтение): `strata_control/vision_reader.py:28-31,38,46-55,73,88,109-153,282,291`;
  `strata_control/hipblaslt_tuning.py:8-9,13-18,29,37,38,161-169,253`;
  `strata_control/setup_config.py:443-451`; `strata_control/pictures.py:491`;
  `serve/server.py:9645`, `:3657`, `:3661`; `serve/inkling_kind.py:428-438,475`;
  `serve/test_qwen4_gguf_vision.py:3-4`; `serve/test_vision_cpu_fallback.py`,
  `test_vision_no_room.py`, `test_vision_ctx_retry.py`.
- `/tmp/opencode/strata-028/docs/AMD_HIP.md`: `:101-107` (шаги настройки, правило Pictures/24 ГБ),
  `:420` (RDNA3 не запускался, ~1.4 GiB VRAM), `:55,:58,:77-78` (семейства и таблицы),
  `:186-191` (`CMAKE_HIP_ARCHITECTURES`).
- Файловая система: `/usr/lib64/strata/components/engine/0.1.75.0-linux-x86_64-hip/` (BUILD.json 33 Б,
  engine-component.json 1031 Б, `strata` 197 988 456 Б, `tuning/gfx1100-hipblaslt-100500.txt`),
  `~/.local/share/strata/components/engine/` (golden `0.1.73-linux-x86_64-hip-rx7900`, 1,1 ГБ:
  BUILD.json 337 Б, engine-component.json 130 873 Б, `strata-vision` 548 848 Б,
  `strata-vision-hip` 1 174 504 Б; симлинк `0.1.75.0-linux-x86_64-hip` → в `/usr`),
  `components/control/0.1.74.4`.
- `/etc/portage`: `repos.conf/eselect-repo.conf:127-130`, `package.use/90-llm:14,:16`,
  `package.accept_keywords/ml:4`, `package.env/00_all:17`, `env/nolto.conf`.
- Portage-запросы (read-only): `equery which`, `equery list -p`, `portageq best_visible`,
  `portageq match`, `qlist`; `git status --porcelain` — подтверждение удаления `sci-ml/strata`.
- Стиль изложения: `docs/registry/instruments.md` (только чтение, не редактировался).
- Локализация (почему русские тексты уже есть и при чём тут `serve/web/locales`):
  `docs/strata-localization.md` — там же проверка каталогов после сборки и ответ на вопрос,
  почему vision-диагностика не требует перевода engine-компонента.
