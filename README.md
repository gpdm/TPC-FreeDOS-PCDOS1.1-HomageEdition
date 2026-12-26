# TPC's FreeDOS "PC DOS 1.1 Homage Edition"

This is just a fun project, replicating the feature
set of [IBM PC DOS 1.1](https://en.wikipedia.org/wiki/IBM_PC_DOS#PC_DOS_1.x) using [FreeDOS](https://freedos.org). No pun intended.

# Why? What for? Sounds useless?

It's an homage to IBM PC DOS 1.1.

I had just acquired an original and almost pristine set of PC DOS 1.1
and had this weird idea of making a modern(ish) FreeDOS homage.

There's no real use for it, and no other reason than that except just
making it happen for fun.


# Okay, get me the Disk Images!

You can download the disk images for 160K, 180K, 320K and 360K
floppies from the [release section](https://github.com/gpdm/TPC-FreeDOS-PCDOS1.1-HomageEdition/releases).

Disk images are provided as raw sector images (IMG), HxC floppy
emulator images (HFE) and KryoFlux stream files.

Intermediate builds are available through
[GitHub Actions](https://github.com/gpdm/TPC-FreeDOS-PCDOS1.1-HomageEdition/actions).

## Writing the Disk Images to Floppy Disks

### Using dd

Okay, that one is obvious, write the RAW images directly to a floppy disk like so:

```bash
sudo dd if=DISK01.360.img of=/dev/fd0 bs=512 conv=fsync
```

### Using Greaseweazle

Write the HFE images directly like so:

```bash
gw write DISK01.360.hfe
```

For further information, refer to the
[Greaseweazle documentation](https://github.com/keirf/greaseweazle/wiki).

### Using KryoFlux

The KryoFlux stream files can be written using the DiskTool Console (DTC),
specifying the first stream file:

```bash
dtc -ftrack00.0.raw -w
```

For further information, refer to the
[KryoFlux documentation](https://www.kryoflux.com/).


# What's included?

Basically, all binary files found on the original IBM PC DOS 1.1
floppy disk were replaced by their FreeDOS counterparts, except for the ones noted below.

| IBM PC DOS 1.1 | Original bytes | Homage Edition | New bytes |
| :--- | ---: | :--- | ---: |
| IBMBIO.COM | 1,920 | [KERNEL.SYS](https://www.ibiblio.org/pub/micro/pc-stuff/freedos/files/dos/kernel/2046/ke2046_86f16.zip) | 46,298 |
| IBMDOS.COM | 6,400 | Handled by KERNEL.SYS |  |
| COMMAND.COM | 4,959 | [COMMAND.COM](https://www.ibiblio.org/pub/micro/pc-stuff/freedos/files/repositories/1.4/util/svarcom.zip) | 25,673 |
| FORMAT.COM | 3,816 | [FORMAT.EXE](https://www.ibiblio.org/pub/micro/pc-stuff/freedos/files/repositories/1.3/base/format/20240808.0/format.zip) | 34,349 |
| CHKDSK.COM | 1,720 | [CHKDSK.EXE](https://www.ibiblio.org/pub/micro/pc-stuff/freedos/files/repositories/1.4/base/chkdsk/20250527.3/chkdsk.zip) | 41,778 |
| SYS.COM | 605 | [SYS.COM](https://www.ibiblio.org/pub/micro/pc-stuff/freedos/files/dos/kernel/2046/ke2046_86f16.zip) | 12,411 |
| DISKCOPY.COM | 2,008 | [DISKCOPY.EXE](https://www.ibiblio.org/pub/micro/pc-stuff/freedos/files/repositories/1.4/base/diskcopy/20260226.3/diskcopy.zip) | 24,520 |
| DISKCOMP.COM | 1,640 | [DISKCOMP.COM](https://www.ibiblio.org/pub/micro/pc-stuff/freedos/files/repositories/1.4/base/diskcomp/20250527.3/diskcomp.zip) | 6,490 |
| COMP.COM | 1,649 | [COMP.COM](https://www.ibiblio.org/pub/micro/pc-stuff/freedos/files/repositories/1.4/base/comp.zip) | 1,764 |
| EXE2BIN.EXE | 1,280 | [EXE2BIN.COM](https://www.ibiblio.org/pub/micro/pc-stuff/freedos/files/repositories/1.4/base/exe2bin.zip) | 8,592 |
| MODE.COM | 2,509 | [MODE.COM](https://www.ibiblio.org/pub/micro/pc-stuff/freedos/files/repositories/1.4/base/mode.zip) | 16,244 |
| EDLIN.COM | 2,392 | [EDLIN.EXE](https://www.ibiblio.org/pub/micro/pc-stuff/freedos/files/repositories/1.4/base/edlin.zip) | 31,492 |
| DEBUG.COM | 5,999 | [DEBUG.COM](https://www.ibiblio.org/pub/micro/pc-stuff/freedos/files/repositories/1.4/base/debug/20250621.0/debug.zip) | 17,330 |
| LINK.EXE | 41,856 | [WARPLINK.EXE](https://www.ibiblio.org/pub/micro/pc-stuff/freedos/files/devel/link/warplink/wl27.zip) | 42,261 |
| BASIC.COM | 11,392 | [GWBASIC.EXE](https://codeberg.org/tkchia/GW-BASIC/releases/download/20261005/GWB26A05.ZIP) (1) | 39,803 |
| BASICA.COM | 16,768 | [GWBASICA.EXE](https://codeberg.org/tkchia/GW-BASIC/releases/download/20261005/GWB26A05.ZIP) (1) | 40,451 |
| ART.BAS | 1,920 | [ART.BAS](https://github.com/microsoft/MS-DOS/blob/2d04cacc5322951f187bb17e017c12920ac8ebe2/v1.25/bin/ART.BAS) (2) | 1,920 |
| SAMPLES.BAS | 2,432 | [SAMPLES.BAS](https://github.com/microsoft/MS-DOS/blob/2d04cacc5322951f187bb17e017c12920ac8ebe2/v1.25/bin/SAMPLES.BAS) (2) | 2,432 |
| MORTGAGE.BAS | 6,272 | [MORTGAGE.BAS](https://github.com/microsoft/MS-DOS/blob/2d04cacc5322951f187bb17e017c12920ac8ebe2/v1.25/bin/MORTGAGE.BAS) (2) | 6,272 |
| COLORBAR.BAS | 1,536 | [COLORBAR.BAS](https://github.com/microsoft/MS-DOS/blob/2d04cacc5322951f187bb17e017c12920ac8ebe2/v1.25/bin/COLORBAR.BAS) (2) | 1,536 |
| CALENDAR.BAS | 3,840 | [CALENDAR.BAS](https://github.com/microsoft/MS-DOS/blob/2d04cacc5322951f187bb17e017c12920ac8ebe2/v1.25/bin/CALENDAR.BAS) (2) | 3,840 |
| MUSIC.BAS | 8,704 | [MUSIC.BAS](https://github.com/microsoft/MS-DOS/blob/2d04cacc5322951f187bb17e017c12920ac8ebe2/v1.25/bin/MUSIC.BAS) (2) | 8,704 |
| DONKEY.BAS | 3,584 | [DONKEY.BAS](https://github.com/microsoft/MS-DOS/blob/2d04cacc5322951f187bb17e017c12920ac8ebe2/v1.25/bin/DONKEY.BAS) (2) | 3,584 |
| CIRCLE.BAS | 1,664 | [CIRCLE.BAS](https://github.com/microsoft/MS-DOS/blob/2d04cacc5322951f187bb17e017c12920ac8ebe2/v1.25/bin/CIRCLE.BAS) (2) | 1,664 |
| PIECHART.BAS | 2,304 | [PIECHART.BAS](https://github.com/microsoft/MS-DOS/blob/2d04cacc5322951f187bb17e017c12920ac8ebe2/v1.25/bin/PIECHART.BAS) (2) | 2,304 |
| SPACE.BAS | 1,920 | [SPACE.BAS](https://github.com/microsoft/MS-DOS/blob/2d04cacc5322951f187bb17e017c12920ac8ebe2/v1.25/bin/SPACE.BAS) (2) | 1,920 |
| BALL.BAS | 2,048 | [BALL.BAS](https://github.com/microsoft/MS-DOS/blob/2d04cacc5322951f187bb17e017c12920ac8ebe2/v1.25/bin/BALL.BAS) (2) | 2,048 |
| COMM.BAS | 4,352 | [COMM.BAS](https://github.com/microsoft/MS-DOS/blob/2d04cacc5322951f187bb17e017c12920ac8ebe2/v1.25/bin/COMM.BAS) (2) | 4,352 |
| **Total** | **147,472** | **Total** | **430,037** |

(1) I left out `BASIC.COM` and `BASICA.COM`, even though I could have taken
them Microsoft's own [MS-DOS repository](https://github.com/microsoft/MS-DOS).

Microsoft did however also open source [GWBASIC](https://github.com/microsoft/GW-BASIC).
Hence I include [Tk Chia's GWBASIC](https://codeberg.org/tkchia/GW-BASIC).

This makes the distro run universally even on non-IBM systems without ROM BASIC.

(2) The .BAS files are the original files as included over 40 years ago
and open-sourced by Microsoft in their [MS-DOS repository](https://github.com/microsoft/MS-DOS).

# FAQ

## But it's significantly larger than the Original!?

Of course, as the basis is the current FreeDOS distribution.

I did some space saving measures, like replacement FreeCOM by SvarCOM, which reduced the footprint by around 30k.

I'm also exploring at the time, if it's possible to strip some extra functionality from the FreeDOS kernel.

## But what about all the other FreeDOS utilities? What about fdisk, ....?

As it's an homage to IBM PC DOS 1.1, it matches the toolset of that release as closely as possible.

So I didn't include anything else on purpose.
The idea is to experience FreeDOS as if it were PC DOS 1.1.


## How do I make the disks myself?

In case you don't want to go with my prebuilt images, you can build the distro yourself.

I originally used a DOS batch file, `MKPCDHDE.BAT` to run from a normal
DOS machine or VM to create those floppy disks.

But it's too tedious, so I replaced it with a shell script, [build.sh](build.sh).

On Linux or macOS, just run `./build.sh` from the project directory.
The script downloads the FreeDOS files and creates the disk images
for all four formats in `BUILD/images`.

# Sources and licensing

The original FreeDOS "PC DOS 1.1" Homage Edition scripts, configuration files and documentation are licensed under the [MIT License](LICENSE).

All third party components retain their respective licenses. The upstream packages, versions, checksums and source URLs are listed in [sources.conf](sources.conf).

See [THIRD_PARTY_NOTICES.txt](THIRD_PARTY_NOTICES.txt) for further details.