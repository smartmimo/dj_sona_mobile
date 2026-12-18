/**
 * Tests for the proxy's header shaping, run against a local fake upstream
 * rather than youtube.com.
 *
 * `createProxyHandler` takes an injectable route table for exactly this reason
 * and `createApp` forwards it, so these exercise the real code path — route
 * resolution, `forwardHeaders`, `streamUpstreamResponse`, the CORS middleware —
 * without a network dependency or a bot-detection flake.
 *
 * They cover the rules that are invisible from the client and fail silently
 * when they change:
 *
 * - the Set-Cookie alias. `Set-Cookie` is a forbidden response-header name, so
 *   a browser client can never read the real one; without the alias,
 *   `WatchPage.get` throws `Unexpected null value` forever.
 * - forcing `origin` and `user-agent` to describe the ROUTE rather than the
 *   page. A youtubei POST carrying a foreign Origin is answered with a 403
 *   "Sorry" HTML page instead of JSON, and a mobile User-Agent makes YouTube
 *   302 to m.youtube.com — a host the youtube route's scope refuses, so the
 *   app sees a 502 on every request made from a phone.
 * - `Access-Control-Expose-Headers`. Without it the browser hides every header
 *   the alias and the downloader depend on.
 * - following redirects. `redirector.googlevideo.com` does not serve bytes; it
 *   302s to a rotating CDN node. A 3xx handed to the browser is chased to a host
 *   that sends no `Access-Control-Allow-Origin`, so the download dies before a
 *   byte arrives — and the Dart rewriter cannot catch it, because it only rewrites
 *   URLs it is handed.
 */
const test = require('node:test');
const assert = require('node:assert/strict');
const http = require('node:http');

const { createApp } = require('../src/app');
const { EXPOSED_HEADERS } = require('../src/cors');
const {
  MAX_REDIRECTS,
  FORCED_USER_AGENT,
  forwardHeaders,
  redirectTargetFor,
} = require('../src/proxy');

const PREFIX = '/api/test';
const APP_ORIGIN = 'http://app.example.test';
const YT_ROUTE = Object.freeze({
  origin: 'https://www.youtube.com',
  prefix: PREFIX,
});

function listen(server) {
  return new Promise((resolve, reject) => {
    server.once('error', reject);
    server.listen(0, '127.0.0.1', () => resolve(server.address().port));
  });
}

function close(server) {
  return new Promise((resolve) => {
    server.close(() => resolve());
    // The fetch client keeps connections alive. Without this, close() waits
    // for them and the run hangs after the first request.
    if (typeof server.closeAllConnections === 'function') {
      server.closeAllConnections();
    }
  });
}

/**
 * Run `body` against a proxy whose single route points at a fake upstream.
 *
 * The route table is replaced rather than appended to, so a test can never
 * reach a real origin by accident. `publicDir` points at a path that does not
 * exist, so the SPA fallback cannot serve anything out of the repo.
 */
async function withProxy(upstreamHandler, body) {
  const upstream = http.createServer(upstreamHandler);
  const upstreamPort = await listen(upstream);

  const app = createApp({
    routes: [{ origin: `http://127.0.0.1:${upstreamPort}`, prefix: PREFIX }],
    publicDir: 'test/__no_such_public_dir__',
  });
  const proxy = http.createServer(app);
  const proxyPort = await listen(proxy);

  try {
    return await body((path) => `http://127.0.0.1:${proxyPort}${path}`);
  } finally {
    await close(proxy);
    await close(upstream);
  }
}

/**
 * Run `body` against a proxy plus TWO fake upstreams, so a redirect can be
 * tested the way the real one happens.
 *
 * The real redirect is cross-host, not cross-path: `redirector.googlevideo.com`
 * 302s to a specific CDN node. A single server cannot express that, because a
 * same-host hop is in scope by default and would prove nothing about the scope
 * rule. So the route names the first upstream `localhost` and the redirect
 * targets `127.0.0.1` — different hostnames to `redirectIsInScope`, which is
 * what makes the rule observable, and both resolve here, so neither hop touches
 * the network.
 *
 * Handlers are called as `(req, res, ctx)`; `ctx` is filled in once both
 * servers are listening, because a handler cannot know the other's port when
 * the test is written.
 */
async function withRedirectTopology({ firstHandler, secondHandler, redirectScope }, body) {
  const ctx = {};

  const first = http.createServer((req, res) => firstHandler(req, res, ctx));
  const firstPort = await listen(first);

  const second = http.createServer((req, res) => secondHandler(req, res, ctx));
  const secondPort = await listen(second);

  ctx.firstOrigin = `http://localhost:${firstPort}`;
  ctx.secondOrigin = `http://127.0.0.1:${secondPort}`;

  const route = { origin: ctx.firstOrigin, prefix: PREFIX };
  if (redirectScope !== undefined) route.redirectScope = redirectScope;

  const app = createApp({
    routes: [route],
    publicDir: 'test/__no_such_public_dir__',
  });
  const proxy = http.createServer(app);
  const proxyPort = await listen(proxy);

  try {
    return await body({
      url: (path) => `http://127.0.0.1:${proxyPort}${path}`,
      ctx,
    });
  } finally {
    await close(proxy);
    await close(first);
    await close(second);
  }
}

test('re-emits upstream Set-Cookie under the alias, and keeps the real header', async () => {
  const cookies = ['SOCS=CAI; Path=/; Secure', 'PREF=hl=en; Path=/; Secure'];

  await withProxy((req, res) => {
    res.writeHead(200, {
      'content-type': 'text/html; charset=utf-8',
      'set-cookie': cookies,
    });
    res.end('<html>watch page</html>');
  }, async (url) => {
    const response = await fetch(url(`${PREFIX}/watch?v=abc`), {
      headers: { origin: APP_ORIGIN },
    });

    assert.equal(response.status, 200);

    // The real header still goes out: the browser stores these for the
    // proxy's own origin, which is what lets a later proxied request carry
    // them back.
    assert.deepEqual(response.headers.getSetCookie(), cookies);

    // The same bytes, under a name JavaScript is allowed to read. Joined with
    // "," and NOT ", " — the consumer's split regex needs a word character
    // immediately after the comma, and a space ends every match but the first.
    // See the note at the emission site in proxy.js.
    assert.equal(
      response.headers.get('x-upstream-set-cookie'),
      'SOCS=CAI; Path=/; Secure,PREF=hl=en; Path=/; Secure',
    );

    // Useless unless the CORS layer exposes it.
    assert.ok(
      EXPOSED_HEADERS.includes('X-Upstream-Set-Cookie'),
      'the alias must be listed in EXPOSED_HEADERS or the browser hides it',
    );
    assert.match(
      response.headers.get('access-control-expose-headers'),
      /X-Upstream-Set-Cookie/,
    );

    // The body has to survive; the watch page is parsed out of it.
    assert.equal(await response.text(), '<html>watch page</html>');
  });
});

test('emits no alias when the upstream sent no cookies', async () => {
  await withProxy((req, res) => {
    res.writeHead(200, { 'content-type': 'application/json' });
    res.end('{}');
  }, async (url) => {
    const response = await fetch(url(`${PREFIX}/youtubei/v1/player`), {
      method: 'POST',
      headers: { origin: APP_ORIGIN, 'content-type': 'application/json' },
      body: '{}',
    });

    assert.equal(response.status, 200);
    // An empty alias would be worse than none: the client could not tell "no
    // cookies" from "the proxy did not run", and an empty set-cookie would
    // satisfy a downstream null check while carrying nothing.
    assert.equal(response.headers.get('x-upstream-set-cookie'), null);
    assert.deepEqual(response.headers.getSetCookie(), []);
    assert.equal(await response.text(), '{}');
  });
});

test('a byte-range response keeps the headers the downloader depends on', async () => {
  await withProxy((req, res) => {
    res.writeHead(206, {
      'content-type': 'audio/mp4',
      'content-range': 'bytes 0-1023/4096',
      'accept-ranges': 'bytes',
      'content-length': '1024',
    });
    res.end(Buffer.alloc(1024, 7));
  }, async (url) => {
    const response = await fetch(url(`${PREFIX}/videoplayback`), {
      headers: { origin: APP_ORIGIN, range: 'bytes=0-1023' },
    });

    assert.equal(response.status, 206);
    // A missing Content-Range makes a successful 206 look like a truncated or
    // corrupt file, so both it and Accept-Ranges must reach the client.
    assert.equal(response.headers.get('content-range'), 'bytes 0-1023/4096');
    assert.equal(response.headers.get('accept-ranges'), 'bytes');

    const expose = response.headers.get('access-control-expose-headers') ?? '';
    assert.match(expose, /Content-Range/);
    assert.match(expose, /Accept-Ranges/);

    assert.equal((await response.arrayBuffer()).byteLength, 1024);
  });
});

test('merges Vary rather than overwriting the CORS one', async () => {
  await withProxy((req, res) => {
    res.writeHead(200, {
      'content-type': 'application/json',
      vary: 'Accept-Encoding',
    });
    res.end('{}');
  }, async (url) => {
    const response = await fetch(url(`${PREFIX}/x`), {
      headers: { origin: APP_ORIGIN },
    });

    // The CORS middleware records Origin first. A plain setHeader from the
    // upstream would drop it, and a cache entry served without `Vary: Origin`
    // can be handed to a different origin with the wrong Allow-Origin.
    const vary = response.headers.get('vary') ?? '';
    assert.match(vary, /Origin/);
    assert.match(vary, /Accept-Encoding/);
  });
});

test('error responses carry the CORS headers too', async () => {
  await withProxy(() => {
    // Never answered: /api/nope matches no route, which is the sendError(404)
    // path.
  }, async (url) => {
    const response = await fetch(url('/api/nope'), {
      headers: { origin: APP_ORIGIN },
    });

    // A proxy that set CORS headers only on success turns a backend failure
    // into an opaque "blocked by CORS" in the console instead of a readable
    // status code.
    assert.equal(response.status, 404);
    assert.equal(
      response.headers.get('access-control-allow-origin'),
      APP_ORIGIN,
    );
    assert.ok(response.headers.get('access-control-expose-headers'));
  });
});

test('forwardHeaders forces origin to the route and rewrites host', () => {
  const headers = forwardHeaders(
    {
      headers: {
        origin: APP_ORIGIN,
        host: 'app.example.test',
        'user-agent': 'flutter-test',
        'x-custom': 'kept',
        connection: 'keep-alive',
      },
    },
    YT_ROUTE,
  );

  // Origin describes the route, never the page. Verified against the live
  // youtubei endpoint: the identical payload is accepted with the route's OWN
  // origin (200 JSON) and rejected with a foreign one (403 "Sorry" HTML), so
  // speaking for the route is strictly safer than saying nothing.
  assert.equal(headers.origin, 'https://www.youtube.com');
  assert.notEqual(headers.origin, APP_ORIGIN);

  // `host` must describe the UPSTREAM, not the client's view of us.
  assert.equal(headers.host, 'www.youtube.com');
  // The client's UA is discarded, not merged: see the next test.
  assert.notEqual(headers['user-agent'], 'flutter-test');
  assert.equal(headers['x-custom'], 'kept');
  // Hop-by-hop headers describe a single transport hop.
  assert.equal(headers.connection, undefined);
});

test('forwardHeaders overrides a mobile user-agent with the desktop one', () => {
  const mobile =
    'Mozilla/5.0 (Linux; Android 10; K) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Mobile Safari/537.36';

  // A browser ALWAYS sends a User-Agent, and on web the app cannot set one —
  // it is a forbidden header name, so fetch/XHR drop the attempt. The old
  // `headers['user-agent'] ??= ...` therefore never fired for a browser client
  // and the phone's UA reached YouTube verbatim. YouTube UA-sniffs and answers
  // with `302 -> m.youtube.com`, which the youtube route's scope refuses, so
  // every request from a phone came back as a 502. Overriding is the fix.
  const headers = forwardHeaders(
    { headers: { 'user-agent': mobile, accept: '*/*' } },
    YT_ROUTE,
  );

  assert.equal(headers['user-agent'], FORCED_USER_AGENT);
  assert.doesNotMatch(headers['user-agent'], /Mobile/);
});

test('forwardHeaders supplies the desktop user-agent when the client sent none', () => {
  const headers = forwardHeaders({ headers: { accept: '*/*' } }, YT_ROUTE);

  // Node's default is `node/24`, which YouTube's bot detection treats
  // differently from a browser.
  assert.equal(headers['user-agent'], FORCED_USER_AGENT);
  assert.match(headers['user-agent'], /^Mozilla\/5\.0/);
});

test('a route may override the origin and user-agent it presents as', () => {
  const route = Object.freeze({
    origin: 'https://open.spotify.com',
    prefix: PREFIX,
    originHeader: 'https://www.youtube.com',
    userAgent: 'custom-agent/1.0',
  });

  const headers = forwardHeaders({ headers: {} }, route);

  // The escape hatch documented in config.js: Origin always equals the route's
  // base URL unless a route names something else.
  assert.equal(headers.origin, 'https://www.youtube.com');
  assert.equal(headers['user-agent'], 'custom-agent/1.0');
  // `host` still describes the machine being dialled, not the Origin.
  assert.equal(headers.host, 'open.spotify.com');
});

test('the forced origin and user-agent reach the upstream on the wire', async () => {
  let seen = null;

  await withProxy((req, res) => {
    seen = { origin: req.headers.origin, userAgent: req.headers['user-agent'] };
    res.writeHead(200, { 'content-type': 'application/json' });
    res.end('{}');
  }, async (url) => {
    const response = await fetch(url(`${PREFIX}/results?search_query=test`), {
      headers: {
        origin: APP_ORIGIN,
        // A phone. A browser cannot be stopped from sending its own UA, which
        // is exactly why the proxy has to override rather than default.
        'user-agent':
          'Mozilla/5.0 (Linux; Android 10; K) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Mobile Safari/537.36',
      },
    });

    assert.equal(response.status, 200);

    // The unit tests above prove forwardHeaders COMPUTES the right values; this
    // proves they survive the trip onto the wire, which is where the bug lived
    // — the computed value was correct and then never used.
    //
    // Origin is the ROUTE's base URL (the fake upstream), not the app's page.
    assert.match(seen.origin, /^http:\/\/127\.0\.0\.1:/);
    assert.notEqual(seen.origin, APP_ORIGIN);

    // The desktop UA, not the phone's.
    assert.equal(seen.userAgent, FORCED_USER_AGENT);
    assert.doesNotMatch(seen.userAgent, /Mobile/);
  });
});

// ---------------------------------------------------------------------------
// Redirects
//
// The failure these cover is silent from the Dart side. The proxy answers 302,
// the browser chases it to a googlevideo node, that node sends no CORS headers,
// and the download is blocked before a byte arrives — reported only as a CORS
// error naming a host the app never asked for.
// ---------------------------------------------------------------------------

test('follows a cross-host redirect so the browser never sees a 3xx', async () => {
  let secondHop = null;

  await withRedirectTopology({
    redirectScope: '127.0.0.1',

    firstHandler: (req, res, ctx) => {
      res.writeHead(302, {
        location: `${ctx.secondOrigin}/videoplayback?sig=abc`,
        'content-type': 'text/html',
      });
      res.end('<html>redirected</html>');
    },

    secondHandler: (req, res) => {
      secondHop = { range: req.headers.range, host: req.headers.host };
      res.writeHead(206, {
        'content-type': 'audio/mp4',
        'content-range': 'bytes 0-1023/4096',
        'accept-ranges': 'bytes',
        'content-length': '1024',
      });
      res.end(Buffer.alloc(1024, 7));
    },
  }, async ({ url }) => {
    const response = await fetch(url(`${PREFIX}/videoplayback?sig=abc`), {
      headers: { origin: APP_ORIGIN, range: 'bytes=0-1023' },
    });

    // One response from the proxy's own origin. `redirected` is the assertion
    // that matters: it is false only if the browser did no chasing itself.
    assert.equal(response.redirected, false);
    assert.equal(response.status, 206);
    assert.equal(response.headers.get('location'), null);

    // The hop kept the request headers the download depends on. A lost Range
    // turns a partial fetch into a whole-file one; a `host` naming the
    // redirector sends the node a request for a virtual host it does not serve.
    assert.equal(secondHop.range, 'bytes=0-1023');
    assert.notEqual(secondHop.host, 'localhost');

    assert.equal(response.headers.get('content-range'), 'bytes 0-1023/4096');
    assert.equal((await response.arrayBuffer()).byteLength, 1024);
  });
});

test('replays the request body on the redirect hop', async () => {
  let replayed = null;
  const payload = '{"videoId":"abc"}';

  await withRedirectTopology({
    redirectScope: '127.0.0.1',

    firstHandler: (req, res, ctx) => {
      // Drain what the proxy sent so the socket is not left holding a body the
      // first hop has no use for.
      req.resume();
      res.writeHead(302, { location: `${ctx.secondOrigin}/youtubei/v1/player` });
      res.end();
    },

    secondHandler: (req, res) => {
      const chunks = [];
      req.on('data', (chunk) => chunks.push(chunk));
      req.on('end', () => {
        replayed = {
          body: Buffer.concat(chunks).toString(),
          contentLength: req.headers['content-length'],
          contentType: req.headers['content-type'],
        };
        res.writeHead(200, { 'content-type': 'application/json' });
        res.end('{}');
      });
    },
  }, async ({ url }) => {
    const response = await fetch(url(`${PREFIX}/youtubei/v1/player`), {
      method: 'POST',
      headers: { origin: APP_ORIGIN, 'content-type': 'application/json' },
      body: payload,
    });

    assert.equal(response.status, 200);

    // The first attempt consumes the request stream, so without buffering the
    // body the second attempt would send nothing and the upstream would see a
    // truncated POST — a 400 that looks like a bad payload, not a proxy bug.
    assert.deepEqual(replayed, {
      body: payload,
      contentLength: String(payload.length),
      contentType: 'application/json',
    });
  });
});

test('refuses a redirect that leaves the route scope, and does not pass it on', async () => {
  let reachedSecondHop = false;

  await withRedirectTopology({
    // No redirectScope: only the route's own host may be followed to.
    firstHandler: (req, res, ctx) => {
      res.writeHead(302, { location: `${ctx.secondOrigin}/videoplayback` });
      res.end();
    },
    secondHandler: (req, res) => {
      reachedSecondHop = true;
      res.writeHead(200, { 'content-type': 'text/plain' });
      res.end('should never be reached');
    },
  }, async ({ url }) => {
    const response = await fetch(url(`${PREFIX}/videoplayback`), {
      headers: { origin: APP_ORIGIN },
    });

    // Refused loudly rather than forwarded. A browser that received this 302
    // would chase it to a host sending no CORS headers — the exact failure this
    // exists to remove — and the message has to say what to change.
    assert.equal(response.status, 502);
    assert.equal(response.headers.get('location'), null);
    assert.equal(reachedSecondHop, false, 'must refuse before dialling, not after');

    const body = await response.json();
    assert.match(body.error, /outside the scope/);
    assert.match(body.error, /redirectScope/);
  });
});

test('gives up after MAX_REDIRECTS instead of spinning', async () => {
  let hops = 0;

  await withProxy((req, res) => {
    hops += 1;
    // Relative, so every hop stays on this host and is in scope without a
    // redirectScope. This is the case the cap exists for: an origin that
    // redirects to itself. A cross-host chain is bounded separately, by the
    // route's scope — which is checked against the ROUTE on every hop, not
    // against the host we are currently on, so a chain has to stay inside it
    // throughout rather than being able to wander out and back.
    res.writeHead(302, { location: '/loop' });
    res.end();
  }, async (url) => {
    const response = await fetch(url(`${PREFIX}/loop`), {
      headers: { origin: APP_ORIGIN },
    });

    // Without the cap this holds a client connection and an upstream socket on
    // every lap, forever.
    assert.equal(response.status, 502);
    assert.ok(
      hops <= MAX_REDIRECTS + 1,
      `expected at most ${MAX_REDIRECTS + 1} hops, made ${hops}`,
    );
    assert.match((await response.json()).error, /exceeded/);
  });
});

test('a 3xx with no location reaches the client with the location dropped', async () => {
  await withProxy((req, res) => {
    res.writeHead(302, { 'content-type': 'text/html' });
    res.end();
  }, async (url) => {
    const response = await fetch(url(`${PREFIX}/x`), {
      headers: { origin: APP_ORIGIN },
    });

    // Nothing to follow, so the status is real — but the header must not be
    // re-emitted, or the browser would make a request the proxy declined.
    assert.equal(response.status, 302);
    assert.equal(response.headers.get('location'), null);
  });
});

test('redirectTargetFor follows only hosts inside the route scope', () => {
  const route = { prefix: PREFIX, redirectScope: 'googlevideo.com' };
  const current = new URL('https://redirector.googlevideo.com/videoplayback?x=1');

  const target = (location) =>
    redirectTargetFor({ statusCode: 302, headers: { location } }, current, route);

  // The real case: the redirector points at a rotating CDN node.
  assert.equal(
    target('https://rr1---sn-5uh5o-f5fk.googlevideo.com/videoplayback?x=1').hostname,
    'rr1---sn-5uh5o-f5fk.googlevideo.com',
  );

  // A relative location resolves against the URL just called.
  assert.equal(target('/final').pathname, '/final');
  // Protocol-relative too.
  assert.equal(
    target('//cdn.googlevideo.com/final').hostname,
    'cdn.googlevideo.com',
  );

  // A lookalike is refused: it contains the scope but does not end with it.
  assert.throws(
    () => target('https://googlevideo.com.evil.example/x'),
    /outside the scope/,
  );
  // The scope appearing in a PATH is not a scope either.
  assert.throws(
    () => target('https://evil.example/googlevideo.com/x'),
    /outside the scope/,
  );
  // A downgrade to plaintext is refused even when the host is in scope: a signed
  // media URL must not be handed to a plaintext hop.
  assert.throws(() => target('http://rr1.googlevideo.com/x'), /outside the scope/);
});

test('redirectTargetFor returns null when there is nothing to follow', () => {
  const route = { prefix: PREFIX };
  const current = new URL('https://www.youtube.com/watch?v=abc');

  const target = (statusCode, headers) =>
    redirectTargetFor({ statusCode, headers }, current, route);

  // Not a redirect at all.
  assert.equal(target(200, {}), null);
  // A 3xx with no location: nothing to do, so stream it through.
  assert.equal(target(302, {}), null);
  // 300 offers several representations and names no single target; picking one
  // would be the proxy guessing.
  assert.equal(target(300, { location: '/x' }), null);
  // A malformed location is the upstream's bug. Streaming the 3xx through with
  // its location dropped beats a parse error surfacing here.
  assert.equal(target(302, { location: 'http://' }), null);

  // Without a redirectScope, only the route's own host is reachable.
  assert.throws(
    () => target(302, { location: 'https://elsewhere.example/x' }),
    /outside the scope/,
  );
  // The route's own host always is, scope or not.
  assert.equal(
    target(302, { location: 'https://www.youtube.com/other' }).pathname,
    '/other',
  );
});