#!/usr/bin/env bash
# FreeDOS PC DOS 1.1 Homage Edition.
# Based on TPC DOS TCPDiag and TPC mwbrowser.

set -euo pipefail
export LC_ALL=C TZ=UTC
export SOURCE_DATE_EPOCH="${SOURCE_DATE_EPOCH:-1725018480}"

VERSION="0.1"
PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"
BUILD_DIR="$PROJECT_DIR/BUILD"
CACHE_DIR="$BUILD_DIR/cache"
IMAGE_DIR="$BUILD_DIR/images"
SOURCES_FILE="$PROJECT_DIR/sources.conf"
FILES_FILE="$PROJECT_DIR/files.conf"
DEPENDENCIES_FILE="$PROJECT_DIR/dependencies.conf"
DISTFILES_DIR="$PROJECT_DIR/DISTFILES"
RESERVE=0
REFRESH=ask
UPX_MODE=yes
SIZES=(160 180 320 360)

PINS=()
FILE_ROWS=()
PAYLOAD_FILES=()
DISK_FILES=()
BOOT_FILES=
COMMON_FILES=

# -----------------------
# Functions
# -----------------------

# Function: die
# Print a fatal error and stop the build.
# Parameters:
# - $*: Error message
die () {
  echo "ERROR: $*" >&2
  exit 1
}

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

  for tool in curl unzip dd mktemp awk wc tr cp mformat mcopy mdir shasum tee cmp; do
    command -v "$tool" >/dev/null || die "required tool missing: $tool"
  done
  if [ "$UPX_MODE" = yes ]; then
    UPX="$(command -v upx || command -v upx-ucl)" || die "required tool missing: upx"
  fi
}

# Function: load_sources
# Read and validate the external, pipe separated package source table.
load_sources () {
  local line id name url digest ver lic extra previous previous_id previous_name

  [ -f "$SOURCES_FILE" ] || die "missing source table: $SOURCES_FILE"

  while IFS= read -r line || [ -n "$line" ]; do
    line="${line%$'\r'}"
    case "$line" in
      ''|\#*) continue ;;
    esac

    IFS='|' read -r id name url digest ver lic extra <<< "$line"
    [[ "$id" =~ ^[a-z0-9][a-z0-9_-]*$ ]] || die "invalid component ID: $id"
    [[ "$name" =~ ^[A-Za-z0-9][A-Za-z0-9._-]*\.zip$ ]] || die "invalid archive name: $name"
    [[ "$url" == https://* ]] || die "HTTPS URL required for $id"
    [[ "$digest" =~ ^[0-9a-f]{64}$ || "$digest" =~ ^sha1:[0-9a-f]{40}$ ]] || die "invalid checksum for $id"
    [[ -n "$ver" && -n "$lic" && -z "$extra" ]] || die "invalid source row: $id"

    # Bash 3.2 on macOS does not support associative arrays.
    for previous in ${PINS[@]+"${PINS[@]}"}; do
      IFS='|' read -r previous_id previous_name _ <<< "$previous"
      [ "$id" != "$previous_id" ] || die "duplicate component: $id"
      [ "$name" != "$previous_name" ] || die "duplicate archive: $name"
    done
    PINS+=("$line")
  done < "$SOURCES_FILE"

  archive_name bootsector >/dev/null || die "missing source component: bootsector"
}

# Function: archive_name
# Resolve a stable component ID to its configured cache filename.
# Parameters:
# - $1: Component ID
archive_name () {
  local row id name

  for row in ${PINS[@]+"${PINS[@]}"}; do
    IFS='|' read -r id name _ <<< "$row"
    if [ "$id" = "$1" ]; then
      printf '%s\n' "$name"
      return 0
    fi
  done

  return 1
}

# Function: choose_refresh
# Ask once whether to refresh an existing archive cache, unless overridden.
choose_refresh () {
  local file answer cached=no

  [ "$REFRESH" = ask ] || return 0

  for file in "$CACHE_DIR"/*.zip; do
    if [ -f "$file" ]; then
      cached=yes
      break
    fi
  done

  if [ "$cached" = no ]; then
    REFRESH=no
    return 0
  fi

  while true; do
    printf 'Refresh cached source archives? [y/N] '
    if ! IFS= read -r answer; then
      die 'no answer received; use --refresh or --no-refresh for unattended builds'
    fi
    case "$answer" in
      y|Y|yes|YES|Yes) REFRESH=yes; return 0 ;;
      ''|n|N|no|NO|No) REFRESH=no; return 0 ;;
      *) echo 'Please answer yes or no.' ;;
    esac
  done
}

# Function: checksum
# Calculate a SHA1 or SHA256 digest on Linux or macOS.
# Parameters:
# - $1: SHA algorithm (1 or 256)
# - $2: File path
checksum () {
  local algorithm="$1" filename="$2"
  
  shasum -a "$algorithm" "$filename" | awk '{print $1}'
}

# Function: check_digest
# Verify an archive against its configured checksum.
# Parameters:
# - $1: File path
# - $2: Expected digest (SHA256 or sha1:...)
check_digest () {
  local algorithm=256 expected="$2"

  if [[ "$expected" == sha1:* ]]; then
    algorithm=1
    expected="${expected#sha1:}"
  fi
  shasum -a "$algorithm" -c -s <<< "$expected  $1"
}

# Function: fetch
# Reuse a valid archive or download, verify and cache a replacement.
# Parameters:
# - $1: Cache filename
# - $2: Source URL
# - $3: Expected checksum
fetch () (
  local name="$1" url="$2" digest="$3"
  local dst="$CACHE_DIR/$name" tmp

  if [ "$REFRESH" = no ] && [ -f "$dst" ]; then
    if check_digest "$dst" "$digest"; then
      echo "cache : $name (checksum OK)"
      return 0
    fi
    echo "cache : $name invalid or outdated; downloading again"
  fi

  # Download outside the synced project directory.
  tmp="$(mktemp "${TMPDIR:-/tmp}/download.XXXXXXXX")"
  trap 'rm -f "$tmp"' EXIT

  echo "fetch : $url"
  curl -fsSL --retry 2 -o "$tmp" "$url" || die "download failed: $url"

  cp "$tmp" "$STAGE_DIR/$name"
  check_digest "$STAGE_DIR/$name" "$digest" || die "checksum mismatch: $name"
  mv -f "$STAGE_DIR/$name" "$dst"

  echo "fetch : $name (checksum OK)"
)

# Function: fetch_sources
# Fetch all configured upstream packages.
fetch_sources () {
  local row id name url digest ver lic

  choose_refresh

  for row in "${PINS[@]}"; do
    IFS='|' read -r id name url digest ver lic <<< "$row"
    fetch "$name" "$url" "$digest"
  done
}

# Function: extract
# Extract a ZIP member by exact archive path or case insensitive basename,
# preferring a unique BIN entry when multiple basenames match.
# Parameters:
# - $1: Component ID
# - $2: Filename or exact archive path
# - $3: Destination path
extract () {
  local component="$1" name="$2" out="$3"
  local archive zip list

  archive="$(archive_name "$component")" || die "unknown component: $component"
  zip="$CACHE_DIR/$archive"

  list="$name"
  if [[ "$name" != */* ]]; then
    list="$(unzip -Z1 "$zip" | awk -F/ -v n="$name" 'toupper($NF)==toupper(n) {print}')"
    if [[ "$list" == *$'\n'* ]]; then
      list="$(printf '%s\n' "$list" | awk 'toupper($0) ~ /(^|\/)BIN\//')"
      [ -n "$list" ] || die "ambiguous $name in $archive"
    fi
    [ -n "$list" ] || die "$name missing in $archive"
    [[ "$list" != *$'\n'* ]] || die "ambiguous $name in $archive"
  fi

  unzip -p "$zip" "$list" > "$out" || die "cannot extract $list"
  [ -s "$out" ] || die "empty file: $list"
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

# Function: copy_distfile
# Copy a local distribution file, preferring the build specific variant.
# Parameters:
# - $1: Relative source path in DISTFILES
# - $2: Destination path
# - $3: Floppy format in KiB
copy_distfile () {
  local file="$1" out="$2" format="$3"
  local source="$DISTFILES_DIR/$file"
  local variant="$DISTFILES_DIR/${file%.*}.${format}.${file##*.}"

  if [ -f "$variant" ]; then
    source="$variant"
  fi
  cp "$source" "$out"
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

    if [ "$file" = CONFIG.SYS ]; then
      awk '{sub(/\r$/, ""); printf "%s\r\n", $0}' "$out" > "$out.tmp"
      mv "$out.tmp" "$out"
    fi
    if [ "$upx" = yes ] && [ "$UPX_MODE" = yes ]; then
      compress_payload "$payload" "$dest"
    fi
    touch -t 202408301148.00 "$out"

    case "$targets" in
      boot)   BOOT_FILES+=" $dest" ;;
      common) COMMON_FILES+=" $dest"; continue ;;
    esac
    PAYLOAD_FILES+=("$dest")
  done

  [ "${PAYLOAD_FILES[0]:-}" = KERNEL.SYS ] || die "KERNEL.SYS must be first"
  [[ " $BOOT_FILES " == *" COMMAND.COM "* ]] || die "COMMAND.COM must be a boot file"
}

# Function: compress_payload
# Compress the selected executables using 8086 compatible UPX compression.
# Parameters:
# - $1: Payload directory
# - $2 onwards: Payload filenames
compress_payload () {
  local payload="$1" file
  shift

  for file in "$@"; do
    if command -v deark >/dev/null && deark -l "$payload/$file" 2>&1 |
      grep -F 'compressed with PKLITE' >/dev/null; then

      echo "Decompress PKLITE: $file"

      deark -m pklite -od "$STAGE_DIR" "$payload/$file"
      mv -f "$STAGE_DIR/output.000.exe" "$payload/$file"
    fi

    "$UPX" --8086 --best "$payload/$file"
    "$UPX" -t "$payload/$file"
  done
}

# Function: bytes
# Determine the exact length of a file.
# Parameters:
# - $1: File path
bytes () {
  wc -c < "$1" | tr -d ' '
}

# Function: free_bytes
# Obtain the actual free space of a formatted floppy image using mtools.
# Parameters:
# - $1: Image path
free_bytes () {
  local actual

  actual="$(mdir -i "$1" :: | awk '/bytes free/ {gsub(/[^0-9]/,"",$0); print $0}')" || return 1
  case "$actual" in
    ''|*[!0-9]*) return 1 ;;
  esac
  printf '%s\n' "$actual"
}

# Function: prepare_boot_sector
# Extract the FreeDOS FAT12 boot sector from the pinned donor floppy image.
prepare_boot_sector () {
  extract bootsector 720k/x86BOOT.img "$STAGE_DIR/x86BOOT.img"
  dd if="$STAGE_DIR/x86BOOT.img" bs=512 count=1 of="$STAGE_DIR/boot.bin" 2>/dev/null
  [ "$(bytes "$STAGE_DIR/boot.bin")" = 512 ] || die 'invalid boot sector'
}

# Function: prepare_archive_manifest
# Calculate upstream archive information once for all image manifests.
prepare_archive_manifest () {
  local row id name url digest ver lic verification

  # I keep my local repos on OneDrive, which is sync'ed across multiple machines.
  # However, that causes sometimes issue du to delays when synchronization occurs.
  # Adding this little sleep here helps to avoid race conditions with OneDrive synchronization.
  # It's totally not needed when you don't use OneDrive for your local repositories.
  sleep 1

  {
    echo 'Upstream archives:'
    for row in "${PINS[@]}"; do
      IFS='|' read -r id name url digest ver lic <<< "$row"
      case "$digest" in
        sha1:*) verification="sha1 ${digest#sha1:}" ;;
        *) verification="sha256 $digest" ;;
      esac
      printf '%s\n  url: %s\n  sha256: %s\n  verification: %s\n  license: %s\n' \
        "$ver" "$url" "$(checksum 256 "$CACHE_DIR/$name")" "$verification" "$lic"
    done
  } > "$ARCHIVE_MANIFEST_FILE"
}

# Function: write_manifest
# Record the image identity, archive provenance and payload hashes.
# Parameters:
# - $1: Payload directory
# - $2: Image path
# - $3: Size in KiB
# - $4: Bootable (yes/no)
# - $5: Actual free bytes
# - $6 onwards: Payload filenames
write_manifest () {
  local payload="$1" artifact="$2" size="$3" boot="$4" actual="$5"
  local file
  shift 5

  {
    echo 'project: FreeDOS PC DOS 1.1 Homage Edition'
    echo "builder_version: $VERSION"
    echo "image: ${artifact##*/}"
    echo "geometry_kib: $size"
    echo "bootable_by_design: $boot"
    echo "free_bytes: $actual"
    echo "built_utc: $(date -u +%Y-%m-%dT%H:%M:%SZ)"
    echo "image_sha256: $(checksum 256 "$artifact")"
    echo
    cat "$ARCHIVE_MANIFEST_FILE"
    echo
    echo 'Files (bytes, SHA256):'
    for file in "$@"; do
      printf '%s %s %s\n' "$file" "$(bytes "$payload/$file")" "$(checksum 256 "$payload/$file")"
    done
  } > "$artifact.manifest.txt"
}

# Function: make_image
# Format the next floppy. Only disk 1 gets the FreeDOS boot sector.
make_image () {
  local size="$1" number="$2" label="FDPCD11HE_$2"
  local img
  printf -v img '%s/%sK/DISK%02d.%s.IMG' "$OUTPUT_DIR" "$size" "$number" "$size"
  local opts=(-i "$img" -C -f "$size" -v "$label" -N "${size}0$number")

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
  local img="$IMAGE" actual file
  shift 3

  for file in "$@"; do
    mcopy -i "$img" "::$file" - | cmp "$payload/$file" - || die "verification failed: $file"
  done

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

# Function: report_payload
# Display the size of each file in a payload.
# Parameters:
# - $1: Payload directory
# - $2 onwards: Payload filenames
report_payload () {
  local payload="$1" file
  shift

  for file in "$@"; do
    printf '%-14s %9d\n' "$file" "$(bytes "$payload/$file")"
  done | sort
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
  if ! output="$(mcopy -m -i "$trial" "${paths[@]}" :: 2>&1)"; then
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

  cp "$SOURCES_FILE" "$FILES_FILE" "$DEPENDENCIES_FILE" "$OUTPUT_DIR/"
  (cd "$OUTPUT_DIR" && shasum -a 256 ./*/*.IMG > SHA256SUMS)
}

# Function: publish_outputs
# Publish complete staged floppy image sets, replacing obsolete images.
publish_outputs () {
  local old="$STAGE_DIR/previous-images"
  if [ -e "$IMAGE_DIR" ]; then
    mv "$IMAGE_DIR" "$old" || die 'cannot stage previous image output'
  fi
  if ! mv "$OUTPUT_DIR" "$IMAGE_DIR"; then
    if [ -e "$old" ]; then
      mv "$old" "$IMAGE_DIR" || {
        # Preserve the previous output even if recovery fails.
        trap - EXIT
        die "cannot restore previous images; saved at $old"
      }
    fi
    die 'cannot publish image output'
  fi
}

# Function: exit_function
# Remove the temporary build directory on exit.
exit_function () {
  rm -rf "$STAGE_DIR"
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
publish_outputs

echo "Images and manifests: $IMAGE_DIR"
