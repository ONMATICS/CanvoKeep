const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const test = require('node:test');
const vm = require('node:vm');

const source = fs.readFileSync(
  path.join(__dirname, '../../web/offline-support.js'),
  'utf8',
);

function harness(register) {
  const elements = new Map();
  const windowListeners = new Map();
  const timers = [];
  const errors = [];
  const warnings = [];

  class Element {
    hidden = true;
    disabled = false;
    textContent = '';
    listeners = new Map();

    addEventListener(type, listener) {
      this.listeners.set(type, listener);
    }

    click() {
      this.listeners.get('click')?.();
    }
  }

  const document = {
    baseURI: 'https://onmatics.github.io/CanvoKeep/',
    getElementById(id) {
      if (!elements.has(id)) elements.set(id, new Element());
      return elements.get(id);
    },
  };
  const readyRegistration = {
    active: null,
    installing: null,
    waiting: null,
    addEventListener() {},
  };
  const serviceWorker = {
    controller: null,
    ready: Promise.resolve(readyRegistration),
    addEventListener() {},
    getRegistration: async () => undefined,
    register,
  };
  const window = {
    location: { reload() {} },
    addEventListener(type, listener) {
      windowListeners.set(type, listener);
    },
  };

  vm.runInNewContext(source, {
    document,
    navigator: { onLine: true, serviceWorker },
    window,
    fetch: async () => ({
      ok: true,
      text: async () => '{"entries":[]}',
    }),
    crypto: { subtle: { digest: async () => new ArrayBuffer(32) } },
    TextEncoder,
    URL,
    Uint8Array,
    console: {
      error: (...args) => errors.push(args),
      info() {},
      warn: (...args) => warnings.push(args),
    },
    setTimeout(callback, delay) {
      const timer = { callback, delay };
      timers.push(timer);
      return timer;
    },
    clearTimeout(timer) {
      const index = timers.indexOf(timer);
      if (index >= 0) timers.splice(index, 1);
    },
  });

  return { elements, errors, timers, warnings, windowListeners };
}

async function flushPromises() {
  await Promise.resolve();
  await Promise.resolve();
  await new Promise(setImmediate);
  await Promise.resolve();
}

test('offline setup errors are reported and the notice dismisses after 6 seconds', async () => {
  const failure = new Error('registration failed');
  const app = harness(() => Promise.reject(failure));
  await flushPromises();

  const status = app.elements.get('pwa-status');
  assert.equal(status.hidden, false);
  assert.match(
    app.elements.get('pwa-status-message').textContent,
    /Offline support could not be set up/,
  );
  assert.equal(app.errors[0][0], 'Could not register Canvokeep offline support.');
  assert.equal(app.errors[0][1], failure);
  assert.equal(app.timers[0].delay, 6000);

  app.timers[0].callback();
  assert.equal(status.hidden, true);
});

test('a successful retry clears the previous failure state and its timer', async () => {
  const active = {};
  const registration = {
    active,
    installing: null,
    waiting: null,
    addEventListener() {},
    update: async () => {},
  };
  let attempts = 0;
  const app = harness(() => {
    attempts++;
    return attempts === 1
      ? Promise.reject(new Error('temporary failure'))
      : Promise.resolve(registration);
  });
  await flushPromises();
  assert.equal(app.elements.get('pwa-status').hidden, false);

  app.elements.get('pwa-retry').click();
  await flushPromises();

  assert.equal(attempts, 2);
  assert.equal(app.elements.get('pwa-status').hidden, true);
  assert.equal(app.timers.length, 0);
});
