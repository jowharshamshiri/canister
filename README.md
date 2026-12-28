# canister

`data:` URLs for Rattle programs: a small image or text that stands in a page or a style sheet as its own address, read into its
MIME type and its bytes, and written from them, by the WHATWG Fetch Standard.

```rattle
use canister::DataUrl;
use mimic::MimeType;

/// The most bytes that a page's URL may have here.
const MAX_URL: usize = 1 << 20;

/// The picture that an `<img src="data:...">` holds: its type, such as `image/png`, and its bytes.
fn picture(src: &str) -> Option<(MimeType, Vec<u8>)> {
    if src.len() > MAX_URL {
        return None;
    }
    let (kind, bytes) = DataUrl::parse(src.as_bytes()).ok()?.into_parts();
    if kind.kind() == "image" { Some((kind, bytes)) } else { None }
}

/// The URL to write for one.
fn src_of(png: Vec<u8>) -> Option<String> {
    let kind = MimeType::new("image", "png").ok()?;
    DataUrl::new(kind, png).to_url().ok()
}
```

**Limit the URL's length before you call `parse`**, as `picture` does: canister has no limit of its own. MIME types are those of the can
`mimic`, which your program needs too if it names `MimeType`.

## Interface

```rattle
#[derive(Clone, Debug, PartialEq, Eq, Drop)]
pub struct DataUrl { /* private */ }

impl DataUrl {
    pub fn new(mime_type: MimeType, body: Vec<u8>) -> DataUrl;
    pub fn parse(url: &[u8]) -> Result<DataUrl, DataUrlError>;

    pub fn mime_type(&self) -> &MimeType;
    pub fn body(&self) -> &[u8];
    pub fn into_parts(self) -> (MimeType, Vec<u8>);

    pub fn to_url(&self) -> Result<String, DataUrlError>;
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum DataUrlError {                                      // Display and std::error::Error
    NotData,
    NoComma,
    InvalidBase64,
    UnwritableType,
}
```

## What each does

**Reading.** `parse` takes the whole URL as text in UTF-8, as it was written or as a URL parser wrote it, with its fragment or without.
It does what a URL parser would do first:

- It drops spaces and control characters at both ends, tabs and line breaks anywhere, and everything from the first `#`. The scheme may be in any
  case.
- Before the comma, it percent-encodes control characters and all that is not ASCII, and in a query a space, `"`, `<` and `>` too. A space is
  also encoded right before a query, and in a path that starts with `/`.

**The type** is what stands before the comma. A `%XX` in it is not decoded, as the standard has it. One that is no MIME type
is no error: it is `text/plain;charset=US-ASCII`, and so is one that is missing. Parameters alone, as in `data:;charset=utf-8,x`, are
those of `text/plain`.

**The body** is what follows the comma, with each `%XX` decoded. A `%` without two hexadecimal digits stays. If the type ends with
`;base64`, the body is then decoded as the standard's forgiving base64: whitespace is skipped, and padding may be missing.

**Writing.** `to_url` writes the type and then the body, always in base64. Some types have no spelling that would be read back, because a
`%XX` in a type is not decoded: those whose text has a `,`, a `#`, a `?`, or a byte that is not printable ASCII. A parameter's
value can have them. `to_url` refuses such a type, also one that `parse` gave.

| `DataUrlError` | When | From |
|---|---|---|
| `NotData` | The URL's scheme is not `data` | `parse` |
| `NoComma` | There is no comma before the end or the fragment | `parse` |
| `InvalidBase64` | The body is marked as base64 and is none | `parse` |
| `UnwritableType` | The type would not be read back | `to_url` |

## Limits

| | |
|---|---|
| Length | None. Limit the URL's length before you call `parse`. A body is never longer than its URL |
| Parameters of a type | Those that `mimic` keeps: the first 1,000 |
| Memory | A few copies of the URL's text. What stands before the comma can grow to three times its length |
| Time | Linear in the length. Each parameter's name is also compared with those kept before it, 1,000 at most. See the times below |

`conformance/run.sh` times URLs of 1 MiB and 8 MiB. On one desktop processor, without other work kept away, 8 MiB took 18 ms as base64, 11 ms as
escapes, and 69 ms as one parameter over and over, the slowest of six kinds. Each took 6 to 8 times as long as 1 MiB.

## What is proved

`rack build` checks these claims, with Rattle toolchain 0.27.376.

| | Claim |
|---|---|
| Every function and method written in `src/`, `Display::fmt` of the error among them | **Total**: it ends and never panics, for every input. That does not cover running out of memory or stack |
| Every index, slice and sum in those | **In bounds** |
| Every function and method | Does nothing beside giving its result but **allocate** (`specs/Allows.antt`): no file, clock or device. A crate that proves such a limit of itself can call them |

What the compiler derives, such as `Debug`, is not part of the first claim.

**Only tested:** what the functions compute, and so also that `parse` reads back what `to_url` wrote. No proof shows that. The tests are:

- [web-platform-tests](https://github.com/web-platform-tests/wpt), in the repository's `conformance/`: 71 of its 72 `data:` URLs. Each that is
  read is also written and read again, and is equal. The one left out is `data://test:test/,X`: see below.
- In `src/tests.rt`, each error, each byte that is dropped, encoded or decoded, and types and bodies that are written and read again.

Rattle is experimental research software: a proof is checked by that toolchain, under the assumptions that the
toolchain's proof report states. A program built with proofs off has only the tests.

## Standard

The [Fetch Standard](https://fetch.spec.whatwg.org/#data-urls)'s `data:` URL processor, and what the
[URL Standard](https://url.spec.whatwg.org/) does to such a URL before it.

**It is no URL parser.** If a slash follows `data:`, a URL parser also checks a host and resolves `..`. canister reads the text as it stands. So
`data://test:test/,X`, whose port is wrong, is read, and a URL parser refuses it. Where that matters, parse the URL first, and give
`parse` what the parser wrote.

## What it does not do

- It does not say whether a page may load or open a `data:` URL, or what its origin is.
- It does not return the fragment.
- It does not read a body in pieces.
- It writes no body as percent-encoded text, only base64.

## Licence

Apache-2.0. `NOTICE` has the terms of the standards, whose algorithms canister follows. The repository's `conformance/` holds a file of
web-platform-tests, under the BSD 3-Clause licence that is beside it. It is no part of this can.
