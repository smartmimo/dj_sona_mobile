/// Web-only routing of the app's outbound HTTP through the wrapper in `server/`.
///
/// Native talks to YouTube and Spotify directly, exactly as it always has. The
/// browser cannot: those origins return no `Access-Control-Allow-Origin` for
/// this app, so the request is rejected before a response can be read. The
/// wrapper removes that boundary — the browser calls one origin, and the server,
/// which CORS does not constrain, forwards to the real host.
///
/// This file is the Dart half of that arrangement and deliberately mirrors
/// `server/src/config.js` -> `ROUTES`. The two must agree: a prefix here the
/// server does not know is a 404, and an origin the server does not have is
/// unreachable. Adding a destination means editing both files.
///
/// Nothing here is influenced by a response body or a parsed URL. The server
/// holds a *fixed* name-to-origin map rather than accepting a destination from
/// the request, and [rewriteForProxy] keeps that property on this side: it only
/// ever rewrites a URL whose origin is already in [kProxyRoutes], and returns
/// every other URL untouched. A URL that cannot be proxied is left alone rather
/// than silently misrouted.
library;

import 'package:djsona_mobile/constants/app_constants.dart';
import 'package:flutter/foundation.dart';

/// One row of the proxy's route table.
class ProxyRoute {
  const ProxyRoute(this.origin, this.prefix);

  /// The upstream this route forwards to, compared against a request URL's
  /// scheme + authority. Carries no trailing slash.
  final String origin;

  /// The path prefix the server mounts this route at, e.g. `/api/youtube`.
  final String prefix;
}

/// Mirror of `server/src/config.js` -> `ROUTES`.
///
/// The third entry is declared by the server for the OAuth token flow and is
/// inert here — no Dart call site names that origin yet. It is listed so the two
/// tables stay comparable and a future token call needs no change to this file.
const List<ProxyRoute> kProxyRoutes = <ProxyRoute>[
  ProxyRoute('https://www.youtube.com', '/api/youtube'),
  ProxyRoute('https://open.spotify.com', '/api/spotify'),
  ProxyRoute('https://accounts.spotify.com', '/api/accounts-spotify'),
];

/// The route for signed media streams, claimed by host suffix rather than by
/// exact origin.
///
/// Google serves audio from a rotating pool of CDN nodes —
/// `rr7---sn-5uh5o-f5f6.googlevideo.com`, `rr4---sn-5uh5o-f5f6.…` — which cannot
/// be enumerated, so the exact-origin table above cannot cover them. The
/// signature is bound to the video rather than the node, though: the same signed
/// path returns identical bytes from any googlevideo host (verified —
/// `redirector.googlevideo.com` served the same `content-range` as the node the
/// URL originally named). So any host under [kMediaHostSuffix] is routed here,
/// the dynamic node name is dropped, and the server keeps ONE fixed destination.
///
/// The server half is `ROUTES.googlevideo` in `server/src/config.js`.
const ProxyRoute kMediaProxyRoute = ProxyRoute(
  'https://redirector.googlevideo.com',
  '/api/googlevideo',
);

/// Hosts [kMediaProxyRoute] claims, matched as a suffix.
///
/// The leading dot is what makes this safe: it demands a subdomain, so a bare
/// `googlevideo.com` is not claimed, and neither is a lookalike such as
/// `googlevideo.com.evil.example`, whose host does not END with the suffix.
const String kMediaHostSuffix = '.googlevideo.com';

/// Optional absolute origin of the proxy, e.g. `http://localhost:8099`.
///
/// Empty (the default) means **same origin**: the wrapper serves the app itself,
/// so a relative `/api/...` prefix is all that is needed and CORS never enters
/// the picture. That is the deployed shape, and also what
/// `flutter build web` + `npm run sync:public` + `npm start` produces.
///
/// Pass `--dart-define=API_PROXY_ORIGIN=http://localhost:8099` when the app is
/// served somewhere else. `flutter run -d chrome` serves from the dev server, so
/// without this every `/api/...` call would hit the dev server and 404 instead
/// of reaching a proxy running on another port.
const String kProxyOrigin = String.fromEnvironment('API_PROXY_ORIGIN');

/// [prefix] with [kProxyOrigin] in front of it, when one was supplied.
String _resolvePrefix(String prefix) {
  return kProxyOrigin.isEmpty ? prefix : '$kProxyOrigin$prefix';
}

/// The proxy prefix for [origin], or null when the table has no route for it.
///
/// Null rather than a guess is the point: a caller that gets null knows the URL
/// cannot be proxied and must be passed through unchanged.
///
/// The media route's own origin resolves too, so the Dart table and
/// `server/src/config.js` can be compared entry by entry — including the one
/// route that is claimed by suffix rather than by exact origin.
String? proxyPrefixFor(String origin) {
  for (final ProxyRoute route in kProxyRoutes) {
    if (route.origin == origin) return _resolvePrefix(route.prefix);
  }
  if (origin == kMediaProxyRoute.origin) {
    return _resolvePrefix(kMediaProxyRoute.prefix);
  }
  return null;
}

/// The prefix a request to [uri] should use, or null when nothing claims it.
///
/// Exact origins in [kProxyRoutes] are checked first, so a routed origin is never
/// shadowed by the suffix rule; only then does [kMediaProxyRoute] claim a host
/// under [kMediaHostSuffix].
String? _prefixFor(Uri uri) {
  final String? exact = proxyPrefixFor('${uri.scheme}://${uri.authority}');
  if (exact != null) return exact;
  if (uri.host.endsWith(kMediaHostSuffix)) {
    return _resolvePrefix(kMediaProxyRoute.prefix);
  }
  return null;
}

/// Base path for scheme-less request paths on web.
///
/// Every scheme-less path in this app is a YouTube one — `SearchApiProvider`
/// passes `"results"` and `"watch"` — so the base is the prefix the table assigns
/// to [AppConstants.youtubeBasePath]. Looking it up rather than restating it is
/// what keeps this file and `server/src/config.js` from drifting apart.
String get webProxyBasePath {
  return proxyPrefixFor(AppConstants.youtubeBasePath) ?? _resolvePrefix('/api/youtube');
}

/// Rewrites an absolute URL whose origin has a route into that route's prefix.
///
/// Returns [url] unchanged when it has no scheme, when no route matches its
/// origin, or when it does not parse at all.
///
/// The remainder after the origin is copied verbatim instead of being rebuilt
/// from `uri.path`/`uri.query`: re-encoding would silently alter escaped
/// characters and signed query parameters, both of which YouTube and Spotify
/// rely on. The server splits the incoming URL on `?` and re-appends the search
/// string, so the query arrives upstream byte-for-byte.
///
/// A routed host is matched as a whole origin (the text between `scheme://` and
/// the next `/`), so `www.youtube.com.evil.example` is not rewritten even though
/// it contains a routed name — that is what keeps the server's fixed-destination
/// property meaningful.
String rewriteForProxy(String url) {
  final Uri? uri = Uri.tryParse(url);
  if (uri == null || !uri.hasScheme) return url;

  final String origin = '${uri.scheme}://${uri.authority}';
  final int originIndex = url.indexOf(origin);
  if (originIndex < 0) return url;

  final String? prefix = _prefixFor(uri);
  if (prefix == null) return url;

  final String remainder = url.substring(originIndex + origin.length);
  return '$prefix${remainder.isEmpty ? '/' : remainder}';
}

/// The URL to actually send for [url], rewritten through the proxy when one of
/// the routes claims its host.
///
/// This is the single entry point for "route this external request": callers
/// hand over an absolute URL and use whatever comes back, without knowing or
/// caring whether a proxy is in play.
///
/// The [kIsWeb] gate lives here rather than at each call site, and that is not
/// cosmetic. [rewriteForProxy] returns a *relative* path, which is only sendable
/// from a page served by the wrapper. Handing one to a native transport is an
/// immediate failure — `IOClient` throws `Invalid argument(s): No host specified
/// in URI` — so gating in the pure rewriting function would have broken every
/// download on Android, iOS and desktop. [rewriteForProxy] stays ungated so the
/// table remains a pure function that tests can assert on; this wrapper is the
/// only place the platform decision is made.
String resolveExternalUrl(String url) {
  if (!kIsWeb) return url;
  return rewriteForProxy(url);
}