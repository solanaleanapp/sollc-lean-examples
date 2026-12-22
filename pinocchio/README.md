# When does a metadata reader stop?

[devesh1011](https://github.com/devesh1011) reported [Pinocchio issue 486](https://github.com/anza-xyz/pinocchio/issues/486) and proposed adding [Iterator::fuse](https://doc.rust-lang.org/std/iter/trait.Iterator.html#method.fuse). This experiment checks that proposal against [the Token-2022 metadata reader at 545b17e](https://github.com/anza-xyz/pinocchio/blob/545b17efcbc2552e4e64127c38ef65b73de7f249/programs/token-2022/src/state/extension/token_metadata.rs#L61-L73).

The reader promises to stop at an invalid UTF-8 key or value. A `for` loop or `collect()` already stops at the first `None`. An explicit call to `next()` after that point is what distinguishes the two versions. With a bad key, the old reader can combine a value with the following key. With a bad value, it can return the following intact pair.

## Result

We generated lists of zero through sixteen pairs. Each length has one valid case and one case per field with that field replaced by the single byte `0xff`. The table counts inputs for which at least one poll after the expected prefix returned more data.

| Input | Cases | Original | With `.fuse()` |
| --- | ---: | ---: | ---: |
| All strings valid | 17 | 0 | 0 |
| Invalid key | 136 | 120 | 0 |
| Invalid value | 136 | 120 | 0 |
| Total | 289 | 240 | 0 |

Both versions returned the correct prefix in all 289 cases. When the malformed field is in the last pair, the iterator has no further step available. That accounts for the remaining 16 cases in each invalid row.

These are deliberately constructed tests. The counts say nothing about the frequency of malformed metadata in real transactions.

## Reproduce

Use Python 3.9+, Git, Lean 4.36.0 and Rust 1.99.1 through rustup. Start at the root of this examples repository. The setup commands fetch public sources and dependencies. If you already have them, use your own checkout path.

```sh
git clone https://github.com/anza-xyz/pinocchio.git ../pinocchio-check
git -C ../pinocchio-check switch --detach 545b17efcbc2552e4e64127c38ef65b73de7f249
cargo +1.99.1 fetch --locked --manifest-path ../pinocchio-check/programs/token-2022/Cargo.toml
python3 pinocchio/compare.py ../pinocchio-check
```

The runner exports the pinned commit into a temporary directory and runs Cargo offline. It checks both reader hashes, requires the original test to fail with the recorded counts and requires the modified test to pass. It leaves the supplied checkout untouched. The original and modified implementations both use the public `TokenMetadataExtension::from_bytes` API.

## What the checks establish

- [Prefix.lean](Prefix.lean) models fields as decoded or absent. It proves that a broken pair stops the visible list exactly at the preceding prefix for any suffix. Every index at or beyond that point returns `none`. The executable emits the expected prefix length for each case.
- [resume_matrix.rs](resume_matrix.rs) encodes real metadata bytes, checks every expected key and value, then calls `next()` another `count + 3` times. The test includes empty strings, NUL, multibyte characters and repeated values.
- [compare.py](compare.py) checks the generated rows, then compares the two Rust runs. The model does not implement UTF-8 decoding or prove the Rust parser correct for all inputs.

For a separate check of the proof file, run `lean -DwarningAsError=true pinocchio/Prefix.lean` from the repository root. The CSV from Lean on macOS had SHA-256 `9a251af9def65f9905bba6fabf96b84de6ee6f137704aa1f9ea0feb7c33da215`.
