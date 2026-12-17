/**
 * Headers this wrapper adds or rewrites. Everything here is applied to *every*
 * response, including 404s and 502s — a proxy that only sets CORS headers on
 * success turns a backend failure into an opaque "blocked by CORS" error in the
 * browser console instead of a readable status code.
 */
const CORS_HEADERS = Object.freeze([
  'Access-Control-Allow-Origin',
  'Access-Control-Allow-Methods',
  'Access-Control-Allow-Headers',
  'Access-Control-Expose-Headers',
  'Access-Control-Max-Age',
]);

/**
 * What the client may send.
 *
 * This is the list that decides whether a preflight succeeds. Any custom
 * header the Flutter app sets has to appear here, or the browser drops the
 * request before it is ever sent — which looks like a mysterious network error
 * rather than a CORS problem.
 *
 * `authorization` is required by the Spotify token flows; `range` by
 * DownloaderApiProvider's byte-range reads; `content-type` by the POST calls.
 */
const ALLOWED_HEADERS = Object.freeze([
  'Accept',
  'Accept-Language',
  'Authorization',
  'Content-Type',
  'Origin',
  'Range',
  'User-Agent',
  'X-Requested-With',
  'x-youtube-client-name',
  'x-youtube-client-version',
  'x-goog-visitor-id'
]);

const ALLOWED_METHODS = Object.freeze([
  'GET', 'HEAD', 'POST', 'PUT', 'PATCH', 'DELETE', 'OPTIONS',
]);

/**
 * Response headers JavaScript is allowed to read on a cross-origin response.
 *
 * Without this header the browser exposes only the CORS-safelisted response
 * headers (Cache-Control, Content-Language, Content-Length, Content-Type,
 * Expires, Last-Modified, Pragma) and silently hides every other one — the
 * value is still on the wire, but `getAllResponseHeaders()` never reports it.
 * That is invisible in the network tab and reads as a bug in the caller.
 *
 * `Content-Range` and `Accept-Ranges` are the ones that matter here:
 * DownloaderApiProvider requests `bytes=0-` and depends on both to size and
 * verify a download. A missing `Content-Range` makes a successful 206 look
 * like a truncated or corrupt file.
 *
 * `Set-Cookie` is deliberately NOT listed, and could not be if it were: it is
 * a *forbidden response-header name*, which the Fetch standard filters out of
 * every response handed to JavaScript — same-origin included — and this header
 * only extends the safelist for names that are not already forbidden.
 *
 * `X-Upstream-Set-Cookie` is the substitute that does work. The proxy
 * re-emits the upstream cookie values under that legal name, the browser
 * exposes it because it is listed here, and `ProxyHttpClient` in
 * `lib/services/proxy_http_client.dart` puts it back under `set-cookie` in the
 * Dart-side header map — which is the map `youtube_explode_dart` actually
 * reads. See `SET_COOKIE_ALIAS` in `proxy.js`; the two names must agree.
 */
const EXPOSED_HEADERS = Object.freeze([
  'Accept-Ranges',
  'Content-Range',
  'Content-Disposition',
  'Content-Encoding',
  'ETag',
  'Retry-After',
  'X-Upstream-Set-Cookie',
]);

const MAX_AGE_SECONDS = 600;

/**
 * True when `origin` is permitted.
 *
 * With no allowlist configured every origin is allowed; the check then costs
 * nothing and stays correct if an allowlist is added later.
 */
function isOriginAllowed(origin, allowedOrigins) {
  if (allowedOrigins.length === 0) return true;
  return allowedOrigins.includes(origin);
}

function applyCorsHeaders(req, res, allowedOrigins) {
  const origin = req.headers.origin;

  // Same-origin requests (and non-browser clients such as curl) send no Origin.
  // Setting Access-Control-Allow-Origin there is pointless, so skip it.
  if (origin && isOriginAllowed(origin, allowedOrigins)) {
    res.setHeader('Access-Control-Allow-Origin', origin);
    // Vary on Origin so a shared cache cannot serve one origin's CORS
    // decision to another.
    res.setHeader('Vary', 'Origin');
  }

  res.setHeader('Access-Control-Allow-Methods', ALLOWED_METHODS.join(', '));
  res.setHeader('Access-Control-Allow-Headers', ALLOWED_HEADERS.join(', '));
  // Set on every response, not just successful ones: a 403 from the media CDN
  // is exactly when the caller needs to read the status headers to explain
  // itself, and a missing expose list turns that into an opaque failure.
  res.setHeader('Access-Control-Expose-Headers', EXPOSED_HEADERS.join(', '));
  res.setHeader('Access-Control-Max-Age', String(MAX_AGE_SECONDS));
}

/**
 * CORS middleware.
 *
 * Preflight is answered here and stops; every other request falls through to
 * the route handler with its headers already set, so error responses carry
 * them too.
 *
 * Note on credentials: `Access-Control-Allow-Credentials: true` is
 * intentionally NOT sent. Browsers reject a response that pairs it with
 * `Access-Control-Allow-Origin: *`, and this wrapper reflects the request Origin
 * rather than a fixed one only when an allowlist is set. dio's default
 * `withCredentials: false` means the app never needs it; adding it would be
 * cargo cult.
 */
function corsMiddleware(options) {
  const { allowedOrigins } = options;

  return function cors(req, res, next) {
    applyCorsHeaders(req, res, allowedOrigins);

    if (req.method === 'OPTIONS') {
      res.statusCode = 204;
      res.end();
      return;
    }

    next();
  };
}

module.exports = {
  corsMiddleware,
  applyCorsHeaders,
  isOriginAllowed,
  CORS_HEADERS,
  ALLOWED_HEADERS,
  ALLOWED_METHODS,
  EXPOSED_HEADERS,
  MAX_AGE_SECONDS,
};