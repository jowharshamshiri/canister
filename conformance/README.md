# Conformance

`run.sh` runs canister on the `data:` URLs of web-platform-tests and fails if one gives another result. It needs an installed Rattle
toolchain 0.27.376, and `rack lock` in the folder above.

| File | Cases | What is compared |
|---|---|---|
| `data-urls.json` | 71 of 72 | The type once it is written, and the bytes, or that the URL is refused |

- Each URL that is read is also written and read again, and has to be equal.
- Left out is `data://test:test/,X`, which has to be refused for its port. A URL parser does that, and canister is none.
- It also times six kinds of long URLs, of 1 MiB and of 8 MiB. It fails if the longer takes more than 32 times as long. Eight times is linear, and
  64 times would be quadratic.

The file is that of `fetch/data-urls/resources/` in [web-platform-tests](https://github.com/web-platform-tests/wpt) at commit
`6b199f22bf686136202e5c769181b37d5eff4fea`, unchanged, with its licence, `LICENSE.md`. `SHA256SUMS` pins both. None of this
folder is part of the can.
