# Canvokeep

Canvokeep is an offline conversation archive for imported messages and media.

## Getting Started

Imported conversations, messages, reading positions, and bookmarks are stored
locally in Drift's SQLite WASM database. Drift uses OPFS when supported and
IndexedDB as a browser-dependent fallback; Canvokeep refuses the volatile
in-memory fallback. Attachments use IndexedDB, and preferences use local
storage. Imported ZIP files are read by the browser and are not uploaded.

## GitHub Pages deployment

The production site is hosted at
[https://onmatics.github.io/CanvoKeep/](https://onmatics.github.io/CanvoKeep/).
The GitHub Actions workflow deploys pushes to `main`; manual runs must also use
`main`. In the repository's **Settings → Pages**, set the build and deployment
source to **GitHub Actions**.

The workflow builds for the repository subpath and publishes only `build/web`:

```sh
dart run tool/build_web.dart --base-href=/CanvoKeep/
```

For local checks, run the focused manifest-generator and base-path routing
tests, then confirm that `build/web/precache_manifest.json` was generated:

```sh
flutter test test/tool/build_web_test.dart
flutter test test/app/web_initial_location_test.dart
```

The build wrapper runs Flutter's release web build with local runtime resources
and content-hashed assets, then generates
`build/web/precache_manifest.json`. Use the wrapper rather than invoking
`flutter build web` directly so the custom service worker always has its
manifest. The workflow adds a `404.html` copy of the app shell so GitHub Pages
can serve the Flutter app for direct path-based routes; GitHub Pages still
returns an HTTP 404 status for those fallback responses.

The generated manifest contains URL-safe paths relative to the app scope and
supplies the static build assets to the service worker, including Flutter's
renderer resources. The worker keeps each new shell in a separate cache until
it is complete; an available update waits for the user to select **Reload to
update**. A first online visit must finish loading and caching before offline
startup is available. Service workers require HTTPS, except on localhost. This
release's static shell is about 46 MiB; the browser downloads it once per app
version before offline startup is ready.

The browser is still responsible for local-storage quotas and eviction.
Canvokeep requests persistent browser storage where supported, but a browser
may decline. Safari 17 and iOS 17 web apps support the Storage API, but WebKit
grants persistent mode heuristically; the standalone app has the same origin
quota as Safari and data may still be evicted under storage pressure or
inactivity. Older Safari versions can differ. Keep another copy of important
archives. Service-worker caches can also be removed by the browser.
When Drift has to use its less-safe IndexedDB database mode, simultaneous app
tabs may race; avoid opening multiple Canvokeep tabs while using the archive.

## Platform installation banners

The mobile Web app shows a Safari Add to Home Screen instruction on iOS. Android
shows an APK action only after a direct GitHub Release asset URL is configured
with `--dart-define=CANVOKEEP_ANDROID_APK_URL=<direct-asset-url>`. No Android
release asset currently exists, so leave this value unset until a signed APK
has been uploaded. Android's package installer performs the installation after
the download; the website cannot silently install an APK.

The Android application ID is currently `com.example.chat_archive` and the
version is `1.0.0+1`. The release build uses an upload key only when
`android/key.properties` supplies `storeFile`, `storePassword`, `keyAlias`, and
`keyPassword`; otherwise it is unsigned. Keep the keystore and properties file
out of source control, and retain the same signing key for future updates to
this application ID. The existing debug signing key is not suitable for
distribution.

On iPhone, add the site from Safari using **Share → Add to Home Screen**. Offline
startup depends on the first successful online load and completed cache setup.
Safari and installed web apps can restrict media playback until a user gesture;
file selection uses the browser's document picker and may vary by iOS version.
These behaviors require testing on the target iPhone and are not equivalent to
Android Chrome. Installability also requires serving the app over HTTPS on the
intended origin.

WhatsApp text exports do not provide a reliable explicit group/private flag.
Canvokeep therefore defaults imported chats to private and uses the
**Group conversation** switch in Chat info to enable participant names for
group chats. It does not infer chat type from the number or names of senders.

Storage policy references: [WebKit storage policy](https://webkit.org/blog/14403/updates-to-storage-policy/)
and [MDN storage quotas and eviction](https://developer.mozilla.org/en-US/docs/Web/API/Storage_API/Storage_quotas_and_eviction_criteria).
