// Local development server for PEGM.
// It regenerates the parser and browser bundle, watches all web sources,
// and asks open browsers to reload after successful builds.
const http = require('http');
const fs = require('fs');
const path = require('path');
const { spawnSync } = require('child_process');

const root = path.resolve(__dirname, '..');
const webRoot = __dirname;
const port = Number(process.env.PORT) || 8080;
const peggyCli = require.resolve('peggy/bin/peggy.js');
const rebuildDelay = 100;
let rebuildTimer = null;
const reloadClients = new Set();

const types = {
  '.html': 'text/html; charset=utf-8',
  '.js': 'text/javascript; charset=utf-8',
  '.css': 'text/css; charset=utf-8',
  '.json': 'application/json',
  '.map': 'application/json',
};

function run(command, args) {
  const result = spawnSync(command, args, {
    cwd: root,
    encoding: 'utf8',
    stdio: 'inherit',
  });
  return !result.error && result.status === 0;
}

function build(reason) {
  clearTimeout(rebuildTimer);
  rebuildTimer = null;
  console.log(`\nRebuilding (${reason})...`);

  if (!run(process.execPath, [peggyCli, 'pegm.peggy', '-o', 'pegm.js'])) {
    console.error('Parser build failed; keeping the previous browser bundle.');
    return;
  }
  if (!run(process.execPath, [path.join(webRoot, 'build.js')])) {
    console.error('Web bundle build failed.');
    return;
  }

  console.log('Build complete.');
  for (const client of reloadClients) {
    client.write('event: reload\ndata: changed\n\n');
  }
}

function scheduleBuild(reason) {
  clearTimeout(rebuildTimer);
  rebuildTimer = setTimeout(() => build(reason), rebuildDelay);
}

function watchFile(filePath) {
  fs.watch(filePath, () => scheduleBuild(path.relative(root, filePath)));
}

watchFile(path.join(root, 'pegm.peggy'));
watchFile(path.join(root, 'compile.js'));

function watchDirectory(directory) {
  let entries;
  try {
    entries = fs.readdirSync(directory, { withFileTypes: true });
  } catch (error) {
    return;
  }
  fs.watch(directory, (_event, fileName) => {
    if (fileName && fileName !== 'dist' && fileName !== 'node_modules') {
      scheduleBuild(path.relative(root, path.join(directory, fileName)));
    }
  });
  for (const entry of entries) {
    if (!entry.isDirectory()) continue;
    if (entry.name === 'dist' || entry.name === 'node_modules') continue;
    watchDirectory(path.join(directory, entry.name));
  }
}

watchDirectory(webRoot);

const reloadScript = `<script>
(() => {
  const source = new EventSource('/__reload');
  source.addEventListener('reload', () => {
    window.dispatchEvent(new Event('pegm:dev-reload'));
    window.location.reload();
  });
})();
</script>`;

const server = http.createServer((req, res) => {
  let url;
  let urlPath;
  try {
    url = new URL(req.url, 'http://localhost');
    urlPath = decodeURIComponent(url.pathname);
  } catch (error) {
    res.writeHead(400).end('Bad request');
    return;
  }

  if (urlPath === '/__reload') {
    res.writeHead(200, {
      'Content-Type': 'text/event-stream',
      'Cache-Control': 'no-cache',
      Connection: 'keep-alive',
    });
    res.write('retry: 500\n\n');
    reloadClients.add(res);
    req.on('close', () => reloadClients.delete(res));
    return;
  }

  const filePath = path.resolve(webRoot, `.${urlPath}`);
  if (filePath !== webRoot && !filePath.startsWith(webRoot + path.sep)) {
    res.writeHead(404).end('Not found');
    return;
  }

  fs.stat(filePath, (error, stat) => {
    if (error) {
      res.writeHead(404).end('Not found');
      return;
    }
    if (stat.isDirectory()) {
      if (!url.pathname.endsWith('/')) {
        res.writeHead(301, { Location: `${url.pathname}/${url.search}` }).end();
        return;
      }
    }
    const target = stat.isDirectory() ? path.join(filePath, 'index.html') : filePath;
    fs.readFile(target, (readError, data) => {
      if (readError) {
        res.writeHead(404).end('Not found');
        return;
      }

      res.setHeader('Cache-Control', 'no-store');
      res.setHeader('Content-Type', types[path.extname(target)] || 'application/octet-stream');
      if (path.extname(target) === '.html') {
        const html = data.toString('utf8');
        const withReload = html.includes('</body>')
          ? html.replace('</body>', `${reloadScript}\n</body>`)
          : `${html}\n${reloadScript}`;
        res.end(withReload);
        return;
      }
      res.end(data);
    });
  });
});

build('initial build');
server.listen(port, '127.0.0.1', () => {
  console.log(`PEGM development server: http://localhost:${port}`);
  console.log('Watching pegm.peggy and web source files.');
});
