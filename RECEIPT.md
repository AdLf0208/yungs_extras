# Package receipt — yungsextras 0.2.10

| field | value |
|---|---|
| version | `0.2.10` |
| file | `yungsextras.hmod` |
| bytes | 137,724 |
| sha256 | `d494c44be04d065fc1d9f9e04d7373fe7437b6a4cae453bc7d52d869247b591d` |
| entries | 217 |
| source | this repository — the tree here is the source that produced the archive |
| game | 26.3 |
| horizon | `7ec3f5b46c2cd06bff377e8080bffef3e7edff19` |
| horizon-mixins | `e59da9094f0c2fdda6c627fe9eff22dec6a906f0` |
| licence | LGPL-3.0-only (upstream `LICENSE_YungsExtras`) |

## Verification of these exact bytes

- Local build twice byte-identical (`cmp`, `CARGO_INCREMENTAL=0`), 217 entries.
- Hosted GitHub Actions run on `test/github-actions-yungsextras` (run id in
  `notes.md`): ladder (fmt/test/clippy/generators), package build + check +
  fits, e2e default `PASS`/`EXIT:0` with the arch chasm differential, and the
  inverted SELFTEST `EXIT:1`. The workflow's in-workflow package build prints
  this sha256.
- `python3 ports/tools/verify-sdk-package.py yungsextras` → 1/1 verified.

## Supersedes

`0.2.9` (140,499 B, sha256
`fb37d4f0b7b3d126a27174762e7ed40f459c2dec8ec0e06e71fd5120b7d06fce`), the head
of registry main after merged PR #2352. The registry entry is ours, so the
next publication is an `Update yungsextras 0.2.10`, never an `Add`.
