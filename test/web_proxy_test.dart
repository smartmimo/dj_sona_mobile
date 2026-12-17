// Pure unit tests for the web proxy route table, the rewriting that routes a
// request through it, and the transport wrapper that applies the rewriting to
// the calls youtube_explode_dart makes internally.
//
// These run on the VM, which is fine: the kIsWeb gate lives in api_service.dart,
// not here. Everything in web_proxy.dart is a pure function of its input, so the
// same assertions describe what the browser will do at runtime.
import 'package:djsona_mobile/constants/app_constants.dart';
import 'package:djsona_mobile/services/api/web_proxy.dart';
import 'package:djsona_mobile/services/proxy_http_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// A [MockClient] that records what it was asked to send, so a test can assert
/// on the URL that actually left the wrapper rather than on the wrapper's
/// internals.
class _RecordingClient extends MockClient {
  _RecordingClient() : super((request) async => http.Response('ok', 200));

  final List<http.BaseRequest> sent = <http.BaseRequest>[];
  bool closed = false;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    sent.add(request);
    return super.send(request);
  }

  @override
  void close() {
    closed = true;
    super.close();
  }
}

void main() {
  group('ProxyHttpClient', () {
    // The wrapper is only allowed to rewrite on web: [resolveExternalUrl] hands
    // back a *relative* path, which a native transport cannot send at all. These
    // tests run on the VM, so they assert the native contract, and the web
    // rewriting itself is asserted against the pure [rewriteForProxy] below —
    // where there is no platform gate to work around.
    test('leaves every URL untouched on native', () async {
      final _RecordingClient inner = _RecordingClient();
      final ProxyHttpClient client = ProxyHttpClient(inner);

      await client.get(Uri.parse(
        'https://rr7---sn-5uh5o-f5f6.googlevideo.com/videoplayback?range=0-',
      ));
      await client.get(Uri.parse('https://www.youtube.com/youtubei/v1/player'));

      // A rewritten URL here would be a relative path and IOClient would throw
      // "No host specified in URI" — the failure that broke downloads before the
      // gate was added.
      expect(
        inner.sent.map((r) => r.url.toString()),
        <String>[
          'https://rr7---sn-5uh5o-f5f6.googlevideo.com/videoplayback?range=0-',
          'https://www.youtube.com/youtubei/v1/player',
        ],
      );
      client.close();
    });

    test('forwards the request unchanged and returns the response', () async {
      final _RecordingClient inner = _RecordingClient();
      final ProxyHttpClient client = ProxyHttpClient(inner);

      final http.Response response =
          await client.get(Uri.parse('https://api.spotify.com/v1/me'));

      expect(response.statusCode, 200);
      expect(inner.sent, hasLength(1));
      client.close();
    });

    test('closes the client it wraps', () {
      final _RecordingClient inner = _RecordingClient();
      final ProxyHttpClient client = ProxyHttpClient(inner);

      client.close();

      // The wrapper must forward close rather than orphan the inner client, or
      // every proxy client would leak its transport for the life of the app.
      expect(inner.closed, isTrue);
    });
  });

  group('rewriteForProxy', () {
    test('rewrites a routed origin to its prefix', () {
      expect(rewriteForProxy('https://open.spotify.com/'), '/api/spotify/');
      expect(rewriteForProxy('https://open.spotify.com/gw/abc/query'), '/api/spotify/gw/abc/query');
      expect(rewriteForProxy('https://www.youtube.com/results'), '/api/youtube/results');
    });

    test('keeps the query verbatim rather than re-encoding it', () {
      // Signed Spotify and Google-Video URLs carry escaped characters and
      // signatures. Rebuilding the query from Uri.query would re-encode them and
      // silently invalidate the signature, so the remainder is copied as-is.
      const String url = 'https://open.spotify.com/gw/x?sig=a%2Fb&c=d%20e';
      expect(rewriteForProxy(url), '/api/spotify/gw/x?sig=a%2Fb&c=d%20e');
    });

    test('leaves an unrouted origin untouched', () {
      // An unrouted host passes through: the deprecated SpotifyApiProvider and
      // any third-party origin must not be misrouted into a proxy prefix.
      expect(rewriteForProxy('https://api.spotify.com/v1/me'), 'https://api.spotify.com/v1/me');
      expect(rewriteForProxy('https://example.com/x'), 'https://example.com/x');
    });

    test('does not match a host that merely starts with a routed one', () {
      // Origins are compared exactly. A lookalike host must not be proxied, or
      // the fixed-destination property the server design rests on would be lost.
      expect(rewriteForProxy('https://www.youtube.com.evil.example/x'), 'https://www.youtube.com.evil.example/x');
      expect(rewriteForProxy('https://open.spotify.com.evil.example/'), 'https://open.spotify.com.evil.example/');
    });

    test('leaves scheme-less and already-relative input alone', () {
      // Scheme-less paths are resolved by basePath, never by the rewriter.
      expect(rewriteForProxy('results'), 'results');
      expect(rewriteForProxy('/api/youtube/results'), '/api/youtube/results');
    });
  });

  group('route table', () {
    test('mirrors server/src/config.js', () {
      expect(proxyPrefixFor('https://www.youtube.com'), '/api/youtube');
      expect(proxyPrefixFor('https://open.spotify.com'), '/api/spotify');
      // Declared by the server for the OAuth flow; inert until a call site uses it.
      expect(proxyPrefixFor('https://accounts.spotify.com'), '/api/accounts-spotify');
      expect(proxyPrefixFor('https://example.com'), isNull);
    });

    test('the base path for scheme-less paths is the YouTube prefix', () {
      // SearchApiProvider passes "results" and "watch" with no scheme, so this is
      // derived from AppConstants.youtubeBasePath rather than restated here.
      expect(webProxyBasePath, '/api/youtube');
      expect(webProxyBasePath, proxyPrefixFor(AppConstants.youtubeBasePath));
    });
  });

  // The signed media hosts are a rotating pool of CDN node names that cannot be
  // enumerated, so they are matched by suffix rather than by exact origin. These
  // are the cases that decide whether the rule is safe.
  group('signed media streams', () {
    test('routes a node under googlevideo.com to the single media prefix', () {
      expect(
        rewriteForProxy('https://rr7---sn-5uh5o-f5f6.googlevideo.com/videoplayback?id=abc'),
        '/api/googlevideo/videoplayback?id=abc',
      );
      // A different node from the same pool: the same route, because the
      // signature is bound to the video rather than the node.
      expect(
        rewriteForProxy('https://rr4---sn-5uh5o-f5f6.googlevideo.com/videoplayback?id=abc'),
        '/api/googlevideo/videoplayback?id=abc',
      );
    });

    test('leaves a lookalike host alone', () {
      // The suffix must END with .googlevideo.com. A host that merely contains
      // the name is not claimed — otherwise a request could aim the proxy's
      // single fixed destination at an attacker's server.
      expect(rewriteForProxy('https://googlevideo.com.evil.example/x'),
          'https://googlevideo.com.evil.example/x');
      // A bare apex is not a subdomain of the routed suffix.
      expect(rewriteForProxy('https://googlevideo.com/x'), 'https://googlevideo.com/x');
    });

    test('a signed media URL keeps its query byte-for-byte', () {
      // Range and signature must survive untouched: the downloader asks for
      // bytes 0- and depends on both the signature and the range.
      const String url = 'https://rr1---sn-a5mesn7s.googlevideo.com/videoplayback'
          '?mime%2Ftype=audio%2Fmp4a&range=0-&signature=o%2Fabc';
      expect(
        rewriteForProxy(url),
        '/api/googlevideo/videoplayback?mime%2Ftype=audio%2Fmp4a&range=0-&signature=o%2Fabc',
      );
    });

    // The platform gate is the one behaviour here that cannot be asserted on the
    // VM: this suite runs natively, where [resolveExternalUrl] must return its
    // input untouched because a relative path is not sendable. The rewriting it
    // performs on web is covered by [rewriteForProxy] above.
    test('resolveExternalUrl passes everything through on native', () {
      const String signed =
          'https://rr1---sn-a5mesn7s.googlevideo.com/videoplayback?range=0-';
      expect(resolveExternalUrl(signed), signed);
      expect(resolveExternalUrl('https://api.spotify.com/v1/me'),
          'https://api.spotify.com/v1/me');
      // Scheme-less input is resolved by basePath, never by the rewriter.
      expect(resolveExternalUrl('results'), 'results');
    });

    test('the media route mirrors server/src/config.js', () {
      expect(kMediaProxyRoute.prefix, '/api/googlevideo');
      expect(proxyPrefixFor(kMediaProxyRoute.origin), kMediaProxyRoute.prefix);
    });
  });

  // The browser filters Set-Cookie out of every response it hands to
  // JavaScript, same-origin or cross, and Access-Control-Expose-Headers cannot
  // override that. So the proxy re-emits the values under a legal name and
  // this wrapper puts them back under `set-cookie`, which is the key
  // youtube_explode_dart reads at watch_page.dart:158. The server half of the
  // arrangement is SET_COOKIE_ALIAS in server/src/proxy.js; these assert the
  // half that runs in Dart, which is the half that can break silently.
  group('set-cookie restoration', () {
    test('puts the aliased cookies back under set-cookie', () async {
      // Comma-joined with no space, matching what the proxy emits. The
      // consumer's split regex needs a word character right after the comma.
      const String cookies = 'SOCS=CAI; Path=/,PREF=hl=en; Path=/';
      final ProxyHttpClient client = ProxyHttpClient(
        MockClient(
          (http.Request request) async => http.Response.bytes(
                <int>[1, 2, 3],
                200,
                headers: <String, String>{
                  'content-type': 'text/html',
                  kUpstreamSetCookieHeader: cookies,
                },
              ),
        ),
      );

      final http.Response response = await client.get(
        Uri.parse('https://www.youtube.com/watch?v=abc'),
      );

      // This is the read that threw `Unexpected null value` before the alias
      // existed. It must now resolve, and to the bytes the proxy sent.
      expect(response.headers['set-cookie'], cookies);
      // The body has to survive the rebuild intact — the watch page is parsed
      // out of it, so a lost body would trade a null crash for a parse crash.
      expect(response.bodyBytes, <int>[1, 2, 3]);
      expect(response.statusCode, 200);
      // The alias is a transport detail, not a header the origin sent. Leaving
      // it in BaseResponse.headers would misrepresent the wire.
      expect(response.headers.containsKey(kUpstreamSetCookieHeader), isFalse);
      client.close();
    });

    test('leaves the response alone when no alias is present', () async {
      // Every native request lands here: resolveExternalUrl does not rewrite
      // off web, so the proxy is never reached and the alias never appears.
      final ProxyHttpClient client = ProxyHttpClient(
        MockClient(
          (http.Request request) async => http.Response(
            'ok',
            200,
            headers: <String, String>{'content-type': 'text/plain'},
          ),
        ),
      );

      final http.Response response = await client.get(
        Uri.parse('https://www.youtube.com/watch?v=abc'),
      );

      expect(response.statusCode, 200);
      expect(response.body, 'ok');
      expect(response.headers.containsKey('set-cookie'), isFalse);
      client.close();
    });

    test('does not overwrite a set-cookie the transport already exposed',
        () async {
      // A same-origin deployment, or IOClient on native, can see the real
      // header. Its value wins; the alias is only the fallback for browsers.
      final ProxyHttpClient client = ProxyHttpClient(
        MockClient(
          (http.Request request) async => http.Response.bytes(
                <int>[1],
                200,
                headers: <String, String>{
                  'set-cookie': 'REAL=1; Path=/',
                  kUpstreamSetCookieHeader: 'ALIASED=2; Path=/',
                },
              ),
        ),
      );

      final http.Response response = await client.get(
        Uri.parse('https://www.youtube.com/watch?v=abc'),
      );

      expect(response.headers['set-cookie'], 'REAL=1; Path=/');
      client.close();
    });

    test('an empty alias is not turned into an empty set-cookie', () async {
      // `setCookies.length > 0` guards the server side, but a client must not
      // invent the header either: an empty value would satisfy a `!= null`
      // check downstream while carrying no cookies at all.
      final ProxyHttpClient client = ProxyHttpClient(
        MockClient(
          (http.Request request) async => http.Response(
            'ok',
            200,
            headers: <String, String>{kUpstreamSetCookieHeader: ''},
          ),
        ),
      );

      final http.Response response = await client.get(
        Uri.parse('https://www.youtube.com/watch?v=abc'),
      );

      expect(response.headers.containsKey('set-cookie'), isFalse);
      client.close();
    });
  });
}