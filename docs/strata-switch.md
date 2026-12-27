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

> **Статус на 2026-12-24 (линия STRATA-UPDATE-2, позиция D).** Разделы 1–8 — снимок
> 2026-12-06…2026-12-11: движок `0.1.75.0`/`0.1.77`, Control `0.1.74.4`, эбилды `0.2.28`/`0.2.29`.
> Они не переписываются (это история проверки), а устаревшие в них числа и пути помечены
> «**[0.2.40]**». Актуальное состояние — **раздел 10**: атом `sci-misc/strata-9999` с `69a0eec` —
> **live на `git-r3`**, пина нет вовсе (HEAD ветки `main`; якоря — **10.12**). Релизный движок `0.2.40`
> — **`0.1.92`** (`engine/CMakeLists.txt:13`), а live-движок фиксированной версии не имеет: `ENGINE_PV`
> перечитывается из клона (на замере 2026-12-24 HEAD `main` = **0.1.93**). Control в сторе —
> **`0.1.92`** (`components/control/active.json`); эбилдов в оверлее по-прежнему пять
> (`0.2.28`, `0.2.29`, `0.2.32`, `0.2.40`, `9999`) — прунинга не было, а `Manifest` теперь держит
> **4 DIST-строки** (у `9999` source-distro нет).

Содержание: 1. диагноз · 2. доставка ebuild в portage · 3. `/etc/portage` · 4. конкуренция с
`::pf4public` · 5. проверка vision · 6. замер скорости до/после · 7. откат · 8. известные
непроверенные вещи · 9. источники · 10. ревизия под `0.2.40` + live на `git-r3` (**10.12**) +
неудачный merge 0.2.40 и гейт тест-программ (#6731) (**10.13**), 2026-12-24.

---

## 1. Почему vision сейчас не работает

Состояние сегодня (только чтение):

| Проверка | Факт |
|---|---|
| `equery which sci-misc/strata` | `/var/db/repos/pf4public/sci-misc/strata/strata-9999.ebuild` — виден (и установлен) атом из `::pf4public` |
| `equery list -p sci-misc/strata`, `portageq best_visible / sci-misc/strata` | `sci-misc/strata-9999` |
| `USE` в `/etc/portage/package.use/90-llm:14` | `sci-misc/strata hip tui desktop build-online` — **флага `vision` нет, и в ebuild `::pf4public` такого флага нет** |
| `/usr/lib64/strata/components/engine/0.1.75.0-linux-x86_64-hip/BUILD.json` | **33 байта**: `{"hipblaslt_version": 100500}` · **[0.2.40]** сегодня это `/usr/lib64/strata/components/engine/0.1.83-linux-x86_64-hip-rx7900/BUILD.json`, и он уже несёт `vision*`-ключи (см. 10.1) |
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
> **[0.2.40]** актуальный `IUSE` — `strata-0.2.40.ebuild:320`: к списку выше добавлены
> `+model-flashnext model-q4lite hy4 +inkling ling32` (у `9999` — то же, `:348`), `REQUIRED_USE`
> `:328`, `RESTRICT` `:341`.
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
  **живой**). **[0.2.40]** сегодня пара называется иначе:
  `~/.local/share/strata/components/engine/0.1.83-linux-x86_64-hip-rx7900` →
  `/usr/lib64/strata/components/engine/0.1.83-linux-x86_64-hip-rx7900` (тоже живой). Имя каталога
  берётся из `ENGINE_PV`: релиз `0.2.40` даёт `0.1.92-linux-x86_64-hip-rx7900`, а live-9999 с `69a0eec`
  фиксированного имени не обещает — версия перечитывается из HEAD `main` (`strata-9999.ebuild:1110`;
  на замере 2026-12-24 это `0.1.93-linux-x86_64-hip-rx7900`, см. 10.12). Суть шага не меняется.
  После `emerge -C` цель исчезнет → ссылка повиснет и **заблокирует** нашу ссылку с тем
  же именем (ситуацию разбирает наш лаунчер: `files/strata-launcher.in:86-98`, сообщение на `:91`).
  Что делать:
  ```sh
  find ~/.local/share/strata/components/engine -maxdepth 1 -xtype l -delete   # ebuild:1347
  # либо ничего: обычный запуск strata сам перелинкует (launcher.in:91-93)
  ```
  Имя каталога движка у нас **то же** (`0.1.75.0-linux-x86_64-hip`; версия берётся из
  `engine/CMakeLists.txt`, `ebuild:778-781`; **[0.2.40]** — `engine/CMakeLists.txt:13`, а читают её
  сейчас в `strata-0.2.40.ebuild:1002` и `:1342-1346`, имя каталога — `0.1.92-…-rx7900`; у live-9999
  после `69a0eec` версия и имя = `project(… VERSION …)` из HEAD `main` на момент merge (см. 10.12),
  поэтому после merge ссылка снова укажет на существующую папку — теперь на нашу.

### 4.3 Чего НЕ удалять

- `~/.local/share/strata/components/engine/0.1.73-linux-x86_64-hip-rx7900/` — **1,1 ГБ, подписан,
  активен**: единственный ридер картинок, который сегодня гарантированно работает (там же
  `hipblaslt_version 100200` и `tuning/gfx1100-hipblaslt-100200.txt`). Не удалять, не править его
  `BUILD.json`, не перемещать. ⚠️ **[0.2.40]** этого каталога в сторе больше нет (проверено
  `ls`/`find` 2026-12-24); в сторе сейчас `0.1.83-…` (симлинк в `/usr`), `0.1.84-…`, `0.1.91-…`.
- `~/.local/share/strata/components/control/0.1.74.4/` (+ `active.json`) — Control-компонент.
  ⚠️ **[0.2.40]** сегодня: `control/{0.1.75.2, 0.1.92}`, `active.json` → **0.1.92**.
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
> **[0.2.40]** ожидание уже стало фактом: в установленном нашем компоненте
> `0.1.83-linux-x86_64-hip-rx7900/` лежат `strata-vision` и `strata-vision-hip`, а `BUILD.json`
> несёт `vision: "gpu"`, `vision_cpu`, `vision_gpu`, `vision_archs: ["gfx1100"]` (проверено чтением
> 2026-12-24; у feed-компонента `0.1.91-…` — `vision_archs: [gfx1100, gfx1101, gfx1102]`).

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
HEAD `7db50583…`; **[0.2.40]** дальше лестница такая: `0.2.32 → 0.1.81`, прежний live-пин `4f07a6b1`
→ `0.1.83`, `0.2.40` (тот же sha был пином `9999` до `69a0eec`) → **`0.1.92`** — всюду
`engine/CMakeLists.txt:13`. У `9999` с `69a0eec` фиксированной версии нет: `ENGINE_PV` перечитывается
из live-клона (`strata-9999.ebuild:1110`), на замере 2026-12-24 HEAD `main` = **0.1.93** — live ≠
фиксированная версия и live ≠ `0.2.40` (см. 10.12)), плюс `data/` с тюнинговыми таблицами релиза, плюс python-пакет `tools`
(см. 5.1.1). SONAME ROCm (`libamdhip64`, `librocblas`, `libhipblaslt`) не бандлятся —
`SYSTEM-LIBS.txt` в компоненте говорит «бери из системы».

**Что рантайм добирает из фида** (наш пакет этого не ставит и не собирает):

| класс фида | у `sequence 154` | как относится к нам |
|---|---|---|
| `control` | 2 пакета (linux, windows), версия 0.1.78 **[0.2.40]**: активный Control на машине — `control/0.1.92`; версия Control из дерева не выводится (см. `docs/strata-engines-readiness.md` (д.1)) | ставится терминалом из фида, не ebuild-ом |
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

### 5.1.3 Патчи и опции по семействам моделей (2026-12-11, линия STRATA-PATCHES)

Главный критерий: всё, что относится к другим семействам, не должно менять путь
`Qwen3.8-Flash-Next` (наша основная модель, `IQ3_S`). Проверено без сборки: сухой прогон
патчей по обоим деревьям (`Strata-0.2.29`, пин `9999`), содержательная сверка диффов
(нормализация в множество действий), инвентаризация целей патча по дереву, чтение
`option(...)`-блоков `engine/CMakeLists.txt`.

| опция / патч | для каких семейств | применено у нас? | эффект на Qwen3.8-Flash-Next | конфликт / компромисс | как включить |
|---|---|---|---|---|---|
| `files/strata-0.2.40-wmma-bf16.patch` (наш; для `0.2.28/0.2.29/0.2.32` лежат одноимённые копии) | все: любой bf16 WMMA (основной GEMM + экспертный unsloth-путь) | **да**, оба актуальных ebuild: `strata-0.2.40.ebuild:992` (`eapply` под grep-guard’ом `:984`); у `9999` имя патча задаёт `PATCH_PV="0.2.40"` (`:279`; **[live-ebuild]** та же пара легла и на HEAD `main` — 10.12) | нет: байты фрагментов приходят только через `reinterpret_cast`/`bit_cast`, замена `typedef __bf16` → `short` бит-идентична | это единственный фикс всех bf16 WMMA-сайтов дерева: 7 сайтов (в 0.2.40: `wmma_gemm.cu:89,508`, `kernels.cu:4309`, `hip_unsloth_wmma.hpp:172,189,207`, `sycl/.../kernels.dp.cpp:2216`); не патчатся только `:207` (`#else`-заглушка, `mma()=__builtin_trap()`, недостижима для gfx1100/gfx1201) и SYCL (вне нашего USE) | уже; применяется при `USE=hip` и если в файле жив `typedef __bf16 hb16` |
| `::pf4public wmma-bf16-r2.patch` | то же | **нет — дубль** | ноль | покрыт ровно тот же набор из 5 ханков (0 отличий после нормализации), т.е. не надмножество; применять его вместе с нашим нельзя — второй падает как уже применённый | не нужен |
| `::pf4public wmma-bf16-r1.patch` | то же | **нет** | ноль | подмножество (3 ханка, без `hip_unsloth_wmma.hpp`) → без ханка `:189` не компилируется активная для gfx1100 ветка unsloth-ядра | не нужен |
| `::pf4public wmma-bf16.patch`, `llama-wmma-bf16.patch` | старые 0.2.x / ggml | **не применим** | — | не ложится на 0.2.29/HEAD: пути `a/src/prefill/...` (layout без `engine/`), `ggml/src/ggml-cuda/mma.cuh` в 0.2.28+ отсутствует | — |
| `USE=+inkling` → `-DSTRATA_BUILD_INKLING{,2}` | Inkling-2-Mini (looped MoE, Vision) | **да, и по умолчанию ON** (в дереве `option(... ON)`: REL `:1096-1097`, HEAD `:1112-1113`; HIP-подряддел `src/inkling2/CMakeLists.txt:242-243`) | нет: `strata-inkling` строился и до этой линии, дефолт сохранён | компромисс только в обратную сторону: `USE=-inkling` уберёт движок, который ждут модели Inkling (Qwen его не использует) | по умолчанию включён; выключить: `USE="-inkling"` |
| `USE=hy4` → `-DSTRATA_BUILD_HY4=ON` | Tencent Hy4-Flash (`.strata`, CUDA **или HIP**) | **добавлен, OFF** | нейтрален: ядра Qwen компилируются так же | +отдельный компайл и объём (~0.3 ГБ на пакет движка); запуск второго движка рядом с загруженной 24 ГБ моделью упирается в VRAM; без `libzstd` апстрим берёт bundled `third_party/zstd-dec` (REL `:1057`, WARNING `:1059`) | `USE="hy4"` |
| `USE=ling32` → `-DSTRATA_BUILD_LING32=ON` | inclusionAI Ling-3.2-Air | **добавлен, OFF** | нейтрален | апстрим описывает опцию как «CUDA, Mode A» (REL `:1019`, HEAD `:1035`); HIP-путь у нас не собирался ни разу → официально непроверен | `USE="ling32"` (эксперимент) |
| `STRATA_BUILD_HY4_FLASH` | Hy4-Flash GGUF | **не вводим** | — | upstream сам ставит `OFF` вне связки «CUDA без HIP» (REL `:794-796`, HEAD `:804-806`): на ROCm опции нет даже в кэше, `-D` был бы мёртвым | только CUDA-сборка |
| `USE=model-flashnext` / `USE=model-q4lite` → `-DSTRATA_GEOMETRY=…` | наша модель / Qwen4-35B-A3B (`.strata` v6, Q4S, GSQ-RCO IQ-паки) | **да**: взаимоисключающая группа, дефолт `+model-flashnext` | **критично**: с `model-q4lite` ядер Qwen3.8-Flash-Next в движке нет вообще (`strata_geometry.cmake:11`/HEAD `:12`) | это и есть единственный жёсткий конфликт: одна геометрия на сборку; оба профиля в `slot=0` → переустановка с заменой; с `q4_lite` включаются `STRATA_Q4S`/`STRATA_Q4_OPT` (`:39-51`) | `USE="-model-flashnext model-q4lite"` |
| shape-движки `SHAPE=hy4\|inkling2\|ling32` | Hy4-Flash, Inkling-2-Mini, Ling-3.2-Air | **невозможно из этого distfile** | ноль — не собирается | в tarball нет `engine/include/strata/core/geometries/{hy4,inkling2,ling32}.hpp` (есть только `flash_next,q4_lite,q4_mid,q4_big,q4_deep`); `tools/packaging/shape_build.sh:19-30` без хедера останавливается, а пакеты фида несут свой хедер (`STRATA_GEOMETRY_FILE`) | только фид либо свой `STRATA_GEOMETRY_FILE`, собранный из файлов модели |
| `dsv41` (DeepSeek-V4.1-Flash) | retired | **не вводим намеренно** | нет | движок выведен из Strata после 0.2.13; модель отвергается до старта (`terminal/strata_control/retired.py:4-6`) | — |
| `STRATA_PF_FUSED` (env/run-config, не cmake) | экспертный prefill, все семейства | **не трогаем** | при `1` expert-путь prefill идёт fused int8 WMMA-ядрами — тот же путь, который чинит наш патч | HIP-дефолт выкл (в 0.2.40 — `prefill.cpp:428` комментарий и `:437` код; в 0.2.29 было `:350-356`), но в живом логе напечатано `STRATA_PF_FUSED=1`; вместе с hipBLASLt-таблицой gfx1100 не мерялось → включать по одному | env `STRATA_PF_FUSED=0/1` или run-config |
| hipBLASLt-таблица gfx1100 | наша карта (не семейство) | стейджится, opt-in | нет (таблица в компоненте есть) | `auto` её не берёт: `AUTO_USES_TABLE=False`, `AUTO_ARCHS` без gfx1100 (`hipblaslt_tuning.py:34,37,253`) | `STRATA_HIPBLASLT_TABLE=on` / `"hipblaslt_table": true` |
| DFlash2 на gfx1100 | Qwen3.8 (спекулятивный decode) | — | это про основную модель: статус `untested`, а `--draft-fallback none` жёсткий | ни один семейный флаг этого не чинит; тема для замеров (§ 6) | `--draft dflash2` с пометкой «untested» |

#### Взаимоисключающие профили: собрать под другую модель без компромисса

Жёсткий конфликт ровно один — геометрия движка (одна на сборку). Он оформлен группой
USE-флагов, которые нельзя включить одновременно
(`REQUIRED_USE`: `?? ( model-flashnext model-q4lite )`), а не молчаливым выбором в ebuild.
Проверено на этой машине через `portage.dep.check_required_use`: текущий набор владельца
(её `package.use` + дефолты IUSE) принимается без изменений, а `model-flashnext model-q4lite`
вместе — отклоняется.

```bash
# как сейчас: дефолт +model-flashnext, поведение установленного пакета не меняется
emerge -1 =sci-misc/strata-9999::sokol08-overlay
# под Qwen4-35B-A3B (GGUF IQ*/.strata v6 + Q4S) - ценой Qwen3.8-Flash-Next в этом движке
USE="-model-flashnext model-q4lite" emerge -1 =sci-misc/strata-9999::sokol08-overlay
```

Это тот же `slot=0` и тот же `PV`: сборка другого профиля **заменяет** установленный движок
(компонент `engine/<ver>-<plat>-<backend>` пересоздаётся), оба профиля рядом не ставятся.
`emerge -pv` новых флагов от владельца не требует — у группы есть дефолт, и
`/etc/portage/package.use` менять не нужно. `pkg_pretend` warning-ом говорит, что профиль
несовместим с карточкой/моделью, `pkg_postinst` — какой профиль активен и чего в нём нет.

FLAG-MAP: флаг → что реально меняет в сборке → с чем несовместим → что теряют другие:

| флаг | что меняет | несовместимость (REQUIRED_USE) | что теряют другие профили/семейства |
|---|---|---|---|
| `+model-flashnext` (дефолт) | `-DSTRATA_GEOMETRY=flash_next` | `?? ( model-flashnext model-q4lite )` — не более одного; оба сразу portage отклоняет | у q4lite-профиля нет ядер Qwen3.8 (IQ3_S не стартует) |
| `model-q4lite` | `-DSTRATA_GEOMETRY=q4_lite`; в этой геометрии включаются `STRATA_Q4S`/`STRATA_Q4_OPT` (`strata_geometry.cmake:39-51`) | тот же `?? ( … )` | путь Qwen3.8-Flash-Next отсутствует в этом движке |
| `+inkling` | `-DSTRATA_BUILD_INKLING=`/`-DSTRATA_BUILD_INKLING2=` (бинарь `strata-inkling`, HIP-подряддел `src/inkling2/CMakeLists.txt:242-243`) | — (дефолт ON = как в установленном пакете) | `-inkling` убирает движок, который ждут модели Inkling-2-Mini |
| `hy4` | `-DSTRATA_BUILD_HY4=ON` (бинарь `strata-hy4`, CUDA/HIP) | — (GPU-бэкенд и так обязателен: `?? ( cuda hip )`) | не мешает никому; цена — компайл и VRAM при запуске |
| `ling32` | `-DSTRATA_BUILD_LING32=ON` (бинарь `strata-ling32`) | `ling32? ( cuda )` | на HIP не проверен (апстрим: CUDA/Mode A) |
| нет флага: `STRATA_BUILD_HY4_FLASH` | не передаётся: tree сам `set(OFF)` вне «CUDA без HIP» | — | на ROCm недоступен ни при каких USE |
| нет флага: `STRATA_PF_FUSED` | не cmake-опция: env / run-config (в 0.2.40 — `prefill.cpp:428`/`:437`) | — | runtime-конфликт с hipBLASLt-таблицей gfx1100 → мерить по очереди |
| нет флага: `dsv41` | не вводим: движок выведен из Strata (`terminal/strata_control/retired.py:4-6`) | — | — |

Пустых «для документации» флагов нет: `model-*` переключают `-DSTRATA_GEOMETRY`,
`hy4/ling32/inkling` — `-DSTRATA_BUILD_*`. Если в группе геометрий не включён ни один флаг,
ebuild всё равно берёт `flash_next` (дефолт `+model-flashnext`, он же фолбэк `usex`), поэтому
путь Qwen3.8-Flash-Next не зависит от действий владельца. `USE="model-flashnext model-q4lite"`
вместе portage не примет; `+ling32` с `USE=hip` не примется (`ling32? ( cuda )`, проверено),
а ровно один GPU-бэкенд и так гарантирует существующая группа `?? ( cuda hip )`.

Что НЕ менялось намеренно: `STRATA_GEOMETRY=flash_next`, состав патчей, все прежние
`-DSTRATA_*`, `REQUIRED_USE`, closure `tools`. Новые флаги либо уже были включены в дереве
(`inkling`), либо выключены и там, и у нас (`hy4`, `ling32`).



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

Полная матрица «класс движка/семейство модели → чем собирается (cmake-цели, якоря файл:строка) → чем упаковать → чем мерить» — в `docs/strata-engines-readiness.md` (read-only исследование по снапшотам v0.2.29 и HEAD; репозиторий и система при исследовании не менялись).

### 5.1.4. Окружение Strata: ревизия /etc/environment (2026-12-11)

Запрошено владельцем: оставить только то, что полезно на RX 7900 XTX (gfx1100) и
Qwen3.8-Flash-Next (пак IQ3_S). **[0.2.40]** ревизия этого блока по дереву 0.2.40 — раздел 10.10
(сдвинувшиеся якоря, `STRATA_PF_GEMM` больше не нужен: ставит движок, дефолт watchdog — 60 с,
`HSA_USERPTR_FOR_PAGED_MEM` подтверждённо мертва в ROCm 10.2 и при этом всё ещё лежит в env-блоке
`strata-iq3_s.json`). Критерий «полезно»: переменная (а) читается движком
(`std::getenv` в снапшотах v0.2.29 и HEAD — имена совпали полностью, ни одна из наших
не переименована), (б) меняет поведение именно на gfx1100/этом паке, (в) не ставится
самим движком (arch-defaults) или лаунчером (run-config/UI). Подтверждение брал из живого
лога `~/.local/share/strata/install/strata-iq3_s.log`.

Оставлено (6 строк, блок в конце `/etc/environment`):

| Переменная | Якорь чтения | Почему осталась |
|---|---|---|
| `STRATA_HIPBLASLT_TABLE=on` | `engine/src/prefill/gemm.cu:289-350` | на gfx1100 таблица opt-in; лог: `hipBLASLt tuning enabled (32 rows, gfx1100, version 100500)` |
| `STRATA_PF_FUSED` — **не в env** | `generate.cpp:13669` **[0.2.40]**: в 0.2.40 этот сайт — `engine/src/prefill/prefill.cpp:7647` (лог `prompt experts on the fused int8 kernels (STRATA_PF_FUSED=1…)`), опрос переключателя — `:437` (комментарий `:428`) | его включает переключатель приложения; гонять A/B надо в run-config, а не здесь |
| `STRATA_PF_GEMM=1` | `prefill.cpp:1106` | fused prompt GEMM на матричных ядрах gfx11; он же условие `STRATA_PF_PAD` |
| `STRATA_PF_SWITCH_MIN_T=4096` | `prefill.cpp:1018` (дефолт 0) | переключения численности только на чанках ≥ 4096 токенов |
| `STRATA_SCORES_THREAD=1` | `kernels/qsa_scores_gfx1100_parity.cpp:130` | gfx1100-ветка QSA-скоринга |
| `STRATA_GDN_CHUNKED=1` | `prefill/kernels.cu:1323` | chunked-рекурренция gated delta rule, RDNA2/3 |
| `STRATA_IO_THREADS=32` | `platform/direct_file.cpp:64` (дефолт Linux 16) | очередь pread expert-файлового слоя; при `expert tiers: file … MB read` стоит перемерить |

Снято и почему:

| Снято | Причина |
|---|---|
| `STRATA_TOPK_STREAM=0` | **вредно для нашей карты**: `=0` возвращает register-ядро, а upstream в `kernels/cuda/qsa_select.cu:4262-4272` прямо пишет, что на HIP/gfx11 широкий kernel нужен («gfx11 has no sm_90 cluster path and fell to the ref radix past the register kernel's reach»). Дефолт (=1) быстрее |
| `STRATA_PIN_GUARD=0` | снимает guard у pin-слоя экспертов (`core/expert_source.cpp:4410`, дефолт 1) — на машине, которая и так живёт на 24.6/25.8 ГиБ VRAM, это лишний риск |
| `STRATA_HIPBLASLT_VERBOSE=0` | проверка **на наличие**, а не на значение (`gemm.cu:221`): `=0` не выключает, а включает сводку с фолбэками. Строка была помечена «временная диагностика» — удалена; включать только на время замера |
| `STRATA_PREFILL_MMQ=1` | no-op: код смотрит только `== 0` (`prefill.cpp:422`), по умолчанию путь и так включён |
| `STRATA_MMQ_KQ=1` | движок сам ставит его для семейства Flash-Next (`qwen35/q36_engine.cu:5426`, `setenv(..., "1", 0)`); при `STRATA_PF_FUSED=1` experts и так идут на fused-ядра, в логе строки `dense MMQ on` нет — MMQ-путь для dense не задействован, поэтому и `STRATA_DENSE_MMQ=1` снят (проверить при смене пака на UD-Q4_K_XL: тогда `gemm.cu:1429` должен напечатать `dense MMQ on`. **Куда возвращать, если запускаешь UD-паки**: не в `/etc/environment`, а в run-config этого профиля — `~/.local/share/strata/install/strata-qwen4-35b-a3b-ud-q4_k_xl.json` и `strata-unsloth-ud-q2_k_xl.json` уже принимают блок `"STRATA_…": "1"` (образец: `strata-iq3_s.json` несёт `STRATA_WATCHDOG_S`/`STRATA_RAM_KEEP_GIB`). Именно для UD/Q4_K этот флаг может быть полезен, а для IQ3_S он инертен — это и есть конфликт профилей) |
| `STRATA_WATCHDOG_S=360` | перекрывается run-config: в `strata-iq3_s.json` стоит `STRATA_WATCHDOG_S=120`, и в окружении живого процесса видно 120. Осмыслить значение: префил 191 925 токенов = 74.7 с, watchdog 120 с — запас тонкий |
| `HSA_USERPTR_FOR_PAGED_MEM=0` | в ROCm 10.2 (`/usr/lib64/libhsa-runtime64.so.1.21.0`) этой строки нет (`HSA_ENABLE_SDMA` есть) — переменная мертва |
| дубликаты `STRATA_SCORES_THREAD` ×3, `STRATA_HIPBLASLT_TABLE` ×2, стиль `export KEY=…` | pam_env понимает и `export `, но mixed-стиль маскирует, какая строка реальная; теперь один блок, без `export` |

Доставка проверена без выхода из сессии: `pam_env.so` стоит в `system-login`/`su`, поэтому
`su - sokol08 -c 'env | grep ^STRATA_'` показывает ровно 6 оставленных переменных.
Пересборка/перезапуск не нужны — `/etc/environment` читается при входе, живой движок
(0.1.75.0) не трогали; новый набор подхватится при следующем старте модели.
Бэкап: `/root/env-backup/etc-environment.2026-12-11`.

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
**[0.2.40]** актуальный путь: `/usr/lib64/strata/components/engine/0.1.83-linux-x86_64-hip-rx7900/tuning/gfx1100-hipblaslt-100500.txt`
(проверено `ls`); golden-каталога 0.1.73 в сторе больше нет.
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
**[0.2.40]** сегодня это `…/engine/0.1.83-linux-x86_64-hip-rx7900` (и симлинк в сторе, и каталог
в `/usr`) — названия изменятся вместе с `ENGINE_PV` (см. 4.2 и 10.1). Ссылка в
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

---

## 10. Ревизия под `0.2.40` (2026-12-24); live на `git-r3` — в 10.12, падение merge — в 10.13

> **[0.2.40]** Раздел — снимок под v0.2.40 (номера якорей, счёт 48/50 у tools, «live новее
> релиза»). Актуальная ревизия — **раздел 11** (2026-12-27, под v0.2.44).

Позиция D линии STRATA-UPDATE-2. Правки этого файла + `docs/strata-engines-readiness.md`; пакет,
`/etc`, git-индекс не трогались, `emerge`/фазы/сборка не запускались.

> **[live-ebuild]** (позиция F того же дня, коммит `69a0eec`). Разделы 10.1–10.11 — снимок **до**
> этого коммита: в них `9999` описан как live на пине `715c2c3b…`, со своим source-DISTFILE. С `69a0eec`
> это не так: `9999` берёт дерево через `git-r3` по HEAD `main`: пина нет, source-DISTFILE нет. Такие места помечены
> «**[live-ebuild]**» и не переписываются; актуальное — **10.12**.

**Деревья, из которых заново
прочитан каждый якорь раздела**: `Strata-0.2.40`
(`.opencode/taskflow/ses_d5eb88f78ffeJRgJs5pe8zV57A/scratch/wave2/trees/Strata-0.2.40`), база
сравнения `Strata-0.2.32` и прежний пин `Strata-4f07a6b1`
(`.opencode/taskflow/ses_d7d4b3cf8ffe1FeUw5eb63OS4R/scratch/trees/`). **Чистка 2026-12-24**
(решение владельца, освобождено ~2 ГБ): распакованные деревья удалены, текстовые замеры и логи
на месте; дерево `0.2.40` при потребности переразобрать из дист-архива
`~/.cache/strata-distfiles/strata-0.2.40.tar.gz` (60 942 747 Б, sha512 `b917ee97…`, сверен с
`Manifest`; `tar -xzOf <архив> <путь>` читает файл не распаковывая — приём в
`docs/registry/instruments.md`). Мои сырые замеры:
`.opencode/taskflow/ses_d59c8560effen5QrtqC9LVg9IP/scratch/raw/anchors*.txt`.

### 10.1 Версионный фундамент и что реально стоит на машине

| предмет | факт на 2026-12-24 (чтение) |
|---|---|
| установленный атом | `sci-misc/strata-9999`; `qlist sci-misc/strata \| wc -l` = **1453**; `equery f sci-misc/strata \| grep -c '^/usr/lib64/strata/tools/.*[.]py$'` = **47** |
| каталог движка в `/usr` | `/usr/lib64/strata/components/engine/0.1.83-linux-x86_64-hip-rx7900/` (единственный). `BUILD.json`: `version 0.1.83`, `source "gentoo sci-misc/strata v9999 4f07a6b1821d"`, `variant rx7900`, `archs [gfx1100]`, `vision gpu`, `vision_cpu strata-vision`, `vision_gpu strata-vision-hip`, `vision_archs [gfx1100]`, `hipblaslt_version 100500`; `engine-component.json` schema 2, `files[]` = **7**; рядом лежат `strata-vision` и `strata-vision-hip`, плюс `tuning/gfx1100-hipblaslt-100500.txt` |
| ⇒ | это сборка **прежнего** пина `4f07a6b1`. **[0.2.40-era]** Эбилд тогда был переставлен на `715c2c3b…` (`PATCH_PV="0.2.40"` тогдашняя `:257`) ⇒ следующий merge должен был дать каталог `0.1.92-linux-x86_64-hip-rx7900`: имя строится из `ENGINE_PV`, который вычитывается из `engine/CMakeLists.txt:13` (`ebuild:1002`, `:1342-1346`). **[live-ebuild]** с `69a0eec` пина нет вовсе: live-9999 чекаутит HEAD `main` (`strata-9999.ebuild:322-324`), `ENGINE_PV` перечитывается из клона (`:1110`), и следующий merge даст каталог по версии этого HEAD — на замере 2026-12-24 это `0.1.93-linux-x86_64-hip-rx7900` (10.12). На диске по-прежнему сборка `4f07a6b1`: merge не запускался |
| лестница `ENGINE_PV` | `0.2.28 → 0.1.75.0` · `0.2.29 → 0.1.77` · `0.2.32 → 0.1.81` · прежний пин `4f07a6b1` → `0.1.83` · **`0.2.40` (и прежний пин `715c2c3b…`) → `0.1.92`** (везде — `engine/CMakeLists.txt:13 project(strata VERSION …)`). **[live-ebuild]** `9999` в этой лестнице не стоит: его версия = `project(… VERSION …)` из HEAD `main` на момент merge; raw-замер HEAD (`curl …/main/engine/CMakeLists.txt`, 2026-12-24) даёт `:13` = **0.1.93** ⇒ live ≠ фиксированная версия и live ≠ `0.2.40` (10.12). Подпроект inkling не синхронен: `engine/src/inkling2/CMakeLists.txt:5` = `0.1.83` (был `0.1.81`) |
| расход с карточкой релиза | в теле релиза v0.2.40 бейдж «eng **0.1.91** / ctl 0.1.92». Источник истины упаковки — `project(… VERSION …)`, то есть **0.1.92**; расхождение зафиксировано в шапке эбилда (`strata-0.2.40.ebuild:23`) и остаётся необъяснённым (версию Control из дерева подтвердить нельзя: top-level-каталога/`CMakeLists` для Control в дереве нет) |
| Control | ставится не пакетом, а терминалом из фида. Стор: `~/.local/share/strata/components/control/{0.1.75.2, 0.1.92}`, `active.json` → **0.1.92**. Все упоминания `0.1.74.4` / `0.1.75.2` / `0.1.78` в разделах 1–7 — история |
| стор движка сегодня | `~/.local/share/strata/components/engine/`: симлинк `0.1.83-linux-x86_64-hip-rx7900` → в `/usr` (живой), плюс feed-каталоги `0.1.84-…` и `0.1.91-…`. **Golden-каталог `0.1.73-linux-x86_64-hip-rx7900` из стора удалён** ⇒ советы «не удалять 0.1.73» (4.3) и эталон раздела 1 больше не действуют |
| shape-компоненты | в сторе есть feed-компонент `components/shapes/q4_lite/engine/0.1.76-linux-x86_64-hip-rx7900/` (`id strata-q4-lite`, `shape q4_lite`, `files[]` = 592). Наш пакет shape-каталогов по-прежнему **не** ставит (`package_engine.py --out …/components/engine`, без `--shape`) |
| эбилды оверлея | `sci-misc/strata/strata-{0.2.28,0.2.29,0.2.32,0.2.40,9999}.ebuild` — пять, прунинга не было. `Manifest` — **[live-ebuild] 4 DIST-строки** (`0.2.28/0.2.29/0.2.32/0.2.40`), `AUX` нет (`thin-manifests`): у `9999` source-DISTFILE нет, дерево приносит `git-r3` (10.12). `files/` — три пары исторических патчей (`0.2.28/0.2.29/0.2.32`) + `strata-0.2.40-{disable-updater,wmma-bf16}.patch` + `strata-launcher.in`; новых `files/strata-9999-*.patch` не понадобилось |
| `IUSE` актуального эбилда | `strata-0.2.40.ebuild:320` = `build-online cuda desktop hip +model-flashnext model-q4lite hy4 +inkling ling32 old-cpu +python test tui +vision` (`REQUIRED_USE` `:328`, `RESTRICT` `:341`). У 9999 набор тот же: `IUSE` `:385`, `REQUIRED_USE` `:393`, `RESTRICT` `:419` (якоря перечитаны после перехода на `git-r3`; прежние `:348/:356/:375` больше не существуют) |

### 10.2 CMake-опции: `option(STRATA_*)` 52 → 63 и наши 26 `-D`

- Метод — regex `^[ \t]*option(STRATA_[A-Z0-9_]+` по всем `CMakeLists.txt`+`*.cmake` дерева:
  **52 имени в 0.2.32 → 63 в 0.2.40**, удалённых **0**, дрейф дефолтов 6 — «ложный» (к главным
  объявлениям добавились дубли в новых подпроектах). Все 11 новых не дают ни чего полезного на
  Linux+HIP и не должны попасть в `-D`: `STRATA_BUILD_DSV41` (`engine/CMakeLists.txt:1443`),
  `STRATA_BUILD_NEMOCHONK` (:1419), `STRATA_BUILD_NEMOCHONK_PACK` (:1376), `STRATA_BUILD_GLIMMER`
  (:1433), `STRATA_BUILD_MUSE_GLIMMER` (:1429), `STRATA_CPU_OPT_ZNVER3` (:171 — тюнинг под Zen 3,
  мы znver4), `STRATA_HIP_PP890_GFX1103` (`engine/cmake/backends/hip.cmake:52` — HIP, но только
  gfx1103), `STRATA_BUILD_DS4_METAL` (`engine/metal/CMakeLists.txt:303`), `STRATA_ENABLE_METAL`
  (`engine/src/glimmer/CMakeLists.txt:49`), `STRATA_ENABLE_MOE_PROVIDER`
  (`engine/cmake/backends/cuda.cmake:355`), `STRATA_GLIMMER_AVX2` (`engine/src/glimmer/CMakeLists.txt:223`).
- Сдвиг якорей в `engine/CMakeLists.txt`, которые эбилд цитирует в комментариях (смысл не менялся):
  `STRATA_ENABLE_SYCL :30` · `STRATA_ENABLE_CUDA :97` · `STRATA_HIP_GFX906 :103` ·
  `STRATA_ENABLE_HIP :110` · `STRATA_AMD_COMMUNITY_TUNING :116` · `STRATA_Q6K_EXPERTS :166` ·
  `STRATA_BUILD_CONVERSATION_TESTS :200` · `STRATA_WERROR :201` · `STRATA_NATIVE_EXPERTS :204` ·
  `STRATA_OWN_CPU_QUANT :210` · `STRATA_WINDOW_MAX_T` (cache) `:128`, **список значений расширен до
  128** (`:129-131`), правило `auto` — блок `:134-158` · `STRATA_BUILD_SPLIT :1283` ·
  `STRATA_BUILD_LING32 :1291` · `STRATA_BUILD_HY4 :1298` · `STRATA_BUILD_INKLING` `:1368` /
  `INKLING2` `:1369` · inkling HIP-подпроект `engine/src/inkling2/CMakeLists.txt:243`.
- **Наши 26 `-DSTRATA_*` живы все** и раскладываются так (замер позиции C на реальном `cmake -C` +
  мой перечёт эбилда): **19** — engine-пас (`strata-0.2.40.ebuild:630-711`; в
  `engine_build/CMakeCache.txt` отсутствующих имён 0, расхождений значения 0), **6**
  `STRATA_VISION_*` — **второй** CMake-пас `terminal/tools/vision` (`ebuild:812-845`, опции
  `terminal/tools/vision/CMakeLists.txt:26-30`), **1** `STRATA_ISA_FLOOR` — только при
  `USE=old-cpu` (`ebuild:737`; `vision/CMakeLists.txt:53`; у этой машины флаг выключен).
  Статический `grep -o -- '-DSTRATA_'` по эбилду даёт 27 токенов, но один из них — комментарий про
  `-DSTRATA_GGML_DIR` (`:156`): ggml-distfile в поставке нет, аргумент не передаётся.
- `STRATA_HIP_WAVE32_KERNELS`: **дефолт OFF**, якорь сдвинулся `hip_backend.cmake:117` (0.2.32) →
  `:145` (0.2.40), формулировка дословно та же («opt-in; OFF keeps upstream's kernels»), апстрим по
  прежнему пишет «NOT yet proven bitwise equal on every card» (`:144`), цифры — только RDNA2.
  Сосед `STRATA_HIP_WAVE32_GFX103` ON (`:152`) — это gfx103x, нас не касается. Валидированный список
  arch не изменился (`hip_backend.cmake:13`: `gfx1100 gfx1103 gfx1151 gfx1201`). **A/B на gfx1100 не
  сделан, бит-экзактность не доказана** → только отдельный USE и поштучный замер.

### 10.3 Env-имена: единый счёт и что он говорит

- Канон счёта (позиция A): уникальные **литералы** `"STRATA_*"` с `grep -o`,
  `--exclude=tests --exclude=*_test* --exclude=*/test/*` (только `getenv(...)` считает хуже):
  **2880** в 0.2.32 · **2926** на пине `4f07a6b1` · **3260** в 0.2.40 (к 0.2.32: **+385 / −5**).
  Мой пересчёт того же метода по тем же деревьям (исключения заданы чуть иначе — только по имени файла,
  без `*/test/*`) даёт **2841 → 3218**, то есть дельта та же (+377), а абсолютное число
  метод-зависимо: в доке держим базис позиции A и не держим никаких номерных списков имён.
- Пять «удалённых» имени — не движок: `STRATA_CI_CACHE`, `STRATA_PKG`, `STRATA_RESULTS`,
  `STRATA_SRC` (были в `.github/**`) и `STRATA_SYCL_Q4LITE_EXE` (`terminal/tools/**`). Движковых
  удалений — 0, переименований — 0.
- «228 имён удалено» из прежних черновиков — **артефакт метода**, а не факт: чтение env переехало на
  реестр `::strata::program::RuntimeConfig::value("STRATA_X")` (уникальных имён в этой форме:
  **0 в 0.2.32 → 360 в 0.2.40**) плюс таблицы дефолтов (`engine/src/core/nv_defaults.cpp`, напр.
  `:365 {"STRATA_SCORES_THREAD", "1"}`).
- **Все прежние номерные списки env-имён и комментарии-якоря требуют перечитывания**: сдвиги вида
  `:199→:201`, `:1060→:1283`, `:1145→:1368` (в `engine/CMakeLists.txt`) молча делают якорь
  несуществующим или указывающим на другое. Ниже перечитаны заново только те якоря, которые здесь стоят.

### 10.4 Дефолты движка на нашей карте (то, что раньше называли «24 gfx11-дефолта»)

- Таблицы arch-дефолтов дискретного RDNA3 — `engine/include/strata/core/gfx11_extra.hpp`;
  применяет их блок `engine/src/core/arch_defaults.cpp:391-445` при `!integrated` (`:397`) для
  gfx1100.
- **На 0.2.40 это 26 exact + 13 wmma = 39** переключателей, включённых по умолчанию на Linux
  (в 0.2.32/пине было 24 + 12 = 36; формулировка «24 gfx11-дефолта» устарела дважды).
  exact — `gfx11_extra.hpp:41-86` (26 безусловных + 1 только-Windows
  `STRATA_VERIFY_ASYNC_LAUNCH`, `:40,:43`; новых к 0.2.40 два — `STRATA_ATTN_V3`, `STRATA_SELECT_LONG`);
  wmma — `:96-116` (13; новый — `STRATA_PF_HCDOWN`, `:106`).
- **`+9 parallel` применяются только при реальном `--batch` / `--slots ≥ 2`**
  (`gfx11_extra.hpp:124-139`, ранний возврат `:127`). В `strata-iq3_s.json` ни `--batch`, ни
  `--slots` нет ⇒ на этой машине девять parallel-ключей **не** применяются.
- Вырубка: `STRATA_GFX11_DEFAULTS=0` — все наборы RDNA3 (`gfx11_extra.hpp:29`),
  `STRATA_GFX11_WMMA_DEFAULTS=0` — только wmma-набор (`:35`). Лог-строки для сверки:
  `arch_defaults.cpp:405` («%zu exact speed switches on by default»), `:420` («%zu matrix-core
  prompt & MoE switches»), `:441` («exact parallel-request switches on for %d batch slots»).
  Отдельный `STRATA_SPEC_COST` (`gfx11_extra.hpp:151-159`) ставится лишь при
  `STRATA_Q4_OPT && STRATA_USE_HIP`, то есть в q4_lite-сборке, а не в нашей `flash_next`.
- **Дефолт `STRATA_WATCHDOG_S` = 60 с**, а не 120:
  `engine/src/program/generate.cpp:21678` (`watchdog_seconds(RuntimeConfig::value("STRATA_WATCHDOG_S"), 60, …)`),
  `=0` выключает watchdog (комментарий `:21673`). В `~/.local/share/strata/install/strata-iq3_s.json`
  блок env и сегодня ставит `"STRATA_WATCHDOG_S": "120"` ⇒ строка раздела 5.1.4 («в run-config
  стоит 120») верна, но 120 — это **значение пользователя**, а не дефолт движка.

### 10.5 Кандидаты на A/B под эту машину (RX 7900 XTX / gfx1100 / 24 ГиБ / ROCm 10.2 / znver4)

**Каждая строка — находка по коду, не измерено на этой карте.** Включать по одному флагу,
фиксировать ttft/decode и golden top-1/KL (список восьмерых прежних позиций жив, якоря перечитаны).

| переключатель | якорь 0.2.40 | оговорка |
|---|---|---|
| `STRATA_KV_HOST_LAZY=1` | `engine/src/core/layer.cpp:759-762` | Linux-only |
| `STRATA_KV_HOST_SHRINK=1` | `core/layer.cpp:1213-1216` | только вместе с lazy |
| `STRATA_EVICT_VRAM_PAGE_CACHE=auto` | `engine/src/program/generate.cpp:16258,16264` | читается через `RuntimeConfig`, не `getenv` |
| `STRATA_PREFIX_AUTO_CKPT=1` | `generate.cpp:31707` | мерить ttft (шум в первом токене) |
| `STRATA_IQ3_SH9=1` | `engine/src/kernels/cuda/iq_kernels.cu:9020` | сдвиг bit — фиксировать golden |
| `STRATA_KV_STREAM_FAST=1` | `engine/src/kernels/cuda/kv_stream.cu:262,272` | апстрим: «0-ULP bitwise exact» (`:262`) |
| `STRATA_MTP_2TIER_VOCAB=1` | `engine/src/core/mtp.cpp:142-146`, использование `:1595`; «has no effect» без установленного подрепа vocab — `:1630` | единственный живой из MTP-блока на HIP |
| `STRATA_HIP_MMVQ_IL=1` | `engine/src/kernels/cuda/native_mmvq.cu:6755,6924` | для IQ3 ожидается инертен |
| **`STRATA_IQ3S_GATHER=0` (новый)** | `engine/src/quant/x86/dot_avx2.cpp:421-427` (гет `:425`) | дефолт = `caps().avx_vnni` (наш znver4 его даёт), апстрим: gather медленнее GPR-загрузок на Zen 2/3/4 (`:421-422`); это CPU-путь |
| **`STRATA_IQ512_DOWN=1` (+`_MIN`) (новый)** | `engine/src/kernels/cpu/native_expert.cpp:991-995` | требует AVX-512 (`cpu_avx512_ok()` `:994`); `=1` заявлен bit-exact с ggml-cpu, `=2` — нет |
| **`STRATA_MMVQ_WIDE_EXACT=1` (новый)** | `engine/src/kernels/cuda/native_mmvq.cu:2783-2784` (режимы `:2777-2781`) | bit-exact wide-MMVQ для Q4K/Q5K/Q6K/IQ4XS (актуально для UD-Q4_K_XL), дефолт выкл |
| `-DSTRATA_HIP_WAVE32_KERNELS=ON` | `engine/cmake/hip_backend.cmake:145` | только с отдельным USE; см. 10.2 |

### 10.6 Стоп-лист: что на этой карте даёт заведомо пустой или вредный замер

- **`STRATA_RDNA23=1` / `STRATA_RDNA23_EXACT`** — флаги читаются в
  `engine/include/strata/core/rdna23_opt.hpp:44`/`:52`, а гейт карты — `:85-91`:gfx1100 **и**
  `multiProcessorCount ∈ {42,84}` **и** VRAM 18–22 ГиБ **и** имя с «7900 XT» без «7900 XTX».
  У 7900 XTX (24 ГиБ) не проходят потолок VRAM и имя. Новое в 0.2.40 — карта `Rx7900Gre`
  (`:94-99`, gfx1100, mp 40/80, 14–18 ГиБ, #10593): это **не** наша карта.
- **Семья `STRATA_KQP_AMD_*` целиком**: мастер-гейты `STRATA_KQP_R9700`
  (`engine/include/strata/core/kqp_amd.hpp:61-63` — gfx1201, ≥28 ГиБ, 64/32 CU) и `STRATA_KQP_STRIX`
  (`:66-68` — gfx1151 integrated); сами флаги `:77-78`, `:106-108`. Для чужой карты сообщение
  `… running stock path` печатается **только если пользователь явно запросил** `STRATA_KQP_R9700`
  (`:127-133`).
- **PP890 / MMVQ_WAVE_R / Q4S_RDNA2**: `STRATA_PP890_*` — gfx1103/gfx1150
  (`terminal/data/settings-register.json:67671`), `STRATA_MMVQ_WAVE_R` — «wave64 GEMV on gfx906»
  (`:54806`), `STRATA_Q4S_RDNA2_SDOT4` — RDNA2 gfx103x (`:73587`).
- **MTP-трио и `STRATA_GDN_PIPE_T8` — CUDA-only, на HIP не компилируются**: гейт
  `#if !defined(STRATA_USE_HIP) && !defined(STRATA_GPU_METAL) && defined(CUDART_VERSION)` —
  `engine/src/core/mtp.cpp:149`, внутри `STRATA_MTP_DUAL_STREAM` `:152`,
  `STRATA_MTP_FAST_PROB_SAMPLE` `:159`, `STRATA_MTP_COND_GRAPH` `:167`;
  `STRATA_GDN_PIPE_T8` — `engine/src/kernels/cuda/verify_kernels.cu:2576` под
  `#if !defined(__HIPCC__) && STRATA_VERIFY_MAX_T >= 8` (`:2569`, комментарий «opt-in, CUDA sm_80+» `:2571`).
- **`STRATA_HIPBLASLT_TABLE=on` обязателен**: `terminal/strata_control/hipblaslt_tuning.py:29`
  (`SWITCH`), `:34` (`AUTO_USES_TABLE = False`), `:37` (`AUTO_ARCHS = ("gfx1151","gfx1150","gfx1103")` —
  **gfx1100 нет и в 0.2.32, и в 0.2.40**), правило отказа в `resolve()` `:253`; движковый сайт —
  `engine/src/prefill/gemm.cu:543`, строка лога «hipBLASLt tuning enabled» — `gemm.cu:652`.
- **`STRATA_PF_GEMM` из `/etc/environment` убирать**: движок ставит сам — он входит в wmma-набор
  arch-дефолтов (`engine/include/strata/core/gfx11_extra.hpp:105 {"STRATA_PF_GEMM", "1"}`), а
  читается в `engine/src/prefill/gemm.cu:1931` и `:2211` (там же условие `STRATA_PF_PAD` —
  `prefill.cpp:1278`). Прежний якорь `prefill.cpp:1106` (раздел 5.1.4) в 0.2.40 относится к
  `STRATA_PF_SWITCH_MIN_T` (`prefill.cpp:1111-1113`).
- **`HSA_USERPTR_FOR_PAGED_MEM` недействителен на ROCm 10.2**: перечитано заново — в
  `/usr/lib64/libhsa-runtime64.so.1.21.0` строк `HSA_USERPTR_FOR_PAGED_MEM` **0**, `HSA_ENABLE_SDMA` —
  5. Апстрим при этом по-прежнему советует переменную (`docs/AMD_HIP.md:421,435,439`,
  `docs/TROUBLESHOOTING.md:361`) — сообщения про R9700/ROCm 7.2 и RX 6800, не про нашу сборку.
  Переменная до сих пор лежит в блоке env устаревшего run-config'а `strata-iq3_s.json` — удаления
  из `/etc/environment` мало.
- **Движок не перезатирает значения пользователя**: `set_default_env` возвращает, если переменная уже
  стоит (`engine/src/program/generate.cpp:5601`), а `set_rdna23_env(name, val, user_was_set)`
  выходит при `user_was_set` (`:5609-5610`) — потому и правдиво, что дефолты arch-таблиц «your value
  is kept» (`arch_defaults.cpp:405`).

### 10.7 Снято апстримом: `STRATA_QWEN4_ON_MAIN` (0.2.34) и прежний вывод про Qwen4

- Флаг **удалён в 0.2.34**: в `terminal/strata_control/qwen4_family.py:65-67` имя оставлено только
  как маркер (`QWEN4_ON_MAIN_ENV = "STRATA_QWEN4_ON_MAIN"`, «RETIRED (0.2.34): no code reads it any
  more»); docstring `qwen4_on_main_enabled()` `:242` — «no switch sends a tier there
  (STRATA_QWEN4_ON_MAIN is retired, 0.2.34)», а `main_route_default()` `:231` игнорирует прежние
  аргументы fit/RAM/класс-карты. В `engine/**` дерева 0.2.40 совпадений по имени — **0** (в 0.2.32
  сайты были в `terminal/setup.py`, `terminal/serve/qwen4_kind.py`, тестах).
- `QWEN4_HIP_MAIN_CLASSES` `:224-228` включает `gfx1100` (`"gfx11": ("gfx1100","gfx1101","gfx1102","gfx1150","gfx1151")`, `:226`) ⇒ route на HIP всегда идёт на main-движок.
- **Честная формулировка вместо прежней.** Прежний вывод «Qwen4-35B-A3B не стартует, потому что
  эбилд не ставит shape-компонент `q4_lite`» к 0.2.40 **не активен**:route выбран по коду Control и
  ведёт на main-движок, а shape-компоненты для этой модели больше не нужны. Что верно и сегодня:
  наш эбилд по-прежнему ставит **один** компонент `engine` и shape-каталогов
  `components/shapes/…` не создаёт; `USE=model-q4lite` по-прежнему даёт
  `-DSTRATA_GEOMETRY=q4_lite` (`strata-0.2.40.ebuild:703`) и остаётся решением владельца (для
  компилируемой геометрии, а не для маршрута). Единственный случай, где Control ещё смотрит на
  q4-lite — сохранённый run-config, который сам называет `strata-q4-lite` (`saved_q4lite`, `:245-247`).
- Раздел 5.1.3 («`USE=model-flashnext`/`model-q4lite`») потому и остаётся про геометрию сборки, а не
  про «запустится ли Qwen4».

### 10.8 Feed и обновления: что делает наш `disable-updater`

- Патч `sci-misc/strata/files/strata-0.2.40-disable-updater.patch` обнуляет
  `DEFAULT_FEED` (`terminal/strata_cli/update_cmd.py:36` → `DEFAULT_FEED = ""`) и
  `endpoints` tauri-приложения (`app/desktop/src-tauri/tauri.conf.json:69` → `[]`).
- Следствие шире, чем «нет самообновления приложения»: с пустым дефолтным фидом не работают и
  feed-пути установки/докачки компонентов (движок, shape-движок, Control) —
  `terminal/setup.py:10644`, `:12988`, `terminal/strata_cli/launch/runner.py:1606`, `:1789`.
  **Новый движок = только пересборка пакета оверлея.**
- Обход, если фид всё-таки нужен, — **не снятие патча**, а явный подписанный источник:
  `STRATA_UPDATE_FEED=<URL>` (`update_cmd.py:37 ENV_FEED`; ключи доверия `update_keys.json` /
  `STRATA_UPDATE_TRUSTED_KEYS`) либо `--feed` у `setup.py`/launch.

### 10.9 Две строки в таблицу раздела 8 (актуальные блокеры 0.2.40)

| # | Что непроверено / блокер | Кто проверяет | Первая команда (только владелец) |
|---|---|---|---|
| 10 | **`=sci-misc/strata-0.2.40` при `USE=desktop` падал на `unpack`** (замер позиции C): distfile v0.2.40 несёт битый `Cargo.lock` (`time-macros 0.2.33` с чексуммой 0.2.32 — `app/desktop/src-tauri/Cargo.lock:4264-4267`), `cargo vendor --locked` = rc=101. В рабочем дереве эбилд уже лечится также, как `9999`: попытка `--locked`, при отказе ewarn + повтор без него (`strata-0.2.40.ebuild:926-942`, порог «вендорилось >100 каталогов» `:943-946`; у `9999` после `69a0eec` якоря сдвинулись: `--locked` `:1041`, ewarn `:1045-1046`, повтор `:1047-1054`, порог `>100` `:1056-1059`, `einfo` `:1060` (прежде `:954-970`). Тот же битый lock жив и на HEAD `main`: на live-клоне `cargo vendor --locked` отказал, повтор без `--locked` вендорил **525** каталогов — след в `…/ses_d599c0fe7ffesW4iq0ifAD34FL/scratch/phases.log:140-142`). Офлайн-путь требует строки в `SRC_URI`: фаза видит только зеркало `${T}/../distdir`, собираемое из `SRC_URI`, поэтому архив `strata-desktop-0.2.40-crates.tar.xz`, просто положенный в `DISTDIR`, фаза не находит | владелец | `ebuild merge`, затем `qlist sci-misc/strata \| grep components/engine` |
| 11 | **Счётчик `tools/*.py` после merge** (ожидание для 0.2.40 — 50: 48 closure-имён + `chat.py` + `highlight.py`; у установленной сейчас сборки от прежнего пина `4f07a6b1` — 47) | владелец | `equery f sci-misc/strata \| grep -c '^/usr/lib64/strata/tools/.*[.]py$'` |
| 12 | **[live-ebuild] live-`9999` после `69a0eec`: compile/merge не проверялись.** Прогнаны rc=0 только `manifest` и `clean`/`setup`/`unpack`/`prepare`/`configure` на клоне HEAD `main`; `src_compile`/`src_install` не запускались ⇒ стейджинг `BUILD.json`/`--build-id`/`COMMIT`, RUNPATH-гард, `SYSTEM-LIBS.txt`, счётчик `tools/*.py`, `vision_archs` не доказаны; live-путь при `USE=-desktop`/без `build-online` не прогонялся | владелец | `emerge -1 =sci-misc/strata-9999::sokol08-overlay` (сеть нужна всегда: `git-r3` даёт свойство `live`) |
| 13 | **merge `0.2.40` падал в `src_compile` на `unknown target 'strata-load'`** — список целей эбилда против апстрим-гейта тест-программ (#6731). Залечено в `c7c5114`, но **повторный merge после фикса не выполнялся**; состав `/usr/bin` после merge меняется (тройки `strata-load`/`-concurrent`/`-overlap` без `USE=test` больше нет). Разбор, якоря и статус — **10.13** | владелец | `emerge -1 =sci-misc/strata-0.2.40::sokol08-overlay` при профиле владельца (`test` выключен), затем `equery f sci-misc/strata \| grep '^/usr/bin/strata'` — без этой тройки |

### 10.10 Сверка раздела 5.1.4 (`/etc/environment`) по дереву 0.2.40

Шесть оставленных тогда строк читает и сегодня; якоря перечитаны (слева — что писал раздел, справа —
0.2.40):

| строка | якорь 0.2.32-era в разделе | якорь 0.2.40 | вердикт |
|---|---|---|---|
| `STRATA_HIPBLASLT_TABLE=on` | `gemm.cu:289-350` | `gemm.cu:543` (чтение), `:652` (лог) | оставить — единственный способ на gfx1100 (10.6) |
| `STRATA_PF_GEMM=1` | `prefill.cpp:1106` | `prefill.cpp:1111-1113` — это уже `STRATA_PF_SWITCH_MIN_T`; сам `PF_GEMM` читается `gemm.cu:1931`/`:2211` и ставится движком (`gfx11_extra.hpp:105`) | **убрать из `/etc/environment`** (избыточно) |
| `STRATA_PF_SWITCH_MIN_T=4096` | `prefill.cpp:1018` | `prefill.cpp:1111-1113` (дефолт 0) | оставить |
| `STRATA_SCORES_THREAD=1` | `qsa_scores_gfx1100_parity.cpp:130` | тот же номер; плюс таблица `nv_defaults.cpp:365` и комментарий `qsa_select.cu:4283` | оставить |
| `STRATA_GDN_CHUNKED=1` | `prefill/kernels.cu:1323` | `prefill/kernels.cu:2081`, `:2093`, `:2625-2628` | оставить (opt-in на gfx11) |
| `STRATA_IO_THREADS=32` | `platform/direct_file.cpp:64` | тот же номер; комментарий `:61` (Linux 16) | оставить |
| `STRATA_WATCHDOG_S` (снята) | «в run-config 120» | дефолт движка **60 с** (`generate.cpp:21678`), run-config и сегодня `120` | держать в run-config, не в env |
| `HSA_USERPTR_FOR_PAGED_MEM` (снята из env) | «мертва в ROCm 10.2» | подтверждено: 0 строк в `libhsa-runtime64.so.1.21.0`; **но** запись осталась в env-блоке `strata-iq3_s.json` | вычистить из run-config |

### 10.11 Источники позиции D

Деревья `Strata-0.2.40` / `Strata-0.2.32` / `Strata-4f07a6b1` (пути в шапке раздела) — это деревья
**релиза и прежних пинов**; к `9999` после `69a0eec` отношения не имеют (тот берёт дерево из `git-r3`).
Файлы пакета
`sci-misc/strata/{strata-0.2.40,strata-9999}.ebuild`, `files/strata-0.2.40-*.patch` (в рабочем дереве
— незакоммиченные правки позиции B, читались без правок), файловая система машины
(`/usr/lib64/strata/components/**`, `~/.local/share/strata/components/**`,
`~/.local/share/strata/install/strata-iq3_s.json`, `/usr/lib64/libhsa-runtime64.so.1.21.0`),
артефакты линии: `.opencode/taskflow/ses_d5a24178bffeFTg5pJ3wG9A3Tc/scratch/facts/01-drift.md`
(позиция A), `.opencode/taskflow/ses_d59e84b04ffem2coBFW5LLpabf/report/summary.md` +
`scratch/raw/{dashd-0240.txt,cargo-vendor-evidence.md,required-use-matrix.txt}` (позиция C),
`.opencode/taskflow/ses_d5a0aa255ffe2auPYBMbwHXZ6x/report/summary.md` (позиция B).
**[live-ebuild]** живые артефакты live-замера (позиция E):
`.opencode/taskflow/ses_d599c0fe7ffesW4iq0ifAD34FL/report/summary.md` и её `scratch/` — `phases.log`
(фазы live-клона), `logs/cargo-vendor{,-nolock}.log`, `clone-main.log` (`git ls-remote --symref`);
raw-замер HEAD: `curl https://raw.githubusercontent.com/Niko1221/Strata/main/engine/CMakeLists.txt`
(2026-12-24).

### 10.12 live на `git-r3`: `9999` больше не snapshot-пinned (`69a0eec`, позиция F)

Факты подраздела — из `sci-misc/strata/strata-9999.ebuild` (после `69a0eec`, +238/−144),
`sci-misc/strata/Manifest` (4 DIST-строки) и логов live-фаз позиции E. Якоря — из **текущего** файла:
`strata-9999.ebuild:286`, `:257`, `:954-970`, `:348/:356/:375` после правки не существуют.

| предмет | факт (якорь — `strata-9999.ebuild`, перечитан 2026-12-24) |
|---|---|
| механизм live | `inherit … git-r3 …` `:344`; `EGIT_REPO_URI="${REPO}.git"` `:322` (`REPO` `:281`), `EGIT_BRANCH="main"` `:323`, `EGIT_SUBMODULES=()` `:324`; `src_unpack` `:945` зовёт `git-r3_src_unpack` `:951`, затем `cargo_src_unpack` `:952`; явного `S=` нет (комментарий `:369-370`) — чекаут в `${WORKDIR}/${P}` |
| пина нет | `EGIT_COMMIT`/`EGIT_TAG`/`STRATA_LIVE_PIN` в эбилде отсутствуют (grep по файлу пуст), escape-hatch сознательно не сделан — правило записано в `:309-311`. `EGIT_CLONE_TYPE`/`EGIT_MIN_CLONE_TYPE` не выставлены (`:296-300`): дефолты eclass'а `single`/`shallow` нас устраивают |
| source-DIST | `SRC_URI` = только `${CARGO_CRATE_URIS}` (`:366-368`, `CRATES` пуст) ⇒ в `Manifest` **4 DIST-строки** (`0.2.28/0.2.29/0.2.32/0.2.40`), у `9999` их нет. Закешированный `strata-9999.tar.gz` в DISTDIR (и в `~/.cache/strata-distfiles/`) осиротел: Manifest его не знает, фаза не ищет |
| идентификация дерева | `strata_tree_commit()` = `git -C "${S}" rev-parse HEAD` → `${STRATA_TREE_COMMIT}` (`:536-543`, значение `:542`); спрашивается один раз на фазу (фазы — отдельные процессы bash). Кормит те же три места, что и релиз: `BUILD.json "source"` (`:1509`, `:1581`), `--build-id` упаковщика (`:1620`), Control-стейджинг `local -x STRATA_COMMIT` → файл `COMMIT` (`:1290-1291`). След реально собранного дерева = sha в `BUILD.json`/`COMMIT`/логе merge, **не** в `Manifest` |
| версия live | `ENGINE_PV` перечитывается из клона: `src_prepare` `:1110-1113`, `src_install` `:1454-1458`. На HEAD `main` это **0.1.93** (raw-замер `engine/CMakeLists.txt:13 project(strata VERSION 0.1.93 LANGUAGES CXX)`, curl HEAD `main` 2026-12-24) против **0.1.92** у `0.2.40`. Локального дерева `main` в оверлее нет ⇒ строчки «где это в дереве» для live не указывается, только источник замера |
| HEAD ≠ тег | `git ls-remote --symref` → `ref: refs/heads/main` + `b931c30634583e5db46bb8ef95433b13d588c249` (2026-12-24; сам коммит 2026-12-23T20:05+01:00). HEAD `main` **впереди** тега `v0.2.40` = `715c2c3b1d19d4b87b1a930e20a3286d25765d11` ⇒ «`9999` и `0.2.40` — одно дерево» неверно (шапка эбилда `:53-56`, `:50-58`) |
| обновление live | правка эбилда и `ebuild manifest` больше **не нужны**: достаточно `emerge -1 =sci-misc/strata-9999::sokol08-overlay`. Цена называется прямо: live не воспроизводим — другая машина или другой день = другое дерево, сломанный `main` = падающий emerge. Релиз по-прежнему обновляется новым эбилдом + patience-проверками |
| прецедент хрупкости | битый `app/desktop/src-tauri/Cargo.lock` (`time-macros 0.2.33` с чексуммой 0.2.32) жив и на HEAD `main`: `cargo vendor --locked` = rc=101 (`logs/cargo-vendor.log`), повтор без `--locked` (`:1047-1054`) вендорил **525** каталогов, `>100`-guard `:1056-1059` пройден (`phases.log:140-142`). Тот же путь в релизном эбилде — `strata-0.2.40.ebuild:926-946` |
| сеть | `git-r3` сам добавляет свойство `live` (`PROPERTIES+=" live"`, комментарий `:301-304`), portage по нему открывает сеть в `unpack` ⇒ **клону сеть нужна всегда**, не только при `USE=build-online` (комментарий `:406-418`). `RESTRICT` `:419` и `PROPERTIES` руками не правились; `mirror` для `9999` инертен (нет source-DISTFILE). `build-online` по-прежнему нужен для npm-шага `src_compile` и для вендоринга краитов (`REQUIRED_USE desktop? ( build-online )`) |
| зависимости | `BDEPEND=` `:493` содержит `dev-vcs/git[curl]` `:494` — назван явно, потому что собственная строка `git-r3` (`>=dev-vcs/git-1.8.2.1[curl]`) простая и нашим присваиванием затирается (комментарий `:487-489`) |
| патчи | `PATCH_PV="0.2.40"` `:279` — та же пара `files/strata-0.2.40-{disable-updater,wmma-bf16}.patch`, что у релиза. На клоне HEAD `main` `b931c306…`: `patch -p1 --dry-run -F0` → rc=0, только `checking file`-строки, ни fuzz'а ни offset'а (замер зафиксирован в `:266-270`). В дереве после `prepare` (grep'ы позиции E): `terminal/strata_cli/update_cmd.py:36` → `DEFAULT_FEED = ""`, `app/desktop/src-tauri/tauri.conf.json:69` → `"endpoints": []`, `engine/src/prefill/wmma_gemm.cu:508` → `typedef short hb16 …`. `PATCHES` (`:526`) под guard'ом **не** подведён намеренно: разъезд якорей обязан уронить merge (`patch reject`), а не молча собрать не-запатченное дерево; wmma-патч — grep-guard `:1087-1088`, `eapply` `:1099`. Новых `files/strata-9999-*.patch` не понадобилось |
| правило на разъезд | зафиксировано в `:272-276`: когда ханк перестаёт ложиться — ребейз тела на это дерево, файл `files/strata-9999-disable-updater.patch` (AUX-записи в Manifest появятся сами), `PATCH_PV="${PV}"`, и в шапке нового файла — против какого коммита ребейз и где перечитаны якоря. Fuzz не ослабляется (`:277-278`) |

**Не проверено / не доказано** (граница ровно та, что не запускалось):

- `src_compile`/`src_install` на live не исполнялись ⇒ стейджинг `BUILD.json`, `--build-id` и файла
  `COMMIT` — следствие кода, а не наблюдение (sha живого дерева виден только в логе `unpack`:
  `* live tree: main at b931c306… (measured from the clone, not pinned)`, `phases.log:135`).
- compile/merge-слой целиком: RUNPATH-гард упаковщика, SONAME-список `SYSTEM-LIBS.txt`, счётчик
  `tools/*.py` (ожидание 50), ключи `vision_archs` в `BUILD.json` live-компонента.
- live-путь при `USE=-desktop` и при `USE=-build-online` (REQUIRED_USE вытесняет его из desktop) —
  фазами не покрыт; правило сети взято из кода portage, не из прогона.
- рантайм и любые A/B-замеры.

**Что проверено rc=0** (позиция E, `USE` как у установленного пакета): `ebuild --force … manifest`
(→ 4 DIST), затем `clean`/`setup`/`unpack`/`prepare`/`configure`: в `${S}` есть `.git`,
`git -C ${S} rev-parse HEAD` совпал с `ls-remote`, патчи применились в `prepare`, в `CMakeCache.txt`
`CMAKE_HIP_ARCHITECTURES:UNINITIALIZED=gfx1100`, `STRATA_ENABLE_HIP:BOOL=yes`,
`STRATA_ENABLE_CUDA:BOOL=no`, configure — «Generating done» (`phases.log:202`, `:246`).

### 10.13 Неудачный merge 0.2.40: список целей compile против гейта тест-программ (#6731)

Позиция G линии STRATA-BUILD-FIX, 2026-12-24. Правка — только этот док и
`docs/strata-engines-readiness.md`: пакет, `/etc`, git-индекс не трогались, `emerge`/фазы/компиляция
не запускались. Источники якорей называются в каждом пункте: лог падения, рабочие эбилды **после**
`c7c5114`, дерево тега `v0.2.40` (переразобрано приёмом `tar -xzOf <архив> <путь>` из архива релиза —
приём описан в `docs/registry/instruments.md`) и raw-`engine/cmake/strata_gpu_engine.cmake` тега
`v0.2.32` и HEAD `main` (curl, 2026-12-24).

Ниже `build.log:NNNN` - это снимок **той самой** неудавшейся попытки 2026-12-24: portage
перезаписывает `temp/build.log` на каждом прогоне, поэтому после повторного merge эти номера
строк перечитывать заново (или заранее сохранить копию: `cp /var/tmp/portage/sci-misc/strata-0.2.40/temp/build.log ~/strata-0.2.40-failed-build.log`).

- **Симптом (наблюдение, а не вывод).** Merge 2026-12-24 при профиле владельца (`build.log:4` — `USE`
  с `build-online desktop … hip … tui`, `test` **нет**; RX 7900 XTX/gfx1100, ROCm 10.2, `amdclang` из
  `rocm-llvm`) упал в `src_compile` **до первой компиляции HIP-исходника**: `build.log:1383` —
  `ninja -v -l0 -j14 strata-plan strata-gguf strata-dequant strata strata-device strata-load strata-concurrent strata-overlap`;
  первым и единственным шагом успел `VerifyGlobs.cmake` (`:1384`), затем
  `ninja: error: unknown target 'strata-load', did you mean 'strata-plan'?` (`:1385`) и
  `… failed (compile phase)` (`:1387`). Cargo/npm-проходы desktop-паса перед этим отработали,
  `configure` прошёл нормально — падал именно запрос целей.
- **Причина — наш список целей, а не код пакета и не wmma-патч.** Upstream #6731 перевёл
  `strata-load`, `strata-concurrent` и `strata-overlap` под `if(STRATA_BUILD_TESTS)`. В дереве `0.2.40`
  (`engine/cmake/strata_gpu_engine.cmake`): гейт открывается на `:31`, внутри него
  `add_executable(strata-load src/core/load_main.cpp)` `:32`, `strata-concurrent` `:35`,
  `strata-overlap` `:39`; `strata-device` остался **вне гейта** — `:23` (он в списке целей жив именно
  поэтому). Обоснование апстрима — комментарий `:26-28`: «#6731: these are test programs… and the
  release builds and the CI compile steps (the cuda-compile and hip-compile presets) say OFF». Наш
  эбилд при `USE=-test` конфигурирует `-DSTRATA_BUILD_TESTS=no` (`build.log:94` — команда `cmake`
  engine-паса; эхо `-- strata tests: OFF (STRATA_BUILD_TESTS=OFF)` — `:125`), поэтому этих трёх целей
  в build-графе нет, а прежняя строка `src_compile` их требовала.
- **Почему раньше собиралось, и почему `9999` упал бы так же.** В теге `v0.2.32` те же три объявления
  вынесены **без гейта**: `strata-load` `:28`, `strata-concurrent` `:31`, `strata-overlap` `:35`
  (`strata-device` и там `:23`) — эбилд `0.2.32` их честно собирал. На HEAD `main` (raw, 2026-12-24)
  картина как в `0.2.40`: комментарий `:26`, `if(STRATA_BUILD_TESTS)` `:31`, `add_executable` `:32`,
  `:35`, `:39` ⇒ live-эбилд на нынешнем HEAD падает идентично (в комментарии `9999` это записано —
  `strata-9999.ebuild:1155-1166`).
- **Как доказать без компиляции.** В `build.ninja` корректно сконфигурированного дерева
  (`${WORKDIR}/Strata-0.2.40/engine_build/build.ninja`, `STRATA_BUILD_TESTS:BOOL=no`) объявлены
  `strata`, `strata-dequant`, `strata-device`, `strata-gguf`, `strata-plan` (плюс `strata-inkling`,
  `strata-q36`, `strata-q36ref`, `strata-topo`) — и **ни одной** из тройки. Приём:
  `grep -oE '^build (strata[-a-z0-9]*):' build.ninja`. Граница честности: этот `build.ninja`
  позицией G **не перечитывался** — `${PF}` закрыт от стороннего читателя (`drwx------ portage`;
  на момент чтения o+x на `${PF}` был проставлен, `temp/build.log` читался, а `work/` — нет), так что
  список целей здесь — ранее зафиксированный замер (сообщение коммита `c7c5114`), а не новое наблюдение.
  Побочная ловушка того же приёма: `ninja -C <dir> -n <цель>` вне env фазы план не только показывает —
  он молча делает «Re-running CMake…» и пересобирает кэш тем, что осталось в кэже; читать
  `build.ninja` безопаснее.
- **Лечение — коммит `c7c5114`** (трогает ровно два эбилда; дерево апстрима не тронуто).
  `sci-misc/strata/strata-0.2.40.ebuild`: в `USE=-test` ветке `src_compile` hip-сборка просит
  `targets+=( strata strata-device )` (`:1064`; обоснование с явной ссылкой на
  `engine/cmake/strata_gpu_engine.cmake:23` и на цитату гейта — комментарий `:1045-1063`), а `dobin`
  этой тройки в `src_install` обёрнут в `if use test; then` (`:1093`, сами `dobin` — `:1098-1100`).
  Ветка `USE=test` (`:1034`) по-прежнему зовёт полный `cmake_src_compile` с `STRATA_BUILD_TESTS=ON`:
  там тройка и строится, и ставится. То же в `sci-misc/strata/strata-9999.ebuild`:
  `targets+=( strata strata-device )` (`:1167`), guard `dobin` — `:1196`, `dobin` тройки — `:1201-1203`.
- **Следствие для `/usr/bin` — раньше доки обещали иначе.** Пакет без `USE=test` больше **не** ставит
  `/usr/bin/strata-load`, `/usr/bin/strata-concurrent`, `/usr/bin/strata-overlap`. Наблюдение **до**
  фикса (чтение 2026-12-24, на диске ещё сборка прежнего пина):
  `equery f sci-misc/strata | grep '^/usr/bin/strata'` перечисляет `strata`, `strata-concurrent`,
  `strata-dequant`, `strata-desktop`, `strata-device`, `strata-gguf`, `strata-load`, `strata-overlap`,
  `strata-plan` — прежняя сборка тройку ставила. Значит чек-лист «после merge» ожидает `/usr/bin`
  **без** этой тройки (при `USE=test` — с ней): см. строку 13 таблицы 10.9 и (д.5)/(д.9) в
  `docs/strata-engines-readiness.md`.
- **Статус.** Причина и лечение известны, фикс закоммичен (`c7c5114`), но на момент написания
  подраздела **повторный merge/compile на этой карте не выполнялся**: фикс сборкой не подтверждён и
  за проверенный выдаваться не должен. Подтверждение — за владельцем (повтор `emerge` при своём
  профиле + команда сверки состава `/usr/bin` из строки 13 таблицы 10.9).

## 11. Ревизия под `0.2.44` (2026-12-27, волна STRATA-UPDATE-3)

Волна до последнего тега: **v0.2.44** (0.2.41–0.2.43 пропущены намеренно — как 0.2.40 пропускал
0.2.33..0.2.39 и хотфикс 0.2.36.1). Все старые эбилды в дереве (0.2.28/0.2.29/0.2.32/0.2.40),
прунинга не было до первого успешного merge новой. Правки — только файлы пакета и доки; full-emerge
не запускался (по рецепту достаточно фаз, см. 11.5).

### 11.1 Дерево и версионный фундамент

| предмет | факт на 2026-12-27 (чтение) |
|---|---|
| метка | `refs/tags/v0.2.44` = **`4e98756a51a61b88bac9acf56c0c78f8ae643e24`** (sha АННОТИРОВАННОГО ОБЪЕКТА — конвенция `STRATA_TAG_COMMIT`), опубликована 2026-12-25T19:16:59Z; `refs/tags/v0.2.44^{}` = `464a7bde8c67caf98a65a971fa8bc9856720941c` |
| идентичность деревьев **[снимок 10.1 перестал действовать]** | `v0.2.44^{}` **=` tip `refs/heads/main`** на 2026-12-27 (перечитано `git ls-remote`) ⇒ релизное дерево `strata-0.2.44.ebuild` и live-дерево `strata-9999.ebuild` снова **одно и то же** (как пара было, пока актуальным был v0.2.40/`715c2c3b…`). Замечание 10.1 «live ≠ фиксированная версия» [0.2.40-era] снова не про эту пару |
| `ENGINE_PV` | **0.1.96** (`engine/CMakeLists.txt:13 project(strata VERSION 0.1.96)`); каталог компонента `0.1.96-linux-x86_64-hip-rx7900`. Лестница: 0.2.28 → 0.1.75.0 · 0.2.29 → 0.1.77 · 0.2.32 → 0.1.81 · пин 4f07a6b1 → 0.1.83 · 0.2.40 → 0.1.92 · **0.2.44 → 0.1.96**. Бейдж тела релиза («engine 0.1.96») и control-ассеты `strata-control-0.1.96-*` согласны — дрейфа бейджа, как у 0.2.40 (**[0.2.40]** там бейдж говорил 0.1.91 при CMake 0.1.92), нет |
| distfile | `strata-0.2.44.tar.gz`: 61 732 483 Б, sha512 `17bca5c4…` — сверен с `Manifest` (`ebuild … manifest`; в оверлее thin-manifests, DIST-строк стало 5). Корень `Strata-0.2.44/` |
| эбилд | `sci-misc/strata/strata-0.2.44.ebuild` — копия 0.2.40 + точечные ханки (якоря, шапка, RELEASE-блок, postinst). `IUSE`/`REQUIRED_USE`/`RESTRICT`/`RDEPEND` **не изменились** (все 5 `terminal/requirements*.txt` byte-identical 0.2.40 → 0.2.44) |

### 11.2 Что в 0.2.41..0.2.44 реально сдвинуло наши якоря

- `engine/CMakeLists.txt` отличается от 0.2.40 ровно **двумя хунками**: версия `:13` и вставка
  **12 строк тест-целей** `:252-263` (cgroup_mount / hc_pad_policy / hip_ttm_budget — внутри
  `STRATA_BUILD_TESTS`, мы их не собираем). Поэтому якоря **ниже `:251` не сдвинулись вообще**, а
  выше — на +12: `STRATA_BUILD_SPLIT :1283→:1295`, `BUILD_LING32 :1291→:1303`, `BUILD_HY4
  :1298→:1310` (гейт CUDA-or-HIP `:1299-1302→:1311-1314`), `BUILD_INKLING/2 :1368-1369→:1380-1381`,
  `BUILD_HY4_FLASH :1059-1063→:1071-1075`; три probe-цели src_compile: `strata-gguf :327`,
  `strata-dequant :330`, `strata-plan :1045` (старая тройка «:818,305,308» была устаревшей ещё для
  0.2.40). Гейт #6731 (`strata-load/concurrent/overlap`) в `strata_gpu_engine.cmake`: регион
  byte-identical, якорь `:31-40 → :31-44` — фикс `c7c5114` (10.13) переносится в 0.2.44 как есть.
- `option(STRATA_*)`: **53 уникальных имени под engine/**, базис engine+terminal+tools = 64 —
  **идентично 0.2.40** (сортированные списки diff пуст). Все наши 26 `-D` живы (22 `option()` + 4
  `set(… CACHE …)`, те же строки); новых `-D` не добавлялось, USE-флаги не трогались.
- Патчи `files/`: все **5 патчаемых файлов byte-identical 0.2.40 → 0.2.44**; тела ханков не менялись,
  копии заведены как `strata-0.2.44-{disable-updater,wmma-bf16}.patch`, dry-run `-F0` rc=0 без
  fuzz/offset (перечитано дважды: по tarball'у и в фазе `prepare`). grep-guard wmma по-прежнему
  стреляет (`wmma_gemm.cu:508 typedef __bf16 hb16` — апстрим не починил), все 7 bf16-сайтов живы,
  новых нет. `PATCH_PV="0.2.44"` у 9999.
- **Прямая польза для нашего контракта RUNPATH** (нового в 0.2.15-наследии не было): апстрим с
  0.2.41 гасит -rpath-вставки link-драйвера ROCm 10.x для Clang/HIP — `-fno-rtlib-add-rpath`
  (`engine/cmake/strata_gpu_engine.cmake:625-631` и `terminal/tools/vision/CMakeLists.txt:91-96`,
  оба gated на Clang). Это ровно тот $ORIGIN-only инвариант, который проверяет `package_engine.py`
  (байт-identical к 0.2.40, отказы `:263`/`:345` на месте): теперь линию держит и апстрим, два
  наших RPATH `-D` остаются как есть.
- Мелкие сдвиги (ничего не меняют в компиляции/установке): `docs/AMD_HIP.md` RDNA3-note
  `:437-438→:471-472` (текст тот же); `drafting.py` LINE_UNTESTED `:100` + docstring-заметка
  `:212-233→:236`; `prefill.cpp` PF_FUSED hip-opt-in `:364-373→:429-440`; `engine_component.py`
  отказ пустого списка arch — всё ещё `:375-376`; SYCL TLA_ATTN `:501-502→:499-501`.
- Волна сама по себе — performance-работа (DMTP-5 по умолчанию на четырёх вендорах, 12_GB GPU
  drafting, кэш многоходовых диалогов, Linux Intel Arc SYCL, фиксы GSQ-RCO/IQ3_S routing) —
  на состав пакета не влияет.

### 11.3 Tools-closure: исправленный счёт (важная поправка к **[0.2.40]** 10.1 и реестру)

`package_terminal.py` byte-identical ⇒ closure не менялся: `INSTALLER_TOOLS` 12, `PAYLOAD` 10,
`TOOLS_SUBSET` 3, `_source_version()` = 0.1.96. **Прямой счёт на этой машине** (установленный
merge 0.2.40, `ls` и `equery f` сходятся): **48 `.py`** под `/usr/lib64/strata/tools` — это
46 уникальных имён closure (`gguf_reader` и `strata_tokenizer` печатаются дважды: в `TOOLS_SUBSET`
в форме `.py`, в closure без суффикса; оба дают один файл, повторный `cp` — безобидный оверрай) +
`chat.py` + `highlight.py`. Число «48 unique / 50 .py», которое цитировали шапка 0.2.40 и реестр,
**считало дубли печатаемых строк**; в 0.2.44-шапке и `pkg_postinst` стоит исправленное
«48 (46 unique + 2)».

### 11.4 Cargo.lock: битый time-macros приехал в тег снова

`app/desktop/src-tauri/Cargo.lock` — 526 `[[package]]`, tauri 2.12.4 (`:3846-3847`), отличается от
lock 0.2.40 ровно **одной строкой** (версия самой shell-пакетной записи `:3628`). Битая запись
`time-macros` на месте (`:4263-4267`: version `0.2.33` при чексуме 0.2.32; index.crates.io,
прочитан 2026-12-27: 0.2.33 не существует вовсе) ⇒ строгий `cargo vendor --locked` отказывает и
retry без него в `src_unpack` — **обязателен для этого релиза** (фаза `unpack` это подтвердила:
отказ rc=101 → retry → 525 каталогов вендорено, rc=0).

### 11.5 Проверка без сборки (2026-12-27) и чек-лист после merge

Прогонено как пользователь, без root, `DISTDIR=/tmp/opencode/strata-044/distfiles`,
`PORTAGE_TMPDIR=/var/tmp/strata-044-verify`, артефакт фактов:
`/tmp/opencode/strata-044/STRATA-0.2.44-FACTS.md`.

- `ebuild … manifest` — ок: +1 DIST-строка (0.2.44), sha512 `17bca5c4…` сверен `sha512sum` по
  фактическому тарболу; AUX не добавлялись (thin-manifests).
- `REQUIRED_USE` через `portage.dep.check_required_use`: реальный USE-набор (`hip tui desktop
  build-online` из package.use + дефолты) — ** истина**; негативные контроли (desktop без
  build-online, vision без hip, cuda+hip, tui без python) — ложь.
- Фазы `setup unpack prepare configure clean` — **rc=0**: `prepare` применил оба патча
  (`Applying strata-0.2.44-…` ×2), `unpack` прошёл по retry-пути (11.4), engine-configure дошёл до
  «Build files have been written» (`STRATA_BUILD_TESTS=OFF`, arch gfx1100, `tests: OFF` эхо).
  Vision-пас намеренно НЕ в этом наборе: он конфигурируется в `src_compile`
  (`strata_vision_build cpu/hip`, `strata-0.2.44.ebuild:1135-1141`). Шум «error: file /etc/gitconfig
  unwritable» в начале `setup` — среда (воспроизводится и на чистом 0.2.40, rc=0), не из пакета.

**Ожидания после первого merge 0.2.44** (обновляют чек-лист 10.9/строку 13 таблицы там же):

- каталог движка `…/components/engine/0.1.96-linux-x86_64-hip-rx7900` (BUILD.json `version
  0.1.96`, `source` несёт первые 12 символов `STRATA_TAG_COMMIT` — т.е. `4e98756a51a6…`;
  тот же sha уходит в staging desktop-контрола);
- `/usr/bin` **без** `strata-load`/`strata-concurrent`/`strata-overlap` при `USE=-test` (гейт #6731,
  фикс 10.13/`c7c5114` жив в 0.2.44);
- **48** `.py` в `/usr/lib64/strata/tools` (11.3 — не 50!);
- RUNPATH компонентов по-прежнему только `$ORIGIN` (на этот раз это удерживает и апстрим, 11.2).

**Статус:** full merge/compile на карте на момент написания НЕ выполнялся — по рецепту «проверка
без сборки» этого достаточно для commit; подтверждение сборки — за владельцем (повторный `emerge`
и те же три сверки состава). До первого успешного merge старые эбилды не трогаются.
