# dj_sona_mobile web wrapper

An Express app that does two jobs:

1. Serves the Flutter web build from `public/` at `/`, with an SPA fallback so
   Flutter's path-based deep links resolve.
2. Proxies the app's outbound HTTP through `/api/*`, so the browser talks to
   one origin and CORS never enters the picture.

## Why the route table is fixed

There is no client-controlled destination. A request to `/api/youtube/results`
can only ever reach `https://www.youtube.com/results`. The server holds a
committed name-to-origin map, so server-side request forgery is *structurally*
impossible rather than filtered — no request can point the server at
`169.254.169.254`, at RFC1918 space, or at a third-party API using the
server's IP.

Adding a destination is a code change in `src/config.js` that goes through
review. It is never something a request can ask for.

| Prefix | Origin | Used by |
| --- | --- | --- |
| `/api/youtube` | `https://www.youtube.com` | `AppConstants.kYouTubeBasePath` |
| `/api/spotify` | `https://open.spotify.com` | `spotify_webview_api_provider.dart` |
| `/api/googlevideo` | `https://redirector.googlevideo.com` | signed audio streams — downloads and playback |
| `/api/accounts-spotify` | `https://accounts.spotify.com` | reserved for the OAuth token flow |

### Why one media route covers every download

Signed audio comes from a rotating pool of CDN nodes —
`rr7---sn-5uh5o-f5f6.googlevideo.com`, `rr4---sn-5uh5o-f5f6.…` — whose names
cannot be enumerated, so an exact-origin table looks like it cannot cover them.
It can. **The signature is bound to the video, not to the node:** the same signed
path returns the same bytes from any googlevideo host. Verified against a live
manifest — the node YouTube handed out and `redirector.googlevideo.com` both
answered `206` with an identical `content-range: bytes 0-1023/3433755`.

So the client drops the dynamic node name and every download is addressed to one
fixed destination. The property above is preserved: nothing a request says can
move that origin. The host is matched by *suffix* (`.googlevideo.com`), and the
leading dot is what makes it safe — a bare apex, or a lookalike such as
`googlevideo.com.evil.example`, is not claimed.

### Redirects are followed here, not in the browser

`redirector.googlevideo.com` does not serve bytes. It answers `302` and points at
a specific CDN node — `rr1---sn-5uh5o-f5fk.googlevideo.com` in the observed case.
Forward that `302` and the browser's `fetch` chases it, landing on a host that
sends no `Access-Control-Allow-Origin`:

```
Access to fetch at 'https://rr1---sn-….googlevideo.com/videoplayback?…'
(redirected from 'http://localhost:8099/api/googlevideo/videoplayback?…')
has been blocked by CORS policy: … No 'Access-Control-Allow-Origin' header
is present on the requested resource.
```

The download dies before a byte arrives, and the error names a host the app never
asked for. The Dart rewriter cannot catch it either: it only rewrites URLs it is
*handed*, and a redirect target never reaches it. So the proxy follows the hop
itself and returns one response from its own origin. The browser never sees a
`3xx`.

Following a redirect hands the choice of destination to the upstream, which is
the one thing the route table exists to prevent, so it is bounded by the route's
`redirectScope` — the same suffix the client claims hosts with
(`kMediaHostSuffix`), so a redirect cannot move the route off `googlevideo.com`.
A redirect leaving the scope is refused with a `502` naming the host and the
config key to change, rather than passed on. The scheme is checked as well: a
`302` that downgrades https to http is refused even when the host is in scope.

The scope belongs to the route and is re-checked on every hop, not inherited from
the host currently being used, so a chain has to stay inside it throughout.

Two further bounds:

- **`MAX_REDIRECTS` (5).** An origin that redirects to itself would otherwise
  hold a client connection and an upstream socket on every lap, forever.
- **`location` is never re-emitted on a `3xx` the proxy did not follow.** A
  browser that saw it would make the request the proxy just declined.

## Behaviour worth knowing

- **Responses stream, requests are buffered.** The response is piped, so a
  multi-megabyte audio file passes through without being held in memory — this
  matters, a buffered response would blow the response limit on Vercel. The
  request body *is* read into memory first, because a redirect has to be
  replayable and the first attempt consumes the stream. Nothing in `lib/`
  uploads, and on web the Dart side already holds the whole body
  (`ProxyHttpClient._sendRewritten` reads `request.bodyBytes`).
- **No body parser is registered.** Content is never interpreted, so
  `content-type` reaches the upstream unmodified for any type, including
  multipart. `content-length` is recomputed from the buffered bytes, and omitted
  entirely when there is no body — a spurious `content-length: 0` on a bodyless
  request is what YouTube's endpoint rejects.
- **CORS headers are applied to every response**, including 404s and 502s. A
  proxy that only sets them on success turns a backend failure into an opaque
  "blocked by CORS" error instead of a readable status code.
- **`Vary` is merged, not overwritten.** The upstream sends its own `Vary`;
  replacing it would drop `Origin` and let a shared cache serve one origin's
  CORS decision to another.
- **Hop-by-hop headers are stripped** (RFC 9110 §7.6.1) and `host` is rewritten
  to the upstream, otherwise a stale `transfer-encoding` frames the body wrong
  and `host` misroutes the request.

## Running locally

```bash
cd server
npm install
npm run sync:public   # copies ../build/web into public/
npm start             # http://localhost:8099
```

`PORT`, `CORS_ORIGINS` and `UPSTREAM_TIMEOUT_MS` are read from the environment.
`CORS_ORIGINS` is a comma-separated allowlist; unset means any origin is
accepted, which is the right default for a wrapper whose job is to be called
from whatever origin the browser is on.

## Deploying to Vercel

`vercel.json` sets `outputDirectory: "public"` — the `public` property is no
longer supported — and rewrites `/api/(.*)` to the `api/index.js` handler. The
Express app is exported directly as a serverless function because an Express
app *is* a `(req, res)` handler; `api/index.js` never calls `listen()`.

The build command runs `npm run sync:public`, so `public/` must exist by then.
Either commit the Flutter web build, or run `flutter build web` in the build
command before the sync.

**Verify the rewrite on first deploy.** Static output plus a function in the
same project is a supported shape, but it is the one part of this setup that
cannot be checked without an actual deployment. If `/api/*` comes back 404
after deploying, drop `outputDirectory` and `rewrites` entirely and let the
Express app serve everything — it already serves both `/` and `/api/*`, at the
cost of every page load becoming a function invocation instead of a CDN hit.

## Flutter side

`lib/services/api/web_proxy.dart` mirrors the table above and is the Dart half of
this arrangement. `lib/services/api/api_service.dart` is its only consumer, and
both `get` and `post` resolve their URL through a single `_resolveUrl` gated on
`kIsWeb` — so native keeps talking to YouTube and Spotify directly, unchanged.

- **Scheme-less paths** — `SearchApiProvider`'s `"results"` and `"watch"` — get
  `basePath` prepended. On web that is the YouTube prefix, *looked up* from
  `AppConstants.youtubeBasePath` rather than restated, so the Dart table and
  `src/config.js` cannot drift apart.
- **Absolute URLs** are offered to the table. One naming a routed origin is
  rewritten to that route's prefix. This is what covers the Spotify webview
  provider's runtime-captured `_requestPath` and its scraped `webPlayerJSUrl`,
  neither of which knows the proxy exists.
- **Anything else is returned untouched.** Origins are compared exactly, so
  `https://www.youtube.com.evil.example` is not proxied, and the deprecated
  `api.spotify.com` URLs — which have no route — pass through rather than being
  silently misrouted. Hosts under `.googlevideo.com` are the one exception to
  exact matching; see *Why one media route covers every download* above.
- The remainder after the origin is copied verbatim, never rebuilt from
  `Uri.path`/`Uri.query`, so signed query parameters are not re-encoded.
- `ApiService.resolveExternalUri` is the entry point for a caller that already
  holds an absolute URL rather than a path — the downloader's signed stream
  address. It applies the same table, and `resolveExternalUrl` is the only place
  the `kIsWeb` decision is made.

`test/web_proxy_test.dart` covers the rewriting, including the cases above.

### Pointing at a proxy on another port

The prefixes are relative by default, which means same origin — correct when the
wrapper serves the app, and that is what `npm run sync:public` + `npm start`
produces. `flutter run -d chrome` serves from the dev server instead, so pass the
proxy's origin explicitly or every `/api/...` call would hit the dev server:

```bash
flutter run -d chrome --dart-define=API_PROXY_ORIGIN=http://localhost:8099
```

### Request shaping: two headers the proxy must not pass through blindly

Verified against live YouTube from this machine, same payload and same IP, direct
versus proxied:

| What the proxy sends upstream | `youtubei/v1/player` result |
|---|---|
| no `Origin` | `200`, playability OK, 27 formats |
| `Origin: https://www.youtube.com` | `200`, playability OK, 27 formats |
| `Origin: http://localhost:<dev port>` | `403` + YouTube's "Sorry" bot page |

So `forwardHeaders` drops `origin` alongside `host`. `Origin` names the page the
request was initiated from; server-to-server there is no such page, and passing
the browser's through makes the upstream see a cross-site request that never
happened. The failure mode is unusually bad — YouTube answers with an HTML page
and a `403`, which reaches the app as an opaque parse error rather than a status
code.

The mirror-image bug is `Access-Control-Expose-Headers`, now sent on every
response. Without it the browser exposes only the CORS-safelisted response
headers and silently hides the rest; `Content-Range` and `Accept-Ranges` are the
ones downloads depend on.

`Set-Cookie` is deliberately absent from that list, and could not be added: it
is a *forbidden response-header name*, which the Fetch standard filters out of
every response handed to JavaScript — same-origin included — and
`Access-Control-Expose-Headers` only extends the safelist for names that are not
already forbidden. So this server re-emits the upstream cookie values under
`X-Upstream-Set-Cookie` instead and lists that in the expose header.
`ProxyHttpClient` in `lib/services/proxy_http_client.dart` reads it back and
puts it under `set-cookie` in the Dart-side header map, which is the map
`youtube_explode_dart` actually reads. Without that round trip `WatchPage.get`
throws `Unexpected null value` on `req.headers['set-cookie']!` and song playback
dies. The real `Set-Cookie` headers are still forwarded alongside the alias.

The alias values are joined with `,` and not `, `. That is not a style choice:
the consumer splits with `(?:^|,)(\w.+?)=(.*?);`, which requires a word
character immediately after the comma. Measured against a live watch page, which
sets five cookies, `, ` yields one and `,` yields five — and the four lost are
`YSC`, `__Secure-YEC`, `VISITOR_PRIVACY_METADATA` and `VISITOR_INFO1_LIVE`, the
visitor-identity ones that keep the player call from being treated as a bot.

## Known limitations

- **Downloads and playback go through `ApiService` on web.** Both resolve their
  URL through `ApiService.resolveExternalUri`, which offers it to the route
  table: a `*.googlevideo.com` host becomes `/api/googlevideo/…` and the server
  forwards to the single fixed origin above. `DownloaderApiProvider` no longer
  bypasses `ApiService` for this.
- **The `kIsWeb` gate is inside `resolveExternalUrl`, and that is load-bearing.**
  A rewritten URL is a *relative* path, which is only sendable from a page the
  wrapper serves. Handing one to a native transport throws
  `Invalid argument(s): No host specified in URI` — so an ungated rewrite would
  break every download on Android, iOS and desktop. `rewriteForProxy` itself
  stays ungated, which keeps the table a pure function the tests can assert on;
  the platform decision is made in exactly one place.
- **`youtube_explode_dart` needs its transport replaced, not configured.** The
  library builds absolute `https://www.youtube.com/youtubei/v1/…` URLs with no
  hook for a custom base, and `BaseRequest.url` is `final`, so the URL cannot be
  edited in place. `ProxyHttpClient` wraps an `http.Client` and is injected via
  `YoutubeHttpClient`, which forwards every call — player, manifest, stream —
  through that client's `send`. `YoutubeUtils.createYoutubeClient()` is the only
  place it is installed.
- **`spotify_webview_api_provider.dart:446` sets a `User-Agent` header.** That
  is a forbidden header name in browsers and is silently dropped. No proxy can
  fix it; that flow needs a different approach on web.
- **`webPlayerJSUrl` is derived at runtime** from page HTML. It is rewritten like
  any other absolute URL, so it is proxied whenever its `src` sits on
  `open.spotify.com`, which is the normal case. A `src` pointing at some other
  CDN host has no route and will be blocked by CORS.
- `SpotifyApiProvider` is `@Deprecated` and its `api.spotify.com` URLs are dead
  code; they are not wired into the table.