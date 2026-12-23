# TPC's FreeDOS PC DOS 1.1 HomageEdition

This is just a fun project, replicating the feature
set of [IBM PC DOS 1.1](https://en.wikipedia.org/wiki/IBM_PC_DOS#PC_DOS_1.x) using [FreeDOS](https://freedos.org). No pun intended.

# Why? What for? Sounds useless?

It's an homage to IBM PC DOS 1.1.

I had just acquired an original and almost pristine set of PC DOS 1.1
and had this weird idea of making a modern(ish) FreeDOS homage.

There's no use, and no other reason than that except just
making it happen for fun.


# Okay, get me the Disk Images!

You can download the disk images for 160K, 180K, 320K and 360K
floppies from the [release section](https://github.com/gpdm/TPC-FreeDOS-PCDOS1.1-HomageEdition/releases).

Intermediate builds are available through [GitHub Actions](https://github.com/gpdm/TPC-FreeDOS-PCDOS1.1-HomageEdition/actions)


# What's included?

Basically, all binary files found on the original IBM PC DOS 1.1
floppy disk were replaced by their FreeDOS counterparts.

| IBM PC DOS 1.1 | FreeDOS Homage Edition |
|----------------|------------------------|
| IBMBIO.COM     | KERNEL.SYS             |
| IBMDOS.COM     | KERNEL.SYS             |
| COMMAND.COM    | COMMAND.COM            |
| FORMAT.COM     | FORMAT.EXE             |
| CHKDSK.COM     | CHKDSK.EXE             |
| SYS.COM        | SYS.COM                |
| DISKCOPY.COM   | DISKCOPY.EXE           |
| DISKCOMP.COM   | DISKCOMP.COM           |
| COMP.COM       | COMP.COM               |
| EXE2BIN.EXE    | EXE2BIN.COM            |
| MODE.COM       | MODE.COM               |
| EDLIN.COM      | EDLIN.EXE              |
| DEBUG.COM      | DEBUG.COM              |
| LINK.EXE       | WARPLINK.EXE           |
| BASIC.COM      | GWBASIC.EXE (2)        |
| BASICA.COM     | GWBASICA.EXE (2)       |
| ART.BAS        | (3)                    |
| SAMPLES.BAS    | (3)                    |
| MORTGAGE.BAS   | (3)                    |
| COLORBAR.BAS   | (3)                    |
| CALENDAR.BAS   | (3)                    |
| MUSIC.BAS      | (3)                    |
| DONKEY.BAS     | (3)                    |
| CIRCLE.BAS     | (3)                    |
| PIECHART.BAS   | (3)                    |
| SPACE.BAS      | (3)                    |
| BALL.BAS       | (3)                    |
| COMM.BAS       | (3)                    |
| -              | CONFIG.SYS             |

(2) I left out `BASIC.COM` and `BASICA.COM`, even though I could have taken
them Microsoft's own [MS-DOS repository](https://github.com/microsoft/MS-DOS).

Microsoft did however also open source [GWBASIC](https://github.com/microsoft/GW-BASIC).
Hence I include [Tk Chia's GWBASIC](https://codeberg.org/tkchia/GW-BASIC).

(3) The .BAS files are the original files as included over 40 years ago
and open-sourced by Microsoft in their [MS-DOS repository](https://github.com/microsoft/MS-DOS).

# But what about all the other FreeDOS utilities? What about fdisk, ....?

As I said, it's an homage to IBM PC DOS 1.1, and as such it's a 1:1
replacement of the tools and commands that were available in this release.

So I didn't include anything else on purpose.
The idea is to experience FreeDOS as if it were PC DOS 1.1.


# How do I make the disks myself?

In case you don't want to go with my prebuilt images, you can build the distro yourself.

I originally used a DOS batch file, `MKPCDHDE.BAT` to run from a normal
DOS machine or VM to create those floppy disks.

But it's too tedious, so I replaced it with a shell script, [build.sh](build.sh).

On Linux or macOS, just run `./build.sh` from the project directory.
The script downloads the FreeDOS files and creates the disk images
for all four formats in `BUILD/images`.

## Sources and licensing

The original FreeDOS "PC DOS 1.1" Homage Edition scripts, configuration files and documentation are licensed under the [MIT License](LICENSE).

All third party components retain their respective licenses. The upstream packages, versions, checksums and source URLs are listed in [sources.conf](sources.conf).

See [THIRD_PARTY_NOTICES.txt](THIRD_PARTY_NOTICES.txt) for further details.