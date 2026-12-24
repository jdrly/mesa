#!/bin/zsh
# gw2 (jdrly/gw2-on-mac#339): build KosmicKrisp as Mach9 v0.8.1's bin/build-mesa.sh built the
# engine's, on GitHub's runner. Only the Vulkan driver is built, out of a tree configured with
# Mach9's options for the whole stack (Zink and EGL too), so every object the driver links is
# compiled as the engine's was. Nothing here runs on my Mac or anywhere but the runner.
#
#   mesa.zsh identity <file>        writes what the CI caches are named by (ADR 0002): macOS, Xcode,
#                                   its SDK and clang, Python, the Homebrew formulae, $BASE_COMMIT,
#                                   what $COMMIT has where the tools' inputs are, and this workflow
#                                   and its scripts
#   mesa.zsh check-brew <identity> <formula>...
#                                   fails unless Homebrew has the versions <identity> names
#   mesa.zsh tools                  stage 1: mesa_clc, vtn_bindgen2 and kk_clc for the host,
#                                   against Homebrew's LLVM, from the commit $SRC has checked out,
#                                   and the list of their inputs
#   mesa.zsh pack-tools <dir> <identity>
#                                   the tools, that list, what the tools load from Homebrew, and
#                                   what they make of KosmicKrisp's own shaders, for the cache
#   mesa.zsh unpack-tools <dir> <identity>
#                                   puts them back where stage 1 has them, and runs them: they have
#                                   to make the same of the same shaders. When anything is off it
#                                   leaves nothing behind and fails, and stage 1 has to be built.
#   mesa.zsh setup                  stage 2's tree: the driver for macOS $MACOSX_DEPLOYMENT_TARGET,
#                                   with the tools of stage 1 and no optional library
#   mesa.zsh build <git sha1>       the driver, its ICD manifest and the bridge library, with
#                                   MESA_GIT_SHA1_OVERRIDE=<git sha1> for the version string
#   mesa.zsh clean-objects          deletes every object the driver links, so the next build
#                                   compiles each again
#   mesa.zsh record <dir>           what compare.py record reads: ninja -t inputs of the driver,
#                                   ninja -t deps, ninja -t compdb
#   mesa.zsh baseline <dir> <identity>
#                                   the record and the bridge library of the build of $BASE_COMMIT,
#                                   which is all the compare and the native test read of it
#   mesa.zsh tool-inputs <changed>  fails when one of the files <changed> lists (one a line) is
#                                   an input of the stage 1 tools, which are built once
#   mesa.zsh test <out> [bridge]    builds $TESTS/native/sparse_linear.m with
#                                   mtl_device.m's compile flags and the build's libmtl_bridge.a,
#                                   and runs its cases. With <bridge>, the engine's commit's
#                                   libmtl_bridge.a: the stand-in case has to fail on
#                                   sparseBufferTier.
#   mesa.zsh stage <dist>           the driver with the engine's install name, signed ad hoc, its
#                                   ICD manifest with the engine's library_path, Mesa's licence
#
# The environment names SRC (the Mesa checkout), BUILD (the directory of both trees), TESTS
# (tests/gw2 of the workflow's commit), MACOSX_DEPLOYMENT_TARGET and MESA_PYTHON_REQUIREMENTS, and
# for identity and test BASE_COMMIT, and for identity COMMIT. As in Mach9's paths, SRC is <root>/src-mesa and BUILD <root>/build/mesa, so the source paths in the
# driver are the engine's.
setopt err_exit pipe_fail no_unset

: ${SRC:?} ${BUILD:?} ${TESTS:?} ${MACOSX_DEPLOYMENT_TARGET:?} ${MESA_PYTHON_REQUIREMENTS:?}
DEPS_PREFIX=/opt/homebrew
TOOLS_BUILD=$BUILD/tools
DRIVER_BUILD=$BUILD/driver
VENV=$BUILD/venv
TOOLS=(src/compiler/clc/mesa_clc src/compiler/spirv/vtn_bindgen2 src/kosmickrisp/clc/kk_clc)
DYLIB=src/kosmickrisp/vulkan/libvulkan_kosmickrisp.dylib
ICD=src/kosmickrisp/vulkan/kosmickrisp_mesa_icd.aarch64.json
BRIDGE=src/kosmickrisp/bridge/libmtl_bridge.a
# the engine's manifest names the driver where the engine has it
ICD_LIBRARY_PATH=../../../lib/external/libvulkan_kosmickrisp.dylib
GW2=${0:A:h}
TOOL_INPUTS=$BUILD/tool-inputs.txt
# what stage 1 is built with, and what else the driver's build takes from Homebrew
TOOL_FORMULAE=(llvm spirv-llvm-translator spirv-tools)
FORMULAE=($TOOL_FORMULAE bison ninja pkgconf)
# where the tools' inputs are, for the caches' identity: wider than the inputs, which only a build
# knows. tool-inputs has the exact list.
TOOL_SOURCES='(meson\.options|(.*/)?meson\.build|(bin|include|src/(c11|compiler|util|vulkan|kosmickrisp/(clc|compiler)))/.*)'

# Mesa's build scripts' Python modules, at Mach9's pinned versions
venv() {
  if [[ ! -x $VENV/bin/python3 ]]; then
    python3 -m venv "$VENV"
    "$VENV/bin/python3" -m pip install --quiet --disable-pip-version-check ${=MESA_PYTHON_REQUIREMENTS}
  fi
}

# The version Homebrew installs of each formula, which is known before it installs one
identity() {
  local out=${1:?} brew sources scripts macos xcode sdk clang python
  : ${BASE_COMMIT:?} ${COMMIT:?}
  brew=$(brew info --json=v2 --formula $FORMULAE |
    jq -r '.formulae[] | "homebrew \(.name) \(.versions.stable)\(if .revision > 0 then "_\(.revision)" else "" end) rebuild \(.bottle.stable.rebuild)"' |
    LC_ALL=C sort)
  [[ $(wc -l <<<"$brew") -eq $#FORMULAE ]] || { echo "::error::Homebrew doesn't know every formula: $brew"; return 1; }
  sources=$(git -C "$SRC" ls-tree -r "$COMMIT" | grep -E $'\t'"$TOOL_SOURCES"'$')
  scripts=$(git -C "$GW2" rev-parse HEAD:.github/gw2 HEAD:.github/workflows/gw2.yml)
  # each in a variable of its own, so one that can't be read stops this instead of leaving a gap
  macos="$(sw_vers -productVersion) $(sw_vers -buildVersion) $(uname -m)"
  xcode=$(xcodebuild -version)
  sdk="$(xcrun -sdk macosx --show-sdk-version) $(xcrun -sdk macosx --show-sdk-build-version)"
  clang=$(/usr/bin/clang --version)
  python=$(python3 -c 'import platform; print(platform.python_version())')
  {
    echo "macOS $macos, built for $MACOSX_DEPLOYMENT_TARGET"
    echo "$xcode"
    echo "SDK $sdk"
    echo "$clang"
    echo "Python $python, $MESA_PYTHON_REQUIREMENTS"
    echo "$brew"
    echo "base $BASE_COMMIT"
    echo "tool sources $(shasum -a 256 <<<"$sources" | cut -d' ' -f1), $(wc -l <<<"$sources" | tr -d ' ') files"
    echo "scripts and workflow ${scripts//$'\n'/ }"
  } >"$out"
}

check_brew() {
  local identity=${1:?} f have want
  shift
  for f in "$@"; do
    # (opt/<formula> is a symlink to Cellar/<formula>/<version>)
    have=$DEPS_PREFIX/opt/$f
    have=${have:A:t}
    want=$(awk -v f="$f" '$1 == "homebrew" && $2 == f { print $3 }' "$identity")
    if [[ -z $want || $have != "$want" ]]; then
      echo "Homebrew has $f $have, and this run's identity says ${want:-nothing}"
      return 1
    fi
  done
}

tools() {
  mkdir -p "$BUILD"
  venv
  local llvm_config=$DEPS_PREFIX/opt/llvm/bin/llvm-config
  cat >"$BUILD/tools-native.ini" <<EOF
[binaries]
c = '/usr/bin/clang'
cpp = '/usr/bin/clang++'
objc = '/usr/bin/clang'
objcpp = '/usr/bin/clang++'
llvm-config = '$llvm_config'
EOF
  (
    unset MACOSX_DEPLOYMENT_TARGET
    export PKG_CONFIG_PATH=$DEPS_PREFIX/lib/pkgconfig
    export PATH=$VENV/bin:$PATH
    "$VENV/bin/python3" -m mesonbuild.mesonmain setup "$TOOLS_BUILD" "$SRC" --native-file "$BUILD/tools-native.ini" \
      --buildtype=release \
      -Dplatforms=macos -Dvulkan-drivers=kosmickrisp -Dgallium-drivers= \
      -Dopengl=false -Dzstd=disabled \
      -Dmesa-clc=enabled -Dprecomp-compiler=enabled >/dev/null ||
      { cat "$TOOLS_BUILD/meson-logs/meson-log.txt" | tail -50; exit 1; }
    ninja -C "$TOOLS_BUILD" $TOOLS
  )
  # the tools' inputs ninja knows from the build files, and the headers the compiler read for each
  # object, from its deps log (the tree built nothing but the tools)
  { ninja -C "$TOOLS_BUILD" -t inputs $TOOLS; ninja -C "$TOOLS_BUILD" -t deps | sed -n 's/^    //p'; } |
    sed -n 's|^\(\.\./\)*src-mesa/||p' | LC_ALL=C sort -u >"$TOOL_INPUTS"
}

# What the tools make of KosmicKrisp's shaders, as src/kosmickrisp/libkk/meson.build runs them.
# (pack-tools and unpack-tools call this where err_exit doesn't reach, so every step is chained.)
probe() {
  local out=${1:?} kk=$SRC/src/kosmickrisp/libkk
  mkdir -p "$out" && (
    cd "$out" &&
      "$TOOLS_BUILD/src/compiler/clc/mesa_clc" -o libkk.spv "$kk"/*.cl -- \
        "-I$SRC/include" "-I$SRC/src/compiler/libcl" "-I$SRC/src/poly/cl" "-I$kk" "-I$SRC/src" \
        -cl-std=cl2.0 -D__OPENCL_VERSION__=200 -DHAVE___BUILTIN_FFS -DHAVE___BUILTIN_CLZ &&
      "$TOOLS_BUILD/src/compiler/spirv/vtn_bindgen2" libkk.spv libkk.cpp libkk.h &&
      "$TOOLS_BUILD/src/kosmickrisp/clc/kk_clc" libkk.spv libkk_shaders.h libkk_shaders.c &&
      [[ -s libkk.spv && -s libkk.cpp && -s libkk.h && -s libkk_shaders.h && -s libkk_shaders.c ]]
  )
}

pack_tools() {
  local dir=${1:?} identity=${2:?} t
  rm -rf "$dir"
  mkdir -p "$dir/bin"
  for t in $TOOLS; do
    cp -p "$TOOLS_BUILD/$t" "$dir/bin/"
  done
  cp "$TOOL_INPUTS" "$dir/tool-inputs.txt"
  python3 -I "$GW2/cache.py" bundle "$dir" "$DEPS_PREFIX" "$TOOLS_BUILD"/$^TOOLS
  probe "$dir/probe"
  python3 -I "$GW2/cache.py" seal "$dir" "$identity"
}

restore_tools() {
  local dir=$1 identity=$2 made=$3 again=$4 t
  # of stage 1's formulae, those the tools load something from (a static library is in the tools)
  local loaded=($dir/homebrew/opt/$^TOOL_FORMULAE(N:t))
  for t in $TOOLS; do
    mkdir -p "$TOOLS_BUILD/${t:h}" && cp -p "$dir/bin/${t:t}" "$TOOLS_BUILD/$t" || return 1
  done
  cp "$dir/tool-inputs.txt" "$TOOL_INPUTS" &&
    python3 -I "$GW2/cache.py" install "$dir" "$DEPS_PREFIX" "$made" &&
    check_brew "$identity" llvm $loaded &&
    probe "$again" &&
    diff -r "$dir/probe" "$again" &&
    echo "the cached tools make the same of KosmicKrisp's shaders as when they were built"
}

unpack_tools() {
  local dir=${1:?} identity=${2:?} made=$BUILD/homebrew-made.txt again=$BUILD/probe
  python3 -I "$GW2/cache.py" check "$dir" "$identity"
  mkdir -p "$BUILD"
  rm -rf "$TOOLS_BUILD" "$again" "$made"
  if ! restore_tools "$dir" "$identity" "$made" "$again"; then
    # stage 1 and brew install have to start from nothing
    if [[ -e $made ]]; then
      python3 -I "$GW2/cache.py" uninstall "$DEPS_PREFIX" "$made"
    fi
    rm -rf "$TOOLS_BUILD" "$TOOL_INPUTS"
    return 1
  fi
}

setup() {
  venv
  local min=-mmacosx-version-min=$MACOSX_DEPLOYMENT_TARGET
  cat >"$BUILD/driver-native.ini" <<EOF
[binaries]
c = '/usr/bin/clang'
cpp = '/usr/bin/clang++'
objc = '/usr/bin/clang'
objcpp = '/usr/bin/clang++'
mesa_clc = '$TOOLS_BUILD/src/compiler/clc/mesa_clc'
vtn_bindgen2 = '$TOOLS_BUILD/src/compiler/spirv/vtn_bindgen2'
kk_clc = '$TOOLS_BUILD/src/kosmickrisp/clc/kk_clc'
bison = '$DEPS_PREFIX/opt/bison/bin/bison'
flex = '/usr/bin/flex'
cmake = 'false'

[built-in options]
c_args = ['$min']
cpp_args = ['$min']
objc_args = ['$min']
c_link_args = ['$min', '-framework', 'CoreGraphics']
cpp_link_args = ['$min', '-framework', 'CoreGraphics']
objc_link_args = ['$min', '-framework', 'CoreGraphics']
EOF
  (
    # as Mach9's stage 2: no pkg-config search, and only the Python environment and the system
    # on PATH, so no library or program Homebrew happens to have changes what is built
    export PKG_CONFIG_LIBDIR=
    export NINJA=${commands[ninja]}
    export PATH=$VENV/bin:/usr/bin:/bin:/usr/sbin:/sbin
    "$VENV/bin/python3" -m mesonbuild.mesonmain setup "$DRIVER_BUILD" "$SRC" --native-file "$BUILD/driver-native.ini" \
      --prefix="$BUILD/driver-install" \
      --buildtype=release \
      -Dplatforms=macos -Dvulkan-drivers=kosmickrisp -Dgallium-drivers=zink \
      -Dopengl=true -Degl=enabled -Dgles1=disabled -Dgles2=disabled \
      -Dglx=disabled -Dgbm=disabled -Ddraw-use-llvm=false \
      -Dvulkan-loader-rpath=@loader_path \
      -Dmesa-clc=system -Dprecomp-compiler=system \
      -Dllvm=disabled -Dspirv-tools=disabled \
      -Dzstd=disabled -Ddisplay-info=disabled -Dexpat=disabled \
      -Dxmlconfig=disabled -Dvalgrind=disabled -Dlibunwind=disabled \
      -Dlmsensors=disabled -Dglvnd=disabled -Dgallium-va=disabled >/dev/null ||
      { tail -50 "$DRIVER_BUILD/meson-logs/meson-log.txt"; exit 1; }
  )
}

driver_ninja() {
  local sha1=$1 ninja=${commands[ninja]:?no ninja}
  shift
  (
    export PATH=$VENV/bin:/usr/bin:/bin:/usr/sbin:/sbin
    MESA_GIT_SHA1_OVERRIDE=$sha1 "$ninja" -C "$DRIVER_BUILD" "$@"
  )
}

build() {
  local sha1=${1:?the git sha1 for the version string}
  driver_ninja "$sha1" $DYLIB $ICD $BRIDGE
  grep -F "(git-${sha1[1,10]})" "$DRIVER_BUILD/src/git_sha1.h"
}

objects() {
  ninja -C "$DRIVER_BUILD" -t inputs $DYLIB | grep '\.o$'
}

clean_objects() {
  local n=0 o
  for o in ${(f)"$(objects)"}; do
    rm -f "$DRIVER_BUILD/$o"
    (( ++n ))
  done
  echo "deleted $n objects"
  (( n > 0 ))
}

record() {
  local out=${1:?}
  mkdir -p "$out"
  ninja -C "$DRIVER_BUILD" -t inputs $DYLIB >"$out/inputs.txt"
  ninja -C "$DRIVER_BUILD" -t deps >"$out/deps.txt"
  ninja -C "$DRIVER_BUILD" -t compdb >"$out/compdb.json"
  python3 -I "$GW2/compare.py" record "$out" "$SRC" "$DRIVER_BUILD"
}

baseline() {
  local dir=${1:?} identity=${2:?}
  record "$dir"
  rm "$dir"/{inputs.txt,deps.txt,compdb.json}
  # (a thin archive would only name its objects)
  [[ $(head -c 7 "$DRIVER_BUILD/$BRIDGE") == '!<arch>' ]] || { echo "::error::$BRIDGE isn't an archive that holds its objects"; return 1; }
  cp "$DRIVER_BUILD/$BRIDGE" "$dir/"
  python3 -I "$GW2/cache.py" seal "$dir" "$identity"
}

tool_inputs() {
  local changed=${1:?} inputs hit
  inputs=$(<"$TOOL_INPUTS")
  # (a list without mesa_clc's own source is no list, and would let every change through)
  grep -Fxq src/compiler/clc/mesa_clc.c "$TOOL_INPUTS" || { echo "::error::$TOOL_INPUTS doesn't list the tools' inputs"; return 1; }
  hit=$(grep -Fxf "$changed" "$TOOL_INPUTS" || true)
  if [[ -n $hit ]]; then
    echo "::error::this commit changes inputs of the stage 1 tools, which are built from the engine's commit only: $hit"
    return 1
  fi
  echo "no input of the stage 1 tools is among the $(wc -l <"$changed" | tr -d ' ') changed files ($(wc -l <<<"$inputs" | tr -d ' ') inputs)"
}

test_native() {
  local out=${1:?} base=${2:-} flags exe c st want
  local bridge=${base:-$DRIVER_BUILD/$BRIDGE}
  mkdir -p "$out"
  flags=(${(0)"$(python3 -I "$GW2/compare.py" flags "$DRIVER_BUILD" src/kosmickrisp/bridge/mtl_device.m)"})
  (( $#flags > 5 )) || { echo "::error::no compile flags of mtl_device.m"; return 1; }
  if [[ -n $base ]]; then
    # With the engine's commit from the cache nothing is built yet, and the test reads generated
    # headers. This object needs the same ones, so ninja makes them. (clean-objects deletes it
    # before this commit's build. What ninja prints isn't the test's, so it goes to the log only.)
    driver_ninja "${BASE_COMMIT:?}" src/kosmickrisp/bridge/libmtl_bridge.a.p/mtl_device.m.o >&2
  fi
  exe=$out/sparse_linear
  /usr/bin/clang "${flags[@]}" ${base:+-DGW2_BASE} -o "$exe" "$TESTS/native/sparse_linear.m" \
    "$bridge" -Wl,-dead_strip -framework Foundation -framework Metal -framework QuartzCore -framework CoreGraphics
  if [[ -n $base ]]; then
    # the engine's commit: the stand-in case has to fail, and on sparseBufferTier
    st=0
    "$exe" stand-in-plain >"$out/base.txt" 2>&1 || st=$?
    cat "$out/base.txt"
    if (( st != 1 )) || ! grep -qx 'FAIL: the bridge sent the buffer sparseBufferTier' "$out/base.txt"; then
      echo "::error::against the engine's commit the stand-in case exited $st without failing on sparseBufferTier, so it doesn't test the bug"
      return 1
    fi
    echo "the engine's commit: the stand-in case fails on sparseBufferTier, as it has to"
    return 0
  fi
  local failed=()
  for c in stand-in-plain stand-in-sparse plain heap nocopy sparse; do
    st=0
    "$exe" $c >"$out/$c.txt" 2>&1 || st=$?
    cat "$out/$c.txt"
    # only the cases that need placement sparse may skip, where the device has none
    want=0
    if (( st == 77 )) && [[ $c == (heap|sparse) ]]; then
      want=77
    fi
    (( st == want )) || failed+=("$c (exit $st)")
  done
  if (( $#failed )); then
    echo "::error::native test failed: ${failed[*]}"
    return 1
  fi
}

stage() {
  local dist=${1:?}
  mkdir -p "$dist"
  cp "$DRIVER_BUILD/$DYLIB" "$dist/"
  chmod u+w "$dist/libvulkan_kosmickrisp.dylib"
  # what meson install does to the file Mach9 staged: it deletes the build's rpaths (KosmicKrisp
  # has no install rpath)
  local rpath
  for rpath in ${(f)"$(otool -l "$dist/libvulkan_kosmickrisp.dylib" | awk '$1 == "cmd" { r = ($2 == "LC_RPATH") } r && $1 == "path" { print $2 }')"}; do
    echo "deleting the build's rpath $rpath"
    install_name_tool -delete_rpath "$rpath" "$dist/libvulkan_kosmickrisp.dylib" 2>/dev/null
  done
  install_name_tool -id @loader_path/libvulkan_kosmickrisp.dylib "$dist/libvulkan_kosmickrisp.dylib" 2>/dev/null
  codesign --force --sign - "$dist/libvulkan_kosmickrisp.dylib"
  codesign --verify --verbose "$dist/libvulkan_kosmickrisp.dylib"
  cp "$DRIVER_BUILD/$ICD" "$dist/"
  plutil -replace ICD.library_path -string "$ICD_LIBRARY_PATH" "$dist/${ICD:t}"
  [[ $(plutil -extract ICD.library_path raw -o - "$dist/${ICD:t}") == "$ICD_LIBRARY_PATH" ]]
  cp "$SRC/docs/license.rst" "$dist/LICENSE.rst"
}

case ${1:-} in
  identity) identity "${2:-}" ;;
  check-brew) check_brew "${@:2}" ;;
  tools) tools ;;
  pack-tools) pack_tools "${2:-}" "${3:-}" ;;
  unpack-tools) unpack_tools "${2:-}" "${3:-}" ;;
  setup) setup ;;
  build) build "${2:-}" ;;
  clean-objects) clean_objects ;;
  record) record "${2:-}" ;;
  baseline) baseline "${2:-}" "${3:-}" ;;
  tool-inputs) tool_inputs "${2:-}" ;;
  test) test_native "${2:-}" "${3:-}" ;;
  stage) stage "${2:-}" ;;
  *) echo "usage: mesa.zsh identity <file> | check-brew <identity> <formula>... | tools | pack-tools <dir> <identity> | unpack-tools <dir> <identity> | setup | build <sha1> | clean-objects | record <dir> | baseline <dir> <identity> | tool-inputs <file> | test <out> [bridge] | stage <dist>" >&2; exit 2 ;;
esac
