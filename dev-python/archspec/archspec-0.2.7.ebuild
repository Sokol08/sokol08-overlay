# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

# dev-python/archspec: the CPU-detection library (a piece of Spack) that
# dev-python/astc-encoder-py needs both while building and while running.  It is a
# Hookshot dependency seen from games-emulation/hookshot: nx2/prompt_requirements.txt
# pins "archspec==0.2.7" with the note that it is astc-encoder-py's runtime dependency,
# and dev-python/astc-encoder-py's setup.py does "from archspec.cpu import host" at
# build time to decide which vectorised extension to compile (sse2 / sse41 / avx2 for
# x86-64, neon for aarch64).  Nothing in ::gentoo, ::guru, ::pypi or ::steam-overlay
# carries it on this machine, so it is new here.
#
# Pure Python: no C, no interpreters' ABI involved.  PYTHON_COMPAT still goes up to
# python3_15 because Hookshot runs the whole build pipeline through the isolated
# default interpreter ("python -I nx2/make_game.py").
#
# 0.2.7 is the version Hookshot pins, and it is what PyPI served for it (verified
# against the PyPI API at packaging time: sdist archspec-0.2.7.tar.gz, needs >=3.6, no
# runtime requirements).  The package installs its JSON microarchitecture database
# inside the module (archspec/json/cpu/microarchitectures.json), so no data files go
# anywhere else.

EAPI=8

DISTUTILS_USE_PEP517=poetry-core
PYTHON_COMPAT=( python3_{13..15} )

inherit distutils-r1

DESCRIPTION="Library to query system architecture and microarchitecture information"
HOMEPAGE="
	https://github.com/archspec/archspec
	https://pypi.org/project/archspec/
"
SRC_URI="mirror://pypi/${PN:0:1}/${PN}/${P}.tar.gz"

LICENSE="Apache-2.0 MIT"
SLOT="0"
KEYWORDS="~amd64"
IUSE=""

BDEPEND="
	dev-python/poetry-core[${PYTHON_USEDEP}]
"

# The upstream test-suite is pytest-based and reads its own test data; not wired up
# here (no IUSE=test), since all this package has to prove on this machine is that the
# isolated interpreter can resolve the host CPU -- which is exactly what astc-encoder-py
# asks it for.  src_test does that.
# RESTRICT is deliberately not set: the python_test below is not upstream's suite (the header says why), it is the
# import-and-use check this consumer needs, and FEATURES=test is what runs it.

python_test() {
	"${EPYTHON}" -I -B -c '
import archspec
from archspec.cpu import host
print("archspec", archspec.__version__, "host:", host().name, "features:", len(host().features))
assert host().vendor
' || die "isolated host() lookup failed under ${EPYTHON}"
}
