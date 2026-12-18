'use strict';

const config = require('./config');
const { DEFAULT_VIDEO_ID, isVideoId, runProbe } = require('./probe');

/**
 * GET /api/probe — the HTTP face of src/probe.js.
 *
 * Exists so the egress question can be asked from inside a deployment rather
 * than from a laptop. The answer depends on the IP the SERVER runs on, which is
 * not the IP you are sitting at: running the CLI locally tells you about your
 * own network and nothing about Vercel's.
 *
 *   GET /api/probe                 default video
 *   GET /api/probe?videoId=...     a specific one
 *   GET /api/probe?media=0         skip the byte-range step
 *
 * Status codes describe whether the PROBE ran, not whether YouTube agreed:
 *   200  probe completed — read `verdict` in the body for the answer
 *   400  videoId is not an 11-character YouTube id
 *   502  the probe could not reach YouTube at all
 *   503  disabled (PROBE_ENABLED=false)
 *
 * A `blocked` verdict is therefore a 200, not an error: the diagnostic worked,
 * it just has bad news. Mapping it to a failure status would make "YouTube
 * refuses this IP" indistinguishable from "the probe itself broke".
 *
 * Exposure: this is a fixed-destination diagnostic, so it introduces no
 * client-controlled routing — the property config.js exists to protect. It does
 * let anyone reach youtube.com and ip-api.com through this server, so set
 * PROBE_ENABLED=false once you no longer need it.
 */
function createProbeHandler(options = {}) {
  return async function probeHandler(req, res) {
    if (!config.probe.enabled) {
      res.status(503).json({
        error: 'The /api/probe diagnostic is disabled. Set PROBE_ENABLED=true to enable it.',
      });
      return;
    }

    // Repeated ?videoId= arrives as an array, which isVideoId rejects on the
    // typeof check rather than coercing into a guess.
    const requestedVideoId = req.query.videoId;
    if (requestedVideoId !== undefined && !isVideoId(requestedVideoId)) {
      res.status(400).json({
        error: 'videoId must be exactly 11 characters of [A-Za-z0-9_-].',
      });
      return;
    }

    const result = await runProbe({
      videoId: requestedVideoId ?? DEFAULT_VIDEO_ID,
      includeMedia: req.query.media !== '0',
      cacheEgress: options.cacheEgress,
      endpoints: options.probeEndpoints,
    });

    res.status(result.verdict === 'error' ? 502 : 200).json(result);
  };
}

module.exports = { createProbeHandler };