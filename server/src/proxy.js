const http = require('node:http');
const https = require('node:https');
const { pipeline } = require('node:stream/promises');

const config = require('./config');

/**
 * Headers that describe a single transport hop and must not be forwarded
 * (RFC 9110 §7.6.1). Passing them through corrupts the upstream connection:
 * a stale `transfer-encoding` makes the upstream frame the body wrong, and a
 * stale `host` routes the request to the wrong virtual host.
 */
const HOP_BY_HOP_HEADERS = Object.freeze([
  'connection',
  'keep-alive',
  'proxy-authenticate',
  'proxy-authorization',
  'te',
  'trailers',
  'transfer-encoding',
  'upgrade',
]);

/**
 * Headers we set ourselves, so they are dropped from the upstream response and
 * cannot silently override the values this wrapper chose.
 *
 * `content-encoding` is deliberately NOT in this list: we do not decode, so
 * the upstream's `content-encoding: gzip` and its compressed bytes must both
 * survive together or the body is corrupt.
 */
const RESPONSE_HEADERS_TO_DROP = Object.freeze([...HOP_BY_HOP_HEADERS]);

/**
 * The name the upstream `Set-Cookie` values are re-emitted under.
 *
 * `Set-Cookie` is a *forbidden response-header name*: the browser filters it
 * out of every response it hands to JavaScript, same-origin or cross, and
 * `Access-Control-Expose-Headers` cannot override that — it only extends the
 * safelist for names that are not already forbidden. So a browser client can
 * never read the real header, however this wrapper is configured.
 *
 * Renaming is the only way across. The bytes travel under a legal name, the
 * browser exposes it because `EXPOSED_HEADERS` in cors.js lists it, and
 * `ProxyHttpClient` puts them back under `set-cookie` in the Dart-side header
 * map — the map `youtube_explode_dart` reads at `watch_page.dart:158`.
 *
 * The Dart half of this is `kUpstreamSetCookieHeader` in
 * `lib/services/proxy_http_client.dart`. The two must agree.
 */
const SET_COOKIE_ALIAS = 'x-upstream-set-cookie';

/**
 * How many times the proxy will follow an upstream redirect before giving up.
 *
 * A cap rather than "until it stops": an origin that redirects to itself would
 * otherwise spin forever, holding a client connection and an upstream socket on
 * every lap.
 */
const MAX_REDIRECTS = 5;

/**
 * The 3xx statuses that name a single target to follow.
 *
 * 300 (Multiple Choices) is deliberately absent — it offers several representations
 * and no single destination, so picking one would be the proxy guessing.
 */
const REDIRECT_STATUSES = Object.freeze(new Set([301, 302, 303, 307, 308]));

/**
 * The User-Agent sent upstream on every request, whatever the client sent.
 *
 * Forced rather than defaulted, and that distinction is the whole fix. This was
 * `headers['user-agent'] ??= ...`, which reads as "use a browser UA if the
 * client did not supply one" — but a browser ALWAYS supplies one, and on web
 * the app cannot supply its own: `User-Agent` is a forbidden header name, so
 * fetch/XHR discard any attempt to set it. The `??=` therefore never fired for
 * the only client that matters, and the phone's real UA reached YouTube
 * verbatim. YouTube UA-sniffs and answers a mobile UA with
 * `302 -> https://m.youtube.com/...`; that host is outside the youtube route's
 * scope (it declares no `redirectScope`, and the suffix rule demands a leading
 * dot), so the redirect was refused and the app saw a 502 naming
 * m.youtube.com.
 *
 * Verified against the live endpoint: a desktop Windows UA gets 200, an Android
 * or iPhone UA gets the 302. Overriding is what makes every browser — desktop
 * or phone — present as the desktop it is not.
 *
 * A route may still name an exception with `userAgent`; see config.js.
 */
const FORCED_USER_AGENT = Object.freeze(
  'Mozilla/5.0 (Macintosh; Intel Mac OS X 15_7_3) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15'
  // 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0 Safari/537.36',
);

const UPSTREAM_AGENT = Object.freeze({
  http: new http.Agent({ keepAlive: true, maxSockets: 64 }),
  https: new https.Agent({ keepAlive: true, maxSockets: 64 }),
});

/**
 * Resolve an incoming request to a route, or null.
 *
 * Matching is on the request path against a committed prefix. Nothing in the
 * client's control influences which origin is chosen, which is the property
 * the whole design rests on.
 */
function resolveRoute(pathname, routes = config.routeByPrefix) {
  for (const route of routes) {
    if (pathname === route.prefix || pathname.startsWith(`${route.prefix}/`)) {
      return route;
    }
  }
  return null;
}

/**
 * Split the request's original URL into pathname and search.
 *
 * `req.originalUrl` is used rather than `req.url` because mounting a handler
 * at `/api` rewrites `req.url` to the stripped remainder, which would make
 * prefix resolution depend on where the handler happens to be mounted.
 * `originalUrl` is stable.
 */
function splitOriginalUrl(req) {
  const raw = req.originalUrl || req.url || '/';
  const queryIndex = raw.indexOf('?');
  return queryIndex === -1
    ? { pathname: raw, search: '' }
    : { pathname: raw.slice(0, queryIndex), search: raw.slice(queryIndex) };
}

/**
 * Build the upstream request path by removing the route prefix.
 *
 * `/api/youtube/results?search_query=x` -> `/results?search_query=x`.
 * Only a literal prefix is deleted; client-supplied segments are never joined,
 * so there is no `..`-traversal surface to reason about.
 */
function upstreamPathFor(route, pathname, search) {
  const rest = pathname.slice(route.prefix.length) || '/';
  const normalized = rest.startsWith('/') ? rest : `/${rest}`;
  return `${normalized}${search}`;
}

function forwardHeaders(req, route, target) {
  const headers = {};

  for (const [name, value] of Object.entries(req.headers)) {
    if (HOP_BY_HOP_HEADERS.includes(name)) continue;
    
    if (name === 'host') continue;
    
    if (name === 'origin') continue;
    // Dropped from the client's copy and re-derived below: both must describe
    // the upstream this wrapper chose, not the page that called it.
    if (name === 'user-agent') continue;
    headers[name] = value;
  }

  // Origin names the base URL the request claims to come from. The only answer
  // that is ever correct here is the one the route table already committed to:
  // a request that resolved to this route speaks for this route's origin, never
  // for the app's page. Forcing it is strictly better than the old "drop it"
  // rule — verified against the live youtubei endpoint, the identical payload is
  // accepted with the route's own Origin and rejected with a foreign one, so a
  // route that speaks for itself is at least as safe as one that says nothing.
  //
  // Note this deliberately does NOT follow redirects, unlike `host` below.
  // `host` is a routing key and must name the machine being dialled, so it
  // tracks every hop. Origin is a policy signal: the origin of a request does
  // not change because the upstream redirected. It stays pinned to the route
  // for the whole chain.
  //
  // A route may name an exception with `originHeader`; see config.js.
  headers.origin = route.originHeader ?? route.origin;

  // Forced, not defaulted. `??=` looked like it did the same thing and did not:
  // a browser always sends a User-Agent and cannot be talked out of it, so the
  // fallback never ran and a phone's UA reached YouTube verbatim. See
  // FORCED_USER_AGENT for the mobile-redirect bug that caused.
  headers['user-agent'] = route.userAgent ?? FORCED_USER_AGENT;

  // Taken from the URL actually being dialled, not from `route.origin`. A
  // redirect lands on a different host — the redirector 302s to a specific CDN
  // node — and a `host` naming the redirector would send that node a request for
  // a virtual host it does not serve.
  headers.host = (target ?? new URL(route.origin)).host;
  return headers;
}

/**
 * Combine two `Vary` values into one deduplicated list.
 *
 * Node gives header values either as a string or an array depending on whether
 * the header was set repeatedly, so both shapes are normalised here.
 */
function mergeVary(existing, incoming) {
  const tokens = new Set();

  for (const value of [].concat(existing ?? [], incoming ?? [])) {
    for (const token of String(value).split(',')) {
      const trimmed = token.trim();
      if (trimmed) tokens.add(trimmed);
    }
  }

  return [...tokens].join(', ');
}

/**
 * Stream the upstream response back to the client.
 *
 * `pipeline` rather than `pipe`: it propagates errors in both directions and
 * destroys both streams on failure, so a client disconnect does not leave the
 * upstream socket dangling.
 *
 * Critically this does NOT buffer. DownloaderApiProvider pulls entire audio
 * files through here; buffering one would blow the response limit on Vercel
 * (and exhaust memory on a long-lived server) for no benefit.
 */
async function streamUpstreamResponse(upstreamRes, res) {
  const { statusCode, statusMessage, headers } = upstreamRes;

  res.statusCode = statusCode;
  if (statusMessage) res.statusMessage = statusMessage;

  // Read out of the upstream bag before the forwarding loop runs. Node gives a
  // repeated header an array value, and `set-cookie` is the one that is
  // routinely repeated — YouTube sets several at once on the watch page.
  const setCookies = [].concat(headers['set-cookie'] ?? []);

  for (const [name, value] of Object.entries(headers)) {
    if (RESPONSE_HEADERS_TO_DROP.includes(name)) continue;

    // A 3xx that reaches here is one we did not follow: no usable `location`,
    // or one outside the route's scope. Drop it rather than pass it on, because
    // a browser that sees it will make the request we just refused to make —
    // straight to a cross-origin host that sends no Access-Control-Allow-Origin.
    // That is the exact failure this exists to remove.
    if (name === 'location' && REDIRECT_STATUSES.has(statusCode)) continue;

    // `vary` is additive, so it must merge rather than overwrite. The CORS
    // middleware has already recorded `Origin` by the time we get here; a
    // plain setHeader would drop it, and a response cached without `Vary:
    // Origin` can then be handed to a different origin with the wrong
    // Access-Control-Allow-Origin.
    if (name.toLowerCase() === 'vary') {
      res.setHeader('vary', mergeVary(res.getHeader('vary'), value));
      continue;
    }

    res.setHeader(name, value);
  }

  // The real `Set-Cookie` headers above still go out untouched: the browser
  // stores them for this origin. They are *additionally* re-emitted under the
  // alias, because JavaScript can never read the forbidden name.
  //
  // Joined with "," and deliberately NOT ", ". That looks like a style choice
  // and is not. The consumer splits the value with
  // `(?:^|,)(\w.+?)=(.*?);` (youtube_explode_dart watch_page.dart:153), which
  // requires a word character immediately after the comma — a space ends every
  // match but the first. Measured against a live watch page, which sets five
  // cookies: ", " yields 1, "," yields 5. The four lost are YSC,
  // __Secure-YEC, VISITOR_PRIVACY_METADATA and VISITOR_INFO1_LIVE — the
  // visitor-identity ones, i.e. exactly the ones that keep the player call
  // from being treated as a bot. A space here would remove the crash and leave
  // playback just as exposed, with nothing to show for it.
  if (setCookies.length > 0) {
    res.setHeader(SET_COOKIE_ALIAS, setCookies.join(','));
  }
  
  await pipeline(upstreamRes, res);

}

function sendError(res, statusCode, message) {
  if (res.headersSent) {
    res.end();
    return;
  }
  res.statusCode = statusCode;
  res.setHeader('content-type', 'application/json; charset=utf-8');
  res.end(JSON.stringify({ error: message }));
}

/**
 * Whether a redirect target is somewhere this route is allowed to follow.
 *
 * Following a redirect hands the choice of destination to the upstream, which is
 * the one thing the route table exists to prevent, so this is the boundary that
 * keeps it bounded. It mirrors `kMediaHostSuffix` in
 * `lib/services/api/web_proxy.dart`: the suffix must be preceded by a dot, so a
 * lookalike such as `googlevideo.com.evil.example` is refused even though it
 * contains the name.
 *
 * The scheme is compared as well. A 302 that downgrades https to http would hand
 * a signed media URL to a plaintext hop, and nothing downstream would notice.
 *
 * Note that the scope belongs to the ROUTE and is re-checked on every hop, not
 * inherited from the host we are currently on. A chain therefore has to stay
 * inside it throughout — it cannot wander out and come back. That is what the
 * googlevideo route wants: every CDN node it is ever pointed at is under
 * `.googlevideo.com`, so a single scope covers the whole chain in both
 * directions.
 */
function redirectIsInScope(target, currentTarget, route) {
  if (target.protocol !== currentTarget.protocol) return false;
  if (target.hostname === currentTarget.hostname) return true;

  const scope = route.redirectScope;
  if (!scope) return false;

  return target.hostname === scope || target.hostname.endsWith(`.${scope}`);
}

/**
 * The URL an upstream 3xx points at, or null when it is not a redirect to follow.
 *
 * Null means "stream this response through": it is not a 3xx, or it carries no
 * `location` worth acting on. A `location` outside the route's scope throws
 * instead of returning null, because that case must not be passed to the browser
 * — a browser would follow it — and must not be followed here either.
 *
 * @throws {Error} when the redirect leaves the route's scope.
 */
function redirectTargetFor(response, currentTarget, route) {
  if (!REDIRECT_STATUSES.has(response.statusCode)) return null;

  const location = response.headers.location;
  if (!location) return null;

  let target;
  try {
    // Resolved against the URL just called, so a relative `location` and a
    // protocol-relative `//host/path` both work.
    target = new URL(location, currentTarget);
  } catch {
    // A malformed Location is the upstream's bug. Null streams the 3xx through
    // with its `location` dropped, which is more use than a parse error here.
    return null;
  }

  if (!redirectIsInScope(target, currentTarget, route)) {
    const scope = route.redirectScope
      ? `this host or any .${route.redirectScope} subdomain`
      : 'this host only';
    throw new Error(
      `Upstream redirected to ${target.host}, which is outside the scope of ` +
        `the '${route.prefix}' route (allowed: ${scope}). Add a redirectScope ` +
        `to that route in server/src/config.js if this destination is expected.`,
    );
  }

  return target;
}

/**
 * Read the request body into memory.
 *
 * Buffering rather than streaming is what makes a redirect replayable. The first
 * attempt consumes `req`, so a second attempt against the redirect target would
 * otherwise send nothing and the upstream would see a truncated POST.
 *
 * The cost is nil here. Nothing in lib/ uploads — there is no MultipartRequest
 * and no file body anywhere — and on web the Dart side already holds the whole
 * body in memory (`ProxyHttpClient._sendRewritten` reads `request.bodyBytes`)
 * before it reaches this server. The RESPONSE side is untouched and still
 * streams; see `streamUpstreamResponse`, which is where buffering an audio file
 * would actually hurt.
 */
function collectRequestBody(req) {
  return new Promise((resolve, reject) => {
    const chunks = [];
    req.on('data', (chunk) => chunks.push(chunk));
    req.on('end', () => resolve(Buffer.concat(chunks)));
    req.on('error', reject);
  });
}

/**
 * Build the Express handler for `/api/*`.
 *
 * Only ever reached for paths that matched a committed prefix, so by the time
 * it runs the destination is already decided.
 */
function createProxyHandler(options = {}) {
  const timeoutMs = options.upstreamTimeoutMs ?? config.upstreamTimeoutMs;
  // Injectable so tests can point a route at a local echo server instead of
  // depending on youtube.com being up and behaving identically every run.
  const routes = options.routes ?? config.routeByPrefix;

  return function proxyHandler(req, res) {
    const { pathname, search } = splitOriginalUrl(req);
    const route = resolveRoute(pathname, routes);

    if (!route) {
      // Unreachable in practice: the router only mounts this for matched
      // prefixes. Kept as a guard so a future mis-mount fails loudly rather
      // than forwarding somewhere unintended.
      sendError(res, 404, 'No proxy route matches this path.');
      return;
    }

    const target = new URL(upstreamPathFor(route, pathname, search), route.origin);

    // Read before the first attempt so that every attempt — this one and any
    // redirect replay — sends the same bytes. See collectRequestBody.
    collectRequestBody(req)
      .then((body) => {
        requestUpstream({
          req,
          res,
          route,
          target,
          body,
          redirectsLeft: MAX_REDIRECTS,
          timeoutMs,
        });
      })
      .catch((error) => {
        sendError(res, 400, `Could not read the request body: ${error.message}`);
      });
  };
}

/**
 * Dial `target`, then either stream the response back or follow its redirect.
 *
 * Recursive rather than looped so each hop gets its own request, its own timeout
 * and its own error handler, and so a failure on a later hop cannot be reported
 * as a failure of the first.
 */
function requestUpstream({
  req,
  res,
  route,
  target,
  body,
  redirectsLeft,
  timeoutMs,
}) {
  const isHttps = target.protocol === 'https:';

  const headers = forwardHeaders(req, route, target);

  // Taken from the bytes actually being sent rather than trusting the client's
  // content-length, and set only when there is one: a spurious `content-length:
  // 0` on a bodyless request is what YouTube's endpoint rejects, and the Dart
  // side goes to some length not to emit it.
  if (body.length > 0) {
    headers['content-length'] = String(body.length);
  } else {
    delete headers['content-length'];
  }

  const upstreamReq = (isHttps ? https : http).request(
    {
      protocol: target.protocol,
      hostname: target.hostname,
      port: target.port || (isHttps ? 443 : 80),
      path: `${target.pathname}${target.search}`,
      method: req.method,
      headers,
      agent: UPSTREAM_AGENT[isHttps ? 'https' : 'http'],
      timeout: timeoutMs,
    },
    (upstreamRes) => {
      let redirect;
      try {
        redirect = redirectTargetFor(upstreamRes, target, route);
      } catch (error) {
        // Out of scope. Refused loudly rather than passed on, because the
        // browser would follow that location to a host sending no CORS headers.
        upstreamRes.destroy();
        sendError(res, 502, error.message);
        return;
      }

      if (!redirect) {
        streamUpstreamResponse(upstreamRes, res).catch((error) => {
          sendError(res, 502, `Upstream response failed: ${error.message}`);
        });
        return;
      }

      if (redirectsLeft <= 0) {
        upstreamRes.destroy();
        sendError(
          res,
          502,
          `Upstream exceeded ${MAX_REDIRECTS} redirects; the last pointed at ${redirect.href}.`,
        );
        return;
      }

      // The redirect body is a short stub. Draining it returns the socket to the
      // keep-alive pool instead of tearing it down, and the error listener keeps
      // a reset stub from surfacing as an unhandled 'error'.
      upstreamRes.resume();
      upstreamRes.on('error', () => {});

      requestUpstream({
        req,
        res,
        route,
        target: redirect,
        body,
        redirectsLeft: redirectsLeft - 1,
        timeoutMs,
      });
    },
  );

  upstreamReq.on('timeout', () => {
    upstreamReq.destroy(new Error(`Upstream timed out after ${timeoutMs}ms`));
  });

  upstreamReq.on('error', (error) => {
    sendError(res, 502, `Upstream request failed: ${error.message}`);
    return undefined;
  });

  // Stop working for a client that has gone away. Without this an aborted
  // download would leave the upstream socket running until its timeout, and on a
  // redirect chain it would leave one running per hop.
  res.on('close', () => {
    if (!res.writableEnded) upstreamReq.destroy();
  });

  upstreamReq.end(body.length > 0 ? body : undefined);
}

module.exports = {
  createProxyHandler,
  streamUpstreamResponse,
  splitOriginalUrl,
  HOP_BY_HOP_HEADERS,
  RESPONSE_HEADERS_TO_DROP,
  FORCED_USER_AGENT,
  resolveRoute,
  upstreamPathFor,
  forwardHeaders,
  MAX_REDIRECTS,
  REDIRECT_STATUSES,
  redirectIsInScope,
  redirectTargetFor,
  collectRequestBody,
};