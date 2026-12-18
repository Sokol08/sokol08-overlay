# Рецепт: обновление sci-misc/strata до нового релиза (Gentoo-оверлей)

- Контур/повод: у апстрима https://github.com/Niko1221/Strata выходит новый тег (0.2.x);
  в оверлее уже есть линейка `sci-misc/strata/{0.2.28,0.2.29,…,9999}.ebuild` и надо выпустить
  следующий релиз-эбилд + подвинуть live-пин. Поисковые слова: strata, ebuild, live-pin,
  PATCH_PV, ENGINE_PV, wmma-bf16, disable-updater, amdgpu_targets.
- Статус: active. Подтверждён: 2026-12-17 (коммит e19871a: 0.2.32 + пин 4f07a6b1).
  Версия-контекст: EAPI-8 эбилд поверх ROCm 10.2 (`hip-10.2.0-r1`, llvm_slot_23,
  `hipconfig --hipclangpath` → `/usr/lib/rocm-llvm/bin` = clang 24), gfx1100/RX 7900 XTX.
  source: ses_d82709529ffevMC46YSKmOyiNR (делегация: разведка → эбилд → фазы → live-пин).

## Что сработало (по шагам)
1. Разведка ДО правки эбилда: скачать тарбол релиза в scratch, `patch -p1 --dry-run` обоими
   патчами `files/`, пересчитать tools-closure скриптом из `package_terminal.py`, снять
   инвентарь `option(STRATA_*)`/`set(… CACHE)` и проверить, что все наши `-DSTRATA_*` живы.
   Всё это — в отдельный артефакт (`strata-<ver>-facts.md`), эбилд пишется по нему.
2. Новый эбилд = копия предыдущего + точечные ханки (у 0.2.32: 29 ханков, 1787 строк):
   `STRATA_TAG_COMMIT` (sha АННОТИРОВАННОЙ МЕТКИ, см. глоссарий реестра) + номерные якоря.
   правки якорей — python-скриптом с `assert count==1` на каждую пару (см. реестр).
3. Имена патчей в files/ задаёт `PATCH_PV` (не `${PV}`): копии файлов патчей кладутся под `strata-<релиз>-*.patch`,
   хунки обновлять только если dry-run падает; grep-guard wmma делает патч no-op, если upstream починился.
4. Проверка без сборки (быстро и достаточно для commit): `ebuild --force … manifest`, затем
   `DISTDIR=/tmp/opencode/distfiles PORTAGE_TMPDIR=… PORTAGE_USERNAME/GRPNAME=$USER ebuild …
   setup unpack prepare configure clean` (без root — иначе chown gid=250), REQUIRED_USE через
   `portage.dep.check_required_use`. Хэши Manifest сверить `sha512sum` по фактическим тарболам.
5. Live-пин 9999: `git ls-remote` head → `STRATA_LIVE_PIN`, `PATCH_PV` = свежий релиз, regeneration
   Manifest; на пине ENGINE_PV может быть НОВЕЕ релизного (0.1.83 при релизе 0.1.81) — это нормально.

## Грабли (чего не делать)
- Не переносить номерные якорь-комментарии из старого эбилда без перечитывания дерева: они врут
  молча (логика при этом целая). Перечитывать якоря по cmp-инвентарю trees (SAME/DIFF из реестра).
- Не пытаться снять `USE=desktop` env-переменной при прогоне фаз — package.use атома сильнее
  (см. реестр); сети требует ровно `unpack` (вендоринг 526 краитов desktop'а).
- Не класть `AUX`-записи в Manifest при `thin-manifests = true` — DIST-строк достаточно.
- Не забывать, что `9999 > <любое 0.2.x>`: установленный live-пакет НЕ пересобирается при смене
  пина и не уступает место релизу — переход требует явного `unmerge` + `emerge =…-0.2.32`
  (или осознанного остаться на 9999).
- Не пунить старые версии (0.2.28/0.2.29) до первой успешной сборки новой.
- Для LIVE-пина обязательно прогонять фазу `unpack`, а не только dry-run патчей + Manifest:
  на пине 4f07a6b1 (2026-12-18) всплыло то, что патчи не ловят, — апстрим при бампе версии
  сделал сплошную замену `0.2.32 -> 0.2.33` по дереву и задел сторонний `time-macros` в
  `app/desktop/src-tauri/Cargo.lock` (version 0.2.33 при checksum от 0.2.32). Строгий
  `cargo vendor --locked` отказывает (rc=101 «cannot update the lock file … --locked»),
  и `emerge` падает в unpack. Лечение в 9999: попробовать `--locked`, при отказе ewarn +
  повтор без него (cargo чинит lock в ${S} и вендорит фактическую резолюцию); релизные
  эбилды остаются строгими. Один только crates-архив в DISTDIR НЕ лечит: с битым lock
  офлайн-сборка тоже падает.
