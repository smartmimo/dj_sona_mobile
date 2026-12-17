/**
 * Vercel serverless entry point.
 *
 * An Express app IS a (req, res) request handler, so it can be exported
 * directly as a serverless function. There is deliberately no listen() here:
 * the platform owns the socket and invokes the handler per request.
 */
const { createApp } = require('../src/app');

module.exports = createApp();