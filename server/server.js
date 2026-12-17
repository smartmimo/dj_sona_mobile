/**
 * Local entry point.
 *
 * Binds a real socket and listens. This file is NOT used on Vercel — the
 * serverless handler in api/index.js exports the app without listening,
 * because the platform owns the socket there.
 */
const config = require('./src/config');
const { createApp } = require('./src/app');

const app = createApp();

const server = app.listen(config.port, () => {
  const { port } = server.address();
  console.log(`dj_sona_mobile web wrapper listening on http://localhost:${port}`);
  console.log('Proxy routes (destination is fixed per prefix; clients cannot choose it):');
  for (const route of config.routeByPrefix) {
    console.log(`  ${route.prefix}/...  ->  ${route.origin}`);
  }
});

// for (const signal of ['SIGINT', 'SIGTERM']) {
//   process.on(signal, () => {
//     server.close(() => process.exit(0));
//   });
// }