const { spawnSync } = require('child_process');
const fs = require('fs');
const path = require('path');

const root = path.resolve(__dirname, '..');

function collectJsFiles(target) {
  const fullPath = path.join(root, target);
  if (!fs.existsSync(fullPath)) return [];

  const stats = fs.statSync(fullPath);
  if (stats.isFile()) return fullPath.endsWith('.js') ? [fullPath] : [];

  return fs.readdirSync(fullPath, { withFileTypes: true }).flatMap((entry) => {
    const child = path.join(target, entry.name);
    return collectJsFiles(child);
  });
}

function run(command, args) {
  const result = spawnSync(command, args, {
    cwd: root,
    stdio: 'inherit',
    shell: false,
  });

  if (result.error) {
    console.error(result.error.message);
    process.exit(1);
  }

  if (result.status !== 0) {
    process.exit(result.status ?? 1);
  }
}

const jsFiles = [
  ...collectJsFiles('server.js'),
  ...collectJsFiles('src'),
  ...collectJsFiles('prisma'),
];

for (const file of jsFiles) {
  run(process.execPath, ['--check', file]);
}

const prismaCli = path.join(root, 'node_modules', 'prisma', 'build', 'index.js');

run(process.execPath, [prismaCli, 'validate']);
