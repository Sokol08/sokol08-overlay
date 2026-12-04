# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

# dev-python/unicorn: the Python bindings of the Unicorn engine, at the version
# Hookshot (games-emulation/hookshot) pins.  Its requirements.txt says "unicorn==2.1.4",
# and the tree uses Unicorn as an emulator of its own output: the harnesses nx2/test_insn.py
# and nx2/test_leaf.py (wrapped by nx2/insn.py, driving third_party/a64-kit/tests/insn_test.py,
# and reused by nx2/test_dll.py) execute lifted AArch64 instructions under Unicorn and compare
# the machine state with what the translator expects.  Building a game does not import it --
# the lift itself is nx2/lift.py, and there is no nx2/a64_lift.py (that name is upstream's own
# stale comment, nx2/insn.py:4) -- but the pin is here, check_linux_prerequisites probes the
# name at the start of every build, and without the package these harnesses cannot run.
#
# NOTHING IN PORTAGE PROVIDES THIS.  dev-libs/unicorn and dev-python/unicorn are absent
# from ::gentoo, ::guru, ::pypi and ::steam-overlay on this machine (searched across
# /var/db/repos), so this ebuild is new.  Unlike capstone there is no separate C
# library package to depend on, so the engine is built from the copy the PyPI sdist
# carries in src/ (316 C files: the engine's own QEMU-derived TCG tree, its
# CMakeLists.txt options all off by default except the arch list
# "x86;arm;aarch64;riscv;mips;sparc;m68k;ppc;s390x;tricore" -- aarch64 is what Hookshot
# needs and it is in that default list).
#
# ONE ENGINE BUILD FOR ALL INTERPRETERS.  distutils-r1 builds the extension per
# interpreter, and this time that would mean compiling the whole 316-file engine once
# per target (three times with this machine's PYTHON_TARGETS).  setup.py has a hook for
# exactly that: build_libraries() copies whatever of prebuilt/libunicorn.so.2 (and
# prebuilt/libunicorn.a) is there into unicorn/lib and returns without compiling.
# src_prepare therefore configures and builds the engine once with cmake, puts the
# results in ${S}/prebuilt, and lets distutils-r1_src_prepare copy the sources, so each
# interpreter build just picks the engine up.  The SONAME the bindings look for is
# libunicorn.so.2 (unicorn/unicorn_py3/unicorn.py:138), which is also the last
# fallback path /usr/lib64 -- so an admin can point LIBUNICORN_PATH at a system engine
# later without touching this package; we keep the engine private in
# .../unicorn/lib because nothing provides such a library here.
#
# PYTHON_COMPAT goes up to python3_15 because Hookshot starts its pipeline with an
# isolated interpreter ("python -I nx2/make_game.py"), which imports from the site-packages
# of whatever python3 names -- 3.15 on this machine (eselect python list).
#
# The version comes from setuptools-scm in the sdist's pyproject.toml, whose
# [tool.setuptools_scm] root points outside the unpacked tree.  Upstream's sdist carries
# PKG-INFO, so the version is only asked for to satisfy the metadata hook; we hand it
# through SETUPTOOLS_SCM_PRETEND_VERSION so no git lookup is attempted in the sandbox.

EAPI=8

DISTUTILS_EXT=1
DISTUTILS_USE_PEP517=setuptools
PYTHON_COMPAT=( python3_{13..15} )

inherit distutils-r1 multiprocessing toolchain-funcs

DESCRIPTION="Python bindings for the Unicorn CPU emulator engine"
HOMEPAGE="
	http://www.unicorn-engine.org/
	https://pypi.org/project/unicorn/
"
SRC_URI="mirror://pypi/${PN:0:1}/${PN}/${P}.tar.gz"

LICENSE="BSD BSD-2 GPL-2 LGPL-2.1"
SLOT="0"
KEYWORDS="~amd64"
IUSE=""

BDEPEND="
	dev-build/cmake
	dev-python/setuptools[${PYTHON_USEDEP}]
	dev-python/setuptools-scm[${PYTHON_USEDEP}]
"

# setup.py reads THREADS for its own cmake call; the engine is not rebuilt because of
# the prebuilt/ trick described in the header.
src_prepare() {
	local uc_src=${S}/src
	local uc_build=${WORKDIR}/unicorn-engine-build

	einfo "Building the bundled Unicorn engine once for all interpreters (aarch64 included)"
	mkdir -p "${uc_build}" || die
	cmake -S "${uc_src}" -B "${uc_build}" \
		-DCMAKE_BUILD_TYPE=Release \
		-DCMAKE_SKIP_RPATH=TRUE \
		-DUNICORN_BUILD_TESTS=OFF \
		-DUNICORN_INSTALL=OFF \
		-DUNICORN_LOGGING=OFF \
		-DUNICORN_FUZZ=OFF \
		|| die "cmake configuration of the bundled Unicorn engine failed"
	cmake --build "${uc_build}" \
		-j "$(makeopts_jobs)" \
		|| die "the bundled Unicorn engine failed to compile"

# Only the shared engine is staged.  setup.py's build_libraries() takes whichever of
	# prebuilt/libunicorn.so.2 and prebuilt/libunicorn.a it finds, and distutils-r1 copies
	# what setup.py left into ${D} once per interpreter -- so shipping the 109 MB static
	# archive would cost ~390 MB of package for a file nothing here links against: the
	# bindings reach the engine through ctypes and its SONAME (unicorn_py3/unicorn.py:138).
	mkdir -p "${S}/prebuilt" || die
	cp "${uc_build}"/libunicorn.so.2 "${S}/prebuilt"/ || die

	distutils-r1_src_prepare
}

src_compile() {
	# The sdist's pyproject asks setuptools-scm for the version, with root pointing
	# outside the unpacked tree; hand it the version instead of letting it look for git.
	local -x SETUPTOOLS_SCM_PRETEND_VERSION=${PV}
	distutils-r1_src_compile
}

# This package's own smoke test, matching how Hookshot loads it (isolated interpreter,
# engine taken from the package's own lib/ directory).
# RESTRICT is deliberately not set: the python_test below is not upstream's suite (the header says why), it is the
# import-and-use check this consumer needs, and FEATURES=test is what runs it.

python_test() {
	"${EPYTHON}" -I -B -c '
import unicorn
assert unicorn.__version__ == "'"${PV}"'", unicorn.__version__
mu = unicorn.Uc(unicorn.UC_ARCH_ARM64, unicorn.UC_MODE_LITTLE_ENDIAN)
mu.mem_map(0x80000000, 0x1000)
mu.mem_write(0x80000000, b"\x00\x00\x80\xd2")
print("unicorn", unicorn.__version__, "engine ok, arm64 uc mapped")
' || die "isolated import/instance failed under ${EPYTHON}"
}
