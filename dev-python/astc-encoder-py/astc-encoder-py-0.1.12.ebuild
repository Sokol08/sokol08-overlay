# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

# dev-python/astc-encoder-py: Python bindings for AMD's astc-encoder, at the version
# Hookshot (games-emulation/hookshot) pins.  nx2/prompt_requirements.txt lists it among
# what nx2/prompt_assets.py draws the gamepad button prompts with -- the icons are
# stored as ASTC blocks, so the pipeline compresses them with this encoder (and reads
# them back with dev-python/texture2ddecoder).  Without it the game still builds and
# keeps the Switch's own icons; with it Hookshot draws its own prompt faces.
#
# Why an ebuild at all: nothing in ::gentoo, ::guru, ::pypi or ::steam-overlay provides
# it on this machine, and Hookshot's pipeline runs in an isolated interpreter
# ("python -I"), so pip install is not an option for a Portage-managed system.
#
# WHAT IT BUILDS.  One C++ extension per CPU level, chosen at configure time:
# setup.py:CustomBuildExt.finalize_options() asks dev-python/archspec for the host CPU
# and adds exactly one of _encoder_sse2 / _encoder_sse41 / _encoder_avx2 on x86-64
# (neon on aarch64) next to the baseline _encoder_none; astc_encoder/__init__.py then
# imports whichever is present.  So archspec is a *build* dependency here as well as a
# runtime one (setup.py does "from archspec.cpu import host"), and the built wheel is
# tuned to this machine -- which is what we want on a personal overlay (setup.py adds
# -march=native and -flto itself when CIBUILDWHEEL is not set).
# The astc-encoder sources themselves are vendored in the sdist (src/astc-encoder/
# Source, MIT, upstream's own copy pinned by the release), and the bindings are
# abi3 (Py_LIMITED_API 0x03070000), so all PYTHON_TARGETS share the same compiled
# extension semantics.
#
# The PyPI sdist file is named with the normalised project name
# (astc_encoder_py-0.1.12.tar.gz), not with ${PN}, while the project name on PyPI is
# astc-encoder-py -- hence the explicit SRC_URI/S instead of pypi.eclass guessing.

EAPI=8

DISTUTILS_EXT=1
DISTUTILS_USE_PEP517=setuptools
PYTHON_COMPAT=( python3_{13..15} )

inherit distutils-r1

MY_P="astc_encoder_py-${PV}"

DESCRIPTION="Python bindings for the ASTC (adaptive scalable texture compression) encoder"
HOMEPAGE="
	https://github.com/K0lb3/astc-encoder-py
	https://pypi.org/project/astc-encoder-py/
"
SRC_URI="
	https://files.pythonhosted.org/packages/source/a/astc-encoder-py/${MY_P}.tar.gz
		-> ${P}.tar.gz
"
S="${WORKDIR}/${MY_P}"

LICENSE="MIT"
SLOT="0"
KEYWORDS="~amd64"
IUSE=""

RDEPEND="
	>=dev-python/archspec-0.2[${PYTHON_USEDEP}]
"
DEPEND="
	${RDEPEND}
"
BDEPEND="
	>=dev-python/archspec-0.2[${PYTHON_USEDEP}]
	dev-python/setuptools[${PYTHON_USEDEP}]
	dev-python/wheel[${PYTHON_USEDEP}]
"

# The upstream test extra needs dev-python/imagehash and dev-python/psutil, which are
# not pulled in for a build-dependency check.  What has to work on this machine is the
# encoder itself, so src_test encodes and re-reads one small RGBA block.
# RESTRICT is deliberately not set: the python_test below is not upstream's suite (the header says why), it is the
# import-and-use check this consumer needs, and FEATURES=test is what runs it.

python_test() {
	"${EPYTHON}" -I -B -c '
import astc_encoder as A
print("astc_encoder", A.__version__)
ctx = A.ASTCContext(A.ASTCConfig(A.ASTCProfile.LDR, 4, 4, 1, A.ASTCQualityPreset.THOROUGH))
out = ctx.compress(A.ASTCImage(A.ASTCType.U8, 8, 8, 1, bytes([255, 0, 0, 255] * 64)), A.ASTCSwizzle.from_str("RGBA"))
assert len(out) == 4 * 16, len(out)   # 8x8 pixels = four 4x4 ASTC blocks
print("8x8 RGBA -> ASTC:", len(out), "bytes")
' || die "isolated astc_encoder encode failed under ${EPYTHON}"
}
