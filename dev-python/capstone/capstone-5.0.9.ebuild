# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

# dev-python/capstone: the Python bindings of the Capstone disassembler, taken from
# PyPI because that is what Hookshot (games-emulation/hookshot) pins: its
# requirements.txt says "capstone==5.0.9", and nx2/census.py, nx2/disasm.py,
# nx2/lift.py and nx2/fault.py run the
# disassembler over the lifted AArch64 code of the game (every function of the exefs
# goes through cs_disasm before it becomes C).
#
# WHY THIS PACKAGE EXISTS AT ALL.  ::gentoo ships the C library
# (dev-libs/capstone, which has 5.0.9 among its versions) and its own bindings inside
# that ebuild under USE=python, but those bindings are built with that ebuild's
# PYTHON_COMPAT, which stops at python3_14 (capstone-5.0.9.ebuild:10).  Hookshot runs
# its whole pipeline through an *isolated* interpreter -- "python -I nx2/make_game.py"
# -- which ignores PYTHONPATH and venvs and imports capstone from the site-packages of
# whatever python3 names, and this machine's python3 is 3.15 (eselect python list).
# So the bindings have to be built for python3_15, and that is what this ebuild does:
# PYTHON_COMPAT=( python3_{13..15} ) against the user's
# PYTHON_TARGETS="python3_15 python3_14 python3_13".
#
# THE C LIBRARY IS NOT VENDORED HERE, ON PURPOSE.  The PyPI sdist is not a pure-Python
# package: it carries the entire C engine in src/ (cs.c, arch/, CMakeLists.txt) and its
# setup.py compiles it during "build" (custom_build -> build_libraries() -> "bash
# make.sh"), then bundles the resulting libcapstone.so into capstone/lib/.  We do not
# want a second private copy of libcapstone in the vdb next to dev-libs/capstone's one
# -- two libraries of the same soname, one of them invisible to revdep-rebuild.  The
# bindings support exactly the other route (setup.py:custom_build skips the C build
# when LIBCAPSTONE_PATH is in the environment), and capstone/__init__.py loads the
# library in this order: $LIBCAPSTONE_PATH, <package>/lib, "", sysconfig platlib, and
# finally the distro path /usr/lib64, where it tries libcapstone.so and then
# libcapstone.so.<CS_VERSION_MAJOR> (capstone/__init__.py:376-411).  So installing the
# bindings against the system library works without any patch and without an
# environment variable at run time: /usr/lib64/libcapstone.so.5 is the file that
# dev-libs/capstone:0/5 installs, and CS_VERSION_MAJOR here is 5.
#
# The slot pin ":0/5" is what keeps this honest: the bindings' ctypes structures must
# match the library's ABI, so a dev-libs/capstone from slot 0/6 (the 6.0.0_alpha*
# versions in the tree) cannot be silently pulled in.  The versions are the same 5.0.9
# on both sides -- the PyPI package and ::gentoo's C library come from the same
# upstream tag -- so the python-side version check and the library agree.
#
# The "[-python]" on that dependency is not cosmetic: ::gentoo's dev-libs/capstone
# builds its own copy of the bindings under USE=python (bindings/python, wrapped by its
# ebuild), and those install into exactly the same site-packages/capstone/** paths this
# package owns, for the interpreters its PYTHON_COMPAT knows (python3_11..14 -- it does
# not cover python3_15, which is the whole reason this package exists).  Two packages
# owning one directory is how files disappear on unmerge, so the flag is demanded off
# here; the C library itself is unaffected.
#
# One more oddity of the upstream bindings worth knowing when reading a Hookshot log:
# the 5.0.9 sdist's capstone/__init__.py builds __version__ from CS_API_MAJOR/MINOR and
# a hard-coded CS_VERSION_EXTRA = 7 (capstone/__init__.py:181-185), so the module
# reports "5.0.7" while the library it loads reports 5.0.9 (cs_version() -> 5.0.1280).
# That is upstream's own version string, not a packaging mixup.
#
# TESTS are not driven by the upstream suite here: capstone's tests/ import the
# bindings and therefore the library, and their expectations are tuned to the copy of
# the C engine bundled in the sdist (several arches are not enabled in the
# CAPSTONE_BUILD_CORE_ONLY build the sdist does).  src_test does the check this
# package actually has to survive on this machine: the module loads the system library
# under every built interpreter with isolated imports, the way Hookshot calls it.

EAPI=8

DISTUTILS_USE_PEP517=setuptools
PYTHON_COMPAT=( python3_{13..15} )

inherit distutils-r1

DESCRIPTION="Python bindings for the Capstone disassembler engine"
HOMEPAGE="
	https://www.capstone-engine.org/
	https://pypi.org/project/capstone/
"
SRC_URI="mirror://pypi/${PN:0:1}/${PN}/${P}.tar.gz"

LICENSE="BSD"
SLOT="0"
KEYWORDS="~amd64"
IUSE=""

RDEPEND="
	>=dev-libs/capstone-5.0.9:0/5[-python]
"
DEPEND="
	${RDEPEND}
"
BDEPEND="
	dev-python/setuptools[${PYTHON_USEDEP}]
"

# The sdist's setup.py compiles the bundled C engine during the build phase unless
# LIBCAPSTONE_PATH is set (setup.py:custom_build); point it at the installed system
# library (DEPEND puts it in the sysroot before the build) so the build phase is
# python-only and nothing is vendored.  This cannot be done with a global assignment:
# get_libdir() is not available in the global scope.
src_compile() {
	local -x LIBCAPSTONE_PATH="${ESYSROOT}/usr/$(get_libdir)/libcapstone.so.5"
	distutils-r1_src_compile
}

src_install() {
	local -x LIBCAPSTONE_PATH="${ESYSROOT}/usr/$(get_libdir)/libcapstone.so.5"
	distutils-r1_src_install
}

src_test() {
	local -x LIBCAPSTONE_PATH="${ESYSROOT}/usr/$(get_libdir)/libcapstone.so.5"
	distutils-r1_src_test
}

# Not the upstream tests -- see the header for why.  The import smoke below is what
# Hookshot's "python -I" pipeline needs.
# RESTRICT is deliberately not set: the python_test below is not upstream's suite (the header says why), it is the
# import-and-use check this consumer needs, and FEATURES=test is what runs it.

python_test() {
	"${EPYTHON}" -I -B -c '
import capstone
lib = capstone.cs_version()
assert lib[0] == 5, lib                       # the bindings are the 5.0.x series, slot 0/5
md = capstone.Cs(capstone.CS_ARCH_ARM64, capstone.CS_MODE_LITTLE_ENDIAN)
ins = list(md.disasm(b"\x00\x00\x80\xd2", 0x80000000))
assert ins and ins[0].mnemonic == "mov", ins
print("capstone", capstone.__version__, "library", lib, "loaded", capstone._cs._name)
' || die "isolated import/disasm failed under ${EPYTHON}"
}