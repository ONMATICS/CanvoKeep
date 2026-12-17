(() => {
  const status = document.getElementById('pwa-status');
  const message = document.getElementById('pwa-status-message');
  const updateButton = document.getElementById('pwa-update');
  const retryButton = document.getElementById('pwa-retry');
  const serviceWorkerSupported = 'serviceWorker' in navigator;
  let registration;
  let registrationAttempt;
  let failureNoticeTimer;
  let failureNoticeVisible = false;
  let hadController = Boolean(
    serviceWorkerSupported && navigator.serviceWorker.controller,
  );
  let refreshing = false;
  let updateReady = false;
  let offlineSetupPending = false;
  let offlineSetupFailed = false;
  const observedWorkers = new WeakSet();

  const renderStatus = () => {
    if (updateReady) {
      message.textContent = 'A Canvokeep update is ready.';
      updateButton.hidden = false;
      retryButton.hidden = true;
      status.hidden = false;
    } else if (!navigator.onLine) {
      message.textContent =
        'You’re offline. Canvokeep can open data retained in this browser.';
      updateButton.hidden = true;
      retryButton.hidden = true;
      status.hidden = false;
    } else if (offlineSetupFailed && failureNoticeVisible) {
      message.textContent =
        'Offline support could not be set up. Stay online while Canvokeep is in use.';
      updateButton.hidden = true;
      retryButton.hidden = !serviceWorkerSupported;
      status.hidden = false;
    } else if (offlineSetupPending) {
      message.textContent =
        'Preparing Canvokeep for offline use. Keep this page open until setup finishes.';
      updateButton.hidden = true;
      retryButton.hidden = true;
      status.hidden = false;
    } else {
      status.hidden = true;
    }
  };

  const clearFailureNotice = () => {
    if (failureNoticeTimer !== undefined) {
      clearTimeout(failureNoticeTimer);
      failureNoticeTimer = undefined;
    }
    failureNoticeVisible = false;
  };

  const showFailureNotice = () => {
    clearFailureNotice();
    failureNoticeVisible = true;
    failureNoticeTimer = setTimeout(() => {
      failureNoticeTimer = undefined;
      failureNoticeVisible = false;
      renderStatus();
    }, 6000);
    renderStatus();
  };

  const reportOfflineFailure = (error) => {
    console.error('Could not register Canvokeep offline support.', error);
    offlineSetupPending = false;
    offlineSetupFailed = true;
    showFailureNotice();
  };

  window.addEventListener('online', () => {
    if (offlineSetupFailed && serviceWorkerSupported) {
      startOfflineSetup();
    } else {
      renderStatus();
    }
  });
  window.addEventListener('offline', renderStatus);
  updateButton.addEventListener('click', () => {
    if (registration && registration.waiting) {
      updateButton.disabled = true;
      registration.waiting.postMessage({ type: 'SKIP_WAITING' });
    }
  });
  retryButton.addEventListener('click', () => {
    if (serviceWorkerSupported) startOfflineSetup();
  });

  if (!serviceWorkerSupported) {
    console.warn(
      'Canvokeep offline support requires a browser with service worker support.',
    );
    offlineSetupFailed = true;
    showFailureNotice();
  } else {
    navigator.serviceWorker.addEventListener('controllerchange', () => {
      offlineSetupFailed = false;
      offlineSetupPending = false;
      clearFailureNotice();
      if (hadController && !refreshing) {
        refreshing = true;
        window.location.reload();
      }
      hadController = true;
      renderStatus();
    });
  }

  const showUpdateWhenInstalled = (workerRegistration) => {
    registration = workerRegistration;
    if (workerRegistration.waiting && workerRegistration.active) {
      updateReady = true;
      renderStatus();
    }
    const observeInstallingWorker = () => {
      const worker = workerRegistration.installing;
      if (!worker || observedWorkers.has(worker)) return;
      observedWorkers.add(worker);
      worker.addEventListener('statechange', () => {
        if (
          worker.state === 'installed' &&
          workerRegistration.active &&
          workerRegistration.active !== worker
        ) {
          updateReady = true;
          renderStatus();
        } else if (
          worker.state === 'redundant' &&
          !workerRegistration.active &&
          !navigator.serviceWorker.controller
        ) {
          reportOfflineFailure(
            new Error(
              `Canvokeep service worker installation failed (${worker.state}).`,
            ),
          );
        }
      });
    };
    observeInstallingWorker();
    workerRegistration.addEventListener('updatefound', observeInstallingWorker);
  };

  const registerPwaWorker = async () => {
    if (!navigator.onLine) {
      const workerRegistration =
        await navigator.serviceWorker.getRegistration();
      if (workerRegistration && workerRegistration.active) {
        showUpdateWhenInstalled(workerRegistration);
        offlineSetupFailed = false;
        offlineSetupPending = false;
        clearFailureNotice();
        renderStatus();
        return;
      }
      throw new Error(
        'Canvokeep has no active service worker available while offline.',
      );
    }

    const manifestResponse = await fetch(
      new URL('precache_manifest.json', document.baseURI),
      { cache: 'no-cache' },
    );
    if (!manifestResponse.ok) {
      throw new Error(
        `Could not load precache manifest (${manifestResponse.status}).`,
      );
    }
    const manifestText = await manifestResponse.text();
    const digest = await crypto.subtle.digest(
      'SHA-256',
      new TextEncoder().encode(manifestText),
    );
    const buildVersion = Array.from(new Uint8Array(digest))
      .map((byte) => byte.toString(16).padStart(2, '0'))
      .join('');
    const serviceWorkerUrl = new URL('service-worker.js', document.baseURI);
    serviceWorkerUrl.searchParams.set('build', buildVersion);
    const workerRegistration = await navigator.serviceWorker.register(
      serviceWorkerUrl,
      {
        scope: new URL('./', document.baseURI).pathname,
        updateViaCache: 'none',
      },
    );
    showUpdateWhenInstalled(workerRegistration);
    offlineSetupFailed = false;
    if (!navigator.serviceWorker.controller) {
      offlineSetupPending = true;
      renderStatus();
    } else {
      offlineSetupPending = false;
      clearFailureNotice();
      renderStatus();
    }
    navigator.serviceWorker.ready
      .then((readyRegistration) => {
        showUpdateWhenInstalled(readyRegistration);
        offlineSetupPending = false;
        offlineSetupFailed = false;
        clearFailureNotice();
        renderStatus();
      })
      .catch(reportOfflineFailure);
    workerRegistration.update().catch((error) => {
      console.warn('Could not check for a Canvokeep update.', error);
    });
  };

  function startOfflineSetup() {
    if (registrationAttempt) return registrationAttempt;
    clearFailureNotice();
    offlineSetupFailed = false;
    offlineSetupPending = true;
    renderStatus();
    registrationAttempt = registerPwaWorker()
      .catch(reportOfflineFailure)
      .finally(() => {
        registrationAttempt = undefined;
      });
    return registrationAttempt;
  }

  if (serviceWorkerSupported) startOfflineSetup();

  if (navigator.storage && typeof navigator.storage.persist === 'function') {
    Promise.resolve()
      .then(async () => {
        if (
          typeof navigator.storage.persisted === 'function' &&
          (await navigator.storage.persisted())
        ) {
          return true;
        }
        return navigator.storage.persist();
      })
      .then((persisted) => {
        if (!persisted) {
          console.info(
            'Browser storage is not marked persistent; the browser may still evict local data.',
          );
        }
      })
      .catch((error) => {
        console.warn('Could not request persistent browser storage.', error);
      });
  }

  renderStatus();
})();
