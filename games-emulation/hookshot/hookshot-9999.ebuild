# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

# Hookshot (https://github.com/ItsNotRexed/Hookshot): a recompilation of The Legend of
# Zelda - Ocarina of Time for PC, from the player's own copy of the game.  What THIS
# ebuild installs is the BUILDER -- the pipeline that turns that copy into a native Linux
# build -- and not the game.  No game data is in the distfile and none could be: the
# game's code is lifted out of the player's own exefs by nx2/lift.py, so neither this
# package nor the vdb may contain anything made from it, and the work the pipeline does
# (tens of GB and tens of minutes of clang) belongs in the user's work folder, not in
# /var/tmp/portage.
#
#   hookshot-build --check --nup <your.nup>            which dump is this, nothing built
#   hookshot-build --nup <your.nup> --out <dir>        build the game
#   hookshot                                           start the folder that was built
#
# LAYOUT.  The tools go to ${EPREFIX}/usr/share/hookshot as the same tree the upstream
# AppImage mounts read-only: scripts/linux/appimage.sh:37-115 is the specification of
# what a build needs, and scripts/linux/check_player_build.sh is the upstream test that
# catches a file left out -- #1567 shipped without third_party/fonts and every player's
# build stopped at LibertinusSans-Regular.ttf while CI stayed green, and v2.0.6 shipped
# without gpu/vk/oot_cheat_items.h, so no Linux build finished (issue 990).  src_install
# below follows that list line by line.  Everything writable goes to the work folder:
# nx2/kit.py's WORK falls back to <root>/work, which under /usr would be a write into the
# system tree, so OUR WRAPPERS ALWAYS SET OOT_WORK (and pass -B, so no __pycache__
# either).  The game folder's own launcher is installed by make_game.py itself from
# builder/linux/hookshot-folder when HOOKSHOT_TOOLS is set -- our wrapper sets it, and
# HOOKSHOT_BUILDER_EXE to /usr/bin/hookshot-build, so "Update" from the game's menu comes
# back to this installation.
#
# NOT copied: tests/ website/ docs/ tools/ .github/ builder/{py,msi,setup} and
# third_party/{sdl2,tracy,crt_shaders,xess} -- appimage.sh leaves the same parts out of
# the player's image: they are upstream's development and Windows-packaging material.
#
# THE TOOLS' OWN NATIVE HELPERS ARE COMPILED AT INSTALL TIME.  Two of them are normally
# compiled on first use, next to their sources: third_party/a64-kit/lift/build_emit.py
# writes liba64emit.so (+ its .sha1 stamp) and nx2/zbic.py writes third_party/zbic/zbic.so.
# In a checkout that is fine; in a read-only /usr it is not.  appimage.sh:28-35 compiles
# both before packing, and src_compile here does the same with the system toolchain,
# including build_emit.py's own stamp key (sha1 of a64emit.cpp + suyu/arm64_to_c.h), so
# the pipeline finds both helpers and never tries to rebuild them.
#
# VULKAN, SPIR-V AND VMA HEADERS.  nx2/build.py:691-741 resolves them in this order: a CPM
# cache (RX_CPM, then <tools>/cpm, then work/eg/.cache/cpm), then HOOKSHOT_VULKAN_HEADERS
# / HOOKSHOT_SPIRV_HEADERS / HOOKSHOT_VMA_HEADERS (a package root or its include/), then
# the system prefixes /usr/local and /usr.  So ::gentoo's dev-util/vulkan-headers and
# dev-util/spirv-headers are found with no setup.  VulkanMemoryAllocator exists in no
# Portage repository on this machine, and inventing dev-libs/vulkan-memory-allocator would
# be a package nobody asked for, so the pinned upstream release that scripts/linux/deps.sh
# uses (VMA v3.3.0) is fetched here and installed in the CPM layout INSIDE the tools tree:
#	usr/share/hookshot/cpm/vulkanmemoryallocator/v3.3.0/include/vk_mem_alloc.h
# exactly what appimage.sh:102-105 does with the headers deps.sh downloaded.  Nothing then
# needs the network in src_compile/compile, and no HOOKSHOT_*_HEADERS has to be exported.
#
# WHY THE PYTHON DEPENDS CARRY NO [${PYTHON_USEDEP}].  Every step of the pipeline runs in
# an isolated interpreter -- `python -I nx2/make_game.py`, as AppRun does -- which ignores
# PYTHONPATH and venvs: capstone, unicorn, numpy, lz4 and zstandard must be in the
# site-packages of whatever python3 names.  A use-dependency would only pin the atom to a
# target this package does not itself choose.  What has to be right is the machine: the
# interpreter python3 names (dev-lang/python-exec's choice, made from PYTHON_TARGETS) must be
# one those packages were built for -- and the pipeline says so itself, at the start of every
# build, when it is not (check_linux_prerequisites).  It is also the reason this overlay carries
# dev-python/capstone and dev-python/unicorn: ::gentoo's own bindings (inside
# dev-libs/capstone, USE=python) stop at python3_14.
#
# OPTIMISATION: upstream's own switches, all read in nx2/build.py with the upstream
# default in brackets; the USE flags turn them on, /etc/hookshot/hookshot.conf overrides
# them per machine, and hookshot-build exports them -- make_game.py's run() starts the
# compile from os.environ (make_game.py:457-462), so whatever the wrapper exports reaches
# nx2/build.py.
#   USE=native-march  sets NOTHING.  With RX_MARCH unset the pipeline asks this CPU
#                     (host_march(), build.py:1201) and, when it has x86-64-v3's features,
#                     builds the game -march=native, writing the CPU clang answered into
#                     every object's key (build.py:1206-1226: -DHOOKSHOT_NATIVE_CPU=..., so
#                     a disk moved to another CPU compiles again rather than faulting on an
#                     instruction it lacks); its third-party objects, compiled for
#                     x86-64-v3, stay reusable (build.py:1230).  Setting RX_MARCH=native by
#                     hand would give up that reuse for the same code, so it is not done.
#                     Flag off: HOOKSHOT_MARCH=x86-64 (the wrapper wrote it into RX_MARCH),
#                     the portable baseline of issue 363: a PC without AVX2 built the game
#                     and stopped at its first AVX2 instruction.
#   USE=chunk-opt     HOOKSHOT_CHUNK_OPT=all  [upstream: empty, so the lifted chunks
#                     compile at -O1; "all" moves every lifted chunk to
#                     HOOKSHOT_CHUNK_LEVEL, whose default is O2 (build.py:826-846), and
#                     HOOKSHOT_CHUNK_PART_MB=6 is what keeps those -O2 units fair in
#                     memory].  Also exported: HOOKSHOT_SPLIT_GIANTS=8 and
#                     HOOKSHOT_LIGHT_PASSES on -- the light module passes need LLVM >= 22,
#                     which the RDEPEND already requires.
#   USE=pgo           the renderer's play profile assets/profiles/hookshot_vk.profdata.xz
#                     is installed and make_game.py unpacks it into the work folder and
#                     passes it as RX_VK_PGO when this clang can read it
#                     (make_game.py:vk_profile_for).  Flag off: the file is not installed,
#                     which is exactly how the pipeline means "no profile".  A player's own
#                     profile of the GAME (work/hookshot_pieces.prof -> RX_PGO) comes from
#                     playing, never from an ebuild; make_game.py picks it up itself.
#   USE=prompts       dev-python/{fonttools,pillow,astc-encoder-py,texture2ddecoder,
#                     archspec}: nx2/prompt_requirements.txt, what nx2/prompt_assets.py
#                     draws the gamepad button prompts with.  Flag off drops them from
#                     RDEPEND and the game keeps the Switch's own icons -- that is
#                     upstream's own degradation, written in that file.
#   USE=dlss / fsr4 / xess  OFF by default: each one is a proprietary SDK under its own
#                     licence (make_game.py --fetch-ngx-sdk --accept-nvidia-license,
#                     --fsr / --fetch-fsr-runtime --accept-amd-license, Intel's
#                     libxess.dll).  This package downloads none of them.  What the flags
#                     do is set the matching default in /etc/hookshot/hookshot.defaults
#                     (fsr4 -> HOOKSHOT_FSR=1, which hookshot-build turns into --fsr) and
#                     say in pkg_postinst what has to be accepted by hand.  AMD's FSR API
#                     headers (third_party/fidelityfx) are installed either way, so
#                     "--fsr" is usable the moment the licence is accepted.
# WHAT IS DELIBERATELY NOT FORWARDED: Portage's CFLAGS/CXXFLAGS and -flto stay out of the
# pipeline.  nx2/build.py chooses the flags of the lifted code (per-chunk -O1/-O2, its own
# light passes) and its object cache is keyed by those flags, so grafting -O3 -flto onto
# them only invalidates the cache.  Hookshot's own C (host/) and renderer (gpu/vk) are the
# places where thin-LTO would be a real choice, and upstream only exercises
# `-flto=thin -fuse-ld=lld` in a test -- docs/development.md:1112-1116 says of it "It does
# not change production flags or add a PGO/LTO switch".  So this ebuild does not touch
# them; tune RX_MARCH / HOOKSHOT_CHUNK_LEVEL / HOOKSHOT_CHUNK_OPT in
# /etc/hookshot/hookshot.conf instead.

EAPI=8

inherit desktop git-r3

MY_PN="Hookshot"
VMA_PV="3.3.0"
# scripts/linux/deps.sh:54 -- not the archive's SHA-256 (GitHub re-packs a tag and its
# archive changes), the SHA-256 of the files the archive unpacks to, by name and content,
# which is what deps.sh's own tree_is() compares.  Verified against the file fetched here.
VMA_TREE="ab0e5e18a0b0ba7303d0df7d3f5610e5dc99f045f8006c2404cb0e49d242d322"

DESCRIPTION="Hookshot Builder (development branch): rebuilds The Legend of Zelda Ocarina of Time from your own copy"
HOMEPAGE="https://github.com/ItsNotRexed/Hookshot"

# Upstream's development branch: the pipeline as it is being written.  The releases go
# through their own ebuilds (hookshot-3.0.2.ebuild), and this one is masked in
# profiles/package.mask: it is here to test a fix against, not to play a game with.  It is
# the same tree otherwise -- which is the point of keeping the two files together, since a
# release tarball of a tag and a checkout of that tag are the same files (`diff -r` of the
# two for v3.0.2 is empty).
EGIT_REPO_URI="https://github.com/ItsNotRexed/${MY_PN}.git"
EGIT_BRANCH="main"           # upstream's own default branch
EGIT_DISABLE_TAGS="1"        # the tags belong to the releases above; this is a commit
SRC_URI="
	https://github.com/GPUOpen-LibrariesAndSDKs/VulkanMemoryAllocator/archive/refs/tags/v${VMA_PV}.tar.gz
		-> vulkanmemoryallocator-${VMA_PV}.tar.gz
"

LICENSE="GPL-3 BSD-2 CC0-1.0 MIT OFL-1.1 Apache-2.0"
# The licences above are of the third-party sources the pipeline compiles into the game's
# renderer, and the texts are installed under usr/share/hookshot/licenses/ exactly as
# appimage.sh:107-115 does it: Dear ImGui (MIT), zstd (BSD-2), the Libertinus fonts
# (OFL-1.1), AMD's FSR API headers (MIT), the FidelityFX SDK shaders behind the FSR 3.1
# headers (MIT), RenHDrum (MIT and Apache-2.0), Kenney's input assets (CC0-1.0), libopus
# (BSD) and VMA (MIT).  Hookshot itself is GPL-3 (LICENSE in the tree).
SLOT="0"
IUSE="+chunk-opt +native-march +pgo +prompts dlss fsr4 xess +desktop-entry"
RESTRICT="test"

# clang, clang++ and lld are what the pipeline compiles and links the game with:
# third_party/a64-kit/tools/toolchain.py finds them through PATH (its own search: EMSDK's
# upstream/bin, ~/emsdk, then PATH -- and ::gentoo's llvm-core/clang puts its slot on PATH
# through /etc/env.d/60llvm-*, which is why no HOOKSHOT_* variable is needed here; when no
# clang does answer, make_game.py's own preflight says so and names every other missing
# prerequisite in the same line, check_linux_prerequisites).  Slot 22 or newer: LLVM 22 is
# what -opt-disable and the light module passes need (build.py:1245-1263).  The rest is
# what the BUILT GAME links or loads: FFmpeg through pkg-config -- the three libraries of
# nx2/build.py's FFMPEG_LIBS, and dav1d because OoT's movies are AV1, the same reason the
# AppImage carries dav1d (the static HOOKSHOT_FFMPEG prefix is the other route); SDL2
# through a dlopen of libSDL2-2.0.so.0 (host/pad_sdl.c; HOST_LIBS, build.py:447, has no
# -lSDL2); the Vulkan loader for gpu/vk; and capstone's C library via dev-python/capstone.
# The two header atoms below sit in RDEPEND and not only in DEPEND on purpose: they are what
# compiles the game's renderer, which the user does after the merge, and nx2/build.py:2043-2053
# dies without them ("no headers for hookshot_vk.so"); an --depclean after this merge would
# otherwise take them away and break the next build.  header_package() finds them under /usr on
# its own, so no CPM entry and no environment variable for these two.
RDEPEND="
	dev-lang/python:*
	|| ( llvm-core/clang:24 llvm-core/clang:23 llvm-core/clang:22 )
	|| ( llvm-core/lld:24 llvm-core/lld:23 llvm-core/lld:22 )
	media-libs/libsdl2
	media-libs/vulkan-loader
	>=media-video/ffmpeg-6[dav1d]
	dev-libs/capstone:0/5
	dev-python/capstone
	dev-python/unicorn
	dev-python/lz4
	dev-python/numpy
	dev-python/zstandard
	dev-util/spirv-headers
	dev-util/vulkan-headers
	prompts? (
		dev-python/fonttools
		dev-python/pillow
		dev-python/astc-encoder-py
		dev-python/texture2ddecoder
		dev-python/archspec
	)
"
DEPEND="${RDEPEND}"
BDEPEND="virtual/pkgconfig"

# No pkg_pretend for the Python side of this: what matters is that the isolated interpreter a
# build runs (python -I) can import capstone, unicorn, lz4, numpy and zstandard, and that is
# exactly what upstream checks itself, at the start of every build, against the requirements
# this package installs -- check_linux_prerequisites, make_game.py:814-827, and
# requirements.txt in the tools tree.  An ebuild-side guess at PYTHON_TARGETS would only be a
# second, weaker version of that sentence, and pkg_pretend cannot ask Portage for it anyway
# (portageq is not allowed in ebuild scope, and the variable is set by the python eclasses
# this package does not inherit -- it chooses no interpreter of its own, see the header).

# git-r3 exports its own src_unpack, and that only writes the checkout: the archive SRC_URI
# names -- the VMA tree, which the release ebuild gets from its tarball -- would be left
# unpacked, and src_prepare would fail on the copy.  So both halves are named here: upstream's
# branch, then Portage's default unpack of the archives lying next to it.
src_unpack() {
	git-r3_src_unpack
	default
}

src_prepare() {
	default

	# VMA, where the pipeline looks for it first (build.py's cpm_dirs(): RX_CPM, then
	# <tools>/cpm).  Assembled here so src_compile/src_test see the same tree src_install
	# writes, and so nothing needs the network or an env variable later.  The folder is named
	# as scripts/linux/deps.sh:196 names it -- the tag, "v3.3.0" -- and build.py takes the
	# newest of what is there (cpm_package), so several versions could sit side by side.
	local cpm="${S}/cpm/vulkanmemoryallocator/v${VMA_PV}"
	mkdir -p "${cpm}" || die
	cp -a "${WORKDIR}/VulkanMemoryAllocator-${VMA_PV}/." "${cpm}/" || die
	# Upstream pins its own VMA in scripts/linux/deps.sh.  Asked for here rather than in a
	# comment, because on the live ebuild that pin moves under this file: the day the tree
	# asks for another VMA, this says so and names the values to write below, instead of a
	# build that fails a half-hour into the compile.
	local want=$(sed -n 's/^VMA=v//p' scripts/linux/deps.sh 2>/dev/null)
	local want_tree=$(sed -n 's/^VMA_TREE=//p' scripts/linux/deps.sh 2>/dev/null)
	if [[ -n ${want} && ${want} != ${VMA_PV} ]]; then
		# not a die: build.py only probes include/vk_mem_alloc.h, so an installed VMA one
		# release behind still builds -- but the day it does not, this is the sentence that
		# says what to change, and it was written before the build rather than after it
		ewarn "this tree's scripts/linux/deps.sh pins VMA v${want}; this ebuild installs v${VMA_PV}."
		ewarn "  The build probes the header, so it is likely to work; if the compile says otherwise,"
		ewarn "  write VMA_PV=\"${want}\" and VMA_TREE=\"${want_tree}\" above (the second is deps.sh's"
		ewarn "  own hash of what the archive unpacks to) and the SRC_URI tag with them."
	fi

	# the same check deps.sh makes of its own download: not the archive's SHA-256, which a
	# re-pack changes, the SHA-256 of the files it unpacks to, by name and content
	local got=$(cd "${cpm}" && find . -type f -print0 | LC_ALL=C sort -z | xargs -0 sha256sum | sha256sum | cut -d' ' -f1)
	[[ ${got} == ${VMA_TREE} ]] || die "the VulkanMemoryAllocator ${VMA_PV} just fetched is not the header set upstream pins:
	  the tree hashes to ${got}, scripts/linux/deps.sh:54 expects ${VMA_TREE}"
	einfo "VMA v${VMA_PV}: the header tree upstream pins (${got:0:12}...)"

	# Windows' linker driver, and nothing else of the Windows packaging: appimage.sh:79
	# removes the same file from the player's image.
	rm -f third_party/a64-kit/tools/lld-link.exe || die
}

src_compile() {
	# appimage.sh:28-35, with the system toolchain: the tools' own helpers, so that the
	# read-only tree never has to be written into (see the header).
	#
	# clang++ and clang, not $(tc-getCXX): these are the two helpers the pipeline would
	# otherwise compile itself with exactly these commands (build_emit.py:19-24,
	# nx2/zbic.py:26-27), and the compilers it compiles everything else with -- the same
	# compiler for the whole tree is one excuse fewer.  They are on PATH (env.d/60llvm-*).
	local lift="${S}/third_party/a64-kit/lift"
	local zbic="${S}/third_party/zbic"

	einfo "compiling the tools' own native helpers (liba64emit.so, zbic.so)"
	clang++ -std=c++20 -O2 -shared -fPIC -Wno-everything \
		-o "${lift}/liba64emit.so" "${lift}/a64emit.cpp" || die "liba64emit.so failed"
	clang -O2 -shared -fPIC -DZSTD_ZBIC_SUPPORT=1 -I"${zbic}" \
		-o "${zbic}/zbic.so" "${zbic}/zstd.c" "${zbic}/zbic_api.c" || die "zbic.so failed"
	# build_emit.py's own stamp key, written the way build_emit.py:17 computes it, so it
	# finds the library below up to date and never tries to rebuild it into a read-only /usr.
	# (a here-document, not <<-'EOF': the dashes would strip the tabs python needs)
	python3 - "${lift}" <<'EOF' || die "the liba64emit.so stamp failed"
import hashlib, os, sys
here = sys.argv[1]
src = [os.path.join(here, "a64emit.cpp"), os.path.join(here, "suyu", "arm64_to_c.h")]
key = hashlib.sha1(b"".join(open(f, "rb").read() for f in src)).hexdigest()
with open(os.path.join(here, "liba64emit.so.sha1"), "w") as out:
    out.write(key)
print("liba64emit.so sha1:", key)
EOF
}


# The game-free half of upstream's own scripts/linux/check_player_build.sh, run here against
# the tree this package installs (the checkout is not what a player uses: whole folders go
# missing between the two).  Upstream wrote that script because a packaged builder missing
# one file is something every player finds and CI does not: #1567 shipped without
# third_party/fonts and every Linux build stopped at LibertinusSans-Regular.ttf while CI
# stayed green; v2.0.6 shipped without gpu/vk/oot_cheat_items.h and no Linux build finished
# (issue 990).  The same script's other half -- a build of a real dump -- needs the player's
# own game files, so it cannot live in an ebuild; docs and the acceptance notes cover it.
verify_tree() {
	local tree=$1
	local work="${T}/verify-work" out="${T}/verify-dry-run.txt" marker="${T}/verify-marker"
	mkdir -p "${work}" || die
	touch "${marker}" || die

	# the pipeline state lists, read back the way make_game.py merges them beside the game
	python3 -I -B "${tree}/nx2/pipeline_states.py" check --dir "${tree}/assets/pipeline_states" ||
		die "assets/pipeline_states/ holds no readable pipeline state list: a new install's first field load would be drawn white for seconds while its pipelines compile (v2.0.8..v2.0.14 shipped none)"

	# the hot list: one f_<guest address> a line, the lifted functions every build compiles at -O2
	[[ -s ${tree}/assets/profiles/hot_funcs.txt ]] &&
		grep -qE '^f_[0-9a-f]{8}$' "${tree}/assets/profiles/hot_funcs.txt" &&
		! grep -qvE '^f_[0-9a-f]{8}$' "${tree}/assets/profiles/hot_funcs.txt" ||
		die "assets/profiles/hot_funcs.txt is missing, or holds a line that is not f_<8 hex>: every lifted function would be built at -O1"

	# The compile's whole start-up up to the compile itself: the headers, the tools' own
	# native helpers, the renderer's sources, the third-party objects' keys.  --dry-run
	# compiles nothing, so this costs seconds and needs no game: it is the check that a file
	# this package left out would otherwise be found by a player, half an hour into a build.
	# the environment make_game.py gives its compile (make_game.py:3041): RX_RELEASE and
	# A64_HOT_CHUNK are what a real build sets, so this start-up is the one a build does
	( cd "${tree}" && OOT_WORK="${work}" RX_RELEASE=1 A64_HOT_CHUNK=1 PYTHONIOENCODING=utf-8 \
		python3 -I -B -u -X utf8 nx2/build.py --standalone --jobs 1 --dry-run ) \
		> "${out}" 2>&1 || die "nx2/build.py --standalone --dry-run stopped in the installed tree: $(tail -3 "${out}")"
	grep -q "the Vulkan back end: Vulkan " "${out}" ||
		die "the installed tree gives the Vulkan back end no headers: $(grep -m1 -iE 'headers|missing' "${out}")"
	grep -qE "dry run: [0-9]+ files to compile besides the lift's, 0 missing" "${out}" ||
		die "the installed tree would ask for a file it does not have: $(tail -2 "${out}")"

	if use pgo; then
		# The play profile is recorded by a recent clang (upstream does it on Linux); an older
		# one cannot read it and would stop the build, so make_game.py asks this same question
		# -- profile_readable, make_game.py:1708-1728 -- and builds the renderer without it.
		# That is a degradation and not an error, so it is said, not failed.
		# unpacked the way make_game.py:1775 does it (its own lzma.open), not with the lzma
		# command: app-arch/xz-utils' lzma reads the old .lzma format and calls this .xz file
		# "not recognized", which is a tool difference and not a word about the profile
		python3 -I -B -c 'import lzma, sys; open(sys.argv[2], "wb").write(lzma.open(sys.argv[1]).read())' \
			"${tree}/assets/profiles/hookshot_vk.profdata.xz" "${T}/verify-profile.profdata" || die
		echo 'int f(int x) { return x + 1; }' > "${T}/verify-profile.c"
		if clang -O2 -Wno-everything "-fprofile-instr-use=${T}/verify-profile.profdata" \
				-c "${T}/verify-profile.c" -o "${T}/verify-profile.o" 2>"${T}/verify-profile.txt"; then
			einfo "verify: this clang reads the play profile: builds of this tree compile the back end with it"
		else
			ewarn "verify: the installed clang does not read assets/profiles/hookshot_vk.profdata.xz:"
			ewarn "  $(head -2 "${T}/verify-profile.txt" | tr '\n' ' ')"
			ewarn "make_game.py notices the same and builds the renderer without the profile (a little"
			ewarn "slower in play).  USE=-pgo leaves the file out instead of carrying one nothing reads."
		fi
	fi
	if use fsr4; then
		# AMD's FSR API headers are part of the tree either way; this says --fsr really works
		# on the installed tree rather than only in a checkout.
		(cd "${tree}" && OOT_WORK="${work}" HOOKSHOT_FSR=1 RX_RELEASE=1 PYTHONIOENCODING=utf-8 \
			python3 -I -B -u -X utf8 nx2/build.py --standalone --jobs 1 --dry-run) \
			> "${T}/verify-fsr.txt" 2>&1 || die "a build with --fsr failed in the installed tree: $(tail -3 "${T}/verify-fsr.txt")"
		grep -q "with AMD FSR 4" "${T}/verify-fsr.txt" ||
			die "--fsr did not compile AMD FSR 4 in (third_party/fidelityfx's headers left out?)"
		einfo "verify: --fsr compiles AMD FSR 4 from the installed headers"
	fi

	# In use this tree is read-only: /usr is not writable, and the AppImage's is a read-only
	# mount.  So the start-up above may not have written a byte into it -- no __pycache__, no
	# liba64emit.so rebuilt, no zbic.so.  Everything newer than the marker is a bug here.
	local written=$(find "${tree}" -type f -newer "${marker}" -print)
	[[ -z ${written} ]] || die "starting a build wrote into the tools tree, which is read-only in use: ${written}"
	rm -f "${marker}"
	einfo "verify: the installed tools tree starts a build whole and is not written into by it"
}

src_install() {
	local TREE="${ED}/usr/share/hookshot"   # (not named T: verify_tree needs ${T} for its own files)
	# ---- the tools, following appimage.sh:43-83 item by item ----
	dodir /usr/share/hookshot /usr/share/hookshot/builder /usr/share/hookshot/gpu/render \
		/usr/share/hookshot/third_party /usr/share/hookshot/licenses
	cp -a nx2 host scripts native assets LICENSE readme.md requirements.txt "${TREE}/" || die
	# requirements.txt, which the AppImage leaves out on purpose ("the AppImage already
	# carries its Python environment", make_game.py:819-827): here the pipeline runs on the
	# system's interpreter, so keeping the file is what makes check_linux_prerequisites say
	# "Python module capstone is not on this interpreter's isolated import path" at the start
	# of a build instead of losing an hour of lift to a ModuleNotFoundError.
	# VERSION is what nx2/version.py reads in a tree with no git: the game prints it as the
	# first line of hookshot_log.txt, so a bug report says which release ran.  Upstream
	# writes `git describe --tags --long` there; the plain release name is what Portage
	# knows, and for the live ebuild the commit is appended by hand.
	local release_name=${PV}
	if [[ ${PV} == 9999 ]]; then
		release_name="9999-$(git -C "${S}" log -1 --format='%h' 2>/dev/null || echo unknown)"
	fi
	echo "${release_name}" > "${TREE}/VERSION" || die

	cp -a builder/linux "${TREE}/builder/" || die
	cp -a gpu/render/*.h "${TREE}/gpu/render/" || die
	# every gpu/vk header host/ includes -- appimage.sh:51 greps them out of host/, because
	# v2.0.6 shipped without gpu/vk/oot_cheat_items.h and no Linux build finished (990)
	local h
	for h in $(grep -rhoE 'gpu/vk/[A-Za-z0-9_/]+[.]h' host | sort -u); do
		if [[ -f ${h} ]]; then
			dodir "/usr/share/hookshot/$(dirname "${h}")"
			cp -a "${h}" "${TREE}/${h}" || die
		fi
	done
	cp -a gpu/vk gpu/compat gpu/third_party "${TREE}/gpu/" || die

	cp -a third_party/opus third_party/kenney_input third_party/kenney_input_keyboard \
		third_party/imgui third_party/zstd third_party/fonts third_party/zbic \
		third_party/fidelityfx "${TREE}/third_party/" || die
	# the whole a64-kit folder, not only its lifting helper (appimage.sh:74-78: shipping
	# only zbic.so stopped builds at a missing third_party/zbic/zstd.h)
	cp -a third_party/a64-kit "${TREE}/third_party/" || die
	rm -f "${TREE}/third_party/a64-kit/tools/lld-link.exe"
	mkdir -p "${TREE}/third_party/renhdrum/include" || die
	cp -a third_party/renhdrum/include/renhdrum.h "${TREE}/third_party/renhdrum/include/" || die

	# RenHDrum's own licenses next to its header; the .so is NOT shipped -- upstream builds
	# it separately (scripts/renhdrum.py build --target linux, named by RENHDRUM_SO) and
	# without it every controller keeps its own rumble (appimage.sh:56-64).
	mkdir -p "${TREE}/licenses" || die
	cp -a third_party/imgui/LICENSE.txt "${TREE}/licenses/imgui-LICENSE.txt" 2>/dev/null
	cp -a third_party/imgui/PROVENANCE.md "${TREE}/licenses/imgui-PROVENANCE.md" 2>/dev/null
	cp -a third_party/zstd/LICENSE "${TREE}/licenses/zstd-LICENSE" 2>/dev/null
	cp -a third_party/zstd/PROVENANCE.md "${TREE}/licenses/zstd-PROVENANCE.md" 2>/dev/null
	cp -a third_party/fonts/libertinus/OFL.txt "${TREE}/licenses/libertinus-OFL.txt" 2>/dev/null
	cp -a third_party/fonts/PROVENANCE.md "${TREE}/licenses/fonts-PROVENANCE.md" 2>/dev/null
	cp -a third_party/fidelityfx/LICENSE.md "${TREE}/licenses/fidelityfx-LICENSE.md" 2>/dev/null
	cp -a third_party/fidelityfx/PROVENANCE.md "${TREE}/licenses/fidelityfx-PROVENANCE.md" 2>/dev/null
	cp -a third_party/fidelityfx-sdk/LICENSE.txt "${TREE}/licenses/fidelityfx-sdk-LICENSE.txt" 2>/dev/null
	cp -a third_party/fidelityfx-sdk/PROVENANCE.md "${TREE}/licenses/fidelityfx-sdk-PROVENANCE.md" 2>/dev/null
	cp -a third_party/renhdrum/LICENSE-MIT "${TREE}/licenses/renhdrum-LICENSE-MIT" 2>/dev/null
	cp -a third_party/renhdrum/LICENSE-APACHE "${TREE}/licenses/renhdrum-LICENSE-APACHE" 2>/dev/null
	cp -a third_party/renhdrum/NOTICE "${TREE}/licenses/renhdrum-NOTICE" 2>/dev/null
	cp -a third_party/renhdrum/PROVENANCE.md "${TREE}/licenses/renhdrum-PROVENANCE.md" 2>/dev/null

	# ---- VMA: src_prepare staged it in the tree ("<tools>/cpm" is where build.py looks
	# first), and the tree is what gets installed ----
	cp -a "${S}/cpm" "${TREE}/" || die
	cp -a "${S}/cpm/vulkanmemoryallocator/v${VMA_PV}/LICENSE.txt" \
		"${TREE}/licenses/vulkanmemoryallocator-LICENSE.txt" || die

	# ---- the PGO play profile of the renderer, and the pipeline state lists ----
	if ! use pgo; then
		rm -f "${TREE}/assets/profiles/hookshot_vk.profdata.xz"
	fi
	# assets/pipeline_states/: appimage.sh:92 refuses to pack without them, and the reason
	# is in that comment -- a fresh install's first field load is drawn white for seconds
	# while its pipelines compile (v2.0.8..v2.0.14 shipped none).
	if [[ -z $(find "${TREE}/assets/pipeline_states" -name '*.bin.xz' 2>/dev/null) ]]; then
		die "assets/pipeline_states/ holds no pipeline state list: the source tree is wrong"
	fi
	# the hot list (assets/profiles/hot_funcs.txt) stays either way: hot_list_for() copies
	# it into the work folder and every lifted function it names compiles -O2 rather than
	# -O1; HOOKSHOT_HOT_LIST=0 in /etc/hookshot/hookshot.conf turns it off per build.

	# ---- modes: the tree is read-only data; the things that must be executable are the
	# shared objects the tools load and the scripts make_game.py copies into the game folder
	# ----
	find "${TREE}" -type d -exec chmod 0755 '{}' + || die
	find "${TREE}" -type f -exec chmod 0644 '{}' + || die
	find "${TREE}" \( -name '*.so' -o -name '*.sh' \) -exec chmod 0755 '{}' + || die
	chmod 0755 "${TREE}/builder/linux/hookshot-folder" "${TREE}/builder/linux/hookshot-launch" \
		"${TREE}/builder/linux/play-diagnostics.sh" || die

	# ---- no __pycache__ (the wrappers run python -B; this keeps an untracked one out too)
	find "${TREE}" -name __pycache__ -prune -exec rm -rf '{}' + || die

	# ---- the wrappers and their configuration ----
	dodir /usr/bin
	insinto /etc/hookshot
	doins "${FILESDIR}/hookshot.conf"

	local f
	for f in hookshot-build hookshot; do
		sed -e "s|@TOOLS@|${EPREFIX}/usr/share/hookshot|g" \
			-e "s|@BINDIR@|${EPREFIX}/usr/bin|g" \
			-e "s|@SYSCONF@|${EPREFIX}/etc/hookshot|g" \
			-e "s|@PYTHON@|${EPREFIX}/usr/bin/python3|g" \
			"${FILESDIR}/${f}.in" > "${ED}/usr/bin/${f}" || die
		chmod 0755 "${ED}/usr/bin/${f}" || die
		# a wrapper that is not valid shell is a package installed broken: said here, where
		# it can be fixed, not in a player's first build
		sh -n "${ED}/usr/bin/${f}" || die "${f}: not valid shell"
	done

	# ---- what this build's USE flags decided.  A shell fragment hookshot-build sources
	# before /etc/hookshot/hookshot.conf, which is where a user's edits belong: this file is
	# what a rebuild rewrites.  Only names the wrapper and Hookshot actually read are set
	# here; what a USE flag only means for the build (pgo, prompts, dlss, xess) is said in a
	# comment, because a variable nothing reads is a variable that lies later. ----
	local u_march=$(usex native-march "" "x86-64")
	local u_chunk=$(usex chunk-opt all "")
	local u_fsr=$(usex fsr4 1 0)
	local u_pgo=$(usex pgo \
		"assets/profiles/hookshot_vk.profdata.xz is in the tools tree: builds use it as RX_VK_PGO" \
		"left out: the renderer is built without a play profile (USE=pgo carries it)")
	local u_prompts=$(usex prompts \
		"installed: the gamepad button prompts are drawn by nx2/prompt_assets.py" \
		"not installed: the game keeps the Switch's own controller icons (upstream's fallback)")
	local u_dlss=$(usex dlss "wanted (nothing was downloaded: --fetch-ngx-sdk --accept-nvidia-license)" "off")
	local u_xess=$(usex xess "wanted (nothing was downloaded: --fetch-xess-runtime --accept-intel-license)" "off")
	cat > "${T}.defaults" <<-EOF || die
		# Chosen by the USE flags of ${PF}, and sourced by ${EPREFIX}/etc/hookshot/hookshot-build
		# before ${EPREFIX}/etc/hookshot/hookshot.conf -- that file documents every one of these
		# the build, wins over this file: every line below is NAME=${NAME:-value}, so a name
		# already in the environment keeps its value and a rebuild of this package still
		# rewrites this file.  A machine's own settings belong in hookshot.conf, never here.
		#
		# HOOKSHOT_MARCH empty is upstream's own default: the pipeline asks this CPU
		# (host_march()) and compiles the game -march=native when it has AVX2, keeping its
		# third-party objects for x86-64-v3 reusable.  x86-64 is the portable baseline (USE=-native-march).
		HOOKSHOT_MARCH=\${HOOKSHOT_MARCH:-${u_march}}
		HOOKSHOT_CHUNK_OPT=\${HOOKSHOT_CHUNK_OPT:-${u_chunk}}
		HOOKSHOT_CHUNK_LEVEL=\${HOOKSHOT_CHUNK_LEVEL:-O2}
		HOOKSHOT_CHUNK_PART_MB=\${HOOKSHOT_CHUNK_PART_MB:-6}
		HOOKSHOT_SPLIT_GIANTS=\${HOOKSHOT_SPLIT_GIANTS:-8}
		HOOKSHOT_LIGHT_PASSES=\${HOOKSHOT_LIGHT_PASSES:-1}
		HOOKSHOT_HOT_LIST=\${HOOKSHOT_HOT_LIST:-1}
		HOOKSHOT_FSR=\${HOOKSHOT_FSR:-${u_fsr}}
		# USE=pgo: the renderer's play profile ${u_pgo}
		# USE=prompts: dev-python/fonttools, pillow, astc-encoder-py, texture2ddecoder, archspec ${u_prompts}
		# USE=dlss: ${u_dlss}
		# USE=xess: ${u_xess}
	EOF
	newins "${T}.defaults" hookshot.defaults
	rm -f "${T}.defaults"

	if use desktop-entry; then
		# The menu entry opens the builder window; its Play action starts what was built.
		sed -e "s|@TOOLS@|${EPREFIX}/usr/share/hookshot|g" \
			-e "s|@BINDIR@|${EPREFIX}/usr/bin|g" \
			-e "s|@PYTHON@|${EPREFIX}/usr/bin/python3|g" \
			"${FILESDIR}/hookshot.desktop" > "${T}.desktop" || die
		newmenu "${T}.desktop" hookshot.desktop
		rm -f "${T}.desktop"
		newicon -s 256 assets/hookshot.png hookshot.png
	fi

	# ---- and the last word: the tree as installed, not as delivered.  Everything above is
	# a list of copies; this is the check that the list is whole (see verify_tree).
	verify_tree "${TREE}"
}

pkg_postinst() {
	elog "Hookshot Builder is installed read-only under ${EPREFIX}/usr/share/hookshot."
	elog "Everything it writes -- the object cache, the lifted code, the game -- goes to its"
	elog "work folder: \$HOOKSHOT_WORK, else \${XDG_CACHE_HOME:-~/.cache}/hookshot-builder."
	elog
	elog "Which dump is this, nothing built:"
	elog "  hookshot-build --check --nup \"<your game>.nup\""
	elog
	elog "Build the game there (tens of GB, tens of minutes of clang):"
	elog "  hookshot-build --nup \"<your game>.nup\" --out \"<an empty folder>\" \\"
	elog "      --language ru --jobs <threads>"
	elog
	elog "Build it again after a change, from the folder (the game's own Update):"
	elog "  hookshot-build --update \"<that folder>\""
	elog
	elog "Keep the middle of a build, so the next one skips the lift altogether:"
	elog "  HOOKSHOT_KEEP_BUILD_FILES=1 hookshot-build --nup ... --out ..."
	elog
	elog "Start what was built (\$HOOKSHOT_GAME in ${EPREFIX}/etc/hookshot/hookshot.conf"
	elog "is the folder /usr/bin/hookshot starts with no argument):"
	elog "  hookshot \"<that folder>\"      # the game itself is <that folder>/bin/hookshot"
	elog
	elog "The knobs -- RX_MARCH/HOOKSHOT_MARCH, HOOKSHOT_CHUNK_OPT/LEVEL/PART_MB,"
	elog "HOOKSHOT_SPLIT_GIANTS, HOOKSHOT_LIGHT_PASSES, HOOKSHOT_HOT_LIST, HOOKSHOT_JOBS,"
	elog "HOOKSHOT_MEM_LIMIT_GB/RESERVE_GB, HOOKSHOT_KEEP_BUILD_FILES -- are documented in"
	elog "${EPREFIX}/etc/hookshot/hookshot.conf; what the USE flags of this package decided"
	elog "is in ${EPREFIX}/etc/hookshot/hookshot.defaults, which that file overrides."
	if ! use prompts; then
		elog
		elog "USE=-prompts: the button-prompt packages are not installed, so the game keeps"
		elog "the Switch's own controller icons (that is upstream's own fallback)."
	fi
	if use dlss || use fsr4 || use xess; then
		elog
		elog "USE=${USE} only says what this machine wants: no SDK was downloaded, and each"
		elog "one is accepted on the command line -- DLSS with '--fetch-ngx-sdk"
		elog "--accept-nvidia-license' (NVIDIA's licence), FSR 4's own runtime with"
		elog "'--fetch-fsr-runtime --accept-amd-license' (AMD's), XeSS with"
		elog "'--fetch-xess-runtime --accept-intel-license' (Intel's).  Building with --fsr"
		elog "needs no runtime on Linux: AMD's API headers are part of this package."
	fi
}
