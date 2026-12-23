#!/usr/bin/env bash
# FreeDOS PC DOS 1.1 Homage Edition.
# Based on TPC DOS TCPDiag and TPC mwbrowser.

set -euo pipefail
export LC_ALL=C

VERSION="0.1"
PROJECT_NAME="FreeDOS PC DOS 1.1 Homage Edition"
PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"
BUILD_DIR="$PROJECT_DIR/BUILD"
CACHE_DIR="$BUILD_DIR/cache"
IMAGE_DIR="$BUILD_DIR/images"
SOURCES_FILE="$PROJECT_DIR/sources.conf"
FILES_FILE="$PROJECT_DIR/files.conf"
DEPENDENCIES_FILE="$PROJECT_DIR/dependencies.conf"
DISTFILES_DIR="$PROJECT_DIR/DISTFILES"
RESERVE=4096
REFRESH=ask
UPX_MODE=yes
SIZES=(160 180 320 360)

PINS=()
FILE_ROWS=()
PAYLOAD_FILES=()
DISK_FILES=()
BOOT_FILES=
COMMON_FILES=

source "$PROJECT_DIR/lib/build/common.sh"

# -----------------------
# Functions
# -----------------------

# Function: usage
# Display the supported command line options.
usage () {
  cat <<'USAGE'
Usage: ./build.sh [--refresh | --no-refresh] [--disable-upx | --enable-upx]
       ./build.sh --version
       ./build.sh --help

  --refresh      Download all source archives again without asking.
  --no-refresh   Reuse verified cached archives; download missing or invalid ones.
  --disable-upx  Leave the original executables as supplied.
  --enable-upx   Compress marked executables for all floppy formats (default).
  --version      Display the builder version.
  --help         Display this help.

* Without a refresh option, asks to refresh already cached ZIP archives.
* Builds the 160K, 180K, 320K and 360K disk sets.
USAGE
}

# Function: parse_args
# Parse command line options and reject incompatible flags.
# Parameters:
# - $@: Command line arguments
parse_args () {
  while [ "$#" -gt 0 ]; do
    case "$1" in
      --refresh)
        [ "$REFRESH" != no ] || die 'conflicting refresh options'
        REFRESH=yes
        ;;
      --no-refresh)
        [ "$REFRESH" != yes ] || die 'conflicting refresh options'
        REFRESH=no
        ;;
      --disable-upx)
        UPX_MODE=no
        ;;
      --enable-upx)
        UPX_MODE=yes
        ;;
      --version)
        echo "FreeDOS PC DOS 1.1 Homage Edition $VERSION"
        exit 0
        ;;
      -h|--help)
        usage
        exit 0
        ;;
      *)
        die "unknown option: $1"
        ;;
    esac
    shift
  done
}

# Function: check_tools
# Check the host utilities required for a complete image build.
check_tools () {
  local tool

  for tool in curl unzip dd mktemp awk wc tr cp mformat mcopy mdir shasum tee; do
    command -v "$tool" >/dev/null || die "required tool missing: $tool"
  done
  if [ "$UPX_MODE" = yes ]; then
    UPX="$(command -v upx || command -v upx-ucl)" || die "required tool missing: upx"
  fi
}

# Function: load_files
# Read the distribution file table and validate its upstream component IDs.
load_files () {
  local line file component member targets upx extra

  [ -f "$FILES_FILE" ] || die "missing file table: $FILES_FILE"

  while IFS= read -r line || [ -n "$line" ]; do
    line="${line%$'\r'}"
    case "$line" in
      ''|\#*) continue ;;
    esac

    IFS='|' read -r file component member targets upx extra <<< "$line"
    [[ -n "$file" && -n "$component" && -n "$targets" && -z "$extra" ]] || die "invalid file row: $line"
    [[ "$file" =~ ^[A-Z0-9_]{1,8}\.[A-Z0-9_]{1,3}$ ]] || die "invalid DOS filename: $file"
    case "$upx" in
      yes|no) ;;
      *) die "invalid UPX flag: $file" ;;
    esac

    case "$targets" in
      boot|util|common) ;;
      *) die "invalid build target: $targets ($file)" ;;
    esac

    if [ "$component" != dist ]; then
      archive_name "$component" >/dev/null || die "missing source component: $component"
    fi
    FILE_ROWS+=("$line")
  done < "$FILES_FILE"

  [ "${#FILE_ROWS[@]}" -gt 0 ] || die "empty file table: $FILES_FILE"
}

# Function: prepare_payload
# Assemble the selected edition from the central distribution file table.
# Populate the file list used for image creation.
# Parameters:
# - $1: Payload directory
# - $2: Floppy format in KiB
prepare_payload () {
  local payload="$1" format="$2"
  local row file component member targets upx dest out

  PAYLOAD_FILES=()
  BOOT_FILES=
  COMMON_FILES=
  mkdir -p "$payload"

  for row in "${FILE_ROWS[@]}"; do
    IFS='|' read -r file component member targets upx <<< "$row"

    dest="$file"
    out="$payload/$dest"
    [ ! -e "$out" ] || die "duplicate destination: $dest ($format)"
    mkdir -p "${out%/*}"

    if [ "$component" = dist ]; then
      copy_distfile "$file" "$out" "$format"
    else
      extract "$component" "${member:-${file##*/}}" "$out"
    fi

    if [ "$upx" = yes ] && [ "$UPX_MODE" = yes ]; then
      compress_payload "$payload" "$dest"
    fi

    case "$targets" in
      boot)   BOOT_FILES+=" $dest" ;;
      common) COMMON_FILES+=" $dest"; continue ;;
    esac
    PAYLOAD_FILES+=("$dest")
  done

  [ "${PAYLOAD_FILES[0]:-}" = KERNEL.SYS ] || die "KERNEL.SYS must be first"
  [[ " $BOOT_FILES " == *" COMMAND.COM "* ]] || die "COMMAND.COM must be a boot file"
}

# Function: make_image
# Format the next floppy. Only disk 1 gets the FreeDOS boot sector.
make_image () {
  local size="$1" number="$2" label="FDPCD11HE_$2"
  local img
  printf -v img '%s/%sK/DISK%02d.%s.IMG' "$OUTPUT_DIR" "$size" "$number" "$size"
  local opts=(-i "$img" -C -f "$size" -v "$label")

  mkdir -p "$OUTPUT_DIR/${size}K"
  if [ "$number" = 1 ]; then
    opts+=(-B "$STAGE_DIR/boot.bin")
  fi
  mformat "${opts[@]}" :: || die "cannot format $img"
  [ "$(bytes "$img")" = "$((size * 1024))" ] || die "wrong image size: ${img##*/}"
  DISK_FILES=()
  IMAGE="$img"
}

# Function: finish_image
# Write the manifest and report after all files have been added.
finish_image () {
  local payload="$1" size="$2" boot="$3"
  local img="$IMAGE" actual
  shift 3

  actual="$(free_bytes "$img")" || die "cannot determine free space: ${img##*/}"
  write_manifest "$payload" "$img" "$size" "$boot" "$actual" "$@" || die "cannot write manifest: $img"
  {
    echo
    echo "$size KiB payload (bytes):"
    report_payload "$payload" "$@"
    echo "format: ${img##*/} ($size KiB)"
    mdir -i "$img" :: || die "cannot list image: $img"
  } | tee -a "$img.manifest.txt" || die "cannot write image report: $img"
}

# Function: try_file
# Like TCPDiag's try_driver, try the file and its dependencies on a copy.
# Only commit the copy when the whole group fits.
try_file () {
  local payload="$1" img="$2" file="$3" dependencies="$4"
  local trial="$STAGE_DIR/trial.img" output actual dependency
  local group=("$file") paths=("$payload/$file")

  while IFS= read -r dependency; do
    [ -n "$dependency" ] || continue
    [[ " $COMMON_FILES " == *" $dependency "* ]] || die "missing common file: $dependency ($file)"
    [[ " ${DISK_FILES[*]-} " != *" $dependency "* ]] || continue
    group+=("$dependency")
    paths+=("$payload/$dependency")
  done <<< "$dependencies"

  cp "$img" "$trial" || die "cannot copy $img"
  if ! output="$(mcopy -i "$trial" "${paths[@]}" :: 2>&1)"; then
    case "$output" in
      *"Disk full"*) return 1 ;;
      *) die "cannot copy $file: $output" ;;
    esac
  fi

  actual="$(free_bytes "$trial")" || die "cannot determine free space: $trial"
  [ "$actual" -ge "$RESERVE" ] || return 1
  mv -f "$trial" "$img" || die "cannot update $img"
  DISK_FILES+=("${group[@]}")
}

# Function: build_images
# Add files in files.conf order. Retry a group on a new disk if necessary.
build_images () {
  local payload size number boot file dependencies

  [ -f "$DEPENDENCIES_FILE" ] || die "missing dependency table: $DEPENDENCIES_FILE"

  for size in "${SIZES[@]}"; do
    payload="$STAGE_DIR/payload-$size"
    prepare_payload "$payload" "$size"
    number=1
    boot=yes
    make_image "$size" "$number"

    for file in "${PAYLOAD_FILES[@]}"; do
      dependencies="$(awk -F: -v file="$file" '$1 == file {sub(/\r$/, "", $2); gsub(/,/, "\n", $2); print $2}' "$DEPENDENCIES_FILE" | sort -u)"

      if [[ " $BOOT_FILES " == *" $file "* ]]; then
        [ "$number" = 1 ] || die "boot file $file must be on disk 1"
        try_file "$payload" "$IMAGE" "$file" "$dependencies" ||
          die "boot file $file does not fit disk 1 ($size KiB)"
      elif ! try_file "$payload" "$IMAGE" "$file" "$dependencies"; then
        finish_image "$payload" "$size" "$boot" "${DISK_FILES[@]}"
        number=$((number + 1))
        boot=no
        make_image "$size" "$number"
        try_file "$payload" "$IMAGE" "$file" "$dependencies" ||
          die "$file and its dependencies do not fit an empty $size KiB disk"
      fi
    done
    finish_image "$payload" "$size" "$boot" "${DISK_FILES[@]}"
  done
}

# -----------------------
# Init
# -----------------------

parse_args "$@"
check_tools

mkdir -p "$CACHE_DIR"
STAGE_DIR="$(mktemp -d "$BUILD_DIR/stage.XXXXXX")"
trap exit_function EXIT

OUTPUT_DIR="$STAGE_DIR/out"
ARCHIVE_MANIFEST_FILE="$STAGE_DIR/archives.manifest.txt"

mkdir -p "$OUTPUT_DIR"

# -----------------------
# Main
# -----------------------

load_sources
load_files
fetch_sources
prepare_archive_manifest
prepare_boot_sector

build_images
publish_images

echo "Images and manifests: $IMAGE_DIR"
