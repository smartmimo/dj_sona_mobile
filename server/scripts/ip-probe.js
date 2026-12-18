#!/usr/bin/env node
/**
 * CLI face of the egress probe.
 *
 * All of the logic lives in src/probe.js, which the /api/probe endpoint also
 * uses. That is deliberate rather than tidy: the two answers have to agree,
 * because the CLI is run from a laptop and the endpoint from a deployment, and a
 * disagreement would mean one of them is lying about whether the host can reach
 * YouTube. One implementation is what makes that impossible.
 *
 * Usage:
 *   node server/scripts/ip-probe.js [videoId] [--headers]
 *   npm run probe:ip
 *
 * Exit status:
 *   0  playable end to end (player OK *and* media bytes fetched)
 *   1  blocked (YouTube answered, but refused)
 *   2  the probe could not run (network/DNS/timeout), or a bad argument
 *
 * --headers prints the request and response headers for every step. That is the
 * difference between "YouTube refused" and "YouTube refused a request that
 * looked wrong", which is worth the extra screen when a verdict is surprising.
 */

'use strict';

const { DEFAULT_VIDEO_ID, isVideoId, runProbe } = require('../src/probe');

const args = process.argv.slice(2);
const showHeaders = args.includes('--headers');

function line(char = '-') {
  return char.repeat(72);
}

function egressLines(egress) {
  if (!egress) return ['egress IP   : unknown (lookup failed; continuing anyway)'];
  const where = [egress.city, egress.regionName, egress.country].filter(Boolean).join(', ');
  return [
    `egress IP   : ${egress.ip}`,
    `location    : ${where}`,
    `network     : ${egress.isp} (${egress.as ?? 'unknown AS'})`,
    `hosting     : ${egress.hosting}`,
    `proxy flag  : ${egress.proxy}`,
  ];
}

function playerLines(label, player, note) {
  if (!player) return [`${label}${note}`];

  if (!player.bodyWasJson) {
    const out = [
      `${label}HTTP ${player.httpStatus} -- body was not JSON`,
      '           (interstitial or challenge page)',
    ];
    if (player.rawHead) out.push(`           first bytes: ${player.rawHead}`);
    return out;
  }

  const out = [`${label}${player.playability ?? '(no status)'}${note}`];
  if (player.playability === 'OK') {
    out.push(
      `           ${player.adaptiveFormatCount} adaptive formats, ` +
        `dashManifest=${player.hasDashManifest ? 'yes' : 'no'}`,
    );
  } else if (player.reason) {
    out.push(`           reason: ${player.reason}`);
  }
  if (player.messages?.length) {
    out.push(`           messages: ${player.messages.join(' | ')}`);
  }
  return out;
}

function headerLines(label, headers) {
  if (!headers) return [];
  const out = [`headers/${label}:`];
  // Whether the freeze held. `false` means the runtime refused a write to the
  // frozen target and the request was retried unfrozen — which is itself the
  // finding, so it gets said out loud rather than buried in the header list.
  if (headers.frozen === false) {
    out.push(`  ! freeze refused, sent unfrozen (${headers.freezeError ?? 'no reason given'})`);
  }
  for (const [name, value] of Object.entries(headers.sent ?? {})) {
    out.push(`  > ${name}: ${value}`);
  }
  for (const [name, value] of Object.entries(headers.received ?? {})) {
    out.push(`  < ${name}: ${value}`);
  }
  return out;
}

async function main() {
  const videoId = args.find((arg) => !arg.startsWith('--')) ?? DEFAULT_VIDEO_ID;
  if (!isVideoId(videoId)) {
    console.error('videoId must be exactly 11 characters of [A-Za-z0-9_-].');
    return 2;
  }

  console.log(line());
  console.log('DJ Sona -- egress probe');
  console.log(line());

  const result = await runProbe({ videoId });

  for (const text of egressLines(result.egress)) console.log(text);
  console.log(`video id    : ${result.videoId}`);
  console.log(line());

  if (result.verdict === 'error') {
    console.error(`probe failed: ${result.error}`);
    console.error('This is a network/timeout failure, not a verdict on the IP.');
    return 2;
  }

  const watch = result.watch;
  if (watch) {
    console.log(`watch page  : HTTP ${watch.status}, ${watch.htmlLength} bytes`);
    console.log(
      `cookies     : ${watch.cookieNames.length ? watch.cookieNames.join(', ') : '(none)'}`,
    );
    console.log(`visitorData : ${watch.hasVisitorData ? 'present' : '(none)'}`);
    console.log(
      `og:url      : ${watch.hasOgUrl ? 'present' : 'MISSING -- WatchPage.get would throw'}`,
    );
    console.log(line());
  }

  for (const text of playerLines(
    'anonymous   : ',
    result.anonymous,
    '   (no cookies -- diagnostic only)',
  )) {
    console.log(text);
  }
  for (const text of playerLines('with cookies: ', result.player, '')) console.log(text);
  console.log(line());

  // Ahead of the blocked branch on purpose: a blocked verdict is exactly when the
  // headers are worth reading, and that path returns early.
  if (showHeaders) {
    for (const text of headerLines('watch', result.watch?.headers)) console.log(text);
    for (const text of headerLines('anonymous', result.anonymous?.headers)) console.log(text);
    for (const text of headerLines('credentialed', result.player?.headers)) console.log(text);
    if (result.media?.headers) {
      for (const text of headerLines('media', result.media.headers)) console.log(text);
    }
    console.log(line());
  }

  if (result.verdict === 'blocked') {
    console.log('VERDICT     : BLOCKED');
    console.log('');
    console.log('YouTube will not serve this app from this egress IP, even with the');
    console.log('watch-page cookies the app sends. No PO token will fix a range-level');
    console.log('gate -- move the proxy to a host that passes, or add account cookies.');
    return 1;
  }

  if (result.audio) {
    console.log(
      `audio itag  : ${result.audio.itag ?? '?'} ` +
        `(${result.audio.mimeType}, ${result.audio.bitrate ?? 0} bps)`,
    );
  }
  if (result.media) {
    console.log(`media HTTP  : ${result.media.status} (206 expected)`);
    console.log(`server      : ${result.media.server ?? '(none)'}`);
    console.log(`content-range: ${result.media.contentRange ?? '(none)'}`);
    console.log(`bytes       : ${result.media.bytes}`);
    console.log(line());
  } else if (result.verdict === 'playable') {
    console.log('VERDICT     : PLAYABLE (media step skipped or no audio-only format).');
    return 0;
  }

  if (result.verdict === 'playable') {
    console.log('VERDICT     : PLAYABLE end to end.');
    console.log('');
    console.log('This host can run server/. Deploy it, then point the app at it:');
    console.log('  --dart-define=API_PROXY_ORIGIN=https://<this-host>');
    return 0;
  }

  console.log(`VERDICT     : PLAYABLE, but media fetch returned ${result.media?.status}.`);
  console.log('');
  console.log('The player call succeeded, so resolution works from here. The media');
  console.log('rejection is a separate signal -- check whether a CDN node or a');
  console.log('range-request quirk is involved before ruling the host out.');
  return 1;
}

// process.exit() is deliberately not used: on Windows it can fire while a fetch
// handle is still closing, which aborts the process with a libuv assertion
// (UV_HANDLE_CLOSING) and reports a stack-buffer-overrun code instead of the
// intended status. Setting exitCode lets the loop drain and keeps the code.
main()
  .then((code) => {
    process.exitCode = code;
  })
  .catch((error) => {
    console.error(`probe failed: ${error?.message ?? error}`);
    process.exitCode = 2;
  });