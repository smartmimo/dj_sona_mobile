import 'package:djsona_mobile/services/api/web_proxy.dart';
import 'package:http/http.dart' as http;

/// The response header the wrapper re-emits the upstream `Set-Cookie` values
/// under.
///
/// `Set-Cookie` is a *forbidden response-header name*: the Fetch standard makes
/// the browser filter it out of every response handed to JavaScript,
/// same-origin or cross, and `Access-Control-Expose-Headers` cannot override
/// that — it only extends the safelist for names that are not already
/// forbidden. A browser client can therefore never read the real header, no
/// matter how the proxy is configured.
///
/// So the proxy sends the same bytes under this legal name and lists it in
/// `Access-Control-Expose-Headers` (`server/src/cors.js`), and this wrapper
/// puts it back under `set-cookie` in the Dart-side header map — which is the
/// map `youtube_explode_dart` reads at `watch_page.dart:158`. The server half
/// of this is `SET_COOKIE_ALIAS` in `server/src/proxy.js`; the two must agree.
const String kUpstreamSetCookieHeader = 'x-upstream-set-cookie';

/// Wraps an [http.Client] so that every request whose host a proxy route claims
/// is rewritten before it leaves the app.
///
/// This exists for the calls youtube_explode_dart makes internally. They go
/// through `package:http`, which on the web is backed by `BrowserClient` and
/// therefore subject to the same same-origin restriction as any other request.
/// The library builds an absolute `https://www.youtube.com/youtubei/v1/...` URL
/// with no extension point for a custom base, and `BaseRequest.url` is `final`,
/// so the URL cannot be edited in place. Replacing the transport is the one place
/// it can be changed.
///
/// On native this is a transparent pass-through, which is why it is safe to
/// install unconditionally rather than behind a platform check: [resolveExternalUrl]
/// carries the `kIsWeb` gate and returns its input unchanged off the web. That
/// gate is not optional here — a rewritten URL is a relative path, and
/// `IOClient` throws `No host specified in URI` if one reaches it.
class ProxyHttpClient extends http.BaseClient {
  ProxyHttpClient([http.Client? inner]) : _inner = inner ?? http.Client();

  final http.Client _inner;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    return _restoreSetCookie(request, await _sendRouted(request));
  }

  /// The URL-routed send, before the cookie alias is undone.
  ///
  /// Split out from [send] so the alias restoration happens on exactly one
  /// path: the rewritten branch and the pass-through branch both end up here.
  Future<http.StreamedResponse> _sendRouted(http.BaseRequest request) {
    // Only an absolute URL has an origin that a route can claim. A relative one
    // is resolved against basePath and must not be touched.
    if (request.url.hasScheme) {
      final String original = request.url.toString();
      final String resolved = resolveExternalUrl(original);
      final Uri? rewritten = resolved == original ? null : Uri.tryParse(resolved);
      if (rewritten != null) return _sendRewritten(request, rewritten);
    }
    return _inner.send(request);
  }

  /// Puts the proxied `Set-Cookie` values back where the caller looks for them.
  ///
  /// See [kUpstreamSetCookieHeader] for why an alias exists at all. This is a
  /// no-op whenever the alias is absent — which is every native request, since
  /// [resolveExternalUrl] does not rewrite off web and so never reaches the
  /// proxy — so the wrapper can be installed unconditionally.
  ///
  /// Rebuilding the response is safe rather than merely convenient:
  ///
  /// - [http.StreamedResponse] takes the body by value, and `toByteStream`
  ///   returns a stream that is already a [http.ByteStream] unchanged
  ///   (http-1.7.0/lib/src/utils.dart:73). The single-subscription stream is
  ///   handed on, not re-subscribed.
  /// - Every other field is copied verbatim. `Response.fromStream` reads
  ///   exactly these, and `youtube_explode_dart` reads only `request` and
  ///   `headers` — never `BaseResponseWithUrl.url` — so downgrading the
  ///   browser client's `StreamedResponseV2` to a plain `StreamedResponse`
  ///   loses nothing.
  /// - The alias is dropped from the result. [http.BaseResponse.headers] is
  ///   documented as "the HTTP headers returned by the server", and leaving a
  ///   synthetic name in it would misrepresent the wire to any future reader.
  ///   Nothing is lost: the same bytes are now under `set-cookie`.
  http.StreamedResponse _restoreSetCookie(
    http.BaseRequest request,
    http.StreamedResponse response,
  ) {
    final String? cookies = response.headers[kUpstreamSetCookieHeader];
    if (cookies == null || cookies.isEmpty) return response;

    // A transport that already exposes the real header needs no help, and its
    // value must not be overwritten. IOClient on native does, and so does a
    // same-origin deployment where the browser is not filtering.
    if (response.headers.containsKey('set-cookie')) return response;

    final Map<String, String> headers = <String, String>{
      ...response.headers,
    }..remove(kUpstreamSetCookieHeader);
    headers['set-cookie'] = cookies;

    return http.StreamedResponse(
      response.stream,
      response.statusCode,
      headers: headers,
      contentLength: response.contentLength,
      request: response.request ?? request,
      isRedirect: response.isRedirect,
      persistentConnection: response.persistentConnection,
      reasonPhrase: response.reasonPhrase,
    );
  }

  /// Sends [request] again against [rewritten], carrying its headers and body.
  ///
  /// A rewritten request has to be a new object: `BaseRequest.url` is `final`, so
  /// the URL cannot be edited in place.
  ///
  /// Only an [http.Request] can be copied. Its body is already in memory, and
  /// `finalize()` would hand back a single-subscription stream that cannot be
  /// replayed — reading it here and forwarding the original would consume the
  /// body twice. Anything else (a `StreamedRequest`) is passed through untouched
  /// rather than copied; no request in this app streams a body, and the YouTube
  /// client's POSTs all go through `BaseClient.post`, which builds a `Request`.
  ///
  /// `contentLength` is copied only for a request that actually has a body.
  /// `Request.contentLength` is computed from the body and is `0` for a bodyless
  /// GET, so copying it unconditionally would add a spurious `content-length: 0`
  /// to every proxy download — which YouTube's endpoint rejects.
  Future<http.StreamedResponse> _sendRewritten(
    http.BaseRequest request,
    Uri rewritten,
  ) async {
    if (request is! http.Request) return _inner.send(request);

    final List<int> body = request.bodyBytes;
    final http.StreamedRequest proxied = http.StreamedRequest(request.method, rewritten)
      ..headers.addAll(request.headers)
      ..persistentConnection = request.persistentConnection;

    if (body.isNotEmpty) {
      proxied.contentLength = body.length;
      proxied.sink.add(body);
    }
    proxied.sink.close();
    return _inner.send(proxied);
  }

  @override
  void close() {
    _inner.close();
    super.close();
  }
}
