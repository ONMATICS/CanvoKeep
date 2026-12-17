const CACHE_PREFIX = 'canvokeep-app-shell-';
const CORE_ASSETS = [
  'index.html',
  'manifest.json',
  'favicon.png',
  'flutter_bootstrap.js',
  'flutter.js',
  'offline-support.js',
  'version.json',
  'drift_worker.js',
  'sqlite3.wasm',
  'icons/apple-touch-icon.png',
  'icons/Icon-192.png',
  'icons/Icon-512.png',
  'icons/Icon-maskable-192.png',
  'icons/Icon-maskable-512.png'
];

function appUrl(path) {
  return new URL(path, self.registration.scope).href;
}

function isWithinAppScope(path) {
  try {
    const segments = path.split('/');
    if (segments.some((segment) => {
      const decoded = decodeURIComponent(segment);
      return decoded === '.' ||
        decoded === '..' ||
        decoded.includes('/') ||
        decoded.includes('\\');
    })) {
      return false;
    }

    const scope = new URL(self.registration.scope);
    const url = new URL(path, scope);
    return url.origin === scope.origin &&
      url.pathname.startsWith(scope.pathname) &&
      !url.search &&
      !url.hash;
  } catch {
    return false;
  }
}

function isUnnecessaryAsset(path) {
  return /\.(?:map|symbols)$/i.test(path) ||
    /(?:^|\/)NOTICES(?:\.|$)/i.test(path) ||
    /^canvaskit\/(?:skwasm|skwasm_heavy|wimp|webparagraph)(?:\/|\.|$)/i.test(path);
}

function manifestPaths(manifest) {
  const entries = manifest.entries || manifest.resources || manifest.files ||
    manifest.assets || manifest;
  const paths = new Set();

  if (Array.isArray(entries)) {
    for (const entry of entries) {
      const path = typeof entry === 'string'
        ? entry
        : entry && (entry.path || entry.url || entry.file);
      if (typeof path === 'string') paths.add(path);
    }
  } else if (entries && typeof entries === 'object') {
    for (const path of Object.keys(entries)) paths.add(path);
  }

  return [...paths].filter((path) =>
    typeof path === 'string' &&
    !isUnnecessaryAsset(path) &&
    path !== 'precache_manifest.json' &&
    path !== 'service-worker.js' &&
    path !== '.last_build_id' &&
    !/^(?:[a-z]+:)?\/\//i.test(path) &&
    !path.startsWith('/') &&
    !path.includes('\\') &&
    isWithinAppScope(path)
  );
}

async function currentShellCache() {
  const names = (await caches.keys()).filter((name) => name.startsWith(CACHE_PREFIX));
  return names.length ? caches.open(names[0]) : null;
}

self.addEventListener('install', (event) => {
  const cacheName = `${CACHE_PREFIX}${Date.now()}-${Math.random().toString(36).slice(2)}`;
  event.waitUntil((async () => {
    const manifestResponse = await fetch(appUrl('precache_manifest.json'), {
      cache: 'no-store'
    });
    if (!manifestResponse.ok) {
      throw new Error(`Could not load precache_manifest.json (${manifestResponse.status}).`);
    }
    const manifest = await manifestResponse.json();
    const urls = new Set([
      self.registration.scope,
      ...CORE_ASSETS.map(appUrl),
      ...manifestPaths(manifest).map(appUrl)
    ]);
    const cache = await caches.open(cacheName);
    const assets = [...urls];
    for (let index = 0; index < assets.length; index += 100) {
      await cache.addAll(assets.slice(index, index + 100));
    }
  })());
});

self.addEventListener('activate', (event) => {
  event.waitUntil((async () => {
    const names = (await caches.keys()).filter((name) => name.startsWith(CACHE_PREFIX));
    const activeCache = names[names.length - 1];
    await Promise.all(names
      .filter((name) => name !== activeCache)
      .map((name) => caches.delete(name)));
    await self.clients.claim();
  })());
});

self.addEventListener('message', (event) => {
  if (event.data && event.data.type === 'SKIP_WAITING') {
    self.skipWaiting();
  }
});

self.addEventListener('fetch', (event) => {
  const request = event.request;
  const url = new URL(request.url);
  if (url.origin !== self.location.origin || request.method !== 'GET') return;

  const scopeUrl = new URL(self.registration.scope);
  if (!url.pathname.startsWith(scopeUrl.pathname)) return;

  event.respondWith((async () => {
    const cache = await currentShellCache();
    if (request.mode === 'navigate') {
      const cachedIndex = cache && await cache.match(appUrl('index.html'));
      if (cachedIndex) return cachedIndex;
      try {
        return await fetch(request);
      } catch (error) {
        if (cache) {
          const cachedRoot = await cache.match(self.registration.scope);
          if (cachedRoot) return cachedRoot;
        }
        throw error;
      }
    }

    if (cache) {
      const cached = await cache.match(request);
      if (cached) return cached;
    }
    return fetch(request);
  })());
});
