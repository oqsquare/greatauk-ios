// Great Auk for iPhone: lets the web screens use the phone's own notifications, login windows, location, printing and app lock.
(() => {
  if (location.protocol !== 'https:' || location.host !== '__HOST__') return;
  const st = __STATE__, send = (t, d = {}) => window.webkit.messageHandlers.ga.postMessage({ t, ...d });
  const put = (o, k, v) => Object.defineProperty(o, k, { value: v, configurable: true, writable: true });

  // Notifications: the web app asks the way it asks every browser, the iPhone answers
  class Note { static get permission() { return st.perm; } static async requestPermission() { return st.perm = await send('ask'); } }
  let sub = null; const taps = [];
  const make = ep => ({ endpoint: ep, unsubscribe: async () => { sub = null; return true; } });
  const reg = { pushManager: {
    subscribe: async () => { const k = await send('address'); if (!k) throw new Error('Notifications could not be turned on. Please try again in a minute.'); return sub = make('apns:' + k); },
    getSubscription: async () => { if (!sub && st.perm === 'granted') { const k = await send('address'); if (k) sub = make('apns:' + k); } return sub; } } };
  put(window, 'Notification', Note); put(window, 'PushManager', function PushManager() {});
  put(navigator, 'serviceWorker', { ready: Promise.resolve(reg), controller: null, register: async () => reg, addEventListener: (t, f) => { if (t === 'message') taps.push(f); } });
  put(navigator, 'standalone', true);
  put(navigator, 'setAppBadge', async n => { send('badge', { n: +n || 0 }); }); put(navigator, 'clearAppBadge', async () => { send('badge', { n: 0 }); });
  put(navigator, 'vibrate', () => { send('buzz'); return true; });
  put(window, 'print', () => { send('print').then(() => window.dispatchEvent(new Event('afterprint'))); });
  put(window, 'SpeechRecognition', undefined); put(window, 'webkitSpeechRecognition', undefined);   // the iPhone keyboard has its own microphone

  // Location: one question from the iPhone, not a second one from the page
  const spot = p => ({ coords: { latitude: p.lat, longitude: p.lng, accuracy: p.acc, altitude: null, altitudeAccuracy: null, heading: null, speed: null }, timestamp: p.at });
  const watch = new Map(); let nextId = 1;
  const tell = (p, ok, no) => p.error ? no && no({ code: p.error, message: p.message, PERMISSION_DENIED: 1, POSITION_UNAVAILABLE: 2, TIMEOUT: 3 }) : ok(spot(p));
  put(navigator, 'geolocation', {
    getCurrentPosition: (ok, no) => { send('place').then(p => tell(p, ok, no)); },
    watchPosition: (ok, no) => { watch.set(nextId, [ok, no]); send('watch', { on: true }); return nextId++; },
    clearWatch: id => { if (watch.delete(id) && !watch.size) send('watch', { on: false }); } });

  put(window, 'GANative', {
    v: 1, get lockName() { return st.lockName; }, get lockOn() { return st.lockOn; },
    login: (p, s) => send('login', { p, state: s.state, nonce: s.nonce, url: s.url || '' }),
    setLock: async on => { st.lockOn = await send('lock', { on: !!on }); },
    openSettings: () => send('settings'),
    _set: d => Object.assign(st, d),
    _place: p => watch.forEach(([ok, no]) => tell(p, ok, no)),
    _link: link => taps.forEach(f => f({ data: { link } })) });
})();
