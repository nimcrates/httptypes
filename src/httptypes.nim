## httptypes — a port of the Rust `http` crate's core types to Nimony.
##
## The type core of the crate: `Method`, `Version`, `StatusCode`,
## `HeaderName`, `HeaderValue` and the `Uri` parser — the natural companion
## of this repo's `httparse` port (an HTTP/1.x byte parser) which deals in
## raw offsets; this module gives those offsets proper types.
##
## Port notes / deviations from the crate:
## - Only the type core is ported: no `Request`/`Response`/`HeaderMap`
##   containers, no `bytes`/`fnv` machinery, no `Extensions`.
## - `Result<T, Invalid*>` fallible constructors became `parse*(s; out x):
##   bool` procs following this repo's no-exceptions convention; error kinds
##   are not distinguished (the crate's `InvalidUri`/`InvalidStatusCode`/
##   ... become plain `false`).
## - `Option<&str>` results became sentinel strings: `schemeStr`/`host` are
##   `""` when the component is absent, `canonicalReason` is `""` for
##   unregistered codes; `query` absence is `hasQuery == false`.
## - `Method` extension methods are stored as a string inside an object
##   (the crate uses an inline array or a heap allocation — one `string`
##   for both cases).
## - `HeaderName` is a `distinct string` holding the lowercased name (the
##   crate lowercases too); `==` is ASCII case-insensitive. `HeaderValue`
##   is a `distinct string` with the crate's byte validation on parse.
## - The `Uri` parser is a direct port of the crate's hand-rolled parser
##   (`uri/mod.rs`, `scheme.rs`, `authority.rs`, `path.rs`): same grammar,
##   same tables, fragments truncated away (they never round-trip, as in
##   the crate).
## - No exceptions anywhere, like the crate... and like the repo.

import std/unicode

# ---------------------------------------------------------------------------
# Shared ASCII helpers
# ---------------------------------------------------------------------------

func eqlIgnoreCase*(a, b: string): bool =
  ## ASCII case-insensitive equality (the crate's `eq_ignore_ascii_case`).
  if a.len != b.len: return false
  var i = 0
  while i < a.len:
    var ca = a[i]
    var cb = b[i]
    if ca >= 'A' and ca <= 'Z': ca = chr(ord(ca) + 32)
    if cb >= 'A' and cb <= 'Z': cb = chr(ord(cb) + 32)
    if ca != cb: return false
    inc i
  result = true

func toAsciiLower*(s: string): string =
  ## Lowercase ASCII letters, leave everything else alone.
  result = ""
  for c in s:
    if c >= 'A' and c <= 'Z':
      result.add chr(ord(c) + 32)
    else:
      result.add c

# ---------------------------------------------------------------------------
# Method
# ---------------------------------------------------------------------------

type
  MethodKind* = enum ## Which standard verb, or an extension method.
    mkOptions
    mkGet
    mkPost
    mkPut
    mkDelete
    mkHead
    mkTrace
    mkConnect
    mkPatch
    mkQuery
    mkExtension ## A non-standard method; `ext` carries the bytes.

  HttpMethod* = object ## The HTTP request method (VERB).
    ## The 10 methods of RFC 7231 plus `PATCH` and `QUERY`, with an
    ## extension fallback for any valid `tchar` token (case-sensitive,
    ## per RFC 9110: methods are compared byte-for-byte).
    kind*: MethodKind
    ext*: string ## Extension bytes ("" for the standard verbs).

const
  httpOptions* = HttpMethod(kind: mkOptions)
  httpGet* = HttpMethod(kind: mkGet)
  httpPost* = HttpMethod(kind: mkPost)
  httpPut* = HttpMethod(kind: mkPut)
  httpDelete* = HttpMethod(kind: mkDelete)
  httpHead* = HttpMethod(kind: mkHead)
  httpTrace* = HttpMethod(kind: mkTrace)
  httpConnect* = HttpMethod(kind: mkConnect)
  httpPatch* = HttpMethod(kind: mkPatch)
  httpQuery* = HttpMethod(kind: mkQuery)

func isMethodChar*(c: char): bool =
  ## RFC 9110 `tchar`: the characters a method (token) may consist of.
  (c in 'a'..'z') or (c in 'A'..'Z') or (c in '0'..'9') or
    c in {'!', '#', '$', '%', '&', '\'', '*', '+', '-', '.', '^', '_', '`',
          '|', '~'}

func methodFromString*(s: string; m: out HttpMethod): bool =
  ## Port of `Method::from_bytes`. Validates the token characters, then
  ## matches the crate's method list exactly (methods are case-sensitive:
  ## `"get"` parses, but as the extension method `"get"`). The out-param is
  ## left untouched when `false` is returned.
  m = HttpMethod(kind: mkExtension, ext: "")
  if s.len == 0: return false
  for c in s:
    if not isMethodChar(c): return false
  case s
  of "OPTIONS": m = httpOptions
  of "GET": m = httpGet
  of "POST": m = httpPost
  of "PUT": m = httpPut
  of "DELETE": m = httpDelete
  of "HEAD": m = httpHead
  of "TRACE": m = httpTrace
  of "CONNECT": m = httpConnect
  of "PATCH": m = httpPatch
  of "QUERY": m = httpQuery
  else: m = HttpMethod(kind: mkExtension, ext: s)
  result = true

func methodToString*(m: HttpMethod): string =
  ## Port of `Method::as_str`.
  case m.kind
  of mkOptions: result = "OPTIONS"
  of mkGet: result = "GET"
  of mkPost: result = "POST"
  of mkPut: result = "PUT"
  of mkDelete: result = "DELETE"
  of mkHead: result = "HEAD"
  of mkTrace: result = "TRACE"
  of mkConnect: result = "CONNECT"
  of mkPatch: result = "PATCH"
  of mkQuery: result = "QUERY"
  of mkExtension: result = m.ext

func isSafe*(m: HttpMethod): bool =
  ## Port of `Method::is_safe`: the request is essentially read-only.
  m.kind in {mkGet, mkHead, mkOptions, mkTrace, mkQuery}

func isIdempotent*(m: HttpMethod): bool =
  ## Port of `Method::is_idempotent`.
  m.kind in {mkPut, mkDelete} or isSafe(m)

func `==`*(a, b: HttpMethod): bool =
  methodToString(a) == methodToString(b)

func `==`*(a: HttpMethod; s: string): bool =
  methodToString(a) == s

func `$`*(m: HttpMethod): string =
  methodToString(m)

# ---------------------------------------------------------------------------
# Version
# ---------------------------------------------------------------------------

type
  HttpVersion* = enum ## Which HTTP spec version.
    http09 ## `HTTP/0.9`
    http10 ## `HTTP/1.0`
    http11 ## `HTTP/1.1`
    http2  ## `HTTP/2.0`
    http3  ## `HTTP/3.0`

func `$`*(v: HttpVersion): string =
  ## The crate's `Debug`/`Display` strings.
  case v
  of http09: result = "HTTP/0.9"
  of http10: result = "HTTP/1.0"
  of http11: result = "HTTP/1.1"
  of http2: result = "HTTP/2.0"
  of http3: result = "HTTP/3.0"

func versionMajor*(v: HttpVersion): int =
  case v
  of http09: result = 0
  of http10, http11: result = 1
  of http2: result = 2
  of http3: result = 3

func versionMinor*(v: HttpVersion): int =
  case v
  of http09: result = 9
  of http10: result = 0
  of http11: result = 1
  of http2, http3: result = 0

# ---------------------------------------------------------------------------
# StatusCode
# ---------------------------------------------------------------------------

type
  HttpStatusCode* = distinct uint16 ## An HTTP status code, 100..999.

func `==`*(a, b: HttpStatusCode): bool = uint16(a) == uint16(b)
func `<`*(a, b: HttpStatusCode): bool = uint16(a) < uint16(b)
func `<=`*(a, b: HttpStatusCode): bool = uint16(a) <= uint16(b)

func asU16*(sc: HttpStatusCode): uint16 =
  ## Port of `StatusCode::as_u16`.
  result = uint16(sc)

func statusCodeFromU16*(n: uint16; sc: out HttpStatusCode): bool =
  ## Port of `StatusCode::from_u16`: valid in `100..=999`.
  sc = HttpStatusCode(0)
  result = n >= 100'u16 and n <= 999'u16
  if result: sc = HttpStatusCode(n)

func statusCodeFromString*(s: string; sc: out HttpStatusCode): bool =
  ## Port of `StatusCode::from_bytes`: exactly three digits, the first
  ## nonzero (so the value lands in 100..999).
  sc = HttpStatusCode(0)
  if s.len != 3: return false
  let a = uint16(ord(s[0]) - ord('0'))
  let b = uint16(ord(s[1]) - ord('0'))
  let c = uint16(ord(s[2]) - ord('0'))
  if a == 0 or a > 9 or b > 9 or c > 9: return false
  sc = HttpStatusCode(a * 100 + b * 10 + c)
  result = true

func isInformational*(sc: HttpStatusCode): bool =
  ## Status in 100..199.
  uint16(sc) >= 100 and uint16(sc) < 200

func isSuccess*(sc: HttpStatusCode): bool =
  ## Status in 200..299.
  uint16(sc) >= 200 and uint16(sc) < 300

func isRedirection*(sc: HttpStatusCode): bool =
  ## Status in 300..399.
  uint16(sc) >= 300 and uint16(sc) < 400

func isClientError*(sc: HttpStatusCode): bool =
  ## Status in 400..499.
  uint16(sc) >= 400 and uint16(sc) < 500

func isServerError*(sc: HttpStatusCode): bool =
  ## Status in 500..599.
  uint16(sc) >= 500 and uint16(sc) < 600

func canonicalReason*(sc: HttpStatusCode): string =
  ## The standardised `reason-phrase`, or `""` for unregistered codes
  ## (the crate returns `None` there).
  case uint16(sc)
  of 100: result = "Continue"
  of 101: result = "Switching Protocols"
  of 102: result = "Processing"
  of 103: result = "Early Hints"
  of 200: result = "OK"
  of 201: result = "Created"
  of 202: result = "Accepted"
  of 203: result = "Non Authoritative Information"
  of 204: result = "No Content"
  of 205: result = "Reset Content"
  of 206: result = "Partial Content"
  of 207: result = "Multi-Status"
  of 208: result = "Already Reported"
  of 226: result = "IM Used"
  of 300: result = "Multiple Choices"
  of 301: result = "Moved Permanently"
  of 302: result = "Found"
  of 303: result = "See Other"
  of 304: result = "Not Modified"
  of 305: result = "Use Proxy"
  of 307: result = "Temporary Redirect"
  of 308: result = "Permanent Redirect"
  of 400: result = "Bad Request"
  of 401: result = "Unauthorized"
  of 402: result = "Payment Required"
  of 403: result = "Forbidden"
  of 404: result = "Not Found"
  of 405: result = "Method Not Allowed"
  of 406: result = "Not Acceptable"
  of 407: result = "Proxy Authentication Required"
  of 408: result = "Request Timeout"
  of 409: result = "Conflict"
  of 410: result = "Gone"
  of 411: result = "Length Required"
  of 412: result = "Precondition Failed"
  of 413: result = "Payload Too Large"
  of 414: result = "URI Too Long"
  of 415: result = "Unsupported Media Type"
  of 416: result = "Range Not Satisfiable"
  of 417: result = "Expectation Failed"
  of 418: result = "I'm a teapot"
  of 421: result = "Misdirected Request"
  of 422: result = "Unprocessable Entity"
  of 423: result = "Locked"
  of 424: result = "Failed Dependency"
  of 425: result = "Too Early"
  of 426: result = "Upgrade Required"
  of 428: result = "Precondition Required"
  of 429: result = "Too Many Requests"
  of 431: result = "Request Header Fields Too Large"
  of 451: result = "Unavailable For Legal Reasons"
  of 500: result = "Internal Server Error"
  of 501: result = "Not Implemented"
  of 502: result = "Bad Gateway"
  of 503: result = "Service Unavailable"
  of 504: result = "Gateway Timeout"
  of 505: result = "HTTP Version Not Supported"
  of 506: result = "Variant Also Negotiates"
  of 507: result = "Insufficient Storage"
  of 508: result = "Loop Detected"
  of 510: result = "Not Extended"
  of 511: result = "Network Authentication Required"
  else: result = ""

const
  httpContinue* = HttpStatusCode(100)
  httpSwitchingProtocols* = HttpStatusCode(101)
  httpProcessing* = HttpStatusCode(102)
  httpEarlyHints* = HttpStatusCode(103)
  httpOk* = HttpStatusCode(200)
  httpCreated* = HttpStatusCode(201)
  httpAccepted* = HttpStatusCode(202)
  httpNonAuthoritativeInformation* = HttpStatusCode(203)
  httpNoContent* = HttpStatusCode(204)
  httpResetContent* = HttpStatusCode(205)
  httpPartialContent* = HttpStatusCode(206)
  httpMultiStatus* = HttpStatusCode(207)
  httpAlreadyReported* = HttpStatusCode(208)
  httpImUsed* = HttpStatusCode(226)
  httpMultipleChoices* = HttpStatusCode(300)
  httpMovedPermanently* = HttpStatusCode(301)
  httpFound* = HttpStatusCode(302)
  httpSeeOther* = HttpStatusCode(303)
  httpNotModified* = HttpStatusCode(304)
  httpUseProxy* = HttpStatusCode(305)
  httpTemporaryRedirect* = HttpStatusCode(307)
  httpPermanentRedirect* = HttpStatusCode(308)
  httpBadRequest* = HttpStatusCode(400)
  httpUnauthorized* = HttpStatusCode(401)
  httpPaymentRequired* = HttpStatusCode(402)
  httpForbidden* = HttpStatusCode(403)
  httpNotFound* = HttpStatusCode(404)
  httpMethodNotAllowed* = HttpStatusCode(405)
  httpNotAcceptable* = HttpStatusCode(406)
  httpProxyAuthenticationRequired* = HttpStatusCode(407)
  httpRequestTimeout* = HttpStatusCode(408)
  httpConflict* = HttpStatusCode(409)
  httpGone* = HttpStatusCode(410)
  httpLengthRequired* = HttpStatusCode(411)
  httpPreconditionFailed* = HttpStatusCode(412)
  httpPayloadTooLarge* = HttpStatusCode(413)
  httpUriTooLong* = HttpStatusCode(414)
  httpUnsupportedMediaType* = HttpStatusCode(415)
  httpRangeNotSatisfiable* = HttpStatusCode(416)
  httpExpectationFailed* = HttpStatusCode(417)
  httpImATeapot* = HttpStatusCode(418)
  httpMisdirectedRequest* = HttpStatusCode(421)
  httpUnprocessableEntity* = HttpStatusCode(422)
  httpLocked* = HttpStatusCode(423)
  httpFailedDependency* = HttpStatusCode(424)
  httpTooEarly* = HttpStatusCode(425)
  httpUpgradeRequired* = HttpStatusCode(426)
  httpPreconditionRequired* = HttpStatusCode(428)
  httpTooManyRequests* = HttpStatusCode(429)
  httpRequestHeaderFieldsTooLarge* = HttpStatusCode(431)
  httpUnavailableForLegalReasons* = HttpStatusCode(451)
  httpInternalServerError* = HttpStatusCode(500)
  httpNotImplemented* = HttpStatusCode(501)
  httpBadGateway* = HttpStatusCode(502)
  httpServiceUnavailable* = HttpStatusCode(503)
  httpGatewayTimeout* = HttpStatusCode(504)
  httpHttpVersionNotSupported* = HttpStatusCode(505)
  httpVariantAlsoNegotiates* = HttpStatusCode(506)
  httpInsufficientStorage* = HttpStatusCode(507)
  httpLoopDetected* = HttpStatusCode(508)
  httpNotExtended* = HttpStatusCode(510)
  httpNetworkAuthenticationRequired* = HttpStatusCode(511)

func asStr*(sc: HttpStatusCode): string =
  ## Port of `StatusCode::as_str`: the three digits, no reason phrase.
  var n = int(uint16(sc))
  result = $n

func `$`*(sc: HttpStatusCode): string =
  ## Port of `Display`: the number plus the canonical reason, or
  ## `<unknown status code>`.
  let reason = canonicalReason(sc)
  if reason.len == 0:
    result = asStr(sc) & " <unknown status code>"
  else:
    result = asStr(sc) & " " & reason

# ---------------------------------------------------------------------------
# HeaderName / HeaderValue
# ---------------------------------------------------------------------------

type
  HttpHeaderName* = distinct string ## A header field name, lowercased.
  HttpHeaderValue* = distinct string ## A header field value, raw bytes.

func isHeaderNameChar*(c: char): bool =
  ## The crate's HEADER_CHARS table: `tchar` (header names are tokens).
  isMethodChar(c)

func headerNameFromString*(s: string; n: out HttpHeaderName): bool =
  ## Port of `HeaderName::from_bytes` — validates the token characters and
  ## lowercases the result (custom names are stored lowercased, exactly as
  ## the crate normalizes them).
  n = HttpHeaderName("")
  if s.len == 0 or s.len > 65535: return false
  for c in s:
    if not isHeaderNameChar(c): return false
  n = HttpHeaderName(toAsciiLower(s))
  result = true

func `==`*(a, b: HttpHeaderName): bool =
  eqlIgnoreCase(string(a), string(b))

func headerNameIs*(n: HttpHeaderName; s: string): bool =
  ## Case-insensitive comparison against a raw string (the crate's
  ## `HeaderName == &str` after normalization).
  eqlIgnoreCase(string(n), s)

func `$`*(n: HttpHeaderName): string = string(n)

func headerValueFromString*(s: string; v: out HttpHeaderValue): bool =
  ## Port of `HeaderValue::from_bytes`: every byte must be HTAB or a
  ## visible ASCII char (`0x20..=0x7E`). The value is kept raw (no
  ## trimming, no obsolete-fold handling — that lives in httparse).
  v = HttpHeaderValue("")
  for c in s:
    let o = ord(c)
    if not (c == '\t' or (o >= 0x20 and o <= 0x7E)): return false
  v = HttpHeaderValue(s)
  result = true

func `==`*(a, b: HttpHeaderValue): bool = string(a) == string(b)
func `$`*(v: HttpHeaderValue): string = string(v)

# The crate's standard header names, in the crate's declaration order.
const
  hdrAccept* = HttpHeaderName("accept")
  hdrAcceptCharset* = HttpHeaderName("accept-charset")
  hdrAcceptEncoding* = HttpHeaderName("accept-encoding")
  hdrAcceptLanguage* = HttpHeaderName("accept-language")
  hdrAcceptRanges* = HttpHeaderName("accept-ranges")
  hdrAccessControlAllowCredentials* =
      HttpHeaderName("access-control-allow-credentials")
  hdrAccessControlAllowHeaders* = HttpHeaderName("access-control-allow-headers")
  hdrAccessControlAllowMethods* = HttpHeaderName("access-control-allow-methods")
  hdrAccessControlAllowOrigin* = HttpHeaderName("access-control-allow-origin")
  hdrAccessControlExposeHeaders* =
      HttpHeaderName("access-control-expose-headers")
  hdrAccessControlMaxAge* = HttpHeaderName("access-control-max-age")
  hdrAccessControlRequestHeaders* =
      HttpHeaderName("access-control-request-headers")
  hdrAccessControlRequestMethod* =
      HttpHeaderName("access-control-request-method")
  hdrAge* = HttpHeaderName("age")
  hdrAllow* = HttpHeaderName("allow")
  hdrAltSvc* = HttpHeaderName("alt-svc")
  hdrAuthorization* = HttpHeaderName("authorization")
  hdrCacheControl* = HttpHeaderName("cache-control")
  hdrCacheStatus* = HttpHeaderName("cache-status")
  hdrCdnCacheControl* = HttpHeaderName("cdn-cache-control")
  hdrConnection* = HttpHeaderName("connection")
  hdrContentDisposition* = HttpHeaderName("content-disposition")
  hdrContentEncoding* = HttpHeaderName("content-encoding")
  hdrContentLanguage* = HttpHeaderName("content-language")
  hdrContentLength* = HttpHeaderName("content-length")
  hdrContentLocation* = HttpHeaderName("content-location")
  hdrContentRange* = HttpHeaderName("content-range")
  hdrContentSecurityPolicy* = HttpHeaderName("content-security-policy")
  hdrContentSecurityPolicyReportOnly* =
      HttpHeaderName("content-security-policy-report-only")
  hdrContentType* = HttpHeaderName("content-type")
  hdrCookie* = HttpHeaderName("cookie")
  hdrDnt* = HttpHeaderName("dnt")
  hdrDate* = HttpHeaderName("date")
  hdrEtag* = HttpHeaderName("etag")
  hdrExpect* = HttpHeaderName("expect")
  hdrExpires* = HttpHeaderName("expires")
  hdrForwarded* = HttpHeaderName("forwarded")
  hdrFrom* = HttpHeaderName("from")
  hdrHost* = HttpHeaderName("host")
  hdrIfMatch* = HttpHeaderName("if-match")
  hdrIfModifiedSince* = HttpHeaderName("if-modified-since")
  hdrIfNoneMatch* = HttpHeaderName("if-none-match")
  hdrIfRange* = HttpHeaderName("if-range")
  hdrIfUnmodifiedSince* = HttpHeaderName("if-unmodified-since")
  hdrLastModified* = HttpHeaderName("last-modified")
  hdrLink* = HttpHeaderName("link")
  hdrLocation* = HttpHeaderName("location")
  hdrMaxForwards* = HttpHeaderName("max-forwards")
  hdrOrigin* = HttpHeaderName("origin")
  hdrPragma* = HttpHeaderName("pragma")
  hdrProxyAuthenticate* = HttpHeaderName("proxy-authenticate")
  hdrProxyAuthorization* = HttpHeaderName("proxy-authorization")
  hdrPublicKeyPins* = HttpHeaderName("public-key-pins")
  hdrPublicKeyPinsReportOnly* = HttpHeaderName("public-key-pins-report-only")
  hdrRange* = HttpHeaderName("range")
  hdrReferer* = HttpHeaderName("referer")
  hdrReferrerPolicy* = HttpHeaderName("referrer-policy")
  hdrRefresh* = HttpHeaderName("refresh")
  hdrRetryAfter* = HttpHeaderName("retry-after")
  hdrSecWebSocketAccept* = HttpHeaderName("sec-websocket-accept")
  hdrSecWebSocketExtensions* = HttpHeaderName("sec-websocket-extensions")
  hdrSecWebSocketKey* = HttpHeaderName("sec-websocket-key")
  hdrSecWebSocketProtocol* = HttpHeaderName("sec-websocket-protocol")
  hdrSecWebSocketVersion* = HttpHeaderName("sec-websocket-version")
  hdrServer* = HttpHeaderName("server")
  hdrSetCookie* = HttpHeaderName("set-cookie")
  hdrStrictTransportSecurity* = HttpHeaderName("strict-transport-security")
  hdrTe* = HttpHeaderName("te")
  hdrTrailer* = HttpHeaderName("trailer")
  hdrTransferEncoding* = HttpHeaderName("transfer-encoding")
  hdrUserAgent* = HttpHeaderName("user-agent")
  hdrUpgrade* = HttpHeaderName("upgrade")
  hdrUpgradeInsecureRequests* = HttpHeaderName("upgrade-insecure-requests")
  hdrVary* = HttpHeaderName("vary")
  hdrVia* = HttpHeaderName("via")
  hdrWarning* = HttpHeaderName("warning")
  hdrWwwAuthenticate* = HttpHeaderName("www-authenticate")
  hdrXContentTypeOptions* = HttpHeaderName("x-content-type-options")
  hdrXDnsPrefetchControl* = HttpHeaderName("x-dns-prefetch-control")
  hdrXFrameOptions* = HttpHeaderName("x-frame-options")
  hdrXXssProtection* = HttpHeaderName("x-xss-protection")

# ---------------------------------------------------------------------------
# Uri
# ---------------------------------------------------------------------------

type
  Uri* = object ## The URI component of a request.
    ## ```text
    ## abc://username:password@example.com:123/path/data?key=value#fragid1
    ## |-|   |-------------------------------||--------| |-------------|
    ## scheme          authority                 path        query
    ## ```
    ##
    ## `scheme`/`authority` are `""` when absent (an origin-form URI);
    ## `pathQuery` holds the path-and-query with any fragment truncated
    ## (the crate drops fragments too); `queryIdx` is the index of the `?`
    ## in `pathQuery`, or -1 when there is no query.
    scheme*: string
    authority*: string
    pathQuery*: string
    queryIdx*: int

const
  uriMaxLen* = 65534    ## The crate's `MAX_LEN` (`u16::MAX - 1`).
  maxSchemeLen* = 64    ## The crate's `MAX_SCHEME_LEN`.
  maxColons* = 8        ## The crate's `MAX_COLONS`.

func initUri*(): Uri =
  ## The crate's `Default`: the URI `/`.
  result = Uri(scheme: "", authority: "", pathQuery: "/", queryIdx: -1)

# --- character classes (the crate's URI_CHARS / AUTHORITY_MAP / SCHEME_CHARS /
# --- PATH_MAP / QUERY_MAP, expressed as classifiers) -----------------------

func isUriChar*(c: char): bool =
  ## The crate's URI_CHARS table: `!#$&'()*+,-./0-9:;=?@A-Z[]_a-z~`.
  c in {'!', '#', '$', '&', '\'', '(', ')', '*', '+', ',', '-', '.', '/',
        '0'..'9', ':', ';', '=', '?', '@'} or
    c in 'A'..'Z' or c in 'a'..'z' or c in {'[', ']', '_', '~'}

func isSchemeChar*(c: char): bool =
  ## The crate's SCHEME_CHARS table: ALPHA / DIGIT / `+` / `-` / `.` / `~`
  ## (the `:` entry is only used to find the scheme's end).
  c in 'A'..'Z' or c in 'a'..'z' or c in '0'..'9' or
    c in {'+', '-', '.', '~'}

func isPathChar*(c: char): bool =
  ## The crate's PATH_MAP VALID class: the WHATWG path set — bytes that need
  ## no percent-encoding, plus `"`, `{`, `}` (accepted for parity with
  ## clients that send them raw). `<`, `>` and `` ` `` must be escaped.
  let o = ord(c)
  result = (o >= 0x21 and o <= 0x7E) and c != '<' and c != '>' and c != '`'

func isQueryChar*(c: char): bool =
  ## The crate's QUERY_MAP VALID class: the WHATWG query set.
  let o = ord(c)
  o == 0x21 or (o >= 0x24 and o <= 0x3B) or o == 0x3D or
    (o >= 0x3F and o <= 0x7E)

type
  AuthErr* = enum ## Why an authority failed validation (crate's AuthorityError).
    aeEmpty
    aeInvalidUriChar
    aeInvalidAuthority
    aeTooManyColons
    aeMismatchedBrackets
    aeInvalidBracketUsage
    aeEmptyAfterAt
    aeInvalidPercent

func authorityClass(b: char): char =
  ## The crate's AUTHORITY_MAP entry for `b`: a byte that is special in an
  ## authority maps to itself; plain host/userinfo bytes map to `P`;
  ## everything else (`%`, obs-text, controls...) maps to `'\0'`.
  case b
  of '/', '?', '#', ':', '[', ']', '@': result = b
  of '!', '$', '&', '\'', '(', ')', '*', '+', ',', '-', '.', ';', '=',
     '0'..'9', 'A'..'Z', '_', 'a'..'z', '~': result = 'P'
  else: result = '\0'

func parseAuthorityPart(s: string; start: int; endPos: var int): bool =
  ## Port of `validate_authority_bytes` + `Authority::parse`: validates the
  ## authority starting at `start`; on success `endPos` is where it ends
  ## (the first `/?#`, or the end of the string). Any error → `false`.
  let hi = s.len - 1
  if start > hi: return false
  var colonCnt = 0
  var startBracket = false
  var endBracket = false
  var hasPercent = false
  var theEnd = -1
  var atSignPos = -1
  var i = start
  while i < s.len:
    let b = s[i]
    let ch = authorityClass(b)
    if ch == 'P':
      inc i
      continue
    if ch == '/' or ch == '?' or ch == '#':
      theEnd = i
      break
    if ch == '\0':
      if b == '%': hasPercent = true
      else: return false
    elif ch == ':':
      if colonCnt >= maxColons: return false
      inc colonCnt
    elif ch == '[':
      if hasPercent or startBracket: return false
      startBracket = true
    elif ch == ']':
      if not startBracket or endBracket: return false
      endBracket = true
      colonCnt = 0
      hasPercent = false
    elif ch == '@':
      atSignPos = i
      colonCnt = 0
      hasPercent = false
    inc i
  if theEnd == -1: theEnd = s.len
  if startBracket != endBracket: return false
  if colonCnt > 1: return false
  if theEnd > 0 and atSignPos == theEnd - 1: return false
  if hasPercent: return false
  endPos = theEnd
  result = true

# --- PathAndQuery scanning (port of scan_path_and_query) -------------------

func scanPathAndQuery(s: string; queryIdx: var int; pathEnd: var int): bool =
  ## Scans `s` as a path-and-query. On success `queryIdx` is the index of
  ## the `?` (-1 when absent) and `pathEnd` the truncated length (any
  ## fragment cut off). Returns false on invalid characters / UTF-8.
  queryIdx = -1
  pathEnd = s.len
  if s.len == 0: return false
  if s.len > uriMaxLen: return false
  if s.len == 1 and s[0] == '*': return true
  if not (s[0] == '/' or s[0] == '?' or s[0] == '#'):
    return false
  var i = 0
  var sawHigh = false
  while i < s.len:
    let c = s[i]
    if c == '?':
      queryIdx = i
      inc i
      break
    if c == '#':
      pathEnd = i
      break
    if ord(c) >= 0x80:
      sawHigh = true
    elif not isPathChar(c):
      return false
    inc i
  if queryIdx >= 0:
    while i < s.len:
      let c = s[i]
      if c == '#':
        pathEnd = i
        break
      if ord(c) >= 0x80:
        sawHigh = true
      elif not isQueryChar(c):
        return false
      inc i
  if sawHigh:
    if validateUtf8(s.substr(0, pathEnd - 1)) != -1:
      return false
  result = true

func parsePathAndQuery(s: string; pq: var string; queryIdx: var int): bool =
  ## Port of `PathAndQuery::from_shared` for the whole string `s`.
  var qIdx = -1
  var pathEnd = 0
  if not scanPathAndQuery(s, qIdx, pathEnd): return false
  if pathEnd == s.len:
    pq = s
  else:
    pq = s.substr(0, pathEnd - 1)
  queryIdx = qIdx
  result = true

# --- Scheme detection (port of Scheme2::parse) ------------------------------

type
  SchemeKind* = enum ## What `Scheme2::parse` found at the front of a URI.
    skNone      ## No scheme: the input is authority- or origin-form.
    skHttp      ## The standard `http` scheme.
    skHttps     ## The standard `https` scheme.
    skOther     ## A custom scheme; `skIdx` is the offset of its `:`.

func scheme2Parse(s: string; sk: var SchemeKind; skIdx: var int): bool =
  ## Port of `Scheme2::parse`. On `false` the scheme is invalid (`SchemeTooLong`).
  sk = skNone
  skIdx = -1
  if s.len >= 7 and eqlIgnoreCase(s.substr(0, 6), "http://"):
    sk = skHttp
    return true
  if s.len >= 8 and eqlIgnoreCase(s.substr(0, 7), "https://"):
    sk = skHttps
    return true
  if s.len > 3:
    for i in 0 ..< s.len:
      let b = s[i]
      if b == ':':
        if s.len < i + 3: break
        if s.substr(i + 1, i + 2) != "//": break
        if i > maxSchemeLen: return false
        sk = skOther
        skIdx = i
        return true
      elif not isSchemeChar(b):
        break
  result = true

# --- Uri parse (port of Uri::from_shared / parse_full) ---------------------

proc parseUri*(s: string; u: out Uri): bool =
  ## Port of `Uri::from_shared`. Accepts origin-form (`/path?query`),
  ## asterisk-form (`*`), authority-form (`host:port`) and absolute-form
  ## (`scheme://authority/path?query`) URIs. Fragments are parsed and
  ## dropped (they do not survive a round-trip, as in the crate). Returns
  ## false on any invalid input; `u` is left as `/` in that case.
  u = initUri()
  if s.len > uriMaxLen: return false
  if s.len == 0: return false
  if s.len == 1:
    if s[0] == '/':
      u.pathQuery = "/"
      return true
    if s[0] == '*':
      u.pathQuery = "*"
      return true
    var endPos = 0
    if not parseAuthorityPart(s, 0, endPos): return false
    if endPos != s.len: return false
    u.authority = s
    u.pathQuery = ""   # crate's PathAndQuery::empty()
    return true
  if s[0] == '/':
    var pq = ""
    var qIdx = -1
    if not parsePathAndQuery(s, pq, qIdx): return false
    u.pathQuery = pq
    u.queryIdx = qIdx
    return true
  # parse_full
  var sk = skNone
  var skIdx = -1
  if not scheme2Parse(s, sk, skIdx): return false
  var rest = ""
  var scheme = ""
  if sk == skHttp:
    scheme = "http"
    rest = s.substr(7)
  elif sk == skHttps:
    scheme = "https"
    rest = s.substr(8)
  elif sk == skOther:
    scheme = s.substr(0, skIdx - 1)
    rest = s.substr(skIdx + 3)
  else:
    rest = s
  var endPos = 0
  if not parseAuthorityPart(rest, 0, endPos): return false
  if sk == skNone:
    if endPos != rest.len: return false
    u.authority = rest
    u.pathQuery = ""   # crate's PathAndQuery::empty(): path() == ""
    return true
  if endPos == 0: return false
  u.scheme = scheme
  u.authority = rest.substr(0, endPos - 1)
  let tail = rest.substr(endPos)
  if tail.len == 0:
    u.pathQuery = "/"
    return true
  var pq = ""
  var qIdx = -1
  if not parsePathAndQuery(tail, pq, qIdx): return false
  u.pathQuery = pq
  u.queryIdx = qIdx
  result = true

# --- Uri accessors (ports of the crate's getters) ---------------------------

func hasScheme*(u: Uri): bool = u.scheme.len > 0

func schemeStr*(u: Uri): string =
  ## `uri.scheme_str()`: "" when the URI is not absolute.
  result = u.scheme

func hasAuthority*(u: Uri): bool = u.authority.len > 0

func authorityStr*(u: Uri): string =
  ## `uri.authority().map(|a| a.as_str())`: "" when absent.
  result = u.authority

func host*(u: Uri): string =
  ## Port of `uri.host()`: the host part of the authority — after any
  ## userinfo (`user:pass@`), including IPv6 `[]` literals, without the
  ## port. "" when the URI has no authority.
  result = ""
  if u.authority.len == 0: return
  # after the last '@'
  var at = -1
  for i in countdown(u.authority.len - 1, 0):
    if u.authority[i] == '@':
      at = i
      break
  let hostPort = if at >= 0: u.authority.substr(at + 1) else: u.authority
  if hostPort.len == 0: return
  if hostPort[0] == '[':
    var close = -1
    for i in 0 ..< hostPort.len:
      if hostPort[i] == ']':
        close = i
        break
    if close >= 0:
      result = hostPort.substr(0, close)
    else:
      result = hostPort
  else:
    var colon = -1
    for i in 0 ..< hostPort.len:
      if hostPort[i] == ':':
        colon = i
        break
    if colon >= 0:
      result = hostPort.substr(0, colon - 1)
    else:
      result = hostPort

func hasPort*(u: Uri): bool =
  ## `uri.port().is_some()`.
  if u.authority.len == 0: return false
  var colon = -1
  for i in countdown(u.authority.len - 1, 0):
    if u.authority[i] == ':':
      colon = i
      break
  if colon < 0: return false
  let digits = u.authority.substr(colon + 1)
  if digits.len == 0 or digits.len > 5: return false
  var v = 0
  for c in digits:
    if c < '0' or c > '9': return false
    v = v * 10 + (ord(c) - ord('0'))
  result = v <= 65535

func portU16*(u: Uri): uint16 =
  ## `uri.port_u16()`: the port number; 0 when there is none.
  if not hasPort(u): return 0'u16
  var colon = -1
  for i in countdown(u.authority.len - 1, 0):
    if u.authority[i] == ':':
      colon = i
      break
  var v = 0
  for c in u.authority.substr(colon + 1):
    v = v * 10 + (ord(c) - ord('0'))
  result = uint16(v)

func path*(u: Uri): string =
  ## Port of `uri.path()`: "" for authority-only URIs, `/` when the path
  ## portion is empty but present, `*` for the asterisk-form.
  if u.pathQuery.len == 0:
    if u.scheme.len > 0: return "/"
    return ""
  var raw = ""
  if u.queryIdx < 0:
    raw = u.pathQuery
  elif u.queryIdx > 0:
    raw = u.pathQuery.substr(0, u.queryIdx - 1)
  else:
    raw = ""          # the query starts at index 0: empty path portion
  if raw.len == 0:
    return "/"
  result = raw

func hasQuery*(u: Uri): bool = u.queryIdx >= 0

func queryStr*(u: Uri): string =
  ## `uri.query()`: the bytes after the `?` (possibly empty); only
  ## meaningful when `hasQuery`.
  if u.queryIdx < 0: return ""
  result = u.pathQuery.substr(u.queryIdx + 1)

func pathAndQuery*(u: Uri): string =
  ## Port of `PathAndQuery::as_str`: the path plus `?query`; the empty
  ## path-and-query renders as `/`, and so does a query without a path
  ## (`?q` → `/?q`, matching the crate's Display of an empty path portion).
  if u.pathQuery.len == 0: return "/"
  if u.pathQuery[0] == '?': return "/" & u.pathQuery
  result = u.pathQuery

func hasPath*(u: Uri): bool =
  u.pathQuery.len > 0 or u.scheme.len > 0

func `==`*(a, b: Uri): bool =
  ## Port of `PartialEq for Uri`: scheme (case-insensitive), authority
  ## (case-insensitive), path and query (byte-exact).
  if not eqlIgnoreCase(a.scheme, b.scheme): return false
  if not eqlIgnoreCase(a.authority, b.authority): return false
  if path(a) != path(b): return false
  if hasQuery(a) != hasQuery(b): return false
  if hasQuery(a) and queryStr(a) != queryStr(b): return false
  result = true

func `==`*(u: Uri; s: string): bool =
  ## Port of `PartialEq<str> for Uri` — lenient about elided components
  ## (an absolute URI equals the string without its trailing `/` etc.).
  var other = s
  var absolute = false
  if u.scheme.len > 0:
    absolute = true
    if other.len < u.scheme.len + 3: return false
    if not eqlIgnoreCase(u.scheme, other.substr(0, u.scheme.len - 1)):
      return false
    other = other.substr(u.scheme.len)
    if other.len < 3: return false
    if other.substr(0, 2) != "://": return false
    other = other.substr(3)
  if u.authority.len > 0:
    absolute = true
    if other.len < u.authority.len: return false
    if not eqlIgnoreCase(u.authority, other.substr(0, u.authority.len - 1)):
      return false
    other = other.substr(u.authority.len)
  let p = path(u)
  if p.len > 0:
    if other.len < p.len or other.substr(0, p.len - 1) != p:
      if absolute and p == "/":
        discard # the path of an absolute URI may be elided entirely
      else:
        return false
    else:
      other = other.substr(p.len)
  if hasQuery(u):
    let q = queryStr(u)
    if other.len == 0: return q.len == 0
    if other[0] != '?': return false
    other = other.substr(1)
    if other.len < q.len: return false
    if other.substr(0, q.len - 1) != q: return false
    other = other.substr(q.len)
  result = other.len == 0 or other[0] == '#'

func `$`*(u: Uri): string =
  ## Port of `Display for Uri`: scheme, authority, path (an asterisk path
  ## is skipped when an authority is present — RFC 9112 3.2.4), `?query`.
  result = ""
  if u.scheme.len > 0:
    result.add u.scheme
    result.add "://"
  result.add u.authority
  if u.authority.len == 0 or path(u) != "*":
    result.add path(u)
  if hasQuery(u):
    result.add '?'
    result.add queryStr(u)
