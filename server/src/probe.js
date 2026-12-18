'use strict';

const { FORCED_USER_AGENT } = require('./proxy');

/**
 * The egress probe.
 *
 * Answers one question: will YouTube serve this app from the IP this process
 * runs on? That decides where `server/` can be deployed, and it cannot be
 * answered by reading code — only by asking from the host in question.
 *
 * It replays what the Flutter app actually sends, in the order the app sends
 * it:
 *
 *   1. the watch page, to harvest the cookies and visitorData that
 *      `youtube_explode_dart` re-sends on every player call;
 *   2. the VISIONOS player request from lib/utils/youtube_utils.dart:50;
 *   3. a byte-range fetch of the highest-bitrate audio-only stream.
 *
 * Step 1 is not optional. Sent anonymously, the player call returns
 * LOGIN_REQUIRED even from an egress range YouTube is perfectly happy with, so
 * a probe that skips the harvest reports a false BLOCKED. Both variants are run
 * and reported: when they disagree, the gap is the cookie harvest doing its job,
 * which is itself the useful signal.
 *
 * Step 3 matters because signed googlevideo URLs are bound to the IP that
 * requested them — the URL carries an explicit `ip=` parameter and Google
 * verifies it — so this also proves the binding the proxy depends on when it
 * both resolves and streams.
 *
 * Shared by `scripts/ip-probe.js` (CLI) and `src/probe-route.js` (HTTP) so the
 * two cannot drift into answering different questions.
 */

/**
 * Mirrors `YoutubeUtils.visionos` in lib/utils/youtube_utils.dart:50. Keep the
 * two in step: a probe that tests a different client than the app sends answers
 * a different question.
 */
const CLIENT = Object.freeze({
  clientName: 'VISIONOS',
  clientVersion: '1.02',
  deviceMake: 'Apple',
  deviceModel: 'RealityDevice17,1',
  // lib/utils/youtube_utils.dart:58
  userAgent:
    'Mozilla/5.0 (Macintosh; Intel Mac OS X 15_7_3) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15',
  osName: 'visionOS',
  osVersion: '26.5.23O471',
  hl: 'en',
  timeZone: 'UTC',
  utcOffsetMinutes: 0,
});

/** A video that is stable, not age-gated, and has audio. */
const DEFAULT_VIDEO_ID = 'JGwWNGJdvx8';

/**
 * YouTube video ids are exactly 11 characters of [A-Za-z0-9_-]. The probe takes
 * one from a query string, so it is validated rather than interpolated: the
 * destination is fixed either way, but an unvalidated id would end up inside a
 * URL this process dials.
 */
const VIDEO_ID_PATTERN = /^[A-Za-z0-9_-]{11}$/;

const TIMEOUT_MS = 30000;

/**
 * The egress lookup is a third-party service with a rate limit, and the probe is
 * reachable over HTTP. Cached per process so a burst cannot spend it.
 * Serverless containers are short-lived, so this bounds rather than guarantees.
 */
const EGRESS_CACHE_TTL_MS = 60000;

const DEFAULT_ENDPOINTS = Object.freeze({
  watch: (videoId) => `https://www.youtube.com/watch?v=${videoId}&hl=en`,
  player: 'https://www.youtube.com/youtubei/v1/player?prettyPrint=false',
  egress:
    'http://ip-api.com/json/?fields=status,country,regionName,city,isp,org,as,query,mobile,proxy,hosting',
});

function isVideoId(value) {
  return typeof value === 'string' && VIDEO_ID_PATTERN.test(value);
}

/**
 * The headers the proxy itself would put on the wire.
 *
 * `origin` is the ROUTE's base URL, never the caller's page: a youtubei POST
 * carrying a foreign Origin is answered with a 403 "Sorry" HTML page instead of
 * JSON, which would read as a probe failure rather than a header mistake. See
 * the note in test/proxy.test.js.
 */
function upstreamHeaders(extra) {
  return Object.assign(
    {
      origin: 'https://www.youtube.com',
      'user-agent': FORCED_USER_AGENT,
    },
    extra,
  );
}

/**
 * Send the headers from a frozen copy.
 *
 * On Vercel the runtime writes x-vercel-id and x-invocation-id onto the object
 * we hand to fetch, so every outbound request leaves carrying a header that
 * identifies its own invocation — a datacenter signal worth keeping away from
 * YouTube. A frozen target refuses those writes: Object.assign onto a
 * non-extensible object is a no-op in sloppy mode.
 *
 * A strict-mode runtime throws on the same write instead, so this retries
 * unfrozen rather than losing the probe. Which path ran is reported as `frozen`
 * because "the freeze held" and "the freeze was refused" are very different
 * findings about what the runtime is doing.
 */
async function fetchFrozen(url, headers, options = {}) {
  const frozen = Object.assign({}, headers);
  Object.freeze(frozen);

  try {
    const response = await fetch(url, Object.assign({}, options, { headers: frozen }));
    return { response, sent: frozen, frozen: true };
  } catch (error) {
    const response = await fetch(url, Object.assign({}, options, { headers }));
    return {
      response,
      sent: headers,
      frozen: false,
      freezeError: error?.message ?? String(error),
    };
  }
}

/**
 * Response headers as a plain object.
 *
 * `set-cookie` is replaced by the real array where the platform exposes one:
 * Headers.forEach collapses it into a single comma-joined string, and expiry
 * dates contain commas, so the joined form cannot be split back apart.
 */
function responseHeadersOf(response) {
  const headers = {};
  response.headers.forEach((value, name) => {
    headers[name] = value;
  });
  if (typeof response.headers.getSetCookie === 'function') {
    const setCookies = response.headers.getSetCookie();
    if (setCookies.length > 0) headers['set-cookie'] = setCookies;
  }
  return headers;
}

let egressCache = null;

/**
 * Where this process's traffic appears to come from, and whether any service
 * already labels it as hosting/proxy traffic. Best-effort by design: a failure
 * here is reported as null rather than aborting the probe, because the YouTube
 * verdict is the part that matters.
 */
async function describeEgress(endpoints, { cache = true } = {}) {
  if (cache && egressCache && Date.now() - egressCache.at < EGRESS_CACHE_TTL_MS) {
    return egressCache.value;
  }

  let value = null;
  try {
    const response = await fetch(endpoints.egress, { signal: AbortSignal.timeout(10000) });
    if (response.ok) {
      const json = await response.json();
      if (json && json.status === 'success') {
        value = {
          ip: json.query,
          city: json.city,
          regionName: json.regionName,
          country: json.country,
          isp: json.isp,
          org: json.org,
          as: json.as,
          mobile: json.mobile,
          proxy: json.proxy,
          hosting: json.hosting,
        };
      }
    }
  } catch {
    value = null;
  }

  if (cache) egressCache = { at: Date.now(), value };
  return value;
}

/**
 * Step 1: the watch page.
 *
 * `hasOgUrl` is reported because `WatchPage.get` throws VideoUnavailableException
 * when that meta tag is missing — a page without it is a page the app cannot use
 * either, and that is a different failure from an IP gate.
 */
async function fetchWatchPage(videoId, endpoints) {
  const requestHeaders = upstreamHeaders({
    accept: 'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
    'accept-language': 'en-US,en;q=0.9',
  });

  const { response, sent, frozen, freezeError } = await fetchFrozen(
    endpoints.watch(videoId),
    requestHeaders,
    { redirect: 'manual', signal: AbortSignal.timeout(TIMEOUT_MS) },
  );

  const html = await response.text();
  const setCookies =
    typeof response.headers.getSetCookie === 'function' ? response.headers.getSetCookie() : [];
  const visitorMatch = html.match(/"visitorData":"([^"]+)"/);

  return {
    status: response.status,
    htmlLength: html.length,
    cookieNames: setCookies.map((cookie) => cookie.split('=')[0]),
    hasVisitorData: Boolean(visitorMatch),
    hasOgUrl: html.includes('og:url'),
    // Live session credentials. Used internally, never returned to a caller.
    cookieHeader: setCookies.map((cookie) => cookie.split(';')[0]).join('; '),
    visitorData: visitorMatch ? visitorMatch[1] : null,
    requestHeaders: sent,
    responseHeaders: responseHeadersOf(response),
    frozen,
    freezeError: freezeError ?? null,
  };
}

/**
 * Step 2: the player call, with the credentials from step 1 attached.
 *
 * `credentials` may be empty, which sends the same request anonymously. Running
 * both is deliberate: when they disagree, the gap is the cookie harvest doing
 * its job, and that tells you the egress range is acceptable rather than gated.
 */
async function fetchPlayerResponse(videoId, credentials, endpoints) {
  const headers = upstreamHeaders({
    'content-type': 'application/json',
    accept: '*/*',
  });
  if (credentials.cookieHeader) headers.cookie = credentials.cookieHeader;
  if (credentials.visitorData) headers['x-goog-visitor-id'] = credentials.visitorData;

  const { response, sent, frozen, freezeError } = await fetchFrozen(
    endpoints.player,
    headers,
    {
      method: 'POST',
      body: JSON.stringify({ context: { client: CLIENT }, videoId }),
      signal: AbortSignal.timeout(TIMEOUT_MS),
    },
  );

  const text = await response.text();
  const received = responseHeadersOf(response);
  const freezeInfo = { frozen, freezeError: freezeError ?? null };

  let body = null;
  try {
    body = JSON.parse(text);
  } catch {
    // Not JSON: almost certainly an interstitial (consent wall, challenge page).
    // Keeping the first bytes is more useful than a parse error alone.
    return {
      status: response.status,
      body: null,
      raw: text.slice(0, 400),
      requestHeaders: sent,
      responseHeaders: received,
      ...freezeInfo,
    };
  }
  return {
    status: response.status,
    body,
    raw: null,
    requestHeaders: sent,
    responseHeaders: received,
    ...freezeInfo,
  };
}

/** `OK`, `LOGIN_REQUIRED`, … or null when there is no body to read. */
function playabilityStatusOf(playerResult) {
  return playerResult?.body?.playabilityStatus?.status ?? null;
}

/**
 * The highest-bitrate audio-only format, which is what
 * `manifest.audioOnly.withHighestBitrate()` selects in the app.
 */
function pickAudioOnly(streamingData) {
  const candidates = [
    ...(streamingData?.adaptiveFormats ?? []),
    ...(streamingData?.formats ?? []),
  ].filter((format) => (format.mimeType ?? '').startsWith('audio/'));

  if (candidates.length === 0) return null;
  return candidates.sort((a, b) => (b.bitrate ?? 0) - (a.bitrate ?? 0))[0];
}

/**
 * Step 3: confirms bytes actually flow, which is the half the player response
 * cannot tell you. A resolved manifest with no media path is a host that cannot
 * serve this app, so this is part of the verdict rather than a bonus check.
 */
async function fetchMediaBytes(url) {
  const requestHeaders = upstreamHeaders({ range: 'bytes=0-2047' });
  const { response, sent, frozen, freezeError } = await fetchFrozen(url, requestHeaders, {
    signal: AbortSignal.timeout(TIMEOUT_MS),
  });
  const bytes = await response.arrayBuffer();
  return {
    status: response.status,
    server: response.headers.get('server'),
    contentRange: response.headers.get('content-range'),
    bytes: bytes.byteLength,
    headers: {
      sent,
      received: responseHeadersOf(response),
      frozen,
      freezeError: freezeError ?? null,
    },
  };
}

/**
 * Summaries rather than the raw bodies: a full player response is large, and
 * neither consumer needs it. The watch summary deliberately omits cookieHeader
 * and visitorData — those are live session credentials.
 *
 * `headers.sent` is read back AFTER the fetch, so it shows what the transport
 * actually had — including anything the runtime wrote onto the object while the
 * request was in flight. That is how a platform injecting its own tracing
 * headers gets noticed. `headers.frozen` says whether the freeze held.
 */
function summarizeWatch(watch) {
  if (!watch) return null;
  return {
    status: watch.status,
    htmlLength: watch.htmlLength,
    cookieNames: watch.cookieNames,
    hasVisitorData: watch.hasVisitorData,
    hasOgUrl: watch.hasOgUrl,
    headers: {
      sent: watch.requestHeaders,
      received: watch.responseHeaders,
      frozen: watch.frozen,
      freezeError: watch.freezeError ?? null,
    },
  };
}

function summarizePlayer(playerResult) {
  if (!playerResult) return null;
  const playability = playerResult.body?.playabilityStatus ?? {};
  const streamingData = playerResult.body?.streamingData ?? null;
  return {
    httpStatus: playerResult.status,
    bodyWasJson: playerResult.body !== null,
    playability: playability.status ?? null,
    reason: playability.reason ?? null,
    messages: playability.messages ?? null,
    adaptiveFormatCount: streamingData?.adaptiveFormats?.length ?? 0,
    hasDashManifest: Boolean(streamingData?.dashManifestUrl),
    rawHead: playerResult.raw ?? null,
    headers: {
      sent: playerResult.requestHeaders ?? null,
      received: playerResult.responseHeaders ?? null,
      frozen: playerResult.frozen ?? null,
      freezeError: playerResult.freezeError ?? null,
    },
  };
}

/**
 * Run the whole sequence and return a verdict.
 *
 * `verdict` is the end-to-end answer:
 *   playable — the player call was accepted AND media bytes arrived
 *   blocked  — YouTube answered, but refused; see `player` for the reason
 *   error    — the probe itself could not run (network, DNS, timeout)
 *
 * Never throws: a diagnostic that throws is a diagnostic nobody can script
 * against. Failures arrive as `verdict: 'error'` with `error` set.
 */
async function runProbe(options = {}) {
  const videoId = options.videoId ?? DEFAULT_VIDEO_ID;
  const endpoints = Object.assign({}, DEFAULT_ENDPOINTS, options.endpoints);
  const includeMedia = options.includeMedia !== false;
  const startedAt = Date.now();

  const result = {
    videoId,
    verdict: 'error',
    egress: null,
    watch: null,
    anonymous: null,
    player: null,
    audio: null,
    media: null,
    error: null,
    durationMs: 0,
  };

  const finish = (verdict) => {
    result.verdict = verdict;
    result.durationMs = Date.now() - startedAt;
    return result;
  };

  try {
    result.egress = await describeEgress(endpoints, { cache: options.cacheEgress !== false });

    // One harvest, reused. Fetching the page twice would send the player call a
    // different session than the one reported above, and the two would no longer
    // describe the same exchange.
    const watch = await fetchWatchPage(videoId, endpoints);
    result.watch = summarizeWatch(watch);

    result.anonymous = summarizePlayer(
      await fetchPlayerResponse(videoId, {}, endpoints),
    );
    const credentialed = await fetchPlayerResponse(videoId, watch, endpoints);
    result.player = summarizePlayer(credentialed);

    if (playabilityStatusOf(credentialed) !== 'OK') return finish('blocked');
    if (!includeMedia) return finish('playable');

    const audio = pickAudioOnly(credentialed.body?.streamingData);
    if (!audio || !audio.url) return finish('playable');

    result.audio = {
      itag: audio.itag ?? null,
      mimeType: audio.mimeType ?? null,
      bitrate: audio.bitrate ?? null,
      contentLength: audio.contentLength ?? null,
    };

    result.media = await fetchMediaBytes(audio.url);
    return finish(
      result.media.status === 206 && result.media.bytes > 0 ? 'playable' : 'blocked',
    );
  } catch (error) {
    result.error = error?.message ?? String(error);
    return finish('error');
  }
}

module.exports = {
  CLIENT,
  DEFAULT_VIDEO_ID,
  DEFAULT_ENDPOINTS,
  VIDEO_ID_PATTERN,
  isVideoId,
  describeEgress,
  fetchWatchPage,
  fetchPlayerResponse,
  playabilityStatusOf,
  pickAudioOnly,
  fetchMediaBytes,
  summarizeWatch,
  summarizePlayer,
  runProbe,
};