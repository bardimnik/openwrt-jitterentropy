# openwrt-jitterentropy

[Русский](README.ru.md)

An OpenWrt package that adds the [JitterEntropy RNG](https://github.com/smuellerDD/jitterentropy-rngd) to an OpenWrt installation.

## Compatibility

- **OpenWrt 25.12** (tested on 25.12.6) — the package uses the new `apk` package format (APK v3) produced by the OpenWrt 25.12 build system.
- Architectures built with the official OpenWrt 25.12.6 SDK: **x86_64** (tested on hardware), **aarch64_cortex-a53** (MediaTek Filogic/MT798x), **arm_cortex-a15_neon-vfpv4** (32-bit ARM, armsr/armv7), **mipsel_24kc** (32-bit MIPS little-endian, ramips/mt7621). The non-x86_64 packages are built but not tested on hardware.
- The Makefile is architecture-neutral: the package builds for any OpenWrt target with the corresponding SDK.

### Prebuilt packages

Download the matching `.apk` from the [v1.3.2-r2 release](https://github.com/bardimnik/openwrt-jitterentropy/releases/tag/v1.3.2-r2). The SHA256 checksums are in the `SHA256SUMS` file attached to the release.

The packages are signed with the key `keys/jitterentropy-bardimnik.pem`. The releases v1.3.2-r1 and v1.3.2-r2 are the exception: they are not signed and need `--allow-untrusted`. For signed packages, copy the public key to the target first; `apk` then installs them without that option:

```sh
scp keys/jitterentropy-bardimnik.pem root@<router>:/etc/apk/keys/
```

### Portability

The package itself is architecture-neutral: the Makefile contains no
architecture-specific code, and `jitterentropy-rngd` is plain C that
relies only on `clock_gettime()` for its entropy source. It can be
built for any OpenWrt target (arm, aarch64, mips, x86, ...) using the
corresponding SDK.

Entropy quality, however, depends on the CPU and its timing behavior:
on some CPUs (notably in virtualized environments, or where the
instruction-timing jitter is too small or deterministic) the Jitter RNG
health tests may fail. On such platforms increase the oversampling rate
with the `-o` option; if health tests keep failing, the Jitter RNG
cannot provide entropy on that hardware at all.

The init script hardcodes the daemon flags (`-v -s --exit-on-error`);
to tune them (e.g. add `-o N`), edit `/etc/init.d/jitterentropy` and
restart the service.

## Description

The `jitterentropy-rngd` application provides a source of good entropy by collecting CPU execution time jitter. The collected entropy is injected into the Linux kernel `/dev/random` device using the `RNDADDENTROPY` ioctl described in `random(4)`.

The entropy in the CPU execution time jitter is magnified by the CPU Jitter Random Number Generator. The CPU Jitter Random Number Generator uses the CPU execution timing jitter to generate a bit stream which complies with different statistical measurements that determine the bit stream is random.

The CPU Jitter Random Number Generator works equally well in virtualized environments as well as on bare-metal provided a high-resolution timer is made available with the `clock_gettime()` function. The currently used timer can be checked by reading the file `/sys/devices/system/clocksource/clocksource0/current_clocksource`. If the clock source shall be changed, one of the available clock sources listed in the file `/sys/devices/system/clocksource/clocksource0/available_clocksource` can be written into the mentioned `current_clocksource` file and the kernel immediately changes the used clock.

The CPU Jitter Random Number Generator unconditionally injects 256 bits of entropy into the Linux kernel during startup time before it daemonizes. Thus, when the invocation of `jitterentropy-rngd` returns, the Linux kernel is seeded with at least 256 bits of entropy. The reader should consider that the Linux kernel performs a schedule operation during the injection of data which implies that immediately after starting `jitterentropy-rngd` the kernel may still complain about insufficient entropy available for `/dev/urandom`.

In addition, `jitterentropy-rngd` injects 256 bits of entropy every 10 minutes unconditionally irrespective whether the kernel has sufficient entropy or not.

## Options

| Option | Description |
|--------|-------------|
| `-v`, `--verbose` | Enable verbose operation. Multiple times increases verbosity. Implies foreground mode. |
| `-p`, `--pid` *FILE* | Write a PID file at the given location. |
| `-h`, `--help` | Display help text. |
| `--version` | Print the version number. |
| `-s`, `--sp800-90b` | Use SP800-90B compliant seeding strategy (256 bits to ChaCha20 DRNG). |
| `-f`, `--flags` *FLAGS* | Specify Jitter RNG allocation flags (see `jitterentropy(3)`). |
| `-o`, `--osr` *OSR* | Specify oversampling rate (see `jitterentropy(3)`). |
| `--status` | Print Jitter RNG status (`jent_status` API). |
| `--exit-on-error` | Exit on any error (exit code equals the errno value) so procd can restart the daemon. |

## Notes

- `jitterentropy-rngd` does not perform write operations on any file system object. Thus, it can be executed on a fully read-only mounted file system.
- The random bit stream generated by `jitterentropy-rngd` is considered to hold full entropy.
- The package ships gzip-compressed man pages: English at `/usr/share/man/man1/jitterentropy-rngd.1.gz` and Russian at `/usr/share/man/ru/man1/jitterentropy-rngd.1.gz`.
- Viewing man pages requires `mandoc` (available in OpenWrt 25.12 repositories; installed automatically as a package dependency). `mandoc` reads pages by path, e.g.:
  - `mandoc /usr/share/man/man1/jitterentropy-rngd.1.gz`
  - `mandoc /usr/share/man/ru/man1/jitterentropy-rngd.1.gz`
- The init script runs the daemon with `-v -s --exit-on-error`; on error procd restarts it.

## Installation

To build the package yourself, unpack the OpenWrt SDK (25.12 tested) and run:

```sh
scripts/build-package.sh --sdk /path/to/sdk --out dist
```

GitHub Actions runs the same script for the architectures listed above.

The SDK needs the usual OpenWrt build tools on the host. On Ubuntu the workflow installs `build-essential gawk libncurses-dev zlib1g-dev zstd file rsync gettext unzip bzip2 wget which`.

The resulting `.apk` is installed with:

```sh
apk add --allow-untrusted jitterentropy-1.3.2-r2-x86_64.apk
/etc/init.d/jitterentropy enable
/etc/init.d/jitterentropy start
```

Replace `-x86_64` with the arch suffix of your target (`aarch64_cortex-a53`, `arm_cortex-a15_neon-vfpv4`, `mipsel_24kc`, ...). `--allow-untrusted` is needed only because this example installs the unsigned v1.3.2-r2 package.

## Licensing

- `jitterentropy-rngd` itself is not part of this repository: the build downloads it. It is Copyright (C) 2017 - 2026 Stephan Mueller and is licensed under the BSD license, with the option to distribute it under GPL-2.0 instead. The full notice is kept in [licenses/jitterentropy-rngd/COPYING](licenses/jitterentropy-rngd/COPYING). The prebuilt packages are distributed under the BSD terms, and every release carries that notice.
- The man pages in `utils/jitterentropy/files/` carry their own permission notice in their headers; the Russian translation keeps it.
- The files created in this fork (`.github/workflows/build.yml`, `scripts/`, these README files) are licensed under [BSD-3-Clause](LICENSE). The changes made in this fork to the files named below are offered under the same license.
- `utils/jitterentropy/Makefile` and `utils/jitterentropy/files/jitterentropy.init` come from [stoickish/openwrt-jitterentropy](https://github.com/stoickish/openwrt-jitterentropy), which does not declare a license.

## References

- Upstream: https://github.com/smuellerDD/jitterentropy-rngd
- JitterEntropy library: https://github.com/smuellerDD/jitterentropy
- `random(4)`, `clock_gettime(2)`, `jitterentropy(3)`
