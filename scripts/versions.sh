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

# Debug adapters, the same file for every platform.
JS_DEBUG_VERSION=1.151.0
JS_DEBUG_SHA=e106f4b93e28240a6d02587709c9b243b866f0fa4a2db3fc44d6e7f69bef27d4
DEBUGPY_VERSION=1.8.22
DEBUGPY_SHA=e489c7268e1c7b41e13b438d9c533d2a7af73fb59bf8cd30fead8286c1c39c4e
DEBUGPY_URL=https://files.pythonhosted.org/packages/44/9d/3cb6693342acf96802dba89934a5b8da43c201d764ebd1f2c0514a3d42bd/debugpy-1.8.22.tar.gz

# Rust. Both are prebuilt; the toolchain itself comes from the machine.
RUST_ANALYZER_VERSION=2026-12-14
RUST_ANALYZER_SHA=(
  ee92f8dc78d46b0e8929d18da8184f40f6e839c009a7bc1b64a3d4ad00ee9e4f
  558f50537c3852ca9f911c08fbc9252def05aedfa45f9c0ad641e93b4eab04db
  f09f3e77c07f928b9dc8d56589fb33104f8fe0a4c2a7ea8cf3984d33f3f34058
  44c2436c03cc11c5d937bcb6724f7af28ee82912bc8dfd40d93d552b4f683584
)
CODELLDB_VERSION=1.12.3
CODELLDB_SHA=(
  2f114a990e1b368dd1dbd33c80c0e719767af2d228391ec0df0571c957f9ac91
  e25cc716b94c62c07fec268ff2785d2b797245b160502baef8b9c970a0c4d8e8
  0887f67d440554617894266f80706b700907c36b95e6e49d23b95a0e05318101
  1cd7f386598022b51a5b93b9ffa23e812b23f519cfe1833384ec4bef4bfd1be1
)

# gopls and Delve refuse newer language versions than the Go they were compiled with, so they are compiled with
# this one even when the machine's Go is older. Go downloads and verifies it by itself.
GOPLS_VERSION=0.23.0
DELVE_VERSION=1.27.2
GO_TOOLCHAIN_VERSION=1.27.5
