# Pinned downloads. SHA-256 sums are per platform, in the order
# macOS arm64, macOS x64, Linux arm64, Linux x64.
# Plugins are pinned in lazy-lock.json, npm servers in servers/package-lock.json.
# shellcheck shell=bash disable=SC2034

NVIM_VERSION=0.12.6
NVIM_SHA=(
  1dbd148222b051ba6c307c4d17a318ed083df018a4f6a5a0ce46955ffc9ab87b
  481424f1dbc85f637d57e47d27d042aa9c883e5a4fe9ee64fc4ee9573b221998
  8f1f64a0bdb97247034038c3823c6cbad5bdf9ecd5751b85494b71c3ee04c815
  474430d53e6264f6d6dd18db42d6dc9df3a1b56ca9e88a325bbf860e1a811d87
)

RG_VERSION=15.2.0
RG_SHA=(
  3750b2e93f37e0c692657da574d7019a101c0084da05a790c83fd335bad973e4
  af7825fcc69a2afc7a7aea55fc9af90e26421d8f20fe59df32e233c0b8a231c1
  800b1e7206afe799dfb5a6901f23147cfaabe0e52210538100f61e86e1740915
  33e15bcf1624b25cdd2a55813a47a2f95dbe126268203e76aa6a585d1e7b149c
)

NODE_VERSION=22.23.2
NODE_SHA=(
  61130f394c1630d211dd50aecc4353d379480f36d3ac913cd85dbba1aed585c6
  58e99022c2ff89395576cc7fd4d98cea24bb68081475d5f88b801ee8729fb026
  013b59cfd2819703a6f4a14ab891fc46fc2a4e3f5bcd92de3fb4929b43e35b30
  b294a556e639d64338823920e5866c21c02741742d2e1529ee1a225c1ec9252a
)

# Only used during installation, to compile the syntax parsers.
TREE_SITTER_VERSION=0.26.11
TREE_SITTER_SHA=(
  0bb646b2a29007233bd44855f00d0b8e238084d5b442f097d841b476318c2c90
  0da547d2622ba1583e4c748bb44db5b79af56462da41acf377b9fdc2eb2cd49f
  e47dd59bf2f21ad7c15771546a724464ee3c008a60fbb61c6860bd19a44b3060
  8dac3c89bb632eece700ea7a261ad963b251f2228c4aef3b58458ebea8dbe4eb
)

# gopls refuses newer language versions than the Go it was compiled with, so it is compiled with
# this one even when the machine's Go is older. Go downloads and verifies it by itself.
GOPLS_VERSION=0.23.0
GOPLS_GO_VERSION=1.27.5
