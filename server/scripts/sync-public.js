/**
 * Copy the Flutter web build into public/.
 *
 * Vercel's `outputDirectory` could point straight at `build/web`, but keeping a
 * `public/` here means `npm start` works without the server knowing where
 * Flutter put its output, and gives one place to hang cache policy later.
 * `public/` is gitignored — it is a build artifact, not source.
 */
const fs = require('node:fs');
const path = require('node:path');

const repoRoot = path.resolve(__dirname, '..', '..');
const source = path.join(repoRoot, 'build', 'web');
const target = path.join(__dirname, '..', 'public');

if (!fs.existsSync(path.join(source, 'index.html'))) {
  console.error(`No Flutter web build found at ${source}`);
  console.error('Run first:  flutter build web --release');
  process.exit(1);
}

fs.rmSync(target, { recursive: true, force: true });
fs.cpSync(source, target, { recursive: true });

const entries = fs.readdirSync(target);
console.log(`Synced build/web -> public/ (${entries.length} top-level entries)`);