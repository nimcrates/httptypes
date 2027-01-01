# httptypes — port of Rust's `http` crate (type core)

> Compiler: Nimony 6.0.0 (commit `a02d1c5c4`, 2026-12-29). Usage and API: [README.md](README.md).

The core types of the `http` crate: `Method`, `Version`, `StatusCode`,
`HeaderName`/`HeaderValue`, and the `Uri` parser. The natural companion of
this repo's `httparse` port, which parses HTTP/1.x byte streams and hands
you raw offsets — this module gives those offsets proper types.

## What is ported
- `HttpMethod` — the crate's 10 standard verbs (`GET`..`QUERY`, `PATCH`)
  plus the extension fallback (`methodFromString`/`methodToString`,
  RFC 9110 token validation), `isSafe`, `isIdempotent`, `==`.
- `HttpVersion` — `HTTP_09`..`HTTP_3` with the crate's `Debug` strings and
  `(major, minor)` accessors.
- `HttpStatusCode` — all ~60 registered codes as constants
  (`httpOk`..`httpNetworkAuthenticationRequired`), `statusCodeFromU16`,
  `statusCodeFromString` (3-digit, first nonzero), `isInformational` ..
  `isServerError`, `canonicalReason`, `asStr`, `$` ("200 OK").
- `HttpHeaderName` — lowercased distinct string, `tchar` validation,
  ASCII case-insensitive `==`/`headerNameIs`, all ~95 of the crate's
  standard names (`hdrAccept`..`hdrXXssProtection`).
- `HttpHeaderValue` — byte validation (HTAB + visible ASCII) as
  `headerValueFromString`; raw storage.
- `parseUri(s; out u)` — a faithful port of the crate's hand-rolled URI
  parser: scheme (with `http`/`https` fast paths, custom schemes up to 64
  chars), authority (IPv6 brackets, userinfo, percent rules, MAX_COLONS),
  path-and-query (WHATWG char classes, fragments truncated), the crate's
  length limit. Accessors: `schemeStr`, `authorityStr`, `host`, `portU16`,
  `path`, `queryStr`, `pathAndQuery`, `hasQuery`; `$` reassembly;
  `==` for Uri/Uri and Uri/string with the crate's lenient elision rules.

## Deviations from the Rust crate
- Only the type core: no `Request`/`Response`/`HeaderMap`/`Extensions`, no
  `bytes`/`fnv` machinery (the assignment says so).
- `Result<T, Invalid*>` constructors → `parse*(s; out x): bool` (repo
  convention: no exceptions); the crate's error kinds are collapsed.
- `Option<&str>` → sentinel values: `schemeStr`/`host` are `""` when
  absent, `canonicalReason` is `""` for unregistered codes, `query`
  absence is `hasQuery == false`.
- `Method`'s inline/allocated extension storage → one `string`.
- `HeaderValue` is validated but stored raw (no trim/obs-fold handling —
  that lives in httparse; the crate's `HeaderValue` keeps raw bytes too).
- No `Display` for methods with format flags; `$` covers the common case.
- Anchored searches, `Input` ranges, `Builder`/`Parts` are not ported.

## Tests
`tests/test_httptypes.nim` ports the crate's own vectors: method
round-trips/`is_idempotent`/extension chars (method.rs), status-code
round-trips and class predicates (tests/status_code.rs), header-name
normalization, and the URI `test_parse!` tables plus the error list from
src/uri/tests.rs. Run with `nimble test`.
