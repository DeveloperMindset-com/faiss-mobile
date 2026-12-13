#!/bin/bash

OPENMP_VERSION="23.1.7"
OPENMP_URL="https://github.com/DeveloperMindset-com/openmp-mobile/releases/download/v$OPENMP_VERSION/openmp.xcframework.zip"
OPENMP_XCFRAMEWORK="openmp.xcframework"

NAME="faiss"
NAME_C="faiss_c"
VERSION="1.16.1"
DIST="dist"
BUILD="build"
BUILD_SHARED_LIBS=OFF
CMAKE_BUILD_TYPE=Release
CPU_CORES=$(sysctl -n hw.ncpu)
CMAKE_TOOLCHAIN_FILE="$PWD/extra/ios.toolchain.cmake"
ENABLE_ARC=0
ENABLE_BITCODE=0
ENABLE_VISIBILITY=1
FAISS_ENABLE_GPU=OFF
FAISS_ENABLE_PYTHON=OFF
BUILD_SHARED_LIBS=OFF
FAISS_ENABLE_C_API=ON
NODE=$(which node)
PARALLEL=OFF # ON|OFF

# TARGETS=("13.1")
# ARCHS=("arm64;arm64e")
# PLATFORMS=("OS64")
# TRIPLES=("ios-arm64_arm64e")

# SIMULATOR_VISIONOS
# VISIONOSCOMBINED
# VISIONOS
# SIMULATORARM64_WATCHOS
# WATCHOS

# oldest deployment targets and archs supported by Xcode 27
TARGETS=("15.0" "15.0" "12.0" "9.0" "9.0" "15.0" "15.0" "1.0" "1.0")
ARCHS=("arm64;arm64e" "arm64;x86_64" "arm64;arm64e;x86_64" "arm64_32;arm64" "arm64;x86_64" "arm64" "arm64;x86_64" "arm64" "arm64")
PLATFORMS=("OS64" "SIMULATOR64" "MAC_UNIVERSAL" "WATCHOS" "SIMULATOR_WATCHOS" "TVOS" "SIMULATOR_TVOS" "VISIONOS" "SIMULATOR_VISIONOS")
TRIPLES=("ios-arm64_arm64e" "ios-arm64_x86_64-simulator" "macos-arm64_arm64e_x86_64" "watchos-arm64_arm64_32" "watchos-arm64_x86_64-simulator" "tvos-arm64" "tvos-arm64_x86_64-simulator" "xros-arm64" "xros-arm64-simulator")

ROOT=$PWD
LOGS="$ROOT/logs"
FRAMEWORK_OUTPUT="$ROOT/$DIST/$NAME.xcframework"
FRAMEWORK_C_OUTPUT="$ROOT/$DIST/$NAME_C.xcframework"
CHECKSUM_FILE="$FRAMEWORK_OUTPUT.sha256"
CHECKSUM_C_FILE="$FRAMEWORK_C_OUTPUT.sha256"

# brew install tree     # if tree was not found
# brew install gh       # if gh was not found

function print() {
    echo "=============================="
    echo $1
    echo "=============================="
}

function replace() {
    local NUMBER=$1
    local LINE=$2
    local FILE=$3

    /usr/bin/perl -n -i -e "print unless $. == $NUMBER" $FILE
    /usr/bin/perl -pi -e "print \"\n\" if $. == $NUMBER" $FILE
    /usr/bin/perl -pi -e "print '$LINE' if $. == $NUMBER" $FILE
}

function fail() {
    echo "ERROR: $1" >&2
    exit 1
}

# verify_xcframework <path> <library name>
# fails unless the xcframework has a root Info.plist and one library per platform
function verify_xcframework() {
    local XCFRAMEWORK=$1
    local LIBRARY=$2

    [ -s "$XCFRAMEWORK/Info.plist" ] || fail "$XCFRAMEWORK has no Info.plist"

    local COUNT=$(find "$XCFRAMEWORK" -name "$LIBRARY" -type f -size +0 | wc -l | tr -d ' ')
    [ "$COUNT" -eq "${#PLATFORMS[@]}" ] || fail "$XCFRAMEWORK contains $COUNT/${#PLATFORMS[@]} copies of $LIBRARY"
}

# verify_zip <zip> <xcframework name> <library name>
function verify_zip() {
    local ZIP=$1
    local XCFRAMEWORK=$2
    local LIBRARY=$3

    local ENTRIES
    ENTRIES=$(unzip -Z1 "$ZIP") || fail "$ZIP is not a valid zip"
    echo "$ENTRIES" | grep -qx "$XCFRAMEWORK/Info.plist" || fail "$ZIP has no $XCFRAMEWORK/Info.plist"

    local COUNT=$(echo "$ENTRIES" | grep -c "/$LIBRARY\$")
    [ "$COUNT" -eq "${#PLATFORMS[@]}" ] || fail "$ZIP contains $COUNT/${#PLATFORMS[@]} copies of $LIBRARY"
}

function clear() {
    rm -rf "$ROOT/$BUILD"
    rm -rf "$ROOT/$DIST"

    rm -rf $LOGS
    mkdir -p $LOGS
}

function download() {
    mkdir -p $DIST
    mkdir -p $BUILD

    print "Initializing FAISS submodule"
    git submodule update --init --recursive

    # OPENMP_ZIP=/path/to/openmp.xcframework.zip uses a local openmp-mobile build instead
    cd $DIST
    if [ -n "$OPENMP_ZIP" ]; then
        cp "$OPENMP_ZIP" "$OPENMP_XCFRAMEWORK.zip" || fail "can't copy $OPENMP_ZIP"
    else
        curl -fL -O $OPENMP_URL || fail "can't download $OPENMP_URL"
    fi
    unzip -q "$OPENMP_XCFRAMEWORK.zip" || fail "can't unzip $OPENMP_XCFRAMEWORK.zip"

    for TRIPLE in ${TRIPLES[@]}; do
        [ -f "$OPENMP_XCFRAMEWORK/$TRIPLE/libomp.a" ] || fail "$OPENMP_XCFRAMEWORK has no $TRIPLE slice"
    done

    rm -rf "$OPENMP_XCFRAMEWORK.zip"
    cd $ROOT

    print "Downloading ios.toolchain.cmake"
    cd extra
    rm -rf ios.toolchain.cmake
    curl -L -O https://raw.githubusercontent.com/eugenehp/ios-cmake/master/ios.toolchain.cmake
    cd $ROOT
}

function configure() {
    ARCH=$1
    PLATFORM=$2
    TARGET=$3
    TRIPLE=$4
    SLICE=$5
    BUILD_DIR="$ROOT/$BUILD/$NAME/$SLICE"
    OUTPUT="$ROOT/$BUILD/$NAME/install/$SLICE"

    EXTRA_FLAGS=""

    echo "Configuring $NAME for $ARCH in $OUTPUT"

    rm -rf $BUILD_DIR
    mkdir -p $BUILD_DIR

    CMAKE_FRAMEWORK_PATH="$ROOT/$DIST/$OPENMP_XCFRAMEWORK/$TRIPLE"

    cmake $NAME -G Xcode -B $BUILD_DIR -DBUILD_SHARED_LIBS=$BUILD_SHARED_LIBS -DCMAKE_TOOLCHAIN_FILE=$CMAKE_TOOLCHAIN_FILE -DCMAKE_INSTALL_PREFIX=$OUTPUT -DPLATFORM=$PLATFORM -DENABLE_BITCODE=$ENABLE_BITCODE -DENABLE_ARC=$ENABLE_ARC -DENABLE_VISIBILITY=$ENABLE_VISIBILITY -DDEPLOYMENT_TARGET=$TARGET -DARCHS=$ARCH -DFAISS_ENABLE_GPU=$FAISS_ENABLE_GPU -DFAISS_ENABLE_METAL=OFF -DFAISS_ENABLE_PYTHON=$FAISS_ENABLE_PYTHON -DBUILD_SHARED_LIBS=$BUILD_SHARED_LIBS -DFAISS_ENABLE_C_API=$FAISS_ENABLE_C_API -DCMAKE_WARN_DEPRECATED=0 -DBUILD_TESTING=OFF -DOpenMP_CXX_LIB_NAMES="libomp" \
        -DOpenMP_libomp_LIBRARY="$CMAKE_FRAMEWORK_PATH/libomp.a" \
        -DOpenMP_CXX_FLAGS="-Xpreprocessor -fopenmp -I$CMAKE_FRAMEWORK_PATH/Headers" \
        -DOpenMP_C_LIB_NAMES="libomp" \
        -DOpenMP_C_FLAGS="-Xpreprocessor -fopenmp -I$CMAKE_FRAMEWORK_PATH/Headers" \
        -DOpenMP_CXX_SPEC_DATE=201811 \
        -DOpenMP_C_SPEC_DATE=201811 \
        -DCMAKE_CXX_FLAGS="-Wno-shorten-64-to-32 -Wno-deprecated-declarations" \
        $EXTRA_FLAGS
}

function single_build() {
    SLICE=$1
    BUILD_DIR="$ROOT/$BUILD/$NAME/$SLICE"

    cmake --build $BUILD_DIR --config $CMAKE_BUILD_TYPE -j $CPU_CORES
}

function install() {
    SLICE=$1
    BUILD_DIR="$ROOT/$BUILD/$NAME/$SLICE"
    OUTPUT="$ROOT/$BUILD/$NAME/install/$SLICE"

    rm -rf "$OUTPUT"
    mkdir -p $OUTPUT

    cmake --build $BUILD_DIR --config $CMAKE_BUILD_TYPE --target install
}

# FAISS picks its SIMD sources once per configure from CMAKE_SYSTEM_PROCESSOR,
# so ARM and Intel archs of a platform are built separately and merged with lipo.
# Prints one ";"-separated arch list per CPU family.
function arch_groups() {
    local ARM=""
    local X86=""

    for A in ${1//;/ }; do
        case $A in
        x86_64 | i386) X86+="${X86:+;}$A" ;;
        *) ARM+="${ARM:+;}$A" ;;
        esac
    done

    [ -n "$ARM" ] && echo "$ARM"
    [ -n "$X86" ] && echo "$X86"
    return 0
}

# merge_slices <platform> <slice>... - lipo the slices' libraries into install/<platform>
function merge_slices() {
    local PLATFORM=$1
    shift
    local INSTALL="$ROOT/$BUILD/$NAME/install"
    local OUTPUT="$INSTALL/$PLATFORM"

    rm -rf "$OUTPUT"
    mkdir -p "$OUTPUT/lib"
    cp -R "$INSTALL/$1/include" "$OUTPUT/"

    for LIB in libfaiss.a libfaiss_c.a; do
        local INPUTS=()
        for SLICE in "$@"; do
            INPUTS+=("$INSTALL/$SLICE/lib/$LIB")
        done
        lipo -create "${INPUTS[@]}" -output "$OUTPUT/lib/$LIB"
        lipo -info "$OUTPUT/lib/$LIB"
    done
}

#XCODE 15 Error: "https://forums.swift.org/t/xcodebuild-create-xcframework-not-working-in-xcode-15-0/67439"
function framework() {
    echo "Preparing framework for $NAME"

    # xcodebuild must create the output itself, don't pre-create it
    rm -rf "$FRAMEWORK_OUTPUT" "$FRAMEWORK_OUTPUT.zip"
    rm -rf "$FRAMEWORK_C_OUTPUT" "$FRAMEWORK_C_OUTPUT.zip"
    mkdir -p "$ROOT/$DIST"

    command="xcodebuild -create-xcframework"
    command_c="xcodebuild -create-xcframework"

    for PLATFORM in ${PLATFORMS[@]}; do
        OUTPUT="$ROOT/$BUILD/$NAME/install/$PLATFORM"
        for FILE in "$OUTPUT/lib/libfaiss.a" "$OUTPUT/lib/libfaiss_c.a" "$OUTPUT/include/faiss/c_api"; do
            [ -e "$FILE" ] || fail "missing $FILE, see $LOGS/$PLATFORM-*.log"
        done
        command+=" -library $(readlink -f "$OUTPUT/lib/libfaiss.a") -headers $(readlink -f "$OUTPUT/include")"
        command_c+=" -library $(readlink -f "$OUTPUT/lib/libfaiss_c.a") -headers $(readlink -f "$OUTPUT/include/faiss/c_api")"
    done

    command+=" -output $FRAMEWORK_OUTPUT"
    command_c+=" -output $FRAMEWORK_C_OUTPUT"

    $command || fail "xcodebuild -create-xcframework failed for $NAME"
    $command_c || fail "xcodebuild -create-xcframework failed for $NAME_C"

    verify_xcframework "$FRAMEWORK_OUTPUT" "libfaiss.a"
    verify_xcframework "$FRAMEWORK_C_OUTPUT" "libfaiss_c.a"

    ditto -c -k --sequesterRsrc --keepParent "$FRAMEWORK_OUTPUT" "$FRAMEWORK_OUTPUT.zip" || fail "zipping $NAME failed"
    ditto -c -k --sequesterRsrc --keepParent "$FRAMEWORK_C_OUTPUT" "$FRAMEWORK_C_OUTPUT.zip" || fail "zipping $NAME_C failed"

    verify_zip "$FRAMEWORK_OUTPUT.zip" "$NAME.xcframework" "libfaiss.a"
    verify_zip "$FRAMEWORK_C_OUTPUT.zip" "$NAME_C.xcframework" "libfaiss_c.a"

    CHECKSUM=$(swift package compute-checksum "$FRAMEWORK_OUTPUT.zip") || fail "checksum failed for $NAME"
    echo $CHECKSUM >$CHECKSUM_FILE
    echo "$NAME - $CHECKSUM"

    CHECKSUM_C=$(swift package compute-checksum "$FRAMEWORK_C_OUTPUT.zip") || fail "checksum failed for $NAME_C"
    echo $CHECKSUM_C >$CHECKSUM_C_FILE
    echo "$NAME_C - $CHECKSUM_C"

    update $CHECKSUM $CHECKSUM_C
}

function update() {
    print "Updating the versions in SPM, Cocoapods"
    CHECKSUM=$1
    CHECKSUM_C=$2

    # SPM via Package.swift
    replace 4 "let version = \"$VERSION\"" "./Package.swift"
    replace 6 "let checksum = \"$CHECKSUM\"" "./Package.swift"
    replace 7 "let checksum_c = \"$CHECKSUM_C\"" "./Package.swift"

    # Cocoapods via FAISS.podspec and FAISS_C.podspec
    replace 2 "  version              = \"$VERSION\"" "./FAISS.podspec"
    replace 2 "  version              = \"$VERSION\"" "./FAISS_C.podspec"

    # Carthage via carthage/faiss-static-xcframework.json
    $NODE extra/update-carthage.js $VERSION
}

function single_platform() {
    ARCH=$1
    PLATFORM=$2
    TARGET=$3
    TRIPLE=$4

    LOG="$LOGS/$PLATFORM-$TARGET.log"

    print "Preparing single platform: $NAME on $PLATFORM:$TARGET($ARCH) as $TRIPLE"

    (
        set -e

        ARCH_GROUPS=($(arch_groups "$ARCH"))
        SLICES=()

        for GROUP in "${ARCH_GROUPS[@]}"; do
            SLICE=$PLATFORM
            if [ ${#ARCH_GROUPS[@]} -gt 1 ]; then
                SLICE="$PLATFORM-${GROUP//;/_}"
            fi
            SLICES+=("$SLICE")

            print "Configuring $NAME on $PLATFORM:$TARGET($GROUP) as $TRIPLE"
            configure $GROUP $PLATFORM $TARGET $TRIPLE $SLICE

            print "Building $NAME on $PLATFORM:$TARGET($GROUP) as $TRIPLE"
            single_build $SLICE

            print "Installing $NAME on $PLATFORM:$TARGET($GROUP) as $TRIPLE"
            install $SLICE
        done

        if [ ${#SLICES[@]} -gt 1 ]; then
            print "Merging ${SLICES[*]} into $PLATFORM"
            merge_slices $PLATFORM "${SLICES[@]}"
        fi
    ) >"$LOG" 2>&1
    STATUS=$?

    if [ $STATUS -ne 0 ]; then
        tail -n 100 "$LOG" >&2
        fail "$NAME failed on $PLATFORM:$TARGET($ARCH), full log in $LOG"
    fi
}

function build() {
    clear
    download

    PIDS=()
    for index in ${!PLATFORMS[@]}; do
        ARCH=${ARCHS[$index]}
        PLATFORM=${PLATFORMS[$index]}
        TARGET=${TARGETS[$index]}
        TRIPLE=${TRIPLES[$index]}

        if [ $PARALLEL == "ON" ]; then
            single_platform $ARCH $PLATFORM $TARGET $TRIPLE & # ampersand enables platfrom runs in parallel
            PIDS+=($!)
        else
            single_platform $ARCH $PLATFORM $TARGET $TRIPLE
        fi
    done

    for PID in ${PIDS[@]}; do
        wait $PID || fail "a parallel platform build failed, see $LOGS"
    done

    framework
}

function release() {
    print "Releasing $VERSION"

    TAG="v$VERSION"
    NOTES="$ROOT/notes.txt"
    CHECKSUM=$(cat $CHECKSUM_FILE)
    CHECKSUM_C=$(cat $CHECKSUM_C_FILE)

    verify_zip "$FRAMEWORK_OUTPUT.zip" "$NAME.xcframework" "libfaiss.a"
    verify_zip "$FRAMEWORK_C_OUTPUT.zip" "$NAME_C.xcframework" "libfaiss_c.a"
    [ "$(swift package compute-checksum "$FRAMEWORK_OUTPUT.zip")" == "$CHECKSUM" ] || fail "$FRAMEWORK_OUTPUT.zip doesn't match $CHECKSUM_FILE"
    [ "$(swift package compute-checksum "$FRAMEWORK_C_OUTPUT.zip")" == "$CHECKSUM_C" ] || fail "$FRAMEWORK_C_OUTPUT.zip doesn't match $CHECKSUM_C_FILE"

    # the tag must point at a pushed commit whose Package.swift has these checksums
    grep -qx "let checksum = \"$CHECKSUM\"" Package.swift || fail "Package.swift doesn't contain $CHECKSUM"
    grep -qx "let checksum_c = \"$CHECKSUM_C\"" Package.swift || fail "Package.swift doesn't contain $CHECKSUM_C"
    git diff --quiet HEAD -- Package.swift FAISS.podspec FAISS_C.podspec carthage/ || fail "commit the updated manifests first"
    git fetch -q origin && git merge-base --is-ancestor HEAD "@{u}" || fail "push HEAD before releasing"
    TARGET_COMMIT=$(git rev-parse HEAD)

    cd $FRAMEWORK_OUTPUT
    cd ../

    echo "# Release $VERSION" >$NOTES
    echo "" >>$NOTES

    echo "## $NAME" >>$NOTES
    echo "\`\`\`shell" >>$NOTES
    # tree "$NAME.xcframework" >> $NOTES
    tree "$NAME.xcframework" -P '*.a' >>$NOTES
    echo "\`\`\`" >>$NOTES
    echo "" >>$NOTES
    echo "Checksum for $NAME - \`$CHECKSUM\`" >>$NOTES
    echo "" >>$NOTES

    echo "## $NAME_C" >>$NOTES
    echo "\`\`\`shell" >>$NOTES
    tree "$NAME_C.xcframework" >>$NOTES
    echo "\`\`\`" >>$NOTES
    echo "" >>$NOTES
    echo "Checksum for $NAME_C - \`$CHECKSUM_C\`" >>$NOTES
    echo "" >>$NOTES

    cd $ROOT

    if [ $(git tag -l "v$VERSION") ]; then
        git tag -d "v$VERSION"
    fi

    gh release create -d \
        -t "$VERSION" \
        -F $NOTES \
        --target $TARGET_COMMIT \
        $TAG \
        "$FRAMEWORK_OUTPUT.zip" \
        "$FRAMEWORK_C_OUTPUT.zip" \
        $CHECKSUM_FILE \
        $CHECKSUM_C_FILE

    rm $NOTES

    gh release view $TAG -w
}

# parse arguments
for arg in "$@"; do
    case $arg in
        --version=*)
            VERSION="${arg#*=}"
            shift
            ;;
    esac
done

# start CLI
option="${1}"

case ${option} in
"release")
    echo "Preparing the release" && release
    ;;
"clear")
    echo "Clearing the dist" && clear
    ;;
"build")
    echo "Building" && build
    ;;
*)
    echo "Commands are: 'build', 'release', 'clear'. "
    ;;
esac
