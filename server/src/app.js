const path = require('node:path');
const express = require('express');

const config = require('./config');
const { corsMiddleware } = require('./cors');
const { createProbeHandler } = require('./probe-route');
const { createProxyHandler } = require('./proxy');

/**
 * Build the Express app.
 *
 * Exported as a factory rather than a singleton so tests can build an isolated
 * instance with a different public directory, and so `api/index.js` creates
 * exactly one app per cold start.
 */
function createApp(options = {}) {
  const app = express();

  app.disable('x-powered-by');
  // Vercel terminates TLS in front of us; without this, req.protocol and
  // req.ip describe the internal hop. Not used for routing decisions here,
  // but it stops Express warning about a missing trust setting.
  app.set('trust proxy', true);

  // CORS first and unconditionally: headers must be present on 404s and 502s
  // too, or a proxy failure surfaces in the browser as an opaque CORS error
  // instead of a readable status code.
  app.use(corsMiddleware({ allowedOrigins: config.allowedOrigins }));

  // /api/probe is mounted AHEAD of the proxy handler. The handler claims every
  // path under /api and resolves it against config.js's route table, which names
  // no `probe` route — so without this, /api/probe would be answered 404 by the
  // very middleware that is supposed to let it through.
  //
  // GET only: the probe is a read-only diagnostic, and a POST would fall through
  // to the proxy handler and 404 like any other unrouted path.
  app.get('/api/probe', createProbeHandler(options));

  // /api is mounted BEFORE static and the SPA fallback. Order matters: if the
  // static handler ran first, a file named `api` under public/ could shadow a
  // proxy route, and a deep link beginning /api could be answered with HTML.
  //
  // The handler resolves routes from req.originalUrl, so mounting at /api does
  // not disturb prefix matching.
  app.use('/api', createProxyHandler(options));

  const publicDir = path.resolve(options.publicDir ?? config.publicDir);

  // Flutter web emits content-hashed filenames under assets/, so those are
  // safe to cache immutably. index.html must not be cached or a new deploy
  // never reaches returning visitors.
  app.use(
    '/assets',
    express.static(path.join(publicDir, 'assets'), {
      immutable: true,
      maxAge: '365d',
    }),
  );

  app.use(
    express.static(publicDir, {
      setHeaders(res, filePath) {
        if (filePath.endsWith('.html')) {
          res.setHeader('Cache-Control', 'no-cache');
        }
      },
    }),
  );

  // SPA fallback. Flutter web uses path-based routing, so a deep link such as
  // /playlist/xyz has no file on disk and must be answered with index.html
  // for the Dart router to take over.
  app.get('*', (req, res) => {
    res.sendFile(path.join(publicDir, 'index.html'), (error) => {
      if (error || res.headersSent) return;
      res.status(404).json({
        error:
          'public/index.html not found. Run `flutter build web` and then `npm run sync:public`.',
      });
    });
  });

  // Terminal error handler. Express's default leaks a stack trace in
  // development mode; this keeps the response shape consistent with the
  // proxy's own JSON errors.
  // eslint-disable-next-line no-unused-vars
  app.use((error, req, res, next) => {
    const status = error.status || error.statusCode || 500;
    if (res.headersSent) {
      res.end();
      return;
    }
    res
      .status(status)
      .json({ error: status >= 500 ? 'Internal server error' : error.message });
  });

  return app;
}

module.exports = { createApp };