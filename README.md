# httptypes — the `http` crate's core types for Nimony

![CI](https://github.com/NimCrates/httptypes/actions/workflows/ci.yml/badge.svg)

A **Nimony** port of the Rust [`http`](https://crates.io/crates/http) crate. Built for **Nimony 6.0.0**
(commit `a02d1c5c4`, 2026-12-29). See [status.md](status.md) for what is ported and how it differs.

## Installation

```sh
nimble install https://github.com/NimCrates/httptypes
# or, inside an Atlas workspace
atlas use https://github.com/NimCrates/httptypes
```

Then add the package to Nimony's search path: `nimony c -p:"$(nimble path httptypes)" app.nim`
(repeat `-p:` for each dependency).

## Dependencies

None.

## Development

```sh
nimble typecheck   # nimony check
nimble test        # test suite
nimble doctest     # run the examples below
nimble docs        # HTML docs in docs/
```

A port of the Rust `http` crate's type core: `Method`, `Version`,
`StatusCode`, `HeaderName`/`HeaderValue`, and the `Uri` parser. Pairs with
this repo's `httparse` (which parses HTTP/1.x byte streams); here those
bytes become types.

Every ```nim block in this file is a complete, runnable program.

## Import

```nim
import std/[syncio, assertions]
import httptypes
echo "ok"
```

## API

| Symbol | Kind | Description |
|---|---|---|
| `HttpMethod` | object | A request method; standard verbs + extension fallback |
| `httpGet`..`httpQuery` | const | The crate's 10 standard methods |
| `methodFromString(s; out m): bool` | func | Parse + validate a method token |
| `methodToString(m): string` | func | `"GET"` |
| `isSafe(m)` / `isIdempotent(m)` | func | RFC 7231 method classes |
| `HttpVersion` | enum | `http09`..`http3`, `$` = `"HTTP/1.1"` |
| `versionMajor/minor(v)` | func | Version split into numbers |
| `HttpStatusCode` | distinct uint16 | Status code, 100..999 |
| `httpOk`, `httpNotFound`, ... | const | All ~60 registered codes |
| `statusCodeFromU16(n; out sc): bool` | func | Validate 100..999 |
| `statusCodeFromString(s; out sc): bool` | func | Exactly 3 digits, first nonzero |
| `isInformational/isSuccess/isRedirection/isClientError/isServerError` | func | 1xx..5xx classes |
| `canonicalReason(sc): string` | func | `""` for unregistered codes |
| `asStr(sc)` / `asU16(sc)` / `$` | func | `"200"` / 200 / `"200 OK"` |
| `HttpHeaderName` | distinct string | Lowercased header name |
| `hdrAccept`, `hdrContentType`, ... | const | All ~95 standard names |
| `headerNameFromString(s; out n): bool` | func | Validate `tchar`, lowercase |
| `headerNameIs(n; s): bool` | func | Case-insensitive compare |
| `eqlIgnoreCase(a, b): bool` | func | ASCII case-insensitive equality |
| `HttpHeaderValue` | distinct string | Validated raw value |
| `headerValueFromString(s; out v): bool` | func | HTAB + visible ASCII check |
| `Uri` | object | scheme / authority / path-and-query / queryIdx |
| `parseUri(s; out u): bool` | proc | The crate's full URI parser |
| `schemeStr/authorityStr/host/portU16` | func | Component getters (`""`/0 when absent) |
| `path/queryStr/pathAndQuery/hasQuery` | func | Path-side getters |
| `$` | func | Reassembly (`scheme://authority/path?query`) |
| `==` | func | Uri/Uri (ci scheme+authority) and Uri/string |

## Example 1 — methods and versions

```nim
import std/[syncio, assertions]
import httptypes

var m: HttpMethod
assert methodFromString("GET", m) and m == httpGet
assert methodToString(httpPost) == "POST"
assert isIdempotent(httpGet) and not isIdempotent(httpPost)

# Any RFC 9110 token is a valid extension method; methods are
# case-sensitive, so "get" is NOT httpGet:
assert methodFromString("get", m) and m != httpGet

# A method with an invalid byte is rejected:
assert not methodFromString("bad method", m)

assert $http11 == "HTTP/1.1"
assert $http2 == "HTTP/2.0"
echo "methods example OK"
```

## Example 2 — status codes

```nim
import std/[syncio, assertions]
import httptypes

assert asU16(httpNotFound) == 404
assert isSuccess(httpOk)
assert isClientError(httpNotFound)
assert canonicalReason(httpNotFound) == "Not Found"
assert canonicalReason(HttpStatusCode(599)) == ""   # unregistered

var sc: HttpStatusCode
assert statusCodeFromU16(200'u16, sc) and sc == httpOk
assert not statusCodeFromU16(99'u16, sc)
assert statusCodeFromString("418", sc) and sc == httpImATeapot
assert not statusCodeFromString("099", sc)

assert asStr(httpOk) == "200"
assert $httpOk == "200 OK"
echo "status example OK"
```

## Example 3 — header names and values

```nim
import std/[syncio, assertions]
import httptypes

var n: HttpHeaderName
assert headerNameFromString("Content-Length", n) and n == hdrContentLength
assert headerNameIs(hdrContentType, "CONTENT-TYPE")

var v: HttpHeaderValue
assert headerValueFromString("text/html", v)
assert not headerValueFromString("bad\x7fvalue", v)
echo "headers example OK"
```

## Example 4 — URIs

```nim
import std/[syncio, assertions]
import httptypes

var u: Uri

# origin form
assert parseUri("/foo/bar?baz", u)
assert path(u) == "/foo/bar"
assert u.hasQuery and queryStr(u) == "baz"
assert host(u) == ""

# absolute form
assert parseUri("https://www.rust-lang.org/install.html", u)
assert u.scheme == "https"
assert host(u) == "www.rust-lang.org"
assert path(u) == "/install.html"
assert portU16(u) == 0

# authority form, with port
assert parseUri("localhost:3000", u)
assert host(u) == "localhost" and portU16(u) == 3000

# fragments are parsed and dropped, like the crate:
assert parseUri("/foo?bar#nope", u)
assert pathAndQuery(u) == "/foo?bar"

# invalid inputs are rejected
assert not parseUri("http://", u)
assert not parseUri("localhost:8080:3030", u)
echo "uri example OK"
```

## Notes

- No exceptions anywhere; fallible constructors return `bool` and leave
  out-params untouched on failure.
- `schemeStr`/`host` use `""` for "absent", `portU16` uses `0`, and
  `canonicalReason` uses `""` — the crate's `Option`s became sentinels.
- See [status.md](status.md) for the full deviation list.

## Credits and license

Ported from [`http`](https://crates.io/crates/http); credit for the design belongs to its authors. The Nim port is by Ghazali.
License: `MIT OR Apache-2.0`. See [LICENSE](LICENSE).
