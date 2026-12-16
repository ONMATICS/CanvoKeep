# Canvokeep

Canvokeep is an offline conversation archive for imported messages and media.

## Getting Started

Imported conversations, messages, reading positions, and bookmarks are stored
locally in Drift's SQLite WASM database. Drift uses OPFS when supported and
IndexedDB as a browser-dependent fallback; Canvokeep refuses the volatile
in-memory fallback. Attachments use IndexedDB, and preferences use local
storage. Imported ZIP files are read by the browser and are not uploaded.

## Web offline support

Create a deployment-ready web build from the repository root with its runtime
resources included locally and with content-hashed assets:

```sh
dart run tool/build_web.dart
```

The command runs `flutter build web --release --no-web-resources-cdn --web-content-hash`,
then generates `build/web/precache_manifest.json` from the files in that
successful build. Use this wrapper rather than running
`flutter build web` directly when preparing a deployment, so the custom service
worker always has its manifest. To deploy under a subpath, pass Flutter's
`--base-href` option through the wrapper, for example:

```sh
dart run tool/build_web.dart --base-href=/canvokeep/
```

Deploy the contents of `build/web`. The generated manifest contains URL-safe
paths relative to the app scope and supplies the static build assets to the
service worker, including Flutter's renderer resources. The worker keeps each
new shell in a separate cache until it is complete; an available update waits
for the user to select **Reload to update**. A first online visit must finish
loading and caching before offline startup is available. Service workers
require HTTPS, except on localhost. This release's static shell is about 46
MiB; the browser downloads it once per app version before offline startup is
ready.

The browser is still responsible for local-storage quotas and eviction.
Canvokeep requests persistent browser storage where supported, but a browser
may decline. Safari 17 and iOS 17 web apps support the Storage API, but WebKit
grants persistent mode heuristically; the standalone app has the same origin
quota as Safari and data may still be evicted under storage pressure or
inactivity. Older Safari versions can differ. Keep another copy of important
archives. Service-worker caches can also be removed by the browser.
When Drift has to use its less-safe IndexedDB database mode, simultaneous app
tabs may race; avoid opening multiple Canvokeep tabs while using the archive.

On iPhone, add the site from Safari using **Share → Add to Home Screen**. Offline
startup depends on the first successful online load and completed cache setup.
Safari and installed web apps can restrict media playback until a user gesture;
file selection uses the browser's document picker and may vary by iOS version.
These behaviors require testing on the target iPhone and are not equivalent to
Android Chrome. Installability also requires serving the app over HTTPS on the
intended origin.

Storage policy references: [WebKit storage policy](https://webkit.org/blog/14403/updates-to-storage-policy/)
and [MDN storage quotas and eviction](https://developer.mozilla.org/en-US/docs/Web/API/Storage_API/Storage_quotas_and_eviction_criteria).
