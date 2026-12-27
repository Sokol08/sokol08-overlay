# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

# Strata (https://github.com/Niko1221/Strata): a local LLM inference engine (C++20)
# for GGUF Flash-Next/MoE models, its python terminal (the strata command, the API
# server, the model installer) and, under USE=desktop, the tauri desktop shell.
#
# strata-9999: THE LIVE VARIANT of this package, a derivative of strata-0.2.28.ebuild
# built by targeted edits from it, not a rewrite. Everything that does the work - the
# phases, the strata_* helpers, the two-pass vision build, the engine-component
# packaging (stage_tuning.py, package_engine.py --tree), BUILD.json, SYSTEM-LIBS.txt,
# the USE flags, the dependencies and the pkg_* messages - is IDENTICAL to
# strata-0.2.28.ebuild on purpose: one fix made there has to show up here, so the two
# files are kept readable as a diff. Every difference is live machinery, and each one
# is documented where it stands:
#   - LIVE SOURCE: git-r3 cloning ${REPO} and building the tip of EGIT_BRANCH="main" at
#     merge time - no tag tarball, no snapshot distfile, and no commit pin of any kind
#     (the owner decided that no EGIT_COMMIT escape hatch exists); see the EGIT_* block;
#   - KEYWORDS="": a moving tree is not a tested release, see its own comment;
#   - no S= at all: git-r3 checks the clone out into ${WORKDIR}/${P}, which is already
#     Portage's default S, see the comment where SRC_URI used to stand;
#   - PATCH_PV: files/ keeps the two patches under release names (0.2.44 since the wave),
#     and the live ebuild asks for exactly those names, see PATCH_PV;
#   - the commit that 0.2.28 names from its tag is measured from the clone here:
#     strata_tree_commit() runs `git -C ${S} rev-parse HEAD`, and feeds the same three
#     places - the component's BUILD.json "source", package_engine's --build-id, and
#     STRATA_COMMIT/COMMIT of the desktop Control staging.
# Comments that state a 0.2.28 fact (a file:line of that tree, the 526 packages of its
# Cargo.lock) describe the release this machinery was derived from. A live ebuild has no
# tree of its own to describe, so a fact below says where it was measured: the live tree
# was last re-read against main's tip 464a7bde8c67caf98a65a971fa8bc9856720941c
# (2026-12-27, git ls-remote), which IS refs/tags/v0.2.44^{} - the very tree
# strata-0.2.44.ebuild builds - so this file and that one describe one and the same tree
# again (like the v0.2.40 pair did while 0.2.40 was current). A number quoted below is a
# fact about that tree, not a promise about the next main. What
# protects them while main drifts: the grep guard of the wmma patch makes it a no-op
# once upstream fixes the typedef, src_prepare re-reads ENGINE_PV from the tree, and
# PATCHES is deliberately NOT guarded, so a stale updater-feed patch fails the merge with
# a patch reject instead of building an unpatched live tree.
# This ebuild is the merge of two lineages on purpose:
#   - ::pf4public's sci-misc/strata machinery (cargo/CRATES, the desktop layout, the
#     engine-COMPONENT install, files/stage-control.py, files/strata-launcher.in), and
#   - our own sci-ml/strata-0.2.15 performance work and ROCm fixes (measured on this
#     box), now re-derived against the 0.2.28 tree.
# The 0.2.28 deltas that change the ebuild are listed under "WHAT CHANGED IN 0.2.16+"
# below; the flags of both lineages stay compatible (see "USE FLAGS").
#
#
# WHAT WAS RE-READ ON THE LIVE TREE - main's tip
# 464a7bde8c67caf98a65a971fa8bc9856720941c (git ls-remote: HEAD -> refs/heads/main, read
# 2026-12-27) IS refs/tags/v0.2.44^{} - the very tree strata-0.2.44.ebuild builds, so
# release tree and live tree are byte-identical again (like the v0.2.40 pair was while
# 0.2.40 was current) and every reading of the Strata-0.2.44 tarball applies to this
# clone without re-measuring it; the notes below say where a number was measured the
# same way as before. The previous re-read (2026-12-24, tip b931c30634583e5db46bb8ef95433b13d588c249,
# "integration: align glimmer vision and nemochonk metal tree with verified 0.2.41
# build") had main AHEAD of v0.2.40; main has moved since, and v0.2.44 (published
# 2026-12-25) was cut at today's tip.
# ENGINE_PV is 0.1.96 in that tree (engine/CMakeLists.txt:13; 0.1.93 at the 2026-12-24
# tip b931c306, 0.1.92 at v0.2.40, 0.1.81 at v0.2.32) - src_prepare re-reads it from ${S}
# whatever main says, so the number here only states where the claim was checked. The
# option(STRATA_*) inventory under engine/ measured there is 53 unique names - the same
# count and the same sorted name list as 0.2.40's (the older note in this file counted
# 63 with a wider grep over more than engine/, so do not read those two numbers as a
# delta). What actually matters was checked name by name: all 26 -DSTRATA_* tokens this
# ebuild really passes (the grep excludes the comment that only names -DSTRATA_GGML_DIR
# in prose) are declared in that tree - 20 of them in engine/ (option()/set()), the rest
# in the vision project of terminal/tools/vision; the 0.2.28 facts about absent MMQ
# switches and about there being no system-ggml switch were not re-checked because this
# ebuild passes no such -D.
# The desktop side still matches the ebuild there: app/desktop/src-tauri/Cargo.lock holds
# 526 [[package]] entries with tauri 2.12.4 at :3846-3847 (the lock differs from the
# v0.2.40 one by ONE line, the shell's own package version at :3628), so the "526 in
# ${MY_PV}" ewarn of src_unpack is not stale (re-read 2026-12-27); engine/third_party/ggml/
# VERSION.txt still pins 3cf03257f219afbe7334045ff7c6a06ac68c627d, so the vendored ggml
# is unchanged; and the Control staging still finds its upstream constants - running the
# tree's own tools/packaging/package_terminal.py resolves PAYLOAD (10 items) and
# TOOLS_SUBSET (3) without a single missing file, add_installer/build_commit are still
# there and _source_version() reports 0.1.96. The release tree has no .gitmodules
# (checked 2026-12-27), hence EGIT_SUBMODULES=() is still a defence, not a fix.
# Both patches apply on that tip: `patch -p1 -d <the 0.2.44 tree> --dry-run -F0` gives
# rc=0 for files/strata-0.2.44-disable-updater.patch (terminal/strata_cli/update_cmd.py,
# app/desktop/src-tauri/tauri.conf.json) and for ...-wmma-bf16.patch
# (engine/src/prefill/wmma_gemm.cu, engine/src/prefill/kernels.cu,
# engine/include/strata/kernels/hip_unsloth_wmma.hpp), printing only the "checking file"
# lines: GNU patch names a hunk that moved ("succeeded at", "with fuzz", "offset") and
# none of that appears, so every hunk is on its own anchor and PATCH_PV stays on the
# release (0.2.44) names. Re-check this pairing whenever main moves - a live branch gives
# no notice (measured 2026-12-27, same -F0 assertion as on b931c306 on 2026-12-24; the
# -F0 flag was used exactly so that a fuzz-free fit is the thing being asserted).
# The wmma grep guard still fires at that tip: wmma_gemm.cu:508 keeps "typedef __bf16
# hb16 __attribute__((ext_vector_type(16)));", upstream has NOT fixed the defect, so the
# patch still does real work; the same 5 typedef sites the patch touches are still in the
# tree, and the two it deliberately leaves alone are still left alone
# (hip_unsloth_wmma.hpp - the #else stub whose mma() traps, and the SYCL copy in
# engine/sycl/src/prefill/kernels.dp.cpp).
# Nothing at that tip broke the ebuild, so no hardcode was re-fitted.
#
#
# STRATA_COMPONENT_CLASSES=engine   # stub, inert on purpose: this package builds ONE class
# Upstream ships several component classes; the "be ready to tune for every engine and
# model" work has to start by naming them (feed sequence 154, read 2026-12-10; member
# names come from tools/packaging/feed_tool.py: engine / control / shape_engines /
# dsv41 / drafters):
#   engine        14 packages - cuda 12.9/13.0, hip+rocm for gfx1151 / gfx1030-32 /
#                               gfx1100-1102 / gfx1200-01, sycl, metal. THIS ebuild builds
#                               exactly this class: engine/CMakeLists.txt (plus the sycl/
#                               and metal projects, which we do not use), one binary per
#                               backend+arch, installed as 0.<ENGINE_PV>-linux-x86_64-hip-rx7900.
#   shape_engines 54 packages - separate versioning, their own build_id 4da72cca05cc; the
#                               hip family covers gfx1100-1103 + gfx1150. Built from the
#                               same tree through the model-building options of
#                               engine/cmake: STRATA_BUILD_HY4, STRATA_BUILD_HY4_FLASH,
#                               STRATA_BUILD_INKLING, STRATA_BUILD_INKLING2,
#                               STRATA_BUILD_LING32, STRATA_BUILD_SPLIT, STRATA_Q6K_EXPERTS,
#                               STRATA_BW_Q4_BUILD, STRATA_HALO_Q4_BUILD. We pass
#                               STRATA_BUILD_SPLIT and the model-family switches
#                               (INKLING/INKLING2/HY4/LING32 - see the family-engine
#                               block of src_configure); the packing entry points for the class
#                               are tools/packaging/{make_model_release.py,feed_tool.py}.
#   dsv41          5 packages - the frozen DeepSeek family, carried in the feed by
#                               feed_tool.py --carry-dsv41 (not built by us).
#   drafters       2 packs    - DFlash2 draft packs: q4_0-bf16sel (sycl only) and
#                               q4_0-selq4 (hip backend). Data, not engines.
#   control      0.1.78 linux + windows - runtime side component the terminal fetches
#                               from the feed; never built by an ebuild.
# The STRATA_MMQ* / STRATA_PF_FUSED / STRATA_PREFILL_FUSED knobs are NOT cache options of
# engine/cmake (option() list checked): they live in the engine sources and in
# tools/packaging/engine_targets.sh, so there is nothing to -D here for them.
# Nothing above is switched on: no new USE flag, no extra define, no default change.
#
# LAYOUT. /usr/$(get_libdir)/strata + /usr/bin/strata, i.e. ::pf4public's layout, so
# the user's component store, run configs and model folders survive the switch from
# that package (unmerge it first: pkg_pretend says so, the file collision would abort
# the merge). USE=python gates the terminal; the engine is never a /usr/bin binary: it
# is an engine component under /usr/$(get_libdir)/strata/components/engine (upstream's
# own engine-component schema), and /usr/bin/strata is the launcher that links it into
# the user's own component store. STRATA_COMPONENTS_DIR is NEVER exported system-wide:
# Strata derives its whole per-user folder from it (<components>/../install), so
# pointing it at the read-only system store sends every write into /usr
# (PF4Public/gentoo-overlay#533, Niko1221/Strata#5591: "Permission denied:
# /usr/lib64/strata/install/third_party"). Still current in 0.2.28 (terminal/bin/strata
# and the launcher are unchanged in that respect), so no env.d, not even a 90strata.
#
# WHAT CHANGED IN 0.2.16+, verified in the v0.2.28 tree (/tmp/opencode/strata-028) and
# NOT in the old 0.2.15 names this ebuild used to carry:
#   - The engine's CMake project is engine/CMakeLists.txt (project(strata VERSION
#     0.1.96 at main's tip 464a7bde = v0.2.44 (measured 2026-12-27), 0.1.93 at b931c306
#     (2026-12-24), 0.1.92 at v0.2.40, 0.1.81 in v0.2.32), cmake_minimum_required
#     3.24); the repo root has no CMakeLists.txt
#     at all, the terminal moved to terminal/, so CMAKE_USE_DIR is set in src_prepare.
#   - llama.cpp's MMQ prompt kernels are GONE from the tree: engine/CMakeLists.txt:108
#     is the only switch in that region and :109-110 says it in words ("llama.cpp's MMQ
#     prompt kernels are no longer in the tree (0.2.16)"), engine/cmake/backends/
#     hip.cmake:30,42 compile strata_pf_own WITH src/prefill/mmq_absent.cpp, and
#     tools/check_no_mmq.py guards it. grep for STRATA_MMQ across every *.cmake and
#     CMakeLists.txt of 0.2.28 returns 7 hits, ALL of them a comment or a test's
#     ENVIRONMENT (STRATA_MMQ_KQ, hip.cmake:112, cuda.cmake:244,260); STRATA_MMQ,
#     STRATA_MMQ_KQUANTS, STRATA_PREFILL_MMQ and STRATA_MMQ_TQ_OVERLAY are declared
#     nowhere (0 hits each). So this ebuild has NO mmq USE flag: it would be a dead
#     flag, and a dead -D on a modern CMake is a "unused variable" warning at best and
#     a cache drift at worst. Every CUDA/HIP build here compiles Strata's own fused
#     prompt kernels (STRATA_PREFILL_FUSED=1, hip.cmake:47).
#   - There is no way to swap the vendored ggml for a system one: STRATA_GGML_DIR and
#     STRATA_SYSTEM_GGML give 0 hits in 0.2.28; the only ggml path option is
#     STRATA_ORACLE_GGML_DIR (engine/cmake/strata_ggml.cmake:12), a TEST oracle that
#     FATAL_ERRORs without STRATA_BUILD_TESTS=ON. engine/third_party/ggml/VERSION.txt
#     pins 3cf03257f219afbe7334045ff7c6a06ac68c627d (identical to ::pf4public's
#     LLAMA_COMMIT, and only ggml-base + ggml-cpu are vendored: engine/third_party/
#     strata-ggml/ggml/src holds ggml-cpu and no ggml-cuda, find -name mma.cuh is
#     empty). Therefore: no llama.cpp/ggml distfile, no -DSTRATA_GGML_DIR, and
#     sci-ml/ggml (installed here as 1.1.1, SLOT 0/1.1.1, no commit recorded in its
#     vdb) is NOT a dependency - the vendored tree is the ABI the engine was written
#     against, and substituting a distro ggml would be an unfixable API drift.
#   - The picture reader is a SECOND, separate CMake project: terminal/tools/vision
#     (not tools/vision), and since 0.2.16 it is Strata's own Qwen vision tower
#     (add_subdirectory(own), target_link_libraries(strata-vision PRIVATE
#     strata_vit_own)): no llama.cpp, no mtmd, no ggml in it, no opencv (grep -i
#     opencv in that tree: 0 hits). LLAMA_DIR is read only with STRATA_VISION_ORACLES
#     (a test oracle; never packaged). Two configure passes are mandatory, because the
#     HIP variant is the SAME target with a different OUTPUT_NAME (CMakeLists.txt:78,
#     84-90): CPU -> <build>/bin/strata-vision, HIP -> <build>/bin/strata-vision-hip.
#     USE=vision is what runs them; see "VISION" below.
#
# VISION. This is the point of this ebuild relative to ::pf4public, which has no
# vision at all (it builds no reader: its package_engine.py call also passes
# --no-picture-reader, whose only effect on Linux is to state that intent - see the
# comment in strata_engine_component, and the installed 9999 component really has no
# reader: a 33-byte BUILD.json with only
# hipblaslt_version, no strata-vision*, so strata_control/vision_reader.py choose()
# answers "this engine has no picture reader: pictures off"). Here both readers are
# built and put INTO the engine component, where vision_reader.find() looks for them
# (files next to the engine binary, no PATH, no subfolder), and BUILD.json records
# vision/vision_cpu/vision_gpu/vision_archs. Known upstream caveat, docs/AMD_HIP.md
# ("Pictures: ... It has not run on an RDNA3 card (gfx1100-gfx1102)"): for gfx1100 the
# GPU reader is unproven upstream, while 24 GB of VRAM makes the runtime pick it BY
# DEFAULT (vision_reader.GPU_MIN_VRAM_GB = 23.5). The automatic fall-back to the CPU
# reader (pictures are read on the CPU) needs strata-vision in the same folder, which
# is exactly what this ebuild installs - but do not expect the GPU reader to work:
# pkg_postinst gives the switch to force CPU reading.
#
# THE COMPONENT IS NOT SELF-CONTAINED, ON PURPOSE. The ROCm here is installed under
# /usr (dev-util/hip-10.2.0-r1, SLOT 0/10.2), so its SONAMEs are system libraries
# (libamdhip64.so.7, librocblas.so.5, libhipblas.so.3, libhipblaslt.so.1, ...); the
# golden upstream component (~/.local/share/strata/components/engine/0.1.73-...-rx7900)
# carries its own ROCm 7.2 runtime instead, including librocroller.so.1,
# libLLVM.so.22.0git and libamd_comgr_loader.so.1 - none of which exists on this
# system. Copying that set in would mix two ROCm generations; copying the system's .so
# in would be a 300 MB duplicate of ldconfig-visible libraries. So nothing is bundled
# (RDEPEND provides the libraries, package_engine.py is told so with --allow-lib), the
# list of libraries left to the OS goes in as SYSTEM-LIBS.txt, and the cost is stated
# plainly: the component follows the system ROCm, so a ROCm bump that changes a SONAME
# needs sci-misc/strata rebuilt (a slot bump of dev-util/hip does exactly that).
#
# USE FLAGS. `hip`, not our old `rocm`: this package takes over the sci-misc/strata
# atom, and /etc/portage/package.use/90-llm already reads "sci-misc/strata hip tui
# desktop build-online" for ::pf4public - keeping pf4public's flag names keeps that
# line valid unchanged (the old "sci-ml/strata tui -vision" line must go with the
# sci-ml/strata removal; pkg_postinst says so). `+python` is on by default because the
# terminal is the only supported way to start an engine component (engine_component.py
# resolves "component:strata-engine" and never searches PATH), and because `tui`
# implies it. `+vision` is on by default because the picture reading is the reason this
# package exists here at all, and because leaving it off silently reproduces pf4public's
# broken "text-only" component; it costs two small binaries on top of a 198 MB engine,
# and USE=-vision is the escape hatch (then --no-picture-reader is passed on purpose).
# `test` gates the engine's own ctest suite - and must be passed explicitly OFF, because
# STRATA_BUILD_TESTS defaults to ON for a release tarball (engine/CMakeLists.txt:162-166).
# `old-cpu` is ::pf4public's knob for an older CPU floor (STRATA_ISA_FLOOR); this box is
# znver4, so the default is the native build (STRATA_PORTABLE=OFF, GGML_NATIVE ON).
# `desktop`+`build-online` are kept from ::pf4public: the tauri shell is Rust (cargo,
# RUST_MIN_VER below) and the host UI is npm - the host UI has no offline mode, so
# desktop? ( build-online ) and RESTRICT's network-sandbox pair is what allows the fetch.
#
# CRATES ARE NOT OFFLINE-READY - READ BEFORE ADDING A SRC_URI LINE.
# app/desktop/src-tauri/Cargo.lock of 0.2.28 has 526 packages (tauri 2.12.4; re-read at
# main's tip b931c306 on 2026-12-24 and again at main's tip 464a7bde = v0.2.44 on
# 2026-12-27: still 526, still tauri 2.12.4) and Cargo.toml sets
# rust-version = "1.77"; ::pf4public ships the crates of its builds as
# one vendor archive in a GitHub release of ITS overlay, folder strata/<old PV>. That
# archive does not exist for 0.2.28 (checked 2026-12-05 with curl -I, HEAD only:
# .../releases/download/strata/0.2.28/strata-desktop-0.2.28-crates.tar.xz -> 404, same
# for 0.2.27 and 0.2.23; 0.2.15 is the only release with assets, 52 087 532 B). So no
# such URL can go into SRC_URI: `ebuild --force ... manifest` fetches every SRC_URI
# entry and would fail on the 404, and the 0.2.15 archive may not be renamed to ${PV} -
# its lock is the 0.2.15 lock, not this one. src_unpack therefore has two paths: the
# self-generated vendor archive (offline, the recipe is in src_unpack; NOT verified:
# nobody has generated it yet), or `cargo vendor --locked` of this Cargo.lock into the
# eclass' vendor dir at build time, with the network open (legal for desktop because of
# the build-online REQUIRED_USE above; cargo_live_src_unpack is NOT an option - the
# eclass refuses it for a versioned PV). Everything after "NOT VERIFIED" in this ebuild is
# exactly that: nothing was compiled, no ebuild phase was run.
#
# 9999 IS NOT DIFFERENT HERE, and for a live branch it cannot be: ::pf4public publishes no
# crate archive for a live tree, and the file this ebuild would use is named after
# ${MY_PV} of a live PV, i.e. strata-desktop-9999-crates.tar.xz in DISTDIR. Such a file
# would freeze the CRATES of one merge only - the tree would still move under it - so it
# buys less for 9999 than for a release. Nobody has generated it. Until it exists, 9999
# vendors whatever Cargo.lock main carries at build time over the network; the unpack
# phase is networked anyway because git-r3 puts `live` in PROPERTIES (see the EGIT_*
# comment), so this does not need build-online, unlike the npm fetch of src_compile.

EAPI=8

MY_PV="${PV%%-r*}"	# patch and launcher file names must not follow a -rN bump

# PATCH_PV: the files/ names of the patches this live ebuild applies. files/ holds them
# under release names, and the live ebuild asks for the newest release's names:
# files/strata-0.2.44-disable-updater.patch and files/strata-0.2.44-wmma-bf16.patch -
# the same pair the 0.2.44 release ebuild uses, so release and live stay on one patch
# (main's tip 464a7bde, read 2026-12-27, IS v0.2.44^{} - release and live are one tree
# again). The 0.2.28/0.2.29/0.2.32/0.2.40 copies under files/ were left untouched as
# history. Both 0.2.44 files apply to the live tree as it stands: `patch -p1 -d <the
# 0.2.44 tree> --dry-run -F0` (measured 2026-12-27 on the release tree, byte-identical
# to the clone; the same bodies were proved on the b931c306 clone on 2026-12-24 before
# either name existed) returns rc=0 and prints only the "checking file" lines - no
# "succeeded at", no "with fuzz", no "offset" - i.e. every hunk of both patches still
# sits on its own anchor, with -F0 allowing no fuzz at all.
# This is still the one place where 9999 does NOT follow ${PV} (PV is 9999); it is a
# documented deviation, not an oversight. A live branch drifts, so this pairing has an
# expiry date: when a hunk stops landing, rebase the body onto that tree, put the result
# under files/strata-9999-disable-updater.patch (and friends - the AUX entries in the
# Manifest appear by themselves), set PATCH_PV="${PV}" here, and write in the header of
# the new file which commit it was rebased against and where its anchors were re-read.
# No fuzz tolerance is added to the ebuild either way: a patch that no longer matches is
# evidence that the live tree moved, not something to paper over.
PATCH_PV="0.2.44"

REPO="https://github.com/Niko1221/Strata"

# LIVE SOURCE: git-r3 against main.
#   EGIT_REPO_URI  - the repository as a git URL (the .git the web UI hides). REPO above
#                    is the same location, only without the suffix.
#   EGIT_BRANCH    - main. Checked, not assumed: `git ls-remote --symref
#                    https://github.com/Niko1221/Strata HEAD` printed
#                    "ref: refs/heads/main	HEAD" with the sha line
#                    464a7bde8c67caf98a65a971fa8bc9856720941c (measured 2026-12-27; the
#                    previous reading was b931c306..., 2026-12-24), i.e. the repository's
#                    HEAD really is main. Naming the branch keeps this ebuild on
#                    the development line if upstream ever flips the default branch.
#   EGIT_SUBMODULES=() - the tree has no .gitmodules (checked in a clone of b931c306 and
#                    again in the v0.2.44 tree, 2026-12-27), and git-r3 reads an UNSET list
#                    as "all submodules": the empty list pins
#                    the clone to none, so a submodule that appears on main later cannot
#                    start pulling third-party code that no phase of this ebuild builds.
#   EGIT_CLONE_TYPE is deliberately NOT set: the eclass already defaults to "single"
#                    (only the requested branch), which is all this build needs, and that
#                    variable is a make.conf knob, not an ebuild's. EGIT_MIN_CLONE_TYPE
#                    stays at the eclass default "shallow": nothing here reads history -
#                    strata_tree_commit() only ever asks for HEAD.
#   PROPERTIES: git-r3 adds `live` to PROPERTIES by itself (the eclass line
#                    PROPERTIES+=" live"), which is exactly the switch Portage uses to open
#                    the network in the unpack phase - so this file does not repeat it, and
#                    RESTRICT below is not asked to cover the clone either.
#   BDEPEND: git-r3's own BDEPEND line (">=dev-vcs/git-1.8.2.1[curl]") is plain, so the
#                    BDEPEND= assignment further down overwrites it; dev-vcs/git[curl] is
#                    therefore restated there (no slot: dev-vcs/git is unsotted, this box
#                    runs git 2.98.0 with USE=curl, which an https clone needs).
# NO EGIT_COMMIT, NO EGIT_TAG, no strata_LIVE_* override, no pin variable of any kind:
# the owner decided the escape hatch is NOT to exist. The tree this ebuild builds is
# whatever refs/heads/main points at when the merge runs.
# What that costs, stated honestly (the old snapshot distfile used to claim the opposite):
# the package Manifest says nothing about the tree - 9999 has no source DISTFILE - so a
# merge is NOT reproducible on another box and nothing but the ebuild log pins what was
# built. The record of one merge is the commit read back from the clone
# (strata_tree_commit) into BUILD.json "source", into package_engine's --build-id and
# into the Control's COMMIT file. This file was checked against main's tip
# 464a7bde8c67caf98a65a971fa8bc9856720941c (= v0.2.44^{}) on 2026-12-27; a later merge can build a tree
# this file has never seen, and then the guards named in the header (the unguarded
# PATCHES, the wmma grep guard, the re-read ENGINE_PV, the closure checks in
# strata_stage_control) are what makes such a merge fail loudly instead of quietly.
EGIT_REPO_URI="${REPO}.git"
EGIT_BRANCH="main"
EGIT_SUBMODULES=()

# The ROCm of this box: dev-util/hip-10.2.0-r1 (SLOT 0/10.2), hipBLAS/hipBLAS-common/
# hipBLASLt/rocBLAS 10.2.0, all installed under /usr and NOT under /opt/rocm. The rocm
# eclass has a target list for the 10.* branch (its official list contains gfx1100), so
# ROCM_VERSION=10.2 makes the := floors below name the slot that is really installed.
# ::pf4public pins 7.2, which still resolves here (its recorded RDEPEND reads
# ">=dev-util/hip-7.2:0/10.2="), but a 7.2 floor would also accept an hip-7.2 slot -
# the 0.2.28 hip_backend.cmake reads ROCm 10's CMake packages, 10.2 is the honest floor.
ROCM_VERSION="10.2"

# app/desktop (tauri): no offline crate list, see the CRATES paragraph in the header.
# CRATES stays empty, so ${CARGO_CRATE_URIS} below adds nothing to SRC_URI and the
# Manifest holds only the source tarball.
CRATES="
"
RUST_MIN_VER="1.77"

PYTHON_COMPAT=( python3_{11..15} )

inherit cargo cmake cuda desktop flag-o-matic git-r3 linux-info python-any-r1 rocm xdg-utils

# No KEYWORDS for a live ebuild (Gentoo policy, and the honest answer here): 9999 clones
# the tip of main, and the 0.2.28 comment "an amd64 KEYWORDS would claim a stability
# the package is not tested for" applies more so to a moving tree. An ebuild with an
# empty KEYWORDS is only installable through an explicit acceptance, which this box
# already has: /etc/portage/package.accept_keywords/ml carries "sci-misc/strata **",
# covering the atom in this repository (ACCEPT_KEYWORDS="~amd64" in make.conf alone
# would not accept a keyword-less live ebuild).

# No source in SRC_URI at all: git-r3 brings the tree (EGIT_REPO_URI above), so 9999 owns
# no source DISTFILE and the package Manifest names no distfile for it. Under
# use-manifests=strict that is normal, not a workaround: strict wants a Manifest, and the
# Manifest of this package carries the EBUILD/AUX digests plus the DIST lines of the
# release ebuilds only. ${CARGO_CRATE_URIS} stays the only item (CRATES is empty - header:
# "CRATES ARE NOT OFFLINE-READY...").
# What the old "snapshot, not git-r3" block bought with its 50 MB DISTFILE and its hash
# (a Manifest that states the exact tree, a loud fetch failure when HEAD moved, one
# archive instead of a clone) is gone, and is NOT claimed here any more: see the
# EGIT_* comment for what a live merge guarantees. What git-r3 gives instead is the real
# repository, .git included: the commit of the built tree is readable (strata_tree_commit)
# and upstream's own packaging sees it too.
SRC_URI="
	${CARGO_CRATE_URIS}
"
# No S= line. git-r3 checks the clone out into ${WORKDIR}/${P} (git-r3_checkout's out_dir
# default, no EGIT_CHECKOUT_DIR here), and ${WORKDIR}/${P} is already Portage's default S,
# i.e. ${WORKDIR}/strata-9999 - so the default works and the snapshot's
# ${WORKDIR}/Strata-<sha> folder name is gone with the snapshot. Every path below is
# written relative to ${S}, not to a folder name, and each of the four the phases really
# need was re-checked in the 464a7bde tree (= v0.2.44, 2026-12-27): engine/CMakeLists.txt (CMAKE_USE_DIR, and
# ENGINE_PV), terminal/tools/vision/CMakeLists.txt (the second configure pass),
# app/desktop/src-tauri/Cargo.toml+Cargo.lock (the desktop vendor path of src_unpack),
# and tools/packaging/package_terminal.py (the Control staging) - all present. ${BUILD_DIR}
# is ${S}/engine_build, also ${S}-relative.
DESCRIPTION="Local LLM inference engine with an OpenAI/Anthropic-compatible API, its terminal and desktop shell"
HOMEPAGE="https://github.com/Niko1221/Strata"

LICENSE="MIT"
SLOT="0"

IUSE="build-online cuda desktop hip +model-flashnext model-q4lite hy4 +inkling ling32 old-cpu +python test tui +vision"

# cuda and hip are one engine binary each and CMake refuses both (engine/CMakeLists.txt
# FATAL_ERRORs on a CUDA+HIP configure); desktop needs the network for the host UI; hip
# needs at least one amdgpu_targets_* from the rocm eclass (see strata_hip_archs(),
# which then intersects them with the wave32 list the project accepts); the terminal is
# what starts the engine and what the tui screens draw on; vision is the GPU picture
# reader of the ROCm engine (its CPU sibling is built with the same flag).
REQUIRED_USE="
	?? ( cuda hip )
	?? ( model-flashnext model-q4lite )
	desktop? ( build-online )
	hip? ( ${ROCM_REQUIRED_USE} )
	ling32? ( cuda )
	tui? ( python )
	vision? ( hip )
"

# the host UI (desktop) fetches npm packages at build time; build-online also opens the
# sandbox for the cargo path of src_unpack (header: "CRATES ARE NOT OFFLINE-READY").
# The engine's ctest suite is only built when USE=test (engine/CMakeLists.txt:166).
# What the live source changes about the network, and this line does not paper over it:
# the git clone of src_unpack needs the network EVERY time now, with or without
# USE=build-online, and Portage grants it by itself - the unpack phase is networked when
# PORTAGE_PROPERTIES contains `live` (doebuild.py, the networked= expression), and git-r3
# puts `live` in PROPERTIES. So no IUSE, no PROPERTIES line and no RESTRICT entry is
# added for the clone; `mirror` is inert for 9999 (it has no source distfile to mirror)
# and is kept only to leave this line identical to the release ebuilds; and
# build-online? ( network-sandbox ) is still what opens the network for the npm fetch of
# src_compile (the crate vendoring of src_unpack needs it too, but unpack is already
# open), which REQUIRED_USE's desktop? ( build-online ) guarantees. The live-only case
# (USE=-build-online, which REQUIRED_USE also forces out of desktop) was not exercised:
# the phase check ran with USE=desktop build-online as installed, so only the code rule
# above was read, not the USE=-desktop merge.
RESTRICT="mirror build-online? ( network-sandbox ) !test? ( test )"

# The terminal's runtime set: requirements.txt of 0.2.28, direct imports only (grep
# counts in 0.2.28: rich 42, textual 18, psutil 16, zstandard 9, jinja2 6, regex 2 - and
# truststore once, strata_control/tls.py). No version floors: the pip pins do not match
# the Portage versions, and these packages only have to RUN on one interpreter, the one
# the python/ shim in src_install starts. zstandard (the .strata manifest is zstd) and
# truststore (the OS trust store for TLS) are new in 0.2.28 relative to our 0.2.15 set;
# colorama is Windows-only in requirements.txt, jsonschema/referencing are lazily
# imported with a hint (optfeature below, not RDEPEND).
STRATA_PY_DEPS=$(python_gen_any_dep '
	dev-python/jinja2[${PYTHON_USEDEP}]
	dev-python/numpy[${PYTHON_USEDEP}]
	dev-python/pillow[${PYTHON_USEDEP}]
	dev-python/psutil[${PYTHON_USEDEP}]
	dev-python/pyyaml[${PYTHON_USEDEP}]
	dev-python/regex[${PYTHON_USEDEP}]
	dev-python/requests[${PYTHON_USEDEP}]
	dev-python/truststore[${PYTHON_USEDEP}]
	dev-python/tqdm[${PYTHON_USEDEP}]
	dev-python/zstandard[${PYTHON_USEDEP}]
	')

# strata launch / strata monitor draw their screens with these two and print plain
# lines when either is missing, so they are an option, not a dependency. Note for this
# machine: dev-python/textual is NOT in ::gentoo (it comes from benzene-overlay, where
# 8.2.8 is installed here); a -tui build does not need it.
STRATA_TUI_DEPS=$(python_gen_any_dep '
	dev-python/rich[${PYTHON_USEDEP}]
	dev-python/textual[${PYTHON_USEDEP}]
	')

# hip and hipBLAS are what the engine asks for by name (hip_backend.cmake:69-70
# find_package(hip CONFIG REQUIRED), find_package(hipblas CONFIG REQUIRED)); rocBLAS
# and hipBLASLt are the QUIET probes (:79, :81) whose absence costs the solution tables
# and whose presence the configure proves by STRATA_ROCBLAS_AVAILABLE /
# STRATA_HIPBLASLT_AVAILABLE reading ON. hipBLAS-common is what carries the shared
# hipBLAS headers (in ::pf4public's list since 0.2.23; installed here as 10.2.0).
# REQUIRED_USE has no python? ( ${PYTHON_REQUIRED_USE} ): python-any-r1 sets that
# variable to a sentinel to catch its use, and an any-of group needs no constraint.
RDEPEND="
	python? (
		${STRATA_PY_DEPS}
		tui? ( ${STRATA_TUI_DEPS} )
	)
	cuda? ( dev-util/nvidia-cuda-toolkit:= )
	desktop? (
		>=net-libs/nodejs-24
		dev-libs/glib
		net-libs/webkit-gtk:4.1
		x11-libs/gtk+:3
	)
	hip? (
		>=dev-util/hip-${ROCM_VERSION}:=
		>=sci-libs/hipBLAS-${ROCM_VERSION}:=
		>=sci-libs/hipBLAS-common-${ROCM_VERSION}:=
		>=sci-libs/hipBLASLt-${ROCM_VERSION}:=
		>=sci-libs/rocBLAS-${ROCM_VERSION}:=
	)
"
DEPEND="${RDEPEND}"

# python is a build tool even without USE=python: the tools/ closure of src_install runs
# tools/packaging/package_terminal.py, packaging/stage_tuning.py and
# packaging/package_engine.py run at install time (they import the standard library and
# the tree's own strata_control/ only, no third-party module), and the desktop control
# gets a smoke test on the system python. BDEPEND's any-dep group for desktop is what
# makes that smoke test able to import the terminal.
# git-r3 does state its own ">=dev-vcs/git-1.8.2.1[curl]", but that is a plain BDEPEND=
# in the eclass and the plain BDEPEND= below overwrites it, so the tool the clone needs
# is named here: dev-vcs/git has no slot, and this box runs git 2.98.0 with USE=curl,
# which the https clone of EGIT_REPO_URI uses. NO comment goes inside the assignment -
# Portage parses every token of these strings as an atom, a '#' line there is a parse
# error, not a comment.
BDEPEND="
	dev-vcs/git[curl]
	${PYTHON_DEPS}
	desktop? (
		>=net-libs/nodejs-24[npm]
		$(python_gen_any_dep '
			dev-python/jinja2[${PYTHON_USEDEP}]
			dev-python/numpy[${PYTHON_USEDEP}]
			dev-python/pillow[${PYTHON_USEDEP}]
			dev-python/psutil[${PYTHON_USEDEP}]
			dev-python/pyyaml[${PYTHON_USEDEP}]
			dev-python/regex[${PYTHON_USEDEP}]
			dev-python/requests[${PYTHON_USEDEP}]
			dev-python/truststore[${PYTHON_USEDEP}]
			dev-python/tqdm[${PYTHON_USEDEP}]
			dev-python/zstandard[${PYTHON_USEDEP}]
			')
	)
"

DOCS=( README.md docs/AMD_HIP.md tools/packaging/ENGINE-COMPONENT.md )

# The feed of an unsigned release feed must not be fetched by an install Portage
# manages: files/strata-0.2.28-disable-updater.patch blanks DEFAULT_FEED in
# terminal/strata_cli/update_cmd.py (line 35 of the 0.2.28 source names the URL) and,
# for the tauri shell, empties plugins.updater.endpoints in
# app/desktop/src-tauri/tauri.conf.json (line 69). The wmma-bf16 fix is applied under a
# grep guard in src_prepare, and files/strata-0.2.28-ggml-wmma-bf16.patch is NOT used:
# its target (third_party/strata-ggml/ggml/src/ggml-cuda/mma.cuh) does not exist in
# 0.2.28 (see the header).
# PATCH_PV, not ${PV}: the patch lives in files/ under its release name (0.2.44 now, see PATCH_PV
	# above). Unguarded on purpose - a live tree whose update_cmd.py drifted away from
	# this patch must fail here, not ship a package that fetches an unsigned feed.
PATCHES=( "${FILESDIR}/${PN}-${PATCH_PV}-disable-updater.patch" )

# strata_tree_commit: THE COMMIT OF THE LIVE TREE, measured from the clone instead
# of named by the ebuild - the live source has no pin, so this is the only way
# anything in this file can say what tree is being built. git-r3 does export
# EGIT_VERSION, but inside the fetch/unpack phase only, so the install phases ask
# git themselves; that is possible here and nowhere else, because git-r3 leaves
# .git in ${S} across the phases while a snapshot archive had nothing to ask.
# ${STRATA_TREE_COMMIT} is per phase: each phase runs in its own bash process, so
# every phase that needs the commit asks once.
strata_tree_commit() {
	local c
	c=$(git -C "${S}" rev-parse HEAD 2>/dev/null) || c=
	if [[ ! ${c} =~ ^[0-9a-f]{40}$ ]]; then
		die "cannot read the live commit: git -C ${S} rev-parse HEAD gave '${c}'"
	fi
	STRATA_TREE_COMMIT=${c}
}

# strata_prefix: the package's own tree, computed where get_libdir is safe to call.
strata_prefix() {
	echo "usr/$(get_libdir)/strata"
}

# strata_rocm_root: the ONE ROCm root for the configure and the install phases (the
# src_configure export does not survive into src_install, and packaging/stage_tuning.py
# needs a root with include/hipblaslt/hipblaslt-version.h). Our old 0.2.15 ebuild
# fell back to /opt/therock-bin, which is wrong on this box (env ROCM_PATH/HIP_PATH are
# not set for a foreign build here; hipconfig reports ROCM_PATH :/usr), so the fallback
# is the prefix. Nothing on this system lives under /opt/rocm.
strata_rocm_root() {
	echo "${ROCM_PATH:-${HIP_PATH:-${EPREFIX}/usr}}"
}

# strata_hip_clang: the HIP DEVICE compiler, found rather than assumed. The 0.2.15
# formula ${rocm_root}/lib/llvm/bin/amdclang++ is invalid here (no such file: /usr/lib/
# llvm holds the llvm-slot installs 22 and 23, neither has amdclang); this box has
# /usr/lib/rocm-llvm/bin/amdclang++ and hipconfig --hipclangpath says exactly that.
# Probing (and dying with the list) beats a silent wrong path: hip-10.2.0 itself was
# built against llvm_slot_23 while its runtime clang is ROCm's own 24.0.0git, so
# substituting one LLVM for the other is not an option.
strata_hip_clang() {
	local d c="$(hipconfig --hipclangpath 2>/dev/null)"
	for d in "${ROCM_HIPCLANG:-}" "${c}" "${EPREFIX}/usr/lib/rocm-llvm/bin" \
		"${EPREFIX}/usr/lib/llvm/24" "${EPREFIX}/usr/lib/llvm" "$(strata_rocm_root)/lib/llvm/bin"; do
		[[ -n ${d} && -x "${d}/amdclang++" ]] && { echo "${d}/amdclang++"; return 0; }
	done
	die "cannot find the HIP device compiler (amdclang++). HIP builds need it; the paths tried were:" \
		"$(hipconfig --hipclangpath 2>/dev/null)" "${EPREFIX}/usr/lib/rocm-llvm/bin" \
		"${EPREFIX}/usr/lib/llvm/24 - set ROCM_HIPCLANG=/path/to/the/hip-clang/bin"
}

# strata_hip_bitcode: the amdgcn device bitcode directory for --rocm-device-lib-path.
# /usr/lib/llvm/amdgcn/bitcode (the 0.2.15 guess) does NOT exist on this box; the real
# one is /usr/lib/amdgcn/bitcode, and --rocm-path=/usr alone is not enough (clang would
# then look for /usr/amdgcn/bitcode).
strata_hip_bitcode() {
	local d clangdir
	clangdir="$(dirname "$(strata_hip_clang)")"
	for d in "${ROCM_DEVICE_BITCODE:-}" "${EPREFIX}/usr/lib/amdgcn/bitcode" \
		"${EPREFIX}/usr/lib/llvm/24/lib/amdgcn/bitcode" "${EPREFIX}/usr/lib/llvm/amdgcn/bitcode" \
		"${clangdir}/../amdgcn/bitcode" "$(strata_rocm_root)/lib/amdgcn/bitcode"; do
		[[ -n ${d} && -d ${d} ]] && { echo "${d}"; return 0; }
	done
	die "cannot find the amdgcn device bitcode (needed by --rocm-device-lib-path): \
dev-util/hip must ship amdgcn/bitcode - set ROCM_DEVICE_BITCODE=/path/to/amdgcn/bitcode"
}

# strata_hip_archs: AMDGPU_TARGETS (USE_EXPAND amdgpu_targets, make.conf here says
# gfx1100) intersected with the wave32 list the project accepts. Two reasons: the rocm
# eclass ";"-joins AMDGPU_TARGETS, and a trailing ";" leaves an EMPTY element in the
# CMake list, which hip_backend.cmake answers FATAL_ERROR for; and every target outside
# its three lists (every gfx9xx CDNA part among them) is a FATAL_ERROR too. The lists
# below are engine/cmake/hip_backend.cmake:13-15 of 0.2.28 (validated gfx1100 gfx1103
# gfx1151 gfx1201; community gfx1101 gfx1150 gfx1200; unvalidated-but-built the rest,
# now including the ROCm 10 additions gfx1153 gfx1170/1171/1172 gfx1250). One helper
# used by src_configure, src_compile (the vision pass) and src_install (the manifest's
# archs) keeps the built set, the recorded archs and the tuning tables in agreement.
strata_hip_archs() {
	local supported=(
		gfx1010 gfx1011 gfx1012
		gfx1030 gfx1031 gfx1032 gfx1034
		gfx1100 gfx1101 gfx1102 gfx1103
		gfx1150 gfx1151 gfx1152 gfx1153
		gfx1170 gfx1171 gfx1172
		gfx1200 gfx1201
	)
	local out='' t
	for t in "${AMDGPU_TARGETS[@]%;}"; do
		[[ " ${supported[*]} " == *" ${t} "* ]] || continue
		out+=" ${t}"
	done
	echo "${out# }"
}

# strata_hip_flags: a clang-compatible subset of CXXFLAGS for the device compiler.
# CMake seeds CMAKE_HIP_FLAGS from CMAKE_CXX_FLAGS and amdclang++ dies on gcc-only
# profile switches (-fvect-cost-model=dynamic here); extend the skip list if a newer
# amdclang rejects more.
strata_hip_flags() {
	# CXXFLAGS, filtered down to what amdclang++ takes in the device role. The C/C++
	# TUs of the same build keep the FULL CXXFLAGS: nothing here touches it, so the
	# strictness of make.conf stays in force everywhere except in the HIP translation
	# units listed below.
	local out='' f
	for f in ${CXXFLAGS}; do
		case ${f} in
			-fvect-cost-model=*) ;;	# gcc-only cost-model knob
			-flto*|-ffat-lto-objects) ;;	# LTO: filter-lto below
			-Werror*)
				# This box has WARNING_FLAGS="-Werror=strict-aliasing" in make.conf and
				# this function is what carries CXXFLAGS into CMAKE_HIP_FLAGS, so it
				# would land on the device TUs. The WMMA fragment loaders of the project
				# read a fragment through a vector type
				# (engine/include/strata/kernels/hip_unsloth_wmma.hpp:175:
				# "const uint4 v = *reinterpret_cast<const uint4*>(p);" then
				# __builtin_bit_cast), which clang reports under -Wstrict-aliasing; the
				# wmma patch of files/ changes the fragment TYPE to short, because the
				# amdgcn builtins __builtin_amdgcn_wmma_f32_16x16x16_bf16_w32[_gfx12]
				# declare their fragment parameters as short ext_vectors and this ROCm's
				# amdclang++ refuses __bf16 ones), it does not remove the punning, and it
				# cannot: the fragment bytes reach the builtin arguments only through
				# reinterpret_cast / __builtin_bit_cast, which is the shape of those
				# builtins. So the HIP TU keeps the
				# warning and loses the hard error. /etc/portage/package.env pins
				# nolto.conf to sci-misc/strata (it drops -Werror and LTO), but that is
				# this machine's configuration, not something the ebuild may assume:
				# filtering here is what makes the merge work on a box that has not
				# opted out (the same reason the LTO filter above is here).
				;;
			*) out+=" ${f}" ;;
		esac
	done
	echo "${out# }"
}

# strata_hip_common_config: the two things every HIP pass of this ebuild needs -
# (e) no LTO (the profile's -flto -ffat-lto-objects make ld.bfd load the LLVMgold
# plugin over amdclang's fat-LTO objects: "bfd plugin: LLVM gold plugin has failed to
# create LTO module: Invalid record", the same disease as sci-ml/ggml bug 983121; this
# box also pins nolto.conf on sci-misc/strata through /etc/portage/package.env/00_all,
# but an env file is a user setting, not a contract, so the filter stays); and the
# per-build-type flags file (f) - see its own comment.
strata_hip_common_config() {
	# the per-config flags below must name the config the build really uses.
	# src_configure sets CMAKE_BUILD_TYPE (the cmake.eclass variable) to Release and the
	# vision passes pass -DCMAKE_BUILD_TYPE=Release themselves, so Release is the
	# default here too - a src_compile that reaches this helper without the eclass
	# variable set would otherwise write "CMAKE_HIP_FLAGS_" and silently do nothing.
	local cfg="${CMAKE_BUILD_TYPE:-Release}"
	filter-lto
	# (f) The reason a plain -DCMAKE_HIP_FLAGS_<CONFIG>= does not work: CMake's HIP
	# language module refills that cache entry, and build.ninja then writes its own
	# "-O2 -g -DNDEBUG" AFTER our CMAKE_HIP_FLAGS, where clang lets the LAST -O win -
	# measured on this box, the device code was being built at -O2 while our profile
	# asks for -O3. cmake.eclass wipes CMAKE_{C,CXX,ASM,linker}_FLAGS_<CONFIG> in its
	# common-config cache but has no HIP variant. CMAKE_PROJECT_INCLUDE (CMake >=3.15)
	# is included at the end of every project() call, i.e. after the language defaults
	# exist and before any target is created, so this is where the per-config flags are
	# set: to "-DNDEBUG", which is what upstream builds with (its CMakeLists hard-sets
	# CMAKE_BUILD_TYPE to Release, engine/CMakeLists.txt:91-93, and it is this ebuild
	# that wipes the flags) - -O3 comes from our CFLAGS/CXXFLAGS/CMAKE_HIP_FLAGS, no -g
	# is added, and the asserts of the HIP sources stay compiled out as upstream has
	# them instead of aborting a prompt on a card.
	cat > "${T}/strata-gentoo-flags.cmake" <<-EOF || die
		set(CMAKE_HIP_FLAGS_${cfg^^} "-DNDEBUG" CACHE STRING "" FORCE)
		set(CMAKE_C_FLAGS_${cfg^^} "-DNDEBUG" CACHE STRING "" FORCE)
		set(CMAKE_CXX_FLAGS_${cfg^^} "-DNDEBUG" CACHE STRING "" FORCE)
	EOF
}

# Every -D below is a name that exists in the v0.2.28 sources (grep in
# /tmp/opencode/strata-028, file:line of the declaration in the comment); nothing is
# inherited from the 0.2.15 option names, which no longer parse. Names that are NOT
# passed on purpose: STRATA_MMQ*, STRATA_GGML_DIR/STRATA_SYSTEM_GGML, -DLLAMA_DIR for
# the engine (all absent from the tree, header), and any LTO switch (the project has
# none: no LLTO/STRATA_LTO/USE_LTO anywhere; the vendored ggml has GGML_LTO, default
# OFF, so filter-lto plus the default is the whole story).
src_configure() {
	# the tauri shell of USE=desktop: its crate configuration (the shell lives in
	# app/desktop/src-tauri, CMake/eclass vendor handling in src_unpack)
	if use desktop; then
		cargo_src_configure --manifest-path "${S}/app/desktop/src-tauri/Cargo.toml"
	fi

	# the engine hard-sets CMAKE_BUILD_TYPE to Release only when unset
	# (engine/CMakeLists.txt:91-93); cmake.eclass defaults to RelWithDebInfo, which
	# would add -g and would be the config whose flags the eclass wipes but the -O2 fix
	# (f) below would not name. One name everywhere.
	CMAKE_BUILD_TYPE=Release

	local mycmakeargs=(
		# backend selection: exactly one of cuda/hip (REQUIRED_USE), otherwise the
		# portable CPU tool set (strata-plan / strata-gguf / strata-dequant).
		-DSTRATA_ENABLE_HIP=$(usex hip)
		-DSTRATA_ENABLE_CUDA=$(usex cuda)
		-DSTRATA_ENABLE_SYCL=OFF	# engine/CMakeLists.txt:28, its own project + return()
		-DSTRATA_HIP_GFX906=OFF	# :101, the wave64 CUDA-compat build, forced-CUDA

		# the tarball defaults STRATA_BUILD_TESTS to ON when tests/ + bench/micro are
		# there and the host is x86 (:162-166), so this must be explicit (header: USE
		# FLAGS). STRATA_BUILD_CONVERSATION_TESTS (:178) stays at its default OFF.
		-DSTRATA_BUILD_TESTS=$(usex test)
		-DSTRATA_WERROR=OFF		# :179

		# the expert paths, passed explicitly against default drift: NATIVE_EXPERTS
		# (:182, native IQ expert rows through ggml-cpu) and Q6K_EXPERTS (:146, the
		# Q6_K gate/up grouped kernels of UD-Q6_K_XL / UD-Q5_K_XL) default ON, and so
		# does OWN_CPU_QUANT (:188, the CPU expert pool on Strata's own quant layer).
		# The fused prefill kernels are no longer switchable (0.2.28 has no MMQ).
		-DSTRATA_NATIVE_EXPERTS=ON
		-DSTRATA_Q6K_EXPERTS=ON
		-DSTRATA_OWN_CPU_QUANT=ON
		-DSTRATA_AMD_COMMUNITY_TUNING=ON	# :114, also a run-time switch of the same name

		# one GPU: strata-split-2/3/4 (multi-card, :984) stays off.
		-DSTRATA_BUILD_SPLIT=OFF

		# ---- Model families: what fights is a USE group, not a silent default here.
		# (a) USE=model-flashnext / model-q4lite choose the ONE geometry this engine's
		#     kernels are compiled for, REQUIRED_USE '?? ( model-flashnext model-q4lite )'.
		#     portage's operator accepts AT MOST ONE of the group here (verified on this
		#     box with portage.dep.check_required_use: both flags enabled is rejected), and
		#     model-flashnext carries the + default.  With neither flag enabled the usex
		#     below still picks flash_next, so the Qwen3.8 path never depends on the owner
		#     adding anything, and no existing /etc/portage/package.use has to change.
		#     They cannot coexist by nature: an engine of another shape carries NO
		#     Qwen3.8-Flash-Next kernels, and both occupy slot 0, so switching profiles
		#     is a rebuild that replaces the other option ('emerge -1' of the same PV).
		#     pkg_pretend/pkg_postinst say that out loud; nothing here dies on it.
		# (b) hy4 / inkling / ling32 add a SEPARATE engine binary of the same tree. They
		#     do not touch the geometry, so they do not fight (a) and are NOT in that
		#     group - they are plain opt-ins, OFF except inkling, which upstream defaults
		#     ON (:1112-1113) and which today's build already carries: turning the flag
		#     off is the only way to drop it, so the flag mirrors the current behaviour.
		#     hy4: STRATA_BUILD_HY4 (:1042), strata-hy4 for CUDA or HIP (:1043-1045).
		#     ling32: STRATA_BUILD_LING32 (:1035), documented "CUDA, Mode A" - REQUIRED_USE
		#     keeps it on cuda, its HIP path has never been compiled here.
		#     inkling: STRATA_BUILD_INKLING/INKLING2, its HIP subproject is added by
		#     src/inkling2/CMakeLists.txt:242-243.
		# STRATA_BUILD_HY4_FLASH gets no -D on purpose: outside "CUDA without HIP" the tree
		# sets it OFF itself (:804-806), so on ROCm it is not even a cache entry.
		# STRATA_PF_FUSED (fused int8 prompt experts) is no cmake option either, only an
		# environment/run-config switch (see the header above), so there is no flag for it
		# - and it is a SECOND prefill path that conflicts with the hipBLASLt table of
		# gfx1100 at run time, which is why both are left alone and only reported.
		-DSTRATA_BUILD_INKLING=$(usex inkling)
		-DSTRATA_BUILD_INKLING2=$(usex inkling)
		-DSTRATA_BUILD_HY4=$(usex hy4)
		-DSTRATA_BUILD_LING32=$(usex ling32)

		# verification-window rows: auto is the project's own rule (:125-136: 16 for
		# HIP, 8 for CUDA), passed to document that the tuning is not accidental.
		-DSTRATA_WINDOW_MAX_T=auto

		# The geometry, straight from the model profile (cmake/strata_geometry.cmake:12
		# defaults to flash_next and USE=model-q4lite overrides it - q4_lite is the only
		# other shape THIS tree ships a header for: geometries/{flash_next,q4_lite,
		# q4_mid,q4_big,q4_deep}.hpp, and the q4_lite block of strata_geometry.cmake also
		# pulls STRATA_Q4S/STRATA_Q4_OPT).  hy4/inkling2/ling32 are NOT geometry names
		# here: tools/packaging/shape_build.sh:19-30 stops without geometries/<SHAPE>.hpp,
		# and the feed packages of those families carry their own geometry header
		# (STRATA_GEOMETRY_FILE), which this distfile does not have - so their shape
		# engine cannot be built from this tarball at all (docs/strata-switch.md 5.1.3).
		-DSTRATA_GEOMETRY="$(usex model-q4lite q4_lite flash_next)"
		-DSTRATA_KEEP_SYMBOLS=OFF	# cmake/strata_symbols.cmake:16

		# native build for THIS box: ggml-cpu gets GGML_NATIVE (cmake/strata_ggml.cmake:
		# 36-61) and the profile is -march=znver4. ::pf4public ships the AVX2-baseline
		# portable engine because its package goes to many CPUs; an overlay for one box
		# takes the native one. old-cpu is their older-CPU floor (mutually exclusive
		# with PORTABLE in the project, :60).
		-DSTRATA_PORTABLE=OFF

		# ccache: the vendored ggml asks for it by default (strata_ggml.cmake:10), the
		# vision project too (terminal/tools/vision/CMakeLists.txt:22); FEATURES here
		# has -ccache (globally off), so don't let either project look for it.
		-DGGML_CCACHE=OFF

		# some CMake/nvcc combos pass the imported targets' system include dirs as
		# -isystem, which puts /usr/include ahead of the C++ standard headers and
		# breaks gcc-16's #include_next <math.h> (::pf4public's #544, this box has gcc 16)
		-DCMAKE_NO_SYSTEM_FROM_IMPORTED=ON

		# RUNPATH of the engine: the component's packager REFUSES a package whose ELFs
		# look for libraries in a folder of the build machine (package_engine.py:216-220
		# asks for exactly this pair), and the terminal links the component into the
		# user's store, where the libraries sit beside the binary.
		-DCMAKE_BUILD_WITH_INSTALL_RPATH=ON
		-DCMAKE_INSTALL_RPATH='$ORIGIN'
	)

	if use old-cpu; then
		# ::pf4public's older-CPU floor: ggml-cpu (which computes every CPU expert row)
		# compiled for AVX instead of this host or the AVX2 baseline; "none" would be
		# SSE4.2. The project FATAL_ERRORs when ISA_FLOOR and PORTABLE are both on
		# (:59-61), which is why STRATA_PORTABLE is passed OFF above in both cases, and
		# why old-cpu + the native build cannot be combined.
		mycmakeargs+=( -DSTRATA_ISA_FLOOR=avx )
	fi

	if use cuda; then
		mycmakeargs+=(
			# CUDA_ARCHITECTURES (make.conf) restricts the compute capabilities, see
			# pkg_pretend; the default is ::pf4public's/upstream's recipe.
			-DCMAKE_CUDA_ARCHITECTURES="${CUDA_ARCHITECTURES:-75-real;86-real;89-real;120-real;120-virtual}"
			# nvcc hard-fails on host compilers newer than its table; no-op otherwise
			-DCMAKE_CUDA_FLAGS=-allow-unsupported-compiler
		)
		local -x CUDAHOSTCXX="$(cuda_gccdir)"
		cuda_add_sandbox
		addpredict "/dev/char/"
	fi

	if use hip; then
		local rocm_root="$(strata_rocm_root)"
		local archs="$(strata_hip_archs)"
		local hip_flags="$(strata_hip_flags)"
		[[ -n ${archs} ]] || die "USE=hip but none of the selected targets (${AMDGPU_TARGETS[*]}) is supported: Strata builds wave32 RDNA only, see engine/cmake/hip_backend.cmake:13-15"
		strata_hip_common_config

		export ROCM_PATH="${rocm_root}"
		export HIP_PATH="${rocm_root}"

		mycmakeargs+=(
			# (a) the AMD HIP path spelled out. hipconfig on this box reports
			# HIP_PLATFORM: amd now (our 0.2.15 header claimed nvidia), and CMake's HIP
			# probing is still worth pinning: the compiler and the root are named, so
			# nothing falls back to nvcc or to a /opt/rocm guess.
			-DCMAKE_HIP_PLATFORM=amd
			-DCMAKE_HIP_COMPILER="$(strata_hip_clang)"
			-DCMAKE_HIP_COMPILER_ROCM_ROOT="${rocm_root}"
			# hip/hipblas/rocblas/hipblaslt CMake CONFIG packages: /usr/lib64/cmake is
			# the ROCm install here, and naming the root first keeps the ROCm package
			# set ahead of any ::gentoo one that might appear later.
			-DCMAKE_PREFIX_PATH="${rocm_root}"
			# (c) the device flags: an explicitly clang-compatible subset, plus the ROCm
			# root and the device bitcode path of THIS install. No rocm_use_clang and no
			# rocm_use_hipcc (fix (d)): the host C/CXX compiler stays the system gcc,
			# because the profile's gcc-only switches kill amdclang++ in the host role
			# (which is exactly what ::pf4public's rocm_use_clang call runs into).
			-DCMAKE_HIP_FLAGS="--rocm-path=${rocm_root} --rocm-device-lib-path=$(strata_hip_bitcode)${hip_flags:+ ${hip_flags}}"
			# the (f) file, written by strata_hip_common_config
			-DCMAKE_PROJECT_INCLUDE="${T}/strata-gentoo-flags.cmake"
			# one card, not ::pf4public's hard-coded gfx1100;gfx1201: an extra arch is
			# an extra device compile and an extra arch in the manifest. Space separated
			# is fine: hip_backend.cmake:18 normalises it into its own list.
			-DCMAKE_HIP_ARCHITECTURES="${archs}"
		)
	fi

	cmake_src_configure
}

# strata_vision_build <cpu|hip>: the picture reader, a SECOND CMake project
# (terminal/tools/vision) that is not add_subdirectory-ed by the engine, so it needs
# its own configure+build pass. CPU and HIP cannot share one build directory: both
# build the target strata-vision and the HIP one only renames its output
# (CMakeLists.txt:78,84-90), so one directory would silently give one of the two
# programs. Artifacts land in <build dir>/bin (RUNTIME_OUTPUT_DIRECTORY, :84).
# Its dependencies are what the tree asks for: Threads, stb_image.h from
# engine/third_party/stb (own/CMakeLists.txt:72), and for HIP enable_language(HIP)
# plus find_package(hip/hipblas) in MODULE mode (own/CMakeLists.txt:42-43) and an
# optional hipblaslt CONFIG probe (:139). opencv/llama.cpp/mtmd/ggml: NOT used.
strata_vision_build() {
	local variant="$1" dir="${WORKDIR}/vision-${1}"
	local rocm_root="$(strata_rocm_root)" archs="$(strata_hip_archs)" hip_flags
	local args=(
		-G Ninja
		-S "${S}/terminal/tools/vision"
		-B "${dir}"
		-DCMAKE_BUILD_TYPE=Release
		-DGGML_CCACHE=OFF
		-DSTRATA_VISION_CUDA=OFF
		-DSTRATA_VISION_SYCL=OFF
		-DSTRATA_VISION_METAL=OFF	# :40, Apple-only (the APPLE guard makes it inert here)
		-DSTRATA_VISION_ORACLES=OFF	# :30, the llama.cpp test oracle: never packaged
		# native, as for the engine (the project's own default is ON = AVX2 floor;
		# setup.py, which builds for the machine it runs on, also passes OFF)
		-DSTRATA_PORTABLE=OFF
		-DCMAKE_BUILD_WITH_INSTALL_RPATH=ON
		-DCMAKE_INSTALL_RPATH='$ORIGIN'
		-DCMAKE_PROJECT_INCLUDE="${T}/strata-gentoo-flags.cmake"
	)

	if [[ ${variant} == hip ]]; then
		[[ -n ${archs} ]] || die "USE=vision,hip but no supported amdgpu_targets_* is selected"
		hip_flags="$(strata_hip_flags)"
		args+=(
			-DSTRATA_VISION_HIP=ON
			# :29, mandatory with STRATA_VISION_HIP (FATAL_ERROR :37-39), and it is
			# compiled into the binary as STRATA_VISION_HIP_ARCHS (:90) - the reader
			# refuses a card that is not in this list before its first kernel (gpu_arch.h)
			-DSTRATA_VISION_HIP_ARCHS="${archs// /;}"
			-DCMAKE_HIP_PLATFORM=amd
			-DCMAKE_HIP_COMPILER="$(strata_hip_clang)"
			-DCMAKE_HIP_COMPILER_ROCM_ROOT="${rocm_root}"
			-DCMAKE_PREFIX_PATH="${rocm_root}"
			-DCMAKE_HIP_FLAGS="--rocm-path=${rocm_root} --rocm-device-lib-path=$(strata_hip_bitcode)${hip_flags:+ ${hip_flags}}"
		)
		# MODULE-mode find_package(hip) of own/CMakeLists.txt reads ROCM_PATH/HIP_PATH
		# (this is what upstream's setup.py exports too, before building the reader)
		export ROCM_PATH="${rocm_root}" HIP_PATH="${rocm_root}"
		local -x HIP_PLATFORM=amd HIP_COMPILER=clang HIP_RUNTIME=rocclr
		local -x LD_LIBRARY_PATH="${EPREFIX}/usr/lib64${LD_LIBRARY_PATH:+:${LD_LIBRARY_PATH}}"
	else
		args+=( -DSTRATA_VISION_HIP=OFF )
	fi

	einfo "configuring strata-vision (${variant}) in ${dir}"
	cmake "${args[@]}" || die "the strata-vision (${variant}) configure failed"
	einfo "building strata-vision (${variant})"
	cmake --build "${dir}" --target strata-vision --parallel "$(get_makeopts_jobs)" \
		|| die "the strata-vision (${variant}) build failed"

	local out="${dir}/bin/$([[ ${variant} == hip ]] && echo strata-vision-hip || echo strata-vision)"
	[[ -x ${out} ]] || die "strata-vision (${variant}) did not produce ${out}"
}

src_unpack() {
	# git-r3 first: it clones into ${S}=${WORKDIR}/${P} and exports EGIT_VERSION for this
	# phase. Only then cargo, and only because with CRATES empty cargo_src_unpack has no
	# archive to unpack at all - it walks ${A}, finds nothing, and just writes the cargo
	# config (cargo_gen_config) for the phases that follow (header: "CRATES ARE NOT
	# OFFLINE-READY").
	git-r3_src_unpack
	cargo_src_unpack

	# THE LIVE COMMIT, measured rather than named: recorded in the log so a merge leaves a
	# trace of the tree it really took, and re-measured per phase where it is used
	# (src_install: Control, BUILD.json, --build-id - each phase is its own bash process).
	strata_tree_commit
	einfo "live tree: ${EGIT_BRANCH} at ${STRATA_TREE_COMMIT} (measured from the clone, not pinned)"

	if use desktop; then
		# Two paths, and the choice is deliberately data-driven rather than a flag:
		# (1) a vendor archive named strata-desktop-${MY_PV}-crates.tar.xz in DISTDIR,
		#     which an overlay owner generates ONCE against THIS Cargo.lock (the same
		#     layout ::pf4public's release asset has: a cargo_home/gentoo prefix that
		#     lands on the cargo eclass' vendor dir), i.e. exactly what path (2) writes:
		#       cd app/desktop/src-tauri && cargo vendor --locked /tmp/opencode/v
		#       mkdir -p /tmp/opencode/vend/cargo_home && mv /tmp/opencode/v /tmp/opencode/vend/cargo_home/gentoo
		#       cd /tmp/opencode/vend && tar -cJf \
		#         "$(portageq envvar DISTDIR)/strata-desktop-${MY_PV}-crates.tar.xz" cargo_home
		#     Put that file in DISTDIR and add the SRC_URI line once it exists; the build
		#     is offline from then on.
		# (2) otherwise the ebuild vendors this release's Cargo.lock itself at build
		#     time (cargo vendor --locked into the eclass' vendor dir, see below); the
		#     network is open because desktop? ( build-online ) puts network-sandbox into
		#     RESTRICT. Costs one network round at build time, offline afterwards.
		local crates="${DISTDIR}/strata-desktop-${MY_PV}-crates.tar.xz"
		if [[ -f ${crates} ]]; then
			einfo "using the vendor crate archive $(basename "${crates}")"
			# expanded onto ${WORKDIR} WITHOUT stripping, so that the archive's
			# cargo_home/gentoo prefix lands on the cargo eclass' vendor directory
			tar xJf "${crates}" -C "${WORKDIR}" || die
		else
			# No archive, so the crates of the Cargo.lock the cloned tree carries are vendored
			# here, over the network, into the very directory the eclass replaces crates-io
			# with. Two things this deliberately is NOT:
			#  - not ::pf4public's way for a release (they publish one crate archive per
			#    release themselves; their 0.2.28 asset does not exist - header), and
			#  - not cargo_live_src_unpack either, although for PV=9999 the eclass would
			#    allow it (0.2.28 cannot call it at all: cargo.eclass dies with
			#    "cargo_live_src_unpack only allowed in live/9999 ebuilds" for a
			#    versioned PV). It is not used here for three reasons: it runs cargo
			#    fetch / cargo vendor in the cwd of the phase with no --manifest-path,
			#    so the caller has to move S (and pushd) into app/desktop/src-tauri
			#    just to feed it, which is what ::pf4public's strata-9999.ebuild does;
			#    it vendorses without --locked, so a Cargo.lock that no longer matches
			#    its sources drifts silently, while --locked here at least proves the lock
			#    against the tree it came with (a live tree has no pin that could freeze
			#    it, hence the retry below); and its CARGO_HOME is ${DISTDIR}/cargo-registry,
			#    i.e. a second growing cache in DISTDIR. The path below is the one
			#    0.2.28 uses, so both ebuilds keep vendor-ing crates the same way.
			#    VERIFIED for 9999 on 2026-12-24 against main's tip b931c306: `ebuild
			#    --force … clean setup unpack prepare configure` returned rc=0 for every
			#    phase (USE=hip desktop build-online tui python vision inkling
			#    model-flashnext), this vendor path wrote 525 crate folders (the >100 guard
			#    passed) after --locked refused the tree's lock - see the retry below, which
			#    main still needs. src_compile/src_install were NOT run here: no compiling
			#    and no merging is a subtask's job.
			# A plain `cargo fetch` could not work either: cargo_src_unpack has already
			# run cargo_gen_config, which writes ${ECARGO_HOME}/config.toml with
			#   [source.crates-io] replace-with = "gentoo" (a directory source on
			#   ${ECARGO_VENDOR}) and [net] offline = true
			# and exports CARGO_HOME to that home, so every cargo call of this build is
			# offline against ${ECARGO_VENDOR}. Therefore the fetch runs from a throwaway
			# CARGO_HOME that carries none of that, and `cargo vendor --locked` writes the
			# layout a directory source wants (crate folders + .cargo-checksum.json) taken
			# from Cargo.lock exactly as shipped (--locked: a lock that needs updating is
			# an error, not a silent drift). The build afterwards stays offline.
			# The network is available because desktop? ( build-online ) removed
			# network-sandbox from RESTRICT.
			ewarn "no strata-desktop-${MY_PV}-crates.tar.xz in DISTDIR: the crates of this"
			ewarn "release's Cargo.lock (526 in ${MY_PV}) are being vendored over the network"
			ewarn "now; the log is ${T}/cargo-vendor.log. Build that archive once (recipe in"
			ewarn "the comment above) if this build must be offline."
			local fetch_home="${T}/cargo-fetch-home" vendored
			mkdir -p "${fetch_home}" || die
			# --locked first: for a release it proves the shipped Cargo.lock is the one
			# being vendored. A live tree may legitimately carry a lock cargo wants to
			# rewrite, and then --locked is a refusal, not a proof: at the old pin 4f07a6b1
			# upstream's blanket 0.2.32 -> 0.2.33 version bump also hit the third-party
			# `time-macros` entry of app/desktop/src-tauri/Cargo.lock, leaving version
			# 0.2.33 with the checksum of 0.2.32 (measured 2026-12-18: `cargo vendor
			# --locked` exits 101 "cannot update the lock file ... because --locked was
			# passed", and the same call without --locked resolves time-macros 0.2.32 and
			# rewrites exactly that one line). So on refusal retry without --locked: cargo
			# repairs the lock in ${S} and vendors the resolution it actually used, which
			# is what the offline build afterwards needs. v0.2.40 turned out to carry the same
			# broken lock inside a TAG, and so does v0.2.44 (the entry still sits at
			# :4263-4267 of the release lock, index read 2026-12-27), so strata-0.2.44.ebuild
			# repeats this retry (measured 2026-12-24: the strict call there dies in unpack,
			# rc=101).
			if ! (
				CARGO_HOME="${fetch_home}" CARGO_NET_OFFLINE=false \
				"${CARGO:-cargo}" vendor --locked \
					--manifest-path "${S}/app/desktop/src-tauri/Cargo.toml" \
					"${ECARGO_VENDOR}" > "${T}/cargo-vendor.log" 2>&1
			); then
				ewarn "cargo vendor --locked refused this tree's Cargo.lock (log: ${T}/cargo-vendor.log);"
				ewarn "retrying without --locked - cargo rewrites the lock in \${S} and vendors that resolution"
				(
					CARGO_HOME="${fetch_home}" CARGO_NET_OFFLINE=false \
					"${CARGO:-cargo}" vendor \
						--manifest-path "${S}/app/desktop/src-tauri/Cargo.toml" \
						"${ECARGO_VENDOR}" > "${T}/cargo-vendor-nolock.log" 2>&1
				) || die "vendoring the tauri crates failed with AND without --locked:" \
					"no DISTDIR crate archive either (USE=desktop needs the network: USE" \
					"build-online). Logs: ${T}/cargo-vendor.log, ${T}/cargo-vendor-nolock.log"
			fi
			vendored=$(find "${ECARGO_VENDOR}" -mindepth 1 -maxdepth 1 -type d | wc -l)
			[[ ${vendored} -gt 100 ]] \
				|| die "cargo vendor wrote only ${vendored} crate folders into ${ECARGO_VENDOR}:" \
					"that is not the whole of Cargo.lock, so the offline build would fail later"
			einfo "vendored ${vendored} crate sources into ${ECARGO_VENDOR}"
		fi
	fi
}

src_prepare() {
	use cuda && cuda_src_prepare
	# the engine's CMake project lives in engine/ (0.2.16+); CMAKE_USE_DIR must be set
	# before cmake_src_prepare checks for ${CMAKE_USE_DIR}/CMakeLists.txt
	CMAKE_USE_DIR="${S}/engine"
	cmake_src_prepare	# applies PATCHES (the updater feed)

	# Strata's own RDNA3/WMMA gemms declare their bf16 fragments as __bf16 vectors,
	# which the amdgcn builtins (__builtin_amdgcn_wmma_f32_16x16x16_bf16_w32) reject:
	# they want a short-vector fragment, and the bytes reach the builtin only through a
	# memcpy/bit-cast, so the typedefs becoming short is bit-identical. Still live in
	# 0.2.28 at engine/src/prefill/wmma_gemm.cu:89,508, engine/src/prefill/kernels.cu:2680
	# and (new since 0.2.15) engine/include/strata/kernels/hip_unsloth_wmma.hpp:172,189,
	# 207 - line 189 is the gfx11 branch this card takes. Applied only while the buggy
	# typedef is in the file, so an upstream fix makes this a no-op instead of a broken
	# patch. The vendored ggml is NOT patched: 0.2.28 carries no CUDA/HIP ggml kernels
	# that would need the same fix (find -name mma.cuh over the release: empty), and the
	# three files above are all of the WMMA path Strata compiles for gfx1100.
	#
	# Nothing of terminal/tools/vision is patched either: the reader's WMMA use is the
	# _Float16 form only (terminal/tools/vision/own/vit_gpu.cu has no bf16 fragment), so
	# the defect this patch fixes does not appear there.
	if use hip && grep -q "typedef __bf16 hb16 __attribute__((ext_vector_type(16)));" \
		"${S}/engine/src/prefill/wmma_gemm.cu"; then
		# the patch of files/ rebased onto the release line (it carries its own header saying why)
		# the typedefs become short, which anchors it touches and why the third typedef
		# of hip_unsloth_wmma.hpp - the #else stub whose mma() is __builtin_trap() - is
		# deliberately left alone: unreachable for gfx1100/gfx1201). Nothing is patching
		# the vendored ggml here: 0.2.28 has no CUDA/ROCm ggml kernels of its own to fix
		# (find -name mma.cuh over the release: empty), so no such patch is referenced.
		# PATCH_PV (see the variable): the file under files/ carries the release name (0.2.44) of
		# this patch, and that pair was last proved against main's tip 464a7bde = v0.2.44^{}
		# (2026-12-27, on the byte-identical release tree) with -F0: no hunk had moved. The grep guard above is what lets a live tree that
		# fixed the typedef skip it instead of failing on a stale patch.
		eapply "${FILESDIR}/${PN}-${PATCH_PV}-wmma-bf16.patch"
	fi

	if use vision; then
		[[ -f ${S}/terminal/tools/vision/CMakeLists.txt ]] \
			|| die "USE=vision, but terminal/tools/vision is not in this release's sources"
	fi

	# the engine version, for the component folder name and its manifest: the CMake
	# project version of engine/CMakeLists.txt (0.1.96 at main's tip 464a7bde = v0.2.44,
	# measured 2026-12-27; 0.1.93 at b931c306 on 2026-12-24; 0.1.92 at v0.2.40, 0.1.81 in
	# v0.2.32), NOT ${PV}.
	ENGINE_PV=$(sed -n 's/^[[:space:]]*project([^)]*VERSION[[:space:]]*\([0-9][0-9.]*\).*/\1/p' \
		"${S}/engine/CMakeLists.txt" | head -n 1)
	if use cuda || use hip; then
		[[ -n ${ENGINE_PV} ]] || die "cannot find the engine version in engine/CMakeLists.txt"
	fi
}

src_compile() {
	if use desktop; then
		# the host web shell (vite). app/host/dist is NOT in the tarball, and the tauri
		# shell embeds app/host/dist at compile time, so this runs before cargo. The
		# fetch is why desktop implies build-online.
		einfo "building the host UI (npm)"
		local -x NPM_CONFIG_CACHE="${WORKDIR}/.npm"
		(
			cd "${S}/app/host" || die
			npm install --no-audit --no-fund || die
			npm run build || die
		)

		# tauri embeds every bundle.resources path (app/desktop/src-tauri/tauri.conf.json
		# lists host/dist, host/server, host/package.json, resources/{node,control,
		# harness,engine-bundle}); resources/harness is not in the tree and is never
		# staged, but the folder has to exist for the embed step (as in ::pf4public)
		mkdir -p "${S}/app/desktop/src-tauri/resources/harness" || die

		# the node runtime is the system node: src_install puts a launcher at the
		# bundled resources/node/node path, so nothing is fetched (cargo_src_configure
		# for the crate ran in src_configure)
		cargo_src_compile
	fi

	if use test; then
		# everything, including the ctest binaries (STRATA_BUILD_TESTS=ON)
		cmake_src_compile
	else
		# exactly the binaries src_install installs. strata-plan, strata-gguf and
		# strata-dequant are built for every backend (engine/CMakeLists.txt:757,285,288)
		# and ::pf4public does not ship them: they are the read-the-GGUF / plan probes.
		local targets=( strata-plan strata-gguf strata-dequant )
		if use cuda; then
			targets+=( strata )
		elif use hip; then
			# The engine plus the GPU diagnostic a release configure still defines:
			# strata-device (engine/cmake/strata_gpu_engine.cmake:23 on HEAD main).
			# strata-load / strata-concurrent / strata-overlap are deliberately NOT
			# requested: upstream #6731 gated them under if(STRATA_BUILD_TESTS)
			# (:31-40 in the v0.2.40 tree; the same gate at :31-44 in v0.2.44 = HEAD main,
			# re-anchored 2026-12-27), while v0.2.32 still had
			# them ungated (:28,31,35 - which is why older ebuilds named them safely).
			# With STRATA_BUILD_TESTS=OFF (every USE=-test build) ninja refuses the list
			# and the merge dies before a single HIP source is compiled:
			#   ninja: error: unknown target 'strata-load', did you mean 'strata-plan'?
			# (measured on this box 2026-12-24 against strata-0.2.40; HEAD main carries
			# the identical gate, so 9999 would fail the same way). The USE=test pass
			# still builds them, and src_install installs them there.
			# strata-q36/strata-q36ref and the CUDA-shaped extras are not installed,
			# so they are not device-compiled for nothing either.
			targets+=( strata strata-device )
		fi
		cmake_src_compile "${targets[@]}"
	fi

	# the two picture readers, each in its own pass (see strata_vision_build)
	if use vision; then
		if [[ ! -f ${T}/strata-gentoo-flags.cmake ]]; then
			strata_hip_common_config
		fi
		strata_vision_build cpu
		strata_vision_build hip
	fi
}

src_install() {
	local libdir="$(strata_prefix)"
	einstalldocs

	# The engine ships almost no install() rules (only src/inkling2 installs its own
	# target), and with Ninja CMake creates no usable 'install' target for the rest -
	# nothing installs the engine binary or the terminal. Everything goes in by hand.
	dobin "${BUILD_DIR}"/strata-plan
	dobin "${BUILD_DIR}"/strata-gguf
	dobin "${BUILD_DIR}"/strata-dequant

	if use cuda || use hip; then
		if use hip; then
			dobin "${BUILD_DIR}"/strata-device
			if use test; then
				# only a STRATA_BUILD_TESTS=ON configure defines these three (upstream
				# #6731), i.e. only the USE=test pass of src_compile builds them; in a
				# release configure ${BUILD_DIR}/strata-load simply does not exist and
				# dobin would die here instead of in src_compile.
				dobin "${BUILD_DIR}"/strata-load
				dobin "${BUILD_DIR}"/strata-concurrent
				dobin "${BUILD_DIR}"/strata-overlap
			fi
			strata_engine_component hip
		else
			strata_engine_component cuda
		fi
	fi

	if use python; then
		# ---- the terminal: the strata command, the API server, the installer. Data
		# only: no pip, no python-install, no venv. Keeping upstream's archive layout is
		# also what makes `strata install` run setup.py in its download-only Control
		# mode instead of the source-checkout mode that would try to build an engine
		# into /usr (VERSION + python/bin below are what mark it as a bundle).
		insinto "/${libdir}"
		doins terminal/strata.py terminal/setup.py terminal/requirements.txt terminal/requirements-monitor.txt
		doins -r terminal/strata_cli terminal/strata_control terminal/serve
		doins -r terminal/data

		insinto "/${libdir}/bench"
		doins -r terminal/bench/prompts

		insinto "/${libdir}/bin"
		doins terminal/bin/strata
		# the tarball ships it 0775, the git checkout 0755: keep the mode explicit
		fperms 0755 "/${libdir}/bin/strata"

		insinto "/${libdir}/ref"
		doins terminal/ref/load.py

		insinto "/${libdir}/docs"
		doins docs/MANAGEMENT_PROTOCOL.md docs/TERMINAL_LAUNCH.md
		# doins keeps using the last insinto: without this reset the tools closure
		# below lands in /${libdir}/docs/tools and the terminal dies at import time
		# with "No module named 'tools.gguf_reader'" (seen on a real merge 9999).
		insinto "/${libdir}"

		# the tools modules the terminal's own paths import: the same closure
		# tools/packaging/package_terminal.py stages into its archive, computed from the
		# upstream constants (INSTALLER_TOOLS / INSTALLER_SCRIPTS / setup_tool_imports /
		# local_imports / TOOLS_SUBSET) instead of guessed at. chat.py and highlight.py
		# go in by name: the closure misses them, but the tools package reaches them.
		local stage t dest
		stage="${T}/tools-stage"
		mkdir -p "${stage}/tools" || die
		while IFS= read -r t; do
			# a closure entry may carry a subpath, so the stage dir is made per entry
			dest="${stage}/tools/${t}.py"
			mkdir -p "$(dirname "${dest}")" || die
			cp "terminal/tools/${t}.py" "${dest}" || die "cannot stage tools/${t}.py"
		done < <(
			"${PYTHON:-python3}" - "${S}" <<'EOF'
import importlib.util, sys
spec = importlib.util.spec_from_file_location("pt", sys.argv[1] + "/tools/packaging/package_terminal.py")
pt = importlib.util.module_from_spec(spec)
spec.loader.exec_module(pt)
names = set(pt.INSTALLER_TOOLS) | set(pt.INSTALLER_SCRIPTS) | set(pt.setup_tool_imports(pt.ROOT))
tools = pt.local_imports(pt.ROOT, tuple(sorted(names)))
[print(name[:-3] if name.endswith(".py") else name) for name in sorted(set(tools) | set(pt.TOOLS_SUBSET))]
EOF
		)
		cp terminal/tools/chat.py terminal/tools/highlight.py "${stage}/tools/" || die
		doins -r "${stage}/tools"

		# the terminal's own version label: strata_cli.version() reads exactly this file
		echo "${PV}" > "${D}/${libdir}/VERSION" || die

		# bin/strata looks for <root>/python/bin/python3 (the private runtime of
		# upstream's terminal archive) before anything on PATH: these shims start the
		# implementation python_setup picked, user site-packages kept out.
		strata_python_shims "${D}/${libdir}/python/bin" "/${libdir}/python/bin"

		# /usr/bin/strata is not a symlink to bin/strata: it first links the packaged
		# engine store into the user's component store (header: LAYOUT)
		strata_launcher strata "the Strata terminal" "/${libdir}/bin/strata"
	fi

	if use desktop; then
		# the tauri shell looks for its resources (host/server/index.mjs) beside itself
		# or in <bindir>/../lib/strata-desktop - a literal lib, not $(get_libdir), and
		# nothing else is tried, so this location is not optional (::pf4public's finding)
		local desktopdir="usr/lib/strata-desktop"

		exeinto "/${desktopdir}"
		doexe "${S}/app/desktop/src-tauri/target/release/strata-desktop"
		strata_launcher strata-desktop "the Strata desktop app" "/${desktopdir}/strata-desktop"

		insinto "/${desktopdir}/host"
		doins -r "${S}/app/host/dist" "${S}/app/host/server"
		doins "${S}/app/host/package.json"

		# the host runs on the system node: the app only ever looks at the bundled
		# resources/node/node path
		local nbin="${D}/${desktopdir}/node"
		mkdir -p "${nbin}" || die
		cat > "${nbin}/node" <<-EOF
		#!/bin/sh
		# Strata host: starts the system node
		exec /usr/bin/node "\$@"
		EOF
		fperms 0755 "/${desktopdir}/node/node"

		# control: the python parts of the terminal, no interpreter and no wheels (the
		# control runs on the system python of PYTHON_COMPAT)
		strata_tree_commit	# the sha of the live tree, measured in ${S}/.git
		local -x STRATA_COMMIT="${STRATA_TREE_COMMIT}"
		strata_stage_control "${S}" "${D}/${desktopdir}/control"
		strata_python_shims "${D}/${desktopdir}/control/python/bin" "/${desktopdir}/control/python/bin"

		# the system python has to run the control: fail the build, not the app
		( cd "${D}/${desktopdir}/control" || die
			PYTHONNOUSERSITE=1 ./python/bin/python3 strata.py --version ) \
			|| die "the control component does not run on the system python (${PYTHON})"

		# No engine-bundle/ on purpose: the app's host copies a bundle into the user's
		# store at a start that finds none and then deletes the copy from the install
		# folder (app/host/server/bundled-engine.mjs removeVerifiedBundle). The launcher
		# links the packaged engine instead - no second copy on disk, and no root run
		# deleting package files.

		newicon "${S}/app/desktop/src-tauri/icons/icon.png" strata-desktop.png
		make_desktop_entry --eapi9 "/usr/bin/strata-desktop" \
			-n "Strata" -i "strata-desktop" \
			-c "Development;Science;" -C "Local AI, tuned to one model."
	fi

	# No env.d on purpose (header: LAYOUT - #533). Nothing is bundled and nothing is
	# prebuilt here, so no QA_DT_FLOW / QA_PREBUILT / QA_EXECSTACK override is needed:
	# every ELF this package installs was compiled by this build, and the ROCm and
	# system libraries stay in the system (see strata_engine_component).
}

# strata_python_shims <staging dir> <image path>: python, python3 and ${EPYTHON}
# starting the implementation python_setup picked, without the user's site-packages
# (upstream's bundle layout under python/bin/, where bin/strata looks first).
strata_python_shims() {
	local stage="$1" image="$2" pname py="${PYTHON}"
	# ${PYTHON} is exported by python_setup in pkg_setup; when src_install runs as a
	# separate phase (ebuild install, or a resumed merge) it may be unset, and an empty
	# value there would write a broken shim. Fall back to the interpreter python3 names
	# - one of PYTHON_TARGETS here either way - and say which one was used.
	[[ -n ${py} ]] || py="$(command -v python3)"
	[[ -n ${py} ]] || die "cannot resolve a python interpreter for the ${image} shims"
	mkdir -p "${stage}" || die
	for pname in python python3 "${EPYTHON:-python3}"; do
		cat > "${stage}/${pname}" <<-EOF || die
		#!/bin/sh
		# Strata (sci-misc/strata): starts the system python (${py})
		export PYTHONNOUSERSITE=1
		export PYTHONDONTWRITEBYTECODE=1
		exec "${py}" "\$@"
		EOF
		fperms 0755 "${image}/${pname}"
	done
}

# strata_launcher <name> <what> <target>: /usr/bin/<name> from files/strata-launcher.in
# - links the packaged engine store into the user's own component store (dropping its
# own dead symlinks on the way), then execs <target>. @PV@ is substituted too, so the
# launcher can name this package in a message; tokens the template does not use are
# simply never matched.
strata_launcher() {
	local name="$1" what="$2" target="$3" prefix="/$(strata_prefix)"
	sed -e "s|@NAME@|${name}|g" -e "s|@WHAT@|${what}|g" -e "s|@PV@|${PV}|g" \
		-e "s|@SYSCOMPS@|${prefix}/components|g" -e "s|@TARGET@|${target}|g" \
		"${FILESDIR}/strata-launcher.in" > "${T}/${name}" || die
	newbin "${T}/${name}" "${name}"
}

# strata_stage_control <source root> <output dir>: the desktop Control payload - the
# same python file set tools/packaging/package_terminal.py puts into its archive, minus
# the interpreter and the wheels. Ported from ::pf4public's files/stage-control.py into
# the ebuild so this package needs no extra files/ helper; the file list still comes
# from the upstream constants (PAYLOAD, TOOLS_SUBSET, add_installer), so it follows the
# tree instead of a hand-maintained list. The STRATA_COMMIT environment names the commit
# by measurement. Since the live clone carries .git, the staged python could read it
# itself (package_terminal.build_commit falls back to `git rev-parse HEAD`), but it
# does not have to: the explicit value wins, is the same sha the phase logged, and
# does not depend on git being reachable from the staging directory.
strata_stage_control() {
	local src="$1" out="$2"
	python3 - "${src}" "${out}" <<'PY' || die "the Control staging failed"
import pathlib, shutil, sys

root, out = map(pathlib.Path, sys.argv[1:3])
for candidate in (root / "tools" / "packaging", root / "packaging"):
    if (candidate / "package_terminal.py").exists():
        sys.path.insert(0, str(candidate))
        break
else:
    raise SystemExit("cannot find tools/packaging/package_terminal.py")
import package_terminal as pt  # noqa: E402

REPO = getattr(pt, "REPO", pt.ROOT)      # 0.2.16+: ROOT is the terminal tree, REPO the repo root
TROOT = pt.ROOT
out.mkdir(parents=True, exist_ok=True)


def payload_src(item):                   # docs/ is the repository's, the rest the terminal's
    return (REPO if item.startswith("docs/") else TROOT) / item


def copy(rel, src):
    dst = out / rel
    if dst.exists():
        shutil.rmtree(dst) if dst.is_dir() else dst.unlink()
    if src.is_dir():
        shutil.copytree(src, dst, ignore=pt.ignore)
    else:
        dst.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(src, dst)


for item in pt.PAYLOAD:
    src = payload_src(item)
    if not src.exists():
        raise SystemExit(f"missing payload item: {item}")
    copy(item, src)

tools_dir = out / "tools"
tools_dir.mkdir(exist_ok=True)
for item in pt.TOOLS_SUBSET:
    src = TROOT / "tools" / item
    if not src.exists():
        raise SystemExit(f"missing tools module: {item}")
    shutil.copy2(src, tools_dir / item)

pt.add_installer(out, source=TROOT)

version = pt._source_version()
(out / "VERSION").write_text(version + "\n", encoding="utf-8")
commit = pt.build_commit()
if commit:
    (out / "COMMIT").write_text(commit + "\n", encoding="utf-8")

bin_dir = out / "bin"
bin_dir.mkdir(exist_ok=True)
shutil.copy2(TROOT / "bin" / "strata", bin_dir / "strata")
(bin_dir / "strata").chmod(0o755)
(out / "README.txt").write_text(pt._readme(version, pt.host_target()), encoding="utf-8")
print(f"staged the Control python parts into {out}")
PY
}

# strata_engine_component <cuda|hip>: the built engine as an ENGINE COMPONENT, which
# is the only supported way for the terminal to start it (strata_control/
# engine_component.py resolves "component:strata-engine", read_manifest() validates the
# schema and verify(full=True) re-hashes the files at every start: a bare /usr/bin
# symlink is not an installation, and editing the manifest afterwards breaks the start).
# The manifest is written by upstream's own tools/packaging/package_engine.py, because
# it is the only code that knows the schema, the licence-notice rules and the RUNPATH
# guard, and it verifies what it wrote (full=True) before renaming the staging folder
# into place. Hand-writing the JSON was the alternative and is deliberately NOT taken:
# the packager needs no network and nothing heavy (standard library + this tree's
# strata_control/), it refuses a wrong package loudly HERE instead of at every start, it
# picks the readers out of --src by name (package_engine.py:62 lists strata-vision and
# strata-vision-hip), it lays licenses/ with the notice for the statically linked
# third-party code (lib_notices.ensure: put(STATIC) is unconditional), and it records
# the sha256/bytes of every file itself. What IS written here is the part upstream only
# writes for CUDA/macOS: the vision keys of BUILD.json (see VISION in the header),
# because stamp_vision_archs() only records CUDA sm_* numbers.
strata_engine_component() {
	local backend="$1" libdir="$(strata_prefix)" rocm_root stage archs arch
	local variant='' arch_args=() allow_args=()

	# ENGINE_PV is set in src_prepare; recomputed here when this phase runs on its own
	# (make install / a single-phase run), because the manifest and the folder name are
	# built from it.
	if [[ -z ${ENGINE_PV} ]]; then
		ENGINE_PV=$(sed -n 's/^[[:space:]]*project([^)]*VERSION[[:space:]]*\([0-9][0-9.]*\).*/\1/p' \
			"${S}/engine/CMakeLists.txt" | head -n 1)
	fi
	[[ -n ${ENGINE_PV} ]] || die "cannot read the engine version from engine/CMakeLists.txt (the component needs it for its folder name and manifest)"

	# the sha that goes into BUILD.json "source" and into --build-id below: the live tree
	# has no pin, so the commit is asked of the clone (every phase pays one git call for it)
	strata_tree_commit

	# --arch is what the manifest records as the component's architectures
	# (engine_component.py:357-360 refuses an empty archs list for a non-cpu backend of
	# schema 2), and it must match what was compiled and which tuning tables are staged:
	# so it is filled per backend below, not from a single guess here.
	arch_args=()

	stage="${T}/engine-stage"
	rm -rf "${stage}" || die
	mkdir -p "${stage}" || die
	cp "${BUILD_DIR}/strata" "${stage}/" || die

	if [[ ${backend} == hip ]]; then
		variant='rx7900'	# the variant of the golden upstream rx7900 build of this card
		rocm_root="$(strata_rocm_root)"

		# one --arch per compiled gfx target (the option is repeatable,
		# package_engine.py:357); the same list strata_engine_archs reads back from the
		# configure cache, so manifest, BUILD.json and tuning/ cannot drift apart.
		for arch in $(strata_engine_archs); do
			arch_args+=( --arch "${arch}" )
		done
		[[ ${#arch_args[@]} -gt 0 ]] || die "no HIP architecture recorded in the configure: the component would have no archs"

		# the picture readers, beside the engine binary: that is the only place
		# strata_control/vision_reader.find() looks. --no-picture-reader is NOT passed
		# then (it is the flag that marks a package as text-only on purpose); without
		# USE=vision it is, so the choice is stated instead of implicit.
		if use vision; then
			cp "${WORKDIR}/vision-cpu/bin/strata-vision" "${stage}/" || die
			cp "${WORKDIR}/vision-hip/bin/strata-vision-hip" "${stage}/" || die
		fi

		# BUILD.json first: the engine's own build record. stage_tuning.py below only
		# adds hipblaslt_version to it (it reads, merges and rewrites it).
		# "portable": false because both projects were configured with
		# -DSTRATA_PORTABLE=OFF (native this box); "vision_archs" is deliberately a list
		# of gfx names (pictures.py._reader_archs also accepts a "gfx1100" string form,
		# and package_engine --stamp-vision would have written the CUDA number form only)
		# so the runtime can gate the GPU reader on the card before starting it.
		# No "hipblaslt_table" key: that switch is read from the environment
		# (STRATA_HIPBLASLT_TABLE) or the run config ("hipblaslt_table": true), never
		# from BUILD.json (hipblaslt_tuning.py:161-169) - and on gfx1100 the table is
		# opt-in because AUTO_USES_TABLE is False and AUTO_ARCHS is gfx1151/gfx1150/
		# gfx1103 (:34,37). Writing it here would be an inert key; pkg_postinst says how
		# to switch it on instead.
		python3 - "${stage}/BUILD.json" "${ENGINE_PV}" "${MY_PV}" "${STRATA_TREE_COMMIT}" \
			"${variant}" "$(strata_engine_archs)" "$(usex vision)" <<'PY' || die
import json, sys
path, engine_pv, pv, commit, variant, archs, vision = sys.argv[1:8]
arch_list = [a for a in archs.split() if a]
out = {
    "version": engine_pv,
    "source": "gentoo sci-misc/strata v%s %s" % (pv, commit[:12]),
    "variant": variant,
    "archs": arch_list,
    "portable": False,
}
if vision == "yes":
    out.update({"vision": "gpu", "vision_cpu": "strata-vision",
                "vision_gpu": "strata-vision-hip", "vision_archs": arch_list})
with open(path, "w", encoding="utf-8") as f:
    json.dump(out, f, indent=1)
    f.write("\n")
PY

		# the hipBLASLt version of the ROCm the engine links against, read from
		# ${rocm_root}/include/hipblaslt/hipblaslt-version.h (1.5.0 -> 100500 here),
		# and the matching tables of THIS tree into <stage>/tuning/: for gfx1100 that is
		# terminal/tools/hip/gfx1100-hipblaslt-100500.txt, i.e. NOT the 100200 table of
		# the golden ROCm-7.2 component, whose numbers do not apply to hipBLASLt 1.5.
		# Without hipblaslt_version the packager refuses the package (check_stage).
		"${PYTHON:-python3}" "${S}/tools/packaging/stage_tuning.py" \
			--stage "${stage}" --archs "$(strata_engine_archs)" --rocm "${rocm_root}" || die

		# the libraries this component deliberately leaves to the system. collect_libs.py
		# is what writes this file upstream, and it is not run, because nothing is
		# bundled (header: "THE COMPONENT IS NOT SELF-CONTAINED"): at install time it
		# would resolve the ROCm SONAMEs under /usr and move them into the SYSTEM list
		# anyway. The same list, declared: the SONAMEs of /usr/lib64 as installed here
		# (hip 7.17, rocBLAS 5.8, hipBLAS 3.8, hipBLASLt 1.5, comgr 3.5,hsa 1.21) plus
		# the base C/C++ runtime. The exact set per binary is only proven by ldd over a
		# built binary, which has not been run (NOT VERIFIED).
		cat > "${stage}/SYSTEM-LIBS.txt" <<-EOF
		libamd_comgr.so.3
		libamdhip64.so.7
		libgcc_s.so.1
		libgomp.so.1
		libhipblas.so.3
		libhipblaslt.so.1
		libhsa-runtime64.so.1
		libm.so.6
		librocblas.so.5
		libstdc++.so.6
		EOF
	else
		# CUDA: ::pf4public's shape (no tuning tables, the toolkit's libraries named,
		# the compute capabilities as sm_/compute_ tokens in the manifest). Carried over
		# for flag compatibility with ::pf4public; NOT exercised on this box (AMD only).
		local cuda_pv arch_nums cuda_archs cuda_arch num tokens token arch_seen
		cuda_archs="${CUDA_ARCHITECTURES:-75-real;86-real;89-real;120-real;120-virtual}"
		cuda_pv=$(nvcc --version 2>/dev/null | sed -n 's/.*release \([0-9][0-9]*\.[0-9][0-9]*\).*/\1/p')
		for cuda_arch in ${cuda_archs//;/ }; do
			num=${cuda_arch%%-*}
			case ${cuda_arch} in
				*-virtual) tokens="compute_${num}" ;;
				*-*) tokens="sm_${num}" ;;
				*) tokens="sm_${num} compute_${num}" ;;
			esac
			for token in ${tokens}; do
				[[ ${arch_seen} == *" ${token} "* ]] || { arch_seen+=" ${token}"; arch_args+=( --arch "${token}" ); }
			done
		done
		arch_nums=$(printf '%s\n' ${cuda_archs//;/ } \
			| sed 's/-.*//' | sort -nu | paste -sd ';' -)
		cat > "${stage}/BUILD.json" <<-EOF
		{
			"version": "${ENGINE_PV}",
			"source": "gentoo sci-misc/strata v${MY_PV} ${STRATA_TREE_COMMIT:0:12}",
			"archs": "${arch_nums}",
			"cuda": "${cuda_pv}",
			"portable": $(usex old-cpu false true)
		}
		EOF
	fi

	# the packager refuses a component whose imports are neither bundled nor OS/driver
	# libraries (packaging/binary_deps.py). These are RDEPEND-provided and their libdir
	# is in the ldconfig cache; libgomp is allowed for every backend, as ::pf4public
	# learned since 0.2.23 (the vendored ggml has GGML_OPENMP forced OFF by
	# engine/cmake/strata_ggml.cmake, so it may not even be needed - naming it is free).
	allow_args=( --allow-lib libgomp.so.1 )
	if [[ ${backend} == hip ]]; then
		allow_args+=( --allow-lib libamdhip64.so.7 --allow-lib libhipblas.so.3
			--allow-lib libhipblaslt.so.1 --allow-lib librocblas.so.5
			--allow-lib libamd_comgr.so.3 --allow-lib libhsa-runtime64.so.1 )
	else
		allow_args+=( --allow-lib libcublas.so.13 --allow-lib libcublasLt.so.13
			--allow-lib libcudart.so.13 )
	fi

	# the packaging itself. --tree: the default file set of package_engine.py is the
	# entrypoint + libraries + BUILD.json + licence files + the picture reader by the
	# name strata-vision (READER_NAMES:65), so with --tree the extra strata-vision-hip,
	# the tuning/ and licenses/ subfolders and SYSTEM-LIBS.txt come along too (the HIP
	# release packages are built that way, for their rocm/ tree).
	# --no-picture-reader says "this package is text-only on purpose": functionally it
	# is allow_none, i.e. it only lifts the packager's refusal of a reader-less package
	# on macOS (package_engine.py:87-94,197), and check_picture_reader's arch demand is
	# CUDA-only (sm_ tokens), so on a Linux HIP package it changes nothing either way.
	# It is passed here exactly when USE=-vision, so that the build log states the
	# intent instead of a reader silently being absent.
	local pack_args=( --tree )
	use vision || pack_args+=( --no-picture-reader )
	# the live commit is part of the id: for a live package ${PV} alone says nothing
	# about the tree that was built, and package_engine writes this id into the
	# component manifest, so a running engine names the commit it came from
	local build_id="gentoo-${PV}-${STRATA_TREE_COMMIT:0:12}"
	local notes="Gentoo sci-misc/strata-${PV}: engine"
	if [[ ${backend} == hip ]]; then
		build_id+="+rocm${ROCM_VERSION}"
		pack_args+=( --variant "${variant}" )
		notes+=" + the ROCm of the system (its libraries are not bundled)"
	else
		build_id+="+cuda"
		notes+=" + the CUDA toolkit of the system (its libraries are not bundled)"
	fi
	use vision && notes+=" + the CPU and GPU picture readers"

	python3 "${S}/tools/packaging/package_engine.py" \
		--src "${stage}" \
		--backend "${backend}" \
		--version "${ENGINE_PV}" \
		--platform linux-x86_64 \
		--out "${D}/${libdir}/components/engine" \
		"${arch_args[@]}" \
		"${allow_args[@]}" \
		--build-id "${build_id}" \
		--notes "${notes}" \
		"${pack_args[@]}" || die "packaging the engine component failed"

	# estrip (after src_install) would break the component's integrity: the manifest
	# records the SHA-256 of every file, so the binaries must survive unstripped
	dostrip -x "/${libdir}/components/engine"
}

# strata_engine_archs: the architectures of the BUILT engine, i.e. what the manifest,
# the tuning tables and BUILD.json must agree on. Read back from the configure cache
# when it exists (its entry type is UNINITIALIZED - hip_backend.cmake only writes the
# CACHE default when the variable is undefined, and this ebuild always passes -D - so
# the type is matched as "anything but =", not as STRING); falls back to the same
# intersection strata_hip_archs computed for the configure.
strata_engine_archs() {
	local archs=''
	if [[ -f ${BUILD_DIR}/CMakeCache.txt ]]; then
		archs=$(sed -n 's/^CMAKE_HIP_ARCHITECTURES:[^=]*=\(.*\)/\1/p' "${BUILD_DIR}/CMakeCache.txt" | head -n 1)
		archs="${archs//;/ }"
	fi
	[[ -n ${archs} ]] || archs="$(strata_hip_archs)"
	echo "${archs}"
}

python_check_deps() {
	# the terminal - and the desktop's Control, the same server - runs on the
	# implementation python_setup picked: all of its packages must be built for it
	python_has_version \
		"dev-python/jinja2[${PYTHON_USEDEP}]" \
		"dev-python/numpy[${PYTHON_USEDEP}]" \
		"dev-python/pillow[${PYTHON_USEDEP}]" \
		"dev-python/psutil[${PYTHON_USEDEP}]" \
		"dev-python/pyyaml[${PYTHON_USEDEP}]" \
		"dev-python/regex[${PYTHON_USEDEP}]" \
		"dev-python/requests[${PYTHON_USEDEP}]" \
		"dev-python/truststore[${PYTHON_USEDEP}]" \
		"dev-python/tqdm[${PYTHON_USEDEP}]" \
		"dev-python/zstandard[${PYTHON_USEDEP}]" || return 1
	if use tui; then
		python_has_version \
			"dev-python/rich[${PYTHON_USEDEP}]" \
			"dev-python/textual[${PYTHON_USEDEP}]" || return 1
	fi
}

pkg_pretend() {
	local libdir="$(strata_prefix)"

	# What this guard is really about: a sci-misc/strata merged from ANOTHER repository.
	# Portage replaces the installed package on its own - same category, package and slot,
	# so the old one is unmerged during the merge and there is no file collision; telling
	# the user to "emerge -C sci-misc/strata" first only kills a running engine early.  What
	# portage cannot repair is the component-store symlink pointing into the folder the old
	# package owned.  Reading the recorded repository also keeps this quiet on our own
	# upgrades: the previous version warned on every single upgrade because it only looked
	# at /usr/bin/strata.  "sokol08-overlay" is the name in profiles/repo_name - if the
	# repository is ever renamed, change it here as well.
	local vdb="${ROOT%/}/var/db/pkg/${CATEGORY}/${PN}-" d foreign=''
	for d in ${vdb}*; do
		[[ -d ${d} ]] || continue
		local repo=''
		[[ -f ${d}/repository ]] && repo="$(< "${d}/repository")"
		[[ ${repo} == sokol08-overlay ]] || foreign+=" ${d##*/} (${repo:-no repository recorded})"
	done
	if [[ -n ${foreign} ]]; then
		ewarn "A sci-misc/strata from another repository owns /${libdir}/**, /usr/lib/strata-desktop/**"
		ewarn "and /usr/bin/strata:${foreign}"
		ewarn "No action is needed for the files: portage replaces that package as part of this merge."
		ewarn "The component store keeps a symlink into the folder it owned; the launcher drops it on"
		ewarn "the next run, or: find ~/.local/share/strata/components/engine -maxdepth 1 -xtype l -delete"
	fi

	# The model profile is a BUILD-time choice, so it is said out loud before the merge:
	# a wrong choice does not break the build, it silently builds an engine in which the
	# model this box runs every day has no kernels.  Warn, never die: the owner may well
	# want the other profile.
	if use model-q4lite; then
		ewarn "USE=model-q4lite: -DSTRATA_GEOMETRY=q4_lite, an engine for the Qwen4-35B-A3B"
		ewarn "shape (.strata/Q4S, and STRATA_Q4S is pulled in with it). It carries NO"
		ewarn "Qwen3.8-Flash-Next kernels: the IQ3_S GGUF model will not start on this build"
		ewarn "until USE='-model-flashnext model-q4lite' (exactly one geometry per engine, so"
		ewarn "the two profiles replace each other in the same slot)."
	fi
	if use hy4 || use ling32 || ! use inkling; then
		ewarn "USE=hy4/ling32/-inkling change only WHICH ENGINE BINARIES are built, never the"
		ewarn "geometry: strata-hy4, strata-ling32, strata-inkling are extra programs of the"
		ewarn "same tree (~0.3 GB and one device compile each). Their Qwen3.8 kernels stay as"
		ewarn "they are; what they cost is build time and, if run next to a loaded 24 GB model,"
		ewarn "the VRAM of this card."
		ewarn "shape-engine caveat: no hy4/inkling2/ling32 header exists in this tarball's"
		ewarn "engine/include/strata/core/geometries/ (only flash_next, q4_lite, q4_mid,"
		ewarn "q4_big, q4_deep), so their own SHAPE build needs the feed's geometry header"
		ewarn "(STRATA_GEOMETRY_FILE) - tools/packaging/shape_build.sh:19-30 stops without it."
	fi
	if use model-flashnext && use hip && [[ -n ${AMDGPU_TARGETS} && ${AMDGPU_TARGETS} != *gfx1100* ]]; then
		ewarn "USE=model-flashnext with AMDGPU_TARGETS='${AMDGPU_TARGETS}': that is the right"
		ewarn "geometry for this box, but none of the targets is gfx1100 - the WMMA bf16 fix"
		ewarn "and the hipBLASLt tuning table of this package are gfx11/gfx12 specific."
	fi

	# portageq is NOT allowed in ebuild scope (phase-helpers.sh dies on it: "portageq is not
	# allowed in ebuild scope"), and pkg_pretend is ebuild scope.  has_version is the
	# supported way to ask portage what is merged.
	if has_version "sci-ml/strata"; then
		ewarn "sci-ml/strata is installed and is being removed from this overlay in favour of"
		ewarn "sci-misc/strata. Remove it and its now dead package.use line:"
		ewarn "  emerge -C sci-ml/strata	# and drop the 'sci-ml/strata tui -vision' line in /etc/portage/package.use/90-llm"
		ewarn "Both packages build the same engine; sci-ml/strata has no vision support at all."
	fi

	if use desktop && ! use build-online; then
		ewarn "desktop needs build-online (REQUIRED_USE): the host UI (app/host) has no"
		ewarn "offline build - npm install runs at build time."
	fi

	if use hip; then
		use desktop >/dev/null && einfo "desktop + hip: the tauri shell links against the system gtk3/webkit2gtk"
		einfo "HIP targets: $(strata_hip_archs) (AMDGPU_TARGETS intersected with the project's wave32 list)"
		einfo "HIP device compiler: $(strata_hip_clang), device bitcode: $(strata_hip_bitcode)"
	fi
}

pkg_setup() {
	python_setup
	use desktop && rust_pkg_setup

	if use hip; then
		linux-info_pkg_setup
		if linux-info_get_any_version && linux_config_exists; then
			if ! linux_chkconfig_present HSA_AMD_SVM; then
				ewarn "USE=hip: the kernel config has no HSA_AMD_SVM. ROCm needs it for"
				ewarn "unified memory (the KV host/VRAM exchange of the engine); without it the"
				ewarn "GPU paths can fail at run time."
			fi
		fi
		# fail here, with a sentence, instead of deep inside the HIP compiler check
		strata_hip_clang > /dev/null
		strata_hip_bitcode > /dev/null
		[[ -n $(strata_hip_archs) ]] || die "USE=hip but AMDGPU_TARGETS (${AMDGPU_TARGETS[*]}) selects nothing Strata can build: wave32 RDNA only, e.g. AMDGPU_TARGETS=\"gfx1100\""
	fi

	# the USE=vision die of sci-ml/strata-0.2.15 is dropped on purpose: in 0.2.28 the
	# reader is a separate project of its own that links nothing but its own tower
	# (header: "WHAT CHANGED IN 0.2.16+"), and src_compile/src_install build and ship it.
	if use vision; then
		einfo "vision: two picture readers will be built from terminal/tools/vision"
		einfo "(CPU strata-vision + GPU strata-vision-hip for $(strata_hip_archs))."
	fi
}

pkg_preinst() {
	# remembered for pkg_postinst: an older install exported STRATA_COMPONENTS_DIR
	# through /etc/env.d/90strata, and the file is still here while the old version is
	# being replaced
	[[ -f ${EROOT}/etc/env.d/90strata ]] && STRATA_OLD_ENVD=1
	return 0
}

pkg_postinst() {
	local libdir="$(strata_prefix)"
	if use desktop; then
		xdg_desktop_database_update
		xdg_icon_cache_update
	fi

	elog "sci-misc/strata-${PV} installs under /${libdir} with the command /usr/bin/strata -"
	elog "the same layout ::pf4public's sci-misc/strata has, so a component store, run"
	elog "configs and model folders made by that package keep working. sci-misc/strata"
	elog "must be unmerged before this one is installed (both own those files)."

	if use python; then
		elog "Strata writes only per-user folders: \$XDG_DATA_HOME/strata (components/,"
		elog "install/ with the run configs and logs), \$XDG_CONFIG_HOME/strata,"
		elog "\$XDG_STATE_HOME/strata, ~/.strata; models go where you point them"
		elog "(default: ~/Documents/Strata). Removing those folders resets Strata."
		elog "STRATA_COMPONENTS_DIR is deliberately NOT exported: pointing it at the"
		elog "read-only /${libdir}/components sends every write of Strata into /usr"
		elog "(#533, Niko1221/Strata#5591). Never run Strata as root."
		optfeature "structured output for the serve/ API (response_format: json_schema)" \
			dev-python/jsonschema dev-python/referencing
		optfeature "the launch/monitor screens (without them strata launch prints plain lines)" \
			dev-python/rich dev-python/textual
	fi

	# Which model profile this engine IS, and what it therefore does not carry.  One line
	# per conflict - this is the report at the end of the build that the box asks for.
	if use model-q4lite; then
		ewarn "Build profile: model-q4lite (-DSTRATA_GEOMETRY=q4_lite, Qwen4-35B-A3B shape)."
		ewarn "Not in this engine: the Qwen3.8-Flash-Next kernels - the IQ3_S GGUF model will"
		ewarn "not start until USE='-model-q4lite model-flashnext' is merged (same slot: the"
		ewarn "two profiles replace one engine, they cannot be installed side by side)."
	else
		elog "Build profile: model-flashnext (-DSTRATA_GEOMETRY=flash_next) - the Qwen3.8"
		elog "engine of this box, behaviour unchanged from the previous builds."
		elog "Not in this engine: a q4_lite shape engine. USE='-model-flashnext model-q4lite'"
		elog "builds that one instead, and then this model has no kernels (one geometry per"
		elog "engine: hy4/inkling2/ling32 shape headers are not in the tarball at all)."
	fi
	local strata_engines="strata"
	use inkling && strata_engines+=" strata-inkling"
	use hy4 && strata_engines+=" strata-hy4"
	use ling32 && strata_engines+=" strata-ling32"
	elog "Engine binaries of this build: ${strata_engines}. USE=hy4/ling32 add one binary,"
	elog "USE=-inkling removes strata-inkling; none of them touches the Qwen3.8 kernels."
	elog "Switches no USE flag can give on this card: strata-hy4-flash (CUDA-only, the tree"
	elog "sets it OFF for every HIP build) and STRATA_PF_FUSED (only an environment/run-config"
	elog "switch) - and PF_FUSED with the gfx1100 hipBLASLt table has never been measured."

	if use cuda || use hip; then
		elog "The engine is a component package under /${libdir}/components/engine (schema 2:"
		elog "its manifest hashes every file and the Control re-checks them at every start)."
		elog "The strata launcher links it into your own component store, so start Strata"
		elog "through /usr/bin/strata or /usr/bin/strata-desktop, not by hand."
		elog "Check it without starting a model:"
		elog "  E=\$(ls -d /${libdir}/components/engine/*/ | tail -n1); cat \"\$E/BUILD.json\""
		elog "  strata components ; strata doctor"
	fi

	if use hip; then
		elog "HIP: wave32 RDNA only, built for $(strata_hip_archs); the ROCm runtime is NOT"
		elog "bundled (the system's /usr ROCm ${ROCM_VERSION} provides the SONAMEs, see the"
		elog "component's SYSTEM-LIBS.txt). After a ROCm slot bump, rebuild this package."
		elog "hipBLASLt tuning: the component carries the table of your ROCm in tuning/,"
		elog "but upstream switches tables on by itself only for gfx1151/gfx1150/gfx1103"
		elog "(hipblaslt_tuning: AUTO_USES_TABLE=False). On gfx1100 it is opt-in:"
		elog "  STRATA_HIPBLASLT_TABLE=on strata launch <config>"
		elog "or \"hipblaslt_table\": true in the run config. Try it: the measured prompt"
		elog "gain on this family is large."
	fi

	if use hip; then
		# What a model family OTHER than Qwen3.8-Flash-Next costs this box, and what it
		# cannot have at all.  Every item is written for the conflict it names, so nothing
		# here changes the Qwen3.8-Flash-Next path: that path is what may NOT regress.
		ewarn "Model families other than Qwen3.8-Flash-Next - conflicts on this card:"
		ewarn " * STRATA_GEOMETRY is not a switch of this package: it stays flash_next. A build of"
		ewarn "   another shape (q4_lite/hy4/inkling2/ling32) compiles ANOTHER model's kernels and"
		ewarn "   carries no Qwen3.8-Flash-Next ones (engine/cmake/strata_geometry.cmake:12,28)."
		ewarn "   Such a family needs its own build directory and a shape component"
		ewarn "   (components/shapes/<shape>/engine); reusing this one is exactly what would break"
		ewarn "   the model this box runs every day."
		ewarn " * USE=hy4 (strata-hy4, CUDA or HIP, engine/CMakeLists.txt:1042) and USE=ling32"
		ewarn "   (Ling-3.2-Air, documented CUDA/Mode A, :1035) are OFF and stay OFF by default:"
		ewarn "   they never change the Qwen3.8 code path, but they add a second device compile"
		ewarn "   (build time, roughly 0.3 GB per engine package), and starting a second engine"
		ewarn "   next to a loaded 24 GB model is what fails first on 24 GB of VRAM. USE=ling32 has"
		ewarn "   never been built for HIP here, so treat it as unverified."
		ewarn " * There is no USE=hy4-flash: STRATA_BUILD_HY4_FLASH is CUDA-only and the tree sets"
		ewarn "   it OFF itself in any HIP build (engine/CMakeLists.txt:804-806) - nothing to"
		ewarn "   enable on ROCm."
		ewarn " * USE=-inkling removes strata-inkling (INKLING/INKLING2 default ON upstream at"
		ewarn "   :1112-1113, so it is already in this build); Qwen3.8 does not use that engine, so"
		ewarn "   flipping it off only saves the compile. dsv41 (DeepSeek-V4.1) is retired upstream"
		ewarn "   (terminal/strata_control/retired.py:4-6) and is deliberately not packaged."
		ewarn " * Two prefill paths of this card have never been measured together: the fused int8"
		ewarn "   prompt experts (STRATA_PF_FUSED - off by default on HIP, engine/src/prefill/"
		ewarn "   prefill.cpp:350-356, yet reported as on in the live log) and the hipBLASLt table"
		ewarn "   just above (auto only for gfx1151/gfx1150/gfx1103). They drive the same WMMA bf16"
		ewarn "   fragments this package patches, so measure one, then the other, not both at once."
		ewarn " * files/*-wmma-bf16.patch is the ONLY bf16 WMMA fix here on purpose: ::pf4public's"
		ewarn "   wmma-bf16-r2.patch is the same five hunks, so applying both makes the second one"
		ewarn "   fail as already applied, and wmma-bf16-r1.patch alone misses"
		ewarn "   hip_unsloth_wmma.hpp:189 - the gfx11 branch this card takes. Their wmma-bf16.patch"
		ewarn "   and llama-wmma-bf16.patch do not apply to this source at all."
		ewarn " * DFlash2 on gfx1100 stays 'untested' upstream (terminal/strata_control/drafting.py"
		ewarn "   :112,213-232) while --draft-fallback none stays hard: a drafter that fails fails"
		ewarn "   the start. No family flag changes that."
	fi

	if use vision; then
		elog "Vision (USE=vision): the engine folder now holds TWO picture readers,"
		elog "strata-vision (CPU) and strata-vision-hip (GPU, compiled for $(strata_hip_archs))."
		elog "That folder is the only place the runtime looks for them, and BUILD.json now"
		elog "records vision / vision_cpu / vision_gpu / vision_archs. Check, without a model:"
		elog "  strata components   # and the read-only diagnostic of this package's launcher:"
		elog "  STRATA_VISION_STATUS=1 strata launch"
		elog "  it prints, per packaged engine, which readers and which archs it carries, and"
		elog "  repairs a dangling component link on the way; it starts nothing"
		elog "  E=\$(ls -d /${libdir}/components/engine/*/ | tail -n1)"
		elog "  ls -l \"\$E\"strata-vision \"\$E\"strata-vision-hip"
		elog "  the readers do not know --help ('unknown argument --help', exit 2); they"
		elog "  are alive when their usage line appears and every SONAME resolves:"
		elog "  \"\$E\"strata-vision 2>&1 | grep -q mmproj && echo CPU reader alive"
		elog "  \"\$E\"strata-vision-hip 2>&1 | grep -q mmproj && echo GPU reader alive"
		elog "  ldd \"\$E\"strata-vision-hip | grep 'not found'   # пусто: ROCm comes from the system"
		elog "And the terminal's python package tools/ must be owned by this package -"
		elog "  without it strata launch dies on \"No module named 'tools.gguf_reader'\":"
		elog "  equery f sci-misc/strata | grep -c '^/${libdir}/tools/.*[.]py$'   # 47 (45 closure names + chat.py + highlight.py)"
		elog "Then in the desktop app, turn on 'Read pictures' for the model (the model"
		elog "downloads its mmproj file next to the GGUF); doctor/serve write the reader"
		elog "section of the run config. A GPU reader that fails to start falls back to the"
		elog "CPU one automatically ('the GPU picture reader did not start ...; pictures are"
		elog "read on the CPU'). Note the upstream state for this card: strata-vision-hip"
		elog "has not been run on an RDNA3 card (docs/AMD_HIP.md, Pictures), while the 24 GB"
		elog "of an RX 7900 XTX make the runtime prefer it by default. If pictures stall or"
		elog "die, force the CPU reader (run-config vision.gpu false / the app's device"
		elog "choice) - and report it upstream either way."
	fi

	if ! use cuda && ! use hip; then
		ewarn "No engine was built: neither cuda nor hip is enabled, so this install is the"
		ewarn "portable CPU tool set (strata-plan / strata-gguf / strata-dequant) plus the"
		ewarn "terminal, and 'strata launch' will find no engine component."
	fi

	if [[ ${STRATA_OLD_ENVD} == 1 ]]; then
		ewarn "The version replaced exported STRATA_COMPONENTS_DIR and STRATA_PYTHON from"
		ewarn "/etc/env.d/90strata. Already-open sessions still carry them: log out and in"
		ewarn "again (or: unset STRATA_COMPONENTS_DIR STRATA_PYTHON). Until then the strata"
		ewarn "launchers ignore a STRATA_COMPONENTS_DIR pointing at the system store."
	fi
	if [[ -d ${EROOT}/usr/$(get_libdir)/strata/install ]]; then
		ewarn "${EROOT}/usr/$(get_libdir)/strata/install exists: a Strata run as root under the"
		ewarn "old layout created it. It is not part of this package; remove it:"
		ewarn "  rm -r ${EROOT}/usr/$(get_libdir)/strata/install"
	fi
}

pkg_postrm() {
	if use desktop; then
		xdg_desktop_database_update
		xdg_icon_cache_update
	fi
}

src_test() {
	# Most of the ctest cases need a GPU or a model pack and skip themselves
	# (SKIP_RETURN_CODE 77), which is noise, not failure. check_amdgpu (rocm eclass) dies
	# with a readable message when the portage user cannot read /dev/kfd or the render
	# nodes, which is the usual cause of a HIP test failure in a sandbox.
	use hip && check_amdgpu
	cmake_src_test
}
