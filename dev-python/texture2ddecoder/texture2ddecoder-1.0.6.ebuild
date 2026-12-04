# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

# dev-python/texture2ddecoder: Python bindings for Perfare's Texture2DDecoder (the
# texture decoders Game-Brew tools use: ASTC, ETC1/2, BC1-BC7, PVRTC, ATC, ...), at the
# version Hookshot (games-emulation/hookshot) pins in nx2/prompt_requirements.txt.
# nx2/prompt_assets.py uses it to read the ASTC/BCN blocks back (texture2ddecoder +
# dev-python/astc-encoder-py are the two halves of the button-prompt round trip: encode
# with one, verify with the other), and dev-python/imageio-style helpers in the tree
# decode the game's UI textures through it.
#
# Not in ::gentoo, ::guru, ::pypi or ::steam-overlay on this machine, so it is new.
#
# WHAT IT BUILDS: one C++ extension (texture2ddecoder._texture2ddecoder) from the
# decoders vendored in the sdist (src/Texture2DDecoder, MIT; crunch's CRN decompressor
# included).  setup.py compiles every .cpp under src/ except Texture2DDecoder.cpp and
# AssemblyInfo.cpp (the MSVC/CLI shell) and adds -std=c++17 -fms-extensions -- the
# latter is a GCC/clang extension the sources need for their anonymous-struct style.
# Py_LIMITED_API is deliberately not used unless CIBUILDWHEEL is set
# (setup.py:USE_LIMITED_API), so on this box each PYTHON_TARGET gets its own normal
# extension module -- fine, and it means nothing special is needed for python3_15.
#
# PYTHON_COMPAT goes up to python3_15 because Hookshot runs its pipeline through the
# isolated default interpreter ("python -I nx2/make_game.py").

EAPI=8

DISTUTILS_EXT=1
DISTUTILS_USE_PEP517=setuptools
PYTHON_COMPAT=( python3_{13..15} )

inherit distutils-r1

DESCRIPTION="Python bindings for the Texture2DDecoder texture decompressors"
HOMEPAGE="
	https://github.com/K0lb3/texture2ddecoder
	https://pypi.org/project/texture2ddecoder/
"
SRC_URI="mirror://pypi/${PN:0:1}/${PN}/${P}.tar.gz"

LICENSE="MIT"
SLOT="0"
KEYWORDS="~amd64"
IUSE=""

BDEPEND="
	dev-python/setuptools[${PYTHON_USEDEP}]
	dev-python/wheel[${PYTHON_USEDEP}]
"

src_prepare() {
	# The vendored src/Texture2DDecoder/endianness.h puns double <-> uint64 through
	# reinterpret_cast (htond/dtonh), and this machine's make.conf puts
	# -Werror=strict-aliasing into CXXFLAGS, which turns those into hard errors:
	#   endianness.h:206: error: dereferencing type-punned pointer will break
	#   strict-aliasing rules [-Werror=strict-aliasing]
	# Upstream builds it as a plain MSVC/GCC extension unit and has no alias-safe
	# variant, so the warning is demoted here instead of patching the vendored copies
	# (the same header comes from Game-Brew's upstream).  The code only ever runs on
	# little-endian x86-64 in Hookshot's pipeline.
	filter-flags -Werror=strict-aliasing
	append-cxxflags -Wno-error=strict-aliasing

	distutils-r1_src_prepare
}

# The upstream test extra wants dev-python/pillow + dev-python/pytest; the check below
# is the part Hookshot actually calls: decode a solid 4x4 ASTC block into RGBA.
# RESTRICT is deliberately not set: the python_test below is not upstream's suite (the header says why), it is the
# import-and-use check this consumer needs, and FEATURES=test is what runs it.

python_test() {
	# a here-document, not -c '...': a python comment about "the game's icons" would end the
	# single-quoted shell string mid-sentence.  - reads the script from stdin.
	"${EPYTHON}" -I -B - <<'PYEOF' || die "isolated texture2ddecoder decode failed under ${EPYTHON}"
import texture2ddecoder as T
print("texture2ddecoder", T.__version__)
# The decoders the Hookshot pipeline reaches for, and one decode of the shape it calls
# (nx2/prompt_assets.py:359-367): decode_astc(data, width, height, block_width,
# block_height) -> BGRA, width*height*4 bytes.  The pixel values of a zeroed block are not
# part of this check -- only that the extension loads and decodes.
for name in ("decode_astc", "decode_etc1", "decode_etc2a8", "decode_bc1", "decode_bc7"):
    assert hasattr(T, name), name
px = T.decode_astc(bytes(16), 4, 4, 4, 4)
assert len(px) == 4 * 4 * 4, len(px)
print("4x4 ASTC block ->", len(px), "bytes of BGRA")
PYEOF
}
