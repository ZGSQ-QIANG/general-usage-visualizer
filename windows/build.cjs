const { execFileSync, spawn } = require('node:child_process');
const fs = require('node:fs');
const path = require('node:path');
const { packager } = require('@electron/packager');
const { version: electronVersion } = require('electron/package.json');
const { productName, version } = require('./package.json');

const root = path.resolve(__dirname, '..');
const output = path.join(root, 'build', 'windows');
const stage = path.join(output, 'app');
const web = path.join(stage, 'web');
const framework = path.join(process.env.SystemRoot, 'Microsoft.NET', 'Framework64', 'v4.0.30319');

async function build() {
  if (process.platform !== 'win32') throw new Error('Build this package on Windows.');
  fs.mkdirSync(web, { recursive: true });
  for (const dir of ['core/overlay', 'core/animation', 'core/settings', 'assets/ragdoll', 'assets/westie']) {
    for (const file of fs.readdirSync(path.join(root, dir))) {
      if (/\.(css|html|js|png)$/.test(file)) fs.copyFileSync(path.join(root, dir, file), path.join(web, file));
    }
  }
  for (const file of ['main.cjs', 'preload.cjs', 'quota.cjs', 'layout.cjs', 'preferences.cjs', 'paw.cjs']) {
    fs.copyFileSync(path.join(__dirname, 'src', file), path.join(stage, file));
  }
  for (const file of ['LICENSE', 'PRIVACY.md', 'SECURITY.md']) fs.copyFileSync(path.join(root, file), path.join(stage, file));
  fs.copyFileSync(path.join(root, 'assets', 'README.md'), path.join(stage, 'ARTWORK.md'));
  fs.writeFileSync(path.join(stage, 'package.json'), JSON.stringify({
    name: 'general-usage-visualizer', version, productName, main: 'main.cjs',
  }));
  const tracker = path.join(stage, 'window-tracker.exe');
  execFileSync(path.join(framework, 'csc.exe'), [
    '/nologo', '/target:exe', '/optimize+', `/out:${tracker}`,
    ...['WindowsBase', 'UIAutomationClient', 'UIAutomationTypes'].map(name => `/reference:${path.join(framework, 'WPF', name + '.dll')}`),
    path.join(__dirname, 'src', 'WindowTracker.cs'),
  ], { stdio: 'inherit' });

  const args = process.argv.slice(2);
  if (args[0] === '--start') {
    const child = spawn(require('electron'), [stage, ...args.slice(1)], { stdio: 'inherit' });
    child.once('error', error => { console.error(error.message); process.exitCode = 1; });
    child.once('exit', code => { process.exitCode = code ?? 1; });
    return;
  }
  const [bundle] = await packager({
    dir: stage, out: output, name: productName, executableName: productName, platform: 'win32',
    arch: 'x64', electronVersion, overwrite: true, asar: { unpack: 'window-tracker.exe' },
    electronZipDir: process.env.ELECTRON_ZIP_DIR || undefined,
    win32metadata: { FileDescription: productName, ProductName: productName, OriginalFilename: `${productName}.exe` },
  });
  const zip = path.join(output, `General-Usage-Visualizer-v${version}-Windows-x64.zip`);
  execFileSync(path.join(process.env.SystemRoot, 'System32', 'tar.exe'), [
    '-a', '-c', '-f', zip, '-C', output, path.basename(bundle),
  ], { stdio: 'inherit' });
  console.log(zip);
}

build().catch(error => { console.error(error.message); process.exitCode = 1; });
