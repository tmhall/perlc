# Installing Perl 5.6.2

Works with perlbrew on macOS 15, arm64. Done December 2026.

## Perl

```
perlbrew install perl-5.6.2 --notest \
  "-Accflags=-Wno-error=implicit-function-declaration -Wno-error=implicit-int -Wno-error=int-conversion"
```

- Current clang rejects 5.6.2's old C without those flags.
- Flags go in `-Accflags`, not `-Dcc`. `-Dcc` builds, but breaks MakeMaker.
- `make test`: 4 of 355 scripts fail. None matter here.

## Modules

cpanm doesn't run on 5.6.2. For each, download, unpack, then:

```
export PATH=~/perl5/perlbrew/perls/perl-5.6.2/bin:$PATH
perl Makefile.PL && make && make test && make install
```

Build tools first, in this order. 5.6.2's own are too old.

1. ExtUtils-MakeMaker 7.78
2. Exporter 5.79
3. ExtUtils-ParseXS 3.52. Last for 5.6.

Exporter and ParseXS fail a few of their own tests. Install anyway.

Then what perlc and its tests need:

- parent 0.244, Carp 1.50, PathTools 3.75, Getopt-Long 2.58
- File-Path 2.24, File-Temp 0.2312, Test-TempDir-Tiny 0.018
- Test-Simple 1.302226. It asks for Term::Table, which won't install: go on
  without it, and use [our stand-in](test2-v0.md). For the wrapper instead,
  1.302199, the last that doesn't ask for it.
- Scalar-List-Utils 1.71
- JSON-PP 4.04 and JSON-PP-Compat5006 1.09, only for
  [`--env-override-json`](json-pp.md)

Details, and why each test fails:
[#569](https://github.com/tmhall/perlc/issues/569).
