/**
 * Tests for the /api/probe diagnostic.
 *
 * Run against a fake YouTube rather than the real one: the probe's job is to
 * report what YouTube would say, and a test that dialled youtube.com would be
 * testing Google's bot detection instead of this code.
 *
 * The fake reproduces the one behaviour that matters most — the player call is
 * answered differently depending on whether the watch-page cookies were carried
 * — because that distinction is the whole reason the diagnostic exists. A probe
 * that skips the harvest reports LOGIN_REQUIRED from a host YouTube is perfectly
 * happy with, which is a false BLOCKED and would send someone off to re-platform
 * a working deployment.
 */
const test = require('node:test');
const assert = require('node:assert/strict');
const http = require('node:http');

const { createApp } = require('../src/app');
const { isVideoId } = require('../src/probe');

const VALID_ID = 'JGwWNGJdvx8';

function listen(server) {
  return new Promise((resolve, reject) => {
    server.once('error', reject);
    server.listen(0, '127.0.0.1', () => resolve(server.address().port));
  });
}

function close(server) {
  return new Promise((resolve) => {
    server.close(() => resolve());
    // The fetch client keeps connections alive; without this close() waits for
    // them and the run hangs after the first request.
    if (typeof server.closeAllConnections === 'function') {
      server.closeAllConnections();
    }
  });
}

/**
 * Stand up a fake YouTube: /egress, /watch, /player and /media on one server.
 *
 * `playability` is what /player answers when the request DOES carry cookies;
 * without cookies it always answers LOGIN_REQUIRED, mirroring the real gate.
 */
async function withFakeYoutube(options, body) {
  const playability = options.playability ?? 'OK';
  const cookieNames = options.cookieNames ?? ['VISITOR_INFO1_LIVE', 'YSC'];
  const ctx = { hits: [], requests: [] };

  const upstream = http.createServer((req, res) => {
    const { pathname } = new URL(req.url, 'http://127.0.0.1');
    ctx.hits.push(pathname);
    // Recorded so a test can assert what actually reached the wire, rather than
    // taking the probe's own account of what it sent on trust.
    ctx.requests.push({ pathname, headers: req.headers });

    if (pathname === '/egress') {
      res.writeHead(200, { 'content-type': 'application/json' });
      res.end(
        JSON.stringify({
          status: 'success',
          query: '203.0.113.9',
          city: 'Testville',
          regionName: 'Testshire',
          country: 'TL',
          isp: 'Fake ISP',
          as: 'AS64496 Fake ISP',
          mobile: false,
          proxy: false,
          hosting: true,
        }),
      );
      return;
    }

    if (pathname === '/watch') {
      res.writeHead(200, {
        'content-type': 'text/html; charset=utf-8',
        'set-cookie': cookieNames.map((name) => `${name}=SECRET-${name}; Path=/; Secure`),
      });
      res.end(
        '<html><meta property="og:url" content="https://www.youtube.com/watch">' +
          '"visitorData":"CgtmYWtlLXZpc2l0b3ItREFUQQ"' +
          '</html>',
      );
      return;
    }

    if (pathname === '/player') {
      const chunks = [];
      req.on('data', (chunk) => chunks.push(chunk));
      req.on('end', () => {
        const authenticated = Boolean(req.headers.cookie);
        ctx.lastPlayerAuth = authenticated;
        ctx.lastPlayerBody = Buffer.concat(chunks).toString();

        if (!authenticated || playability !== 'OK') {
          res.writeHead(200, { 'content-type': 'application/json' });
          res.end(
            JSON.stringify({
              playabilityStatus: {
                status: 'LOGIN_REQUIRED',
                reason: 'Sign in to confirm you are not a bot',
              },
            }),
          );
          return;
        }

        res.writeHead(200, {
          'content-type': 'application/json',
          'x-fake-yt': 'yes',
        });
        res.end(
          JSON.stringify({
            playabilityStatus: { status: 'OK' },
            streamingData: {
              adaptiveFormats: [
                // A video format at a HIGHER bitrate than the audio one, so a
                // picker that forgets the audio/ filter gets the wrong itag.
                { itag: 18, mimeType: 'video/mp4', bitrate: 700000, url: `${ctx.mediaOrigin}/media` },
                {
                  itag: 251,
                  mimeType: 'audio/webm; codecs="opus"',
                  bitrate: 151105,
                  url: `${ctx.mediaOrigin}/media`,
                },
              ],
            },
          }),
        );
      });
      return;
    }

    if (pathname === '/media') {
      res.writeHead(206, {
        'content-type': 'audio/webm',
        'content-range': 'bytes 0-2047/4159651',
        'accept-ranges': 'bytes',
        'content-length': '2048',
        server: 'gvs 1.0',
      });
      res.end(Buffer.alloc(2048, 3));
      return;
    }

    res.writeHead(404, { 'content-type': 'text/plain' });
    res.end('not found');
  });

  const port = await listen(upstream);
  ctx.mediaOrigin = `http://127.0.0.1:${port}`;

  const app = createApp({
    routes: [],
    publicDir: 'test/__no_such_public_dir__',
    probeEndpoints: {
      watch: (videoId) => `http://127.0.0.1:${port}/watch?v=${videoId}`,
      player: `http://127.0.0.1:${port}/player`,
      egress: `http://127.0.0.1:${port}/egress`,
    },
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
    await close(upstream);
  }
}

test('isVideoId accepts an 11-character id and rejects everything else', () => {
  assert.ok(isVideoId(VALID_ID));
  assert.ok(isVideoId('dQw4w9WgXcQ'));
  assert.ok(isVideoId('aaaaaaaaaaa'));

  assert.ok(!isVideoId(''), 'empty');
  assert.ok(!isVideoId('short'), 'too short');
  assert.ok(!isVideoId('aaaaaaaaaaaa'), 'too long');
  assert.ok(!isVideoId('aaaaaaaaa!a'), 'a character YouTube does not use in an id');
  assert.ok(!isVideoId(null));
  assert.ok(!isVideoId(undefined));
  // A repeated ?videoId= arrives as an array. Rejecting it beats coercing to a
  // guess about which one the caller meant.
  assert.ok(!isVideoId([VALID_ID]));
});

test('a host YouTube accepts reports playable end to end', async () => {
  await withFakeYoutube({}, async ({ url, ctx }) => {
    const response = await fetch(url('/api/probe'));

    // 200 rather than 404: the probe is mounted ahead of the proxy handler,
    // which claims every path under /api and would answer it 404, since no
    // route in config.js is named `probe`.
    assert.equal(response.status, 200);

    const result = await response.json();
    assert.equal(result.verdict, 'playable');
    assert.equal(result.videoId, VALID_ID);

    // The watch page was fetched, and its cookies carried into the player call.
    assert.equal(result.watch.status, 200);
    assert.equal(result.watch.hasOgUrl, true);
    assert.equal(result.watch.hasVisitorData, true);
    assert.deepEqual(result.watch.cookieNames, ['VISITOR_INFO1_LIVE', 'YSC']);
    assert.equal(ctx.lastPlayerAuth, true, 'the credentialed call must carry cookies');

    // The anonymous call is reported alongside it. The gap between the two is
    // the signal: same host, same client, different answer.
    assert.equal(result.anonymous.playability, 'LOGIN_REQUIRED');
    assert.equal(result.player.playability, 'OK');
    assert.equal(result.player.adaptiveFormatCount, 2);

    // Highest-bitrate AUDIO-only format. The fake offers a video format at a
    // higher bitrate, so a picker that drops the audio/ filter gets 18.
    assert.equal(result.audio.itag, 251);
    assert.match(result.audio.mimeType, /^audio\//);

    assert.equal(result.media.status, 206);
    assert.equal(result.media.bytes, 2048);
    assert.equal(result.media.contentRange, 'bytes 0-2047/4159651');

    assert.equal(result.egress.ip, '203.0.113.9');
    assert.equal(result.egress.hosting, true);
    assert.ok(result.durationMs >= 0);
  });
});

test('a host YouTube refuses reports blocked, not error', async () => {
  await withFakeYoutube({ playability: 'LOGIN_REQUIRED' }, async ({ url }) => {
    const response = await fetch(url('/api/probe'));

    // 200, not 5xx: the diagnostic ran and produced an answer. A blocked host
    // is a finding, not a failure — mapping it to 502 would make "YouTube
    // refuses this IP" indistinguishable from "the probe could not run".
    assert.equal(response.status, 200);

    const result = await response.json();
    assert.equal(result.verdict, 'blocked');
    assert.equal(result.player.playability, 'LOGIN_REQUIRED');
    assert.match(result.player.reason, /Sign in to confirm/);

    // No point fetching media from a manifest that was never handed over.
    assert.equal(result.audio, null);
    assert.equal(result.media, null);
  });
});

test('a malformed videoId is rejected before anything is dialled', async () => {
  await withFakeYoutube({}, async ({ url, ctx }) => {
    const response = await fetch(url('/api/probe?videoId=not-a-real-id'));

    assert.equal(response.status, 400);
    assert.match((await response.json()).error, /11 characters/);

    // Validation happens ahead of the probe, so not one request left.
    assert.deepEqual(ctx.hits, []);
  });
});

test('does not lift the harvested session to the top level', async () => {
  await withFakeYoutube({}, async ({ url }) => {
    const result = await (await fetch(url('/api/probe'))).json();

    // The cookie header and visitor data are inputs to the next stage, not
    // results of it. Reporting them as top-level fields would duplicate them
    // across every stage that carries them.
    assert.equal(result.watch.cookieHeader, undefined);
    assert.equal(result.watch.visitorData, undefined);
  });
});

test('reports the headers sent and received at every step', async () => {
  await withFakeYoutube({}, async ({ url, ctx }) => {
    const result = await (await fetch(url('/api/probe'))).json();

    // Sent — what we asked the transport to put on the wire. `origin` in
    // particular: a youtubei POST with a foreign Origin is answered with a 403
    // HTML page, which would otherwise read as a blocked host.
    assert.equal(result.watch.headers.sent.origin, 'https://www.youtube.com');
    assert.equal(result.player.headers.sent.origin, 'https://www.youtube.com');
    assert.ok(result.player.headers.sent['user-agent'], 'the forced UA should be reported');
    assert.ok(
      result.player.headers.sent['x-goog-visitor-id'],
      'the visitor id should be reported as sent',
    );

    // Received — what the upstream actually answered with.
    assert.equal(result.watch.headers.received['content-type'], 'text/html; charset=utf-8');
    assert.equal(result.player.headers.received['x-fake-yt'], 'yes');
    assert.equal(result.media.headers.received.server, 'gvs 1.0');

    // And the session really crossed the wire, not merely reported as sent.
    const playerCall = ctx.requests.find((r) => r.pathname === '/player' && r.headers.cookie);
    assert.ok(playerCall, 'the credentialed call must carry a cookie header');
    assert.match(
      playerCall.headers.cookie,
      /VISITOR_INFO1_LIVE=SECRET-VISITOR_INFO1_LIVE/,
    );
  });
});

test('sends every request from a frozen copy of the headers', async () => {
  await withFakeYoutube({}, async ({ url, ctx }) => {
    const result = await (await fetch(url('/api/probe'))).json();

    // Vercel's runtime writes x-vercel-id and x-invocation-id onto the object
    // handed to fetch, so the probe freezes a copy before sending. Node is not
    // strict-mode, so that write is dropped rather than thrown: `frozen` stays
    // true and no request is retried.
    assert.equal(result.watch.headers.frozen, true);
    assert.equal(result.player.headers.frozen, true);
    assert.equal(result.media.headers.frozen, true);
    assert.equal(result.watch.headers.freezeError, null);
    assert.equal(result.player.headers.freezeError, null);
    assert.equal(result.media.headers.freezeError, null);

    // A rejected freeze would have retried unfrozen, adding a call. Egress is
    // excluded because describeEgress caches at module scope and the suite shares
    // one process, so whether it appears here depends on test order.
    assert.deepEqual(
      ctx.hits.filter((pathname) => pathname !== '/egress'),
      ['/watch', '/player', '/player', '/media'],
    );

    // Freezing must not cost anything the probe depends on.
    const playerCall = ctx.requests.find((r) => r.pathname === '/player' && r.headers.cookie);
    assert.ok(playerCall, 'the credentialed call must carry a cookie header');
    assert.equal(playerCall.headers['x-goog-visitor-id'], 'CgtmYWtlLXZpc2l0b3ItREFUQQ');
  });
});