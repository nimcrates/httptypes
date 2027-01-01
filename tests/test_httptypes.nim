## Tests for httptypes, porting the `http` crate's own test vectors:
## method.rs, status.rs + tests/status_code.rs, header name tests, and the
## URI tables from src/uri/tests.rs.
import std/[syncio, assertions]
import httptypes

proc checkUri(s: string; scheme, authority, host, pth: string; hasQ: bool;
              q: string; port: uint16; alts: seq[string]) =
  var u: Uri
  assert parseUri(s, u), "failed to parse: " & s
  assert u.scheme == scheme, s & ": scheme " & u.scheme
  assert u.authority == authority, s & ": authority " & u.authority
  assert host(u) == host, s & ": host " & host(u)
  assert path(u) == pth, s & ": path " & path(u)
  assert u.hasQuery == hasQ, s & ": hasQuery"
  assert queryStr(u) == q, s & ": query " & queryStr(u)
  assert portU16(u) == port, s & ": port"
  # round trips: the crate checks `uri == orig_str` and `to_string` reparse
  assert u == s, s & ": partial eq to original str"
  let s2 = $u
  var u2: Uri
  assert parseUri(s2, u2), "to_string output parses again: " & s2
  assert u2 == s, s & ": round trip still equals original str"
  for alt in alts:
    var ua: Uri
    assert parseUri(alt, ua), "alt parse: " & alt
    assert u == ua, s & " == alt " & alt
  assert u == u, s & ": clones are equal"

proc main =
  # ---- Method (crate: method.rs tests) ---------------------------------
  var m: HttpMethod
  assert methodFromString("GET", m) and m == httpGet
  assert methodToString(httpGet) == "GET"
  assert methodToString(httpPost) == "POST"
  assert methodFromString("WOW", m) and methodToString(m) == "WOW"
  assert methodFromString("wOw!!", m) and methodToString(m) == "wOw!!"
  let longMethod = "This_is_a_very_long_method.It_is_valid_but_unlikely."
  assert methodFromString(longMethod, m) and methodToString(m) == longMethod
  assert not methodFromString("", m)
  assert not methodFromString("\x10", m)
  assert not methodFromString("\xc0", m)
  # every valid method character round-trips (crate: test_extension_method_chars)
  const validChars = "!#$%&'*+-.^_`|~0123456789" &
    "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz"
  for c in validChars:
    assert methodFromString($c, m) and methodToString(m) == $c
  # methods are case-sensitive: "get" is an extension, not GET
  assert methodFromString("get", m) and m != httpGet
  # is_safe / is_idempotent (crate: test_is_idempotent)
  assert isIdempotent(httpOptions)
  assert isIdempotent(httpGet)
  assert isIdempotent(httpPut)
  assert isIdempotent(httpDelete)
  assert isIdempotent(httpHead)
  assert isIdempotent(httpTrace)
  assert isIdempotent(httpQuery)
  assert not isIdempotent(httpPost)
  assert not isIdempotent(httpConnect)
  assert not isIdempotent(httpPatch)
  assert isSafe(httpGet) and not isSafe(httpPost)

  # ---- Version ----------------------------------------------------------
  assert $http11 == "HTTP/1.1"
  assert $http09 == "HTTP/0.9"
  assert $http2 == "HTTP/2.0"
  assert $http3 == "HTTP/3.0"
  assert http11 != http2
  assert versionMajor(http2) == 2 and versionMinor(http11) == 1

  # ---- StatusCode (crate: tests/status_code.rs) -------------------------
  var sc: HttpStatusCode
  for ok in ["100", "101", "199", "200", "250", "299", "321", "399", "499",
             "599", "600", "999"]:
    assert statusCodeFromString(ok, sc), ok
  for bad in ["0", "00", "10", "40", "99", "000", "010", "099", "1000", "1999"]:
    assert not statusCodeFromString(bad, sc), bad
  var n = 100'u16
  while n <= 999'u16:  # crate: roundtrip
    assert statusCodeFromU16(n, sc)
    assert asU16(sc) == n
    var s = ""
    s.add $n
    assert statusCodeFromString(s, sc) and asU16(sc) == n
    inc n
  # the crate's doc examples
  assert statusCodeFromU16(200'u16, sc) and sc == httpOk
  assert asU16(httpNotFound) == 404
  assert isSuccess(httpOk)
  assert isInformational(httpContinue)
  assert isInformational(HttpStatusCode(199))
  assert not isInformational(httpOk)
  assert isSuccess(HttpStatusCode(299))
  assert not isSuccess(HttpStatusCode(199))
  assert not isSuccess(HttpStatusCode(300))
  assert isRedirection(httpMultipleChoices)
  assert isRedirection(HttpStatusCode(399))
  assert not isRedirection(HttpStatusCode(299))
  assert not isRedirection(httpBadRequest)
  assert isClientError(httpBadRequest)
  assert isClientError(HttpStatusCode(499))
  assert not isClientError(HttpStatusCode(399))
  assert not isClientError(httpInternalServerError)
  assert isServerError(httpInternalServerError)
  assert isServerError(HttpStatusCode(599))
  assert not isServerError(HttpStatusCode(499))
  assert not isServerError(HttpStatusCode(600))
  # canonical reasons (the crate's full table)
  assert canonicalReason(httpOk) == "OK"
  assert canonicalReason(httpNotFound) == "Not Found"
  assert canonicalReason(httpImATeapot) == "I'm a teapot"
  assert canonicalReason(httpNonAuthoritativeInformation) ==
      "Non Authoritative Information"
  assert canonicalReason(httpUnavailableForLegalReasons) ==
      "Unavailable For Legal Reasons"
  assert canonicalReason(HttpStatusCode(599)) == ""
  assert asStr(httpOk) == "200"
  assert $httpOk == "200 OK"
  assert $HttpStatusCode(999) == "999 <unknown status code>"

  # ---- HeaderName / HeaderValue -----------------------------------------
  var hn: HttpHeaderName
  assert headerNameFromString("Accept", hn) and hn == hdrAccept
  assert headerNameFromString("CONTENT-LENGTH", hn) and hn == hdrContentLength
  assert headerNameFromString("custom-header", hn) and
      headerNameIs(hn, "Custom-Header")
  assert not headerNameFromString("", hn)
  assert not headerNameFromString("content{}{}length", hn)
  assert headerNameIs(hdrContentType, "content-type")
  assert $hdrUserAgent == "user-agent"
  var hv: HttpHeaderValue
  assert headerValueFromString("text/html", hv)
  assert not headerValueFromString("bad\x7fvalue", hv)

  # ---- Uri: the crate's test_parse tables (src/uri/tests.rs) -------------
  checkUri("/some/path/here?and=then&hello#and-bye", "", "", "",
           "/some/path/here", true, "and=then&hello", 0, @[])
  checkUri("http://127.0.0.1:61761/chunks", "http", "127.0.0.1:61761",
           "127.0.0.1", "/chunks", false, "", 61761, @[])
  checkUri("https://127.0.0.1:61761", "https", "127.0.0.1:61761",
           "127.0.0.1", "/", false, "", 61761, @["https://127.0.0.1:61761/"])
  checkUri("*", "", "", "", "*", false, "", 0, @[])
  checkUri("localhost", "", "localhost", "localhost", "", false, "", 0,
           @["LOCALHOST", "LocaLHOSt"])
  checkUri("S", "", "S", "S", "", false, "", 0, @[])
  checkUri("localhost:3000", "", "localhost:3000", "localhost", "", false, "",
           3000, @["localhosT:3000"])
  checkUri("http://127.0.0.1:80", "http", "127.0.0.1:80", "127.0.0.1", "/",
           false, "", 80, @["http://127.0.0.1:80/"])
  checkUri("http://127.0.0.1/#?", "http", "127.0.0.1", "127.0.0.1", "/",
           false, "", 0, @[])
  checkUri("http://127.0.0.1/path?", "http", "127.0.0.1", "127.0.0.1",
           "/path", true, "", 0, @[])
  checkUri("http://127.0.0.1?foo=bar", "http", "127.0.0.1", "127.0.0.1", "/",
           true, "foo=bar", 0, @[])
  checkUri("http://127.0.0.1#foo/bar", "http", "127.0.0.1", "127.0.0.1", "/",
           false, "", 0, @[])
  checkUri("http://127.0.0.1#foo?bar", "http", "127.0.0.1", "127.0.0.1", "/",
           false, "", 0, @[])
  checkUri("http://a:b@127.0.0.1:1234/", "http", "a:b@127.0.0.1:1234",
           "127.0.0.1", "/", false, "", 1234, @[])
  checkUri("http://a:b@127.0.0.1/", "http", "a:b@127.0.0.1", "127.0.0.1", "/",
           false, "", 0, @[])
  checkUri("http://a@127.0.0.1/", "http", "a@127.0.0.1", "127.0.0.1", "/",
           false, "", 0, @[])
  checkUri("user@localhost:3000", "", "user@localhost:3000", "localhost", "",
           false, "", 3000, @[])
  checkUri("user:pass@localhost:3000", "", "user:pass@localhost:3000",
           "localhost", "", false, "", 3000, @[])
  checkUri("http://[2001:0db8:85a3:0000:0000:8a2e:0370:7334]/", "http",
           "[2001:0db8:85a3:0000:0000:8a2e:0370:7334]",
           "[2001:0db8:85a3:0000:0000:8a2e:0370:7334]", "/", false, "", 0, @[])
  checkUri("http://[::1]/", "http", "[::1]", "[::1]", "/", false, "", 0, @[])
  checkUri("http://[::]/", "http", "[::]", "[::]", "/", false, "", 0, @[])
  checkUri("http://[2001:db8::2:1]/", "http", "[2001:db8::2:1]",
           "[2001:db8::2:1]", "/", false, "", 0, @[])
  checkUri("http://[2001:0db8:85a3:0000:0000:8a2e:0370:7334]:8008/", "http",
           "[2001:0db8:85a3:0000:0000:8a2e:0370:7334]:8008",
           "[2001:0db8:85a3:0000:0000:8a2e:0370:7334]", "/", false, "", 8008,
           @[])
  checkUri("/echo/abcdefgh_i-j%20/abcdefg_i-j%20478", "", "", "",
           "/echo/abcdefgh_i-j%20/abcdefg_i-j%20478", false, "", 0, @[])
  checkUri("/foo=bar|baz\\^~%", "", "", "", "/foo=bar|baz\\^~%", false, "", 0,
           @[])
  checkUri("/?foo={bar|baz}\\^`", "", "", "", "/", true,
           "foo={bar|baz}\\^`", 0, @[])
  # path_and_query string (crate: test_uri_to_path_and_query)
  const pqInputs = ["/", "/foo?bar", "/foo?bar#nope", "*"]
  const pqWants = ["/", "/foo?bar", "/foo?bar", "*"]
  for i in 0 ..< pqInputs.len:
    var u: Uri
    assert parseUri(pqInputs[i], u)
    assert pathAndQuery(u) == pqWants[i], pqInputs[i]
  var uh: Uri
  for s in ["http://hyper.rs", "http://hyper.rs/"]:
    assert parseUri(s, uh)
    assert pathAndQuery(uh) == "/", s
  assert parseUri("http://hyper.rs?query", uh)
  assert pathAndQuery(uh) == "/?query"
  # crate: test_partial_eq_path_with_terminating_questionmark
  var u: Uri
  assert parseUri("/path?", u)
  assert u == "/path"

  # ---- Uri error cases (crate: test_uri_parse_error) --------------------
  for bad in ["http://", "htt:p//host", "hyper.rs/", "hyper.rs?key=val",
              "?key=val", "localhost/", "localhost?key=val", "\x00",
              "http://[::1", "http://::1]", "localhost:8080:3030", "@",
              "http://username:password@/wut", "/?foo\rbar", "/?foo\nbar",
              "/?<", "/?>"]:
    var ub: Uri
    assert not parseUri(bad, ub), "should fail: " & bad

  echo "httptypes: all tests passed"

main()
