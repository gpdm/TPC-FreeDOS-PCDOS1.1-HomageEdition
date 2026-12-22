#!/usr/bin/env bash
# Build the FreeDOS PC DOS 1.1 Homage Edition on Linux or macOS.
set -euo pipefail
cd "$(dirname "$0")"
export LC_ALL=C TZ=UTC
export SOURCE_DATE_EPOCH="${SOURCE_DATE_EPOCH:-1725018480}"

die() { echo "ERROR: $*" >&2; exit 1; }
usage() {
    cat <<'USAGE'
Usage: ./build.sh [--refresh | --no-refresh | --offline] [--enable-upx | --disable-upx]

  --refresh      Download and verify every archive again.
  --no-refresh   Reuse verified archives and fetch missing or invalid ones (default).
  --offline      Use only verified archives in BUILD/cache.
  --enable-upx   Pack COMMAND.COM, DEBUG.COM and DISKCOPY.EXE (default).
  --disable-upx  Use the original executables and adjust the disk layouts.
USAGE
}

mode=
pack=
for arg in "$@"; do
    case "$arg" in
        --refresh|--no-refresh|--offline)
            [[ -z $mode ]] || die "Choose one download mode."
            mode=$arg ;;
        --enable-upx|--disable-upx)
            [[ -z $pack ]] || die "Choose one compression mode."
            pack=$arg ;;
        --help|-h) usage; exit 0 ;;
        *) usage; die "Unknown argument $arg" ;;
    esac
done

if [[ $pack == --disable-upx ]]; then pack=no; else pack=yes; fi
if [[ $mode != --offline ]]; then command -v curl >/dev/null || die "Missing curl"; fi
for tool in unzip shasum mformat mcopy mdir nasm; do
    command -v "$tool" >/dev/null || die "Missing $tool"
done
if [[ $pack == yes ]]; then
    upx=$(command -v upx || command -v upx-ucl) || die "Missing UPX"
fi

mkdir -p BUILD/cache
stage=$(mktemp -d BUILD/tmp.XXXXXXXX)
trap 'rm -rf "$stage"' EXIT
mkdir "$stage/files" "$stage/images" "$stage/upstream"

# Keep a known good cache entry until its replacement passes verification.
verify() {
    [[ -f $1 ]] && echo "$2  $1" | shasum -a 256 -c - >/dev/null 2>&1
}

# Use a fresh local file for each download, even if the project is on OneDrive.
fetch() (
    local archive=$1 url=$2 sha=$3 tmp status
    tmp=$(mktemp "${TMPDIR:-/tmp}/homage.XXXXXXXX")
    trap 'rm -f "$tmp"' EXIT
    echo "Fetching $archive"
    curl -fsSL --retry 3 --connect-timeout 15 --max-time 120 "$url" -o "$tmp" || {
        status=$?
        if [[ $status == 23 ]]; then
            echo "Cannot write $archive to $tmp. Check free space and write access." >&2
        fi
        exit "$status"
    }

    # Verify the copy on the project volume before replacing the cached ZIP.
    cp "$tmp" "$stage/$archive"
    verify "$stage/$archive" "$sha" || die "Bad checksum for $archive"
    mv "$stage/$archive" "BUILD/cache/$archive"
)

while IFS='|' read -r id archive url sha || [[ -n $id ]]; do
    [[ -n $id && $id != \#* ]] || continue
    [[ $id =~ ^[a-zA-Z0-9_]+$ && $archive =~ ^[a-zA-Z0-9_.-]+\.zip$ ]] || die "Invalid source $id"
    [[ $url == https://* && $sha =~ ^[a-f0-9]{64}$ ]] || die "Invalid URL or SHA256 for $id"
    [[ ! -e $stage/upstream/$archive ]] || die "Duplicate archive $archive"
    file="BUILD/cache/$archive"
    if [[ $mode == --refresh ]] || ! verify "$file" "$sha"; then
        [[ $mode != --offline ]] || die "Missing or invalid $file"
        fetch "$archive" "$url" "$sha"
    fi
    cp "$file" "$stage/upstream/$archive"
done < sources.conf

extract() {
    local archive
    archive=$(awk -F'|' -v id="$1" '$1==id {print $2}' sources.conf)
    [[ -n $archive && $archive != *$'\n'* ]] || die "Missing or duplicate component $1"
    unzip -p "$stage/upstream/$archive" "$2" > "$3"
    [[ -s $3 ]] || die "Missing $2 in $archive"
}

# Assemble the boot sector from the same kernel release. mformat fills the BPB.
extract bootsrc SOURCE/ke2043/boot/boot.asm "$stage/boot.asm"
nasm -f bin -dISFAT12 "$stage/boot.asm" -o "$stage/boot.bin"
[[ $(wc -c < "$stage/boot.bin") -eq 512 ]] || die "Invalid boot sector size"
printf 'FRDOS5.1' | dd of="$stage/boot.bin" bs=1 seek=3 conv=notrunc 2>/dev/null

while IFS='|' read -r name id member compress d160 d180 raw160 raw180 raw320 || [[ -n $name ]]; do
    [[ -n $name && $name != \#* ]] || continue
    [[ $name =~ ^[A-Z0-9_]{1,8}\.[A-Z0-9_]{1,3}$ ]] || die "Invalid filename $name"
    [[ $d160:$d180:$raw160:$raw180:$raw320 =~ ^[12]:[12]:[123]:[12]:[12]$ ]] || die "Invalid disk number for $name"
    [[ $compress == yes || $compress == no ]] || die "Invalid UPX setting for $name"
    path="$stage/files/$name"
    [[ ! -e $path ]] || die "Duplicate file $name"
    if [[ $id == dist && $name == CONFIG.SYS ]]; then
        # A Git patch or a source ZIP can contain LF even with .gitattributes.
        awk '{sub(/\r$/, ""); printf "%s\r\n", $0}' "DISTFILES/$member" > "$path"
    elif [[ $id == dist ]]; then
        cp "DISTFILES/$member" "$path"
    else
        extract "$id" "$member" "$path"
    fi
    if [[ $pack == yes && $compress == yes ]]; then
        "$upx" --8086 --best "$path"
        "$upx" -q -t "$path"
    fi
    touch -t 202408301148.00 "$path"
done < files.conf

make_disk() {
    local size=$1 disk=$2 dir="$stage/images/${1}K"
    local img="$dir/DISK0$2.$1.IMG" label="FDPCD11HE_$2"
    local name id member compress d160 d180 raw160 raw180 raw320 target
    local -a opts=(-i "$img" -C -f "$size" -v "$label" -N "${size}0$disk") files=()
    local path
    mkdir -p "$dir"
    while IFS='|' read -r name id member compress d160 d180 raw160 raw180 raw320 || [[ -n $name ]]; do
        [[ -n $name && $name != \#* ]] || continue
        case "$size:$pack" in
            160:yes) target=$d160 ;;
            180:yes) target=$d180 ;;
            160:no)  target=$raw160 ;;
            180:no)  target=$raw180 ;;
            320:no)  target=$raw320 ;;
            *)   target=1 ;;
        esac
        if [[ $target == "$disk" ]]; then files+=("$stage/files/$name"); fi
    done < files.conf

    [[ -n ${files[0]:-} ]] || die "No files for ${size}K disk $disk"
    if [[ $disk == 1 ]]; then
        [[ ${files[0]##*/} == KERNEL.SYS ]] || die "KERNEL.SYS must be first"
        [[ " ${files[*]} " == *" $stage/files/COMMAND.COM "* ]] || die "Missing COMMAND.COM on ${size}K disk 1"
        opts+=(-B "$stage/boot.bin")
    fi
    mformat "${opts[@]}" ::
    mcopy -m -i "$img" "${files[@]}" :: || die "Cannot populate ${size}K disk $disk, check files.conf"
    [[ $(wc -c < "$img") -eq $((size * 1024)) ]] || die "Wrong size for $img"
    for path in "${files[@]}"; do
        mcopy -i "$img" "::${path##*/}" - | cmp "$path" -
    done
    mdir -i "$img" :: | tee "$img.manifest.txt"
}

for size in 160 180 320 360; do
    make_disk "$size" 1
    if [[ $size -lt 320 || ( $size == 320 && $pack == no ) ]]; then make_disk "$size" 2; fi
    if [[ $size == 160 && $pack == no ]]; then make_disk "$size" 3; fi
done
cp sources.conf files.conf "$stage/images/"
(cd "$stage/images" && shasum -a 256 ./*/*.IMG > SHA256SUMS)
rm -rf BUILD/images BUILD/upstream
mv "$stage/images" "$stage/upstream" BUILD/
echo "Done. Disk images are in BUILD/images."
