# Capture::Tiny on Perl 5.6

Declares 5.6, but `capture` dies there: it calls `binmode` with no layers.

## Plan

`Local::Capture`, in `t/lib`. Tests use it instead of Capture::Tiny.

- 5.8 and up: passes Capture::Tiny through.
- Below: our own, about 25 lines. Point STDOUT and STDERR at temp files, run
  the code, put them back, read the files.
- Only `capture`, `capture_stdout` and `capture_stderr`. We use no others.

Must catch child processes too, not only Perl's own prints: most tests run
perlc. Reopening the real file handles does that. `tie` or a `$fh` in memory
doesn't.

Tried on 5.6.2 in the [whole suite](test2-v0.md#tried). No test failed because
of it.

## Rejected

- Fix Capture::Tiny. One line, but never wait on upstream.
- Skip the tests that capture. About 30 of 45 files, and 22 of the 23
  end-to-end ones.
