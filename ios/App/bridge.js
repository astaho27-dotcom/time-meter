/* 시간 계량기 · 아이폰 앱 연결 스크립트
 *
 * index.html은 한 글자도 바꾸지 않고, 아이폰 앱이 이 파일을 페이지 맨 앞에 덧붙인다.
 * 하는 일
 *  1. 앞으로 8일 치 일정을 페이지의 계산 엔진(buildOcc)으로 펼쳐 앱에 넘긴다 → 위젯·잠금화면·다이내믹 아일랜드
 *  2. 이 기기 저장(localStorage)을 앱에도 백업해 두고, 비어 있으면 되살린다
 *  3. 웹에서 안 되는 것을 앱이 대신한다: 진동(navigator.vibrate), 화면 켜두기(navigator.wakeLock),
 *     클립보드, 캘린더 중계 서버 요청이 막혔을 때 다시 보내기
 *  4. 시간대별 배경색을 앱에 알려 상태 막대 글자색을 맞춘다
 */
(function () {
  'use strict';
  if (window.__tm) return;
  var W = window.webkit && window.webkit.messageHandlers;
  var H = W && W.tm, R = W && W.tmReply;
  function post(type, data) { try { if (H) H.postMessage({ type: type, data: data }); } catch (e) {} }
  function ask(op, data) {
    if (!R) return Promise.reject(new Error('no native'));
    var m = { op: op }; for (var k in data) m[k] = data[k];
    return R.postMessage(m);
  }

  var HOUR = 3600000, DAYMS = 86400000;
  var BACK = 12 * HOUR, AHEAD = 8 * DAYMS;
  var PREFIX = /^timemeter\./;

  /* ---------- 2. 저장 되살리기 (앱이 window.__tmRestore를 앞에 붙여 준다) ---------- */
  try {
    var RS = window.__tmRestore;
    if (RS && typeof RS === 'object') {
      var force = !!RS.__force; delete RS.__force;
      if (force || !localStorage.getItem('timemeter.v1')) {
        for (var key in RS) if (PREFIX.test(key) && typeof RS[key] === 'string') localStorage.setItem(key, RS[key]);
      }
    }
  } catch (e) {}
  try { delete window.__tmRestore; } catch (e) { window.__tmRestore = undefined; }

  var backupT = null;
  function backupNow() {
    clearTimeout(backupT); backupT = null;
    try {
      var out = {}, n = 0;
      for (var i = 0; i < localStorage.length; i++) {
        var k = localStorage.key(i);
        if (PREFIX.test(k)) { out[k] = localStorage.getItem(k); n++; }
      }
      if (n) post('backup', JSON.stringify(out));
    } catch (e) {}
  }
  function backupSoon() { if (!backupT) backupT = setTimeout(backupNow, 1200); }
  try {
    var _set = Storage.prototype.setItem, _rm = Storage.prototype.removeItem;
    Storage.prototype.setItem = function (k) { var r = _set.apply(this, arguments); if (this === window.localStorage && PREFIX.test(String(k))) backupSoon(); return r; };
    Storage.prototype.removeItem = function (k) { var r = _rm.apply(this, arguments); if (this === window.localStorage && PREFIX.test(String(k))) backupSoon(); return r; };
  } catch (e) {}

  /* ---------- 3. 웹에서 안 되는 것 ---------- */
  // 진동 → 아이폰 햅틱
  try { navigator.vibrate = function (p) { post('haptic', Array.isArray(p) ? p : [Number(p) || 30]); return true; }; } catch (e) {}

  // 화면 켜두기 → 앱이 자동 잠금을 막는다
  try {
    var sentinel = null;
    var wl = {
      request: function () {
        if (!sentinel || sentinel.released) {
          var ls = [];
          sentinel = {
            type: 'screen', released: false, onrelease: null,
            addEventListener: function (t, f) { if (t === 'release' && typeof f === 'function') ls.push(f); },
            removeEventListener: function (t, f) { var i = ls.indexOf(f); if (i >= 0) ls.splice(i, 1); },
            release: function () {
              if (this.released) return Promise.resolve();
              this.released = true; post('wake', false);
              var ev = { type: 'release', target: this };
              ls.slice().forEach(function (f) { try { f(ev); } catch (e) {} });
              if (typeof this.onrelease === 'function') try { this.onrelease(ev); } catch (e) {}
              return Promise.resolve();
            }
          };
        }
        post('wake', true);
        return Promise.resolve(sentinel);
      }
    };
    Object.defineProperty(navigator, 'wakeLock', { value: wl, configurable: true });
  } catch (e) {}

  // 클립보드 (앱 주소에서 막혀 있을 때만)
  try {
    if (!navigator.clipboard || !navigator.clipboard.readText) {
      Object.defineProperty(navigator, 'clipboard', {
        configurable: true,
        value: {
          readText: function () { return ask('clipRead', {}).then(function (t) { return String(t || ''); }); },
          writeText: function (t) { return ask('clipWrite', { text: String(t) }).then(function () {}); }
        }
      });
    }
  } catch (e) {}

  // 캘린더 중계 서버 요청이 앱 안에서 막히면 앱이 대신 보낸다
  try {
    var _fetch = window.fetch.bind(window);
    window.fetch = function (input, init) {
      return _fetch(input, init).catch(function (err) {
        var url = typeof input === 'string' ? input : (input && input.url) || '';
        if (!/^https:\/\//i.test(url) || !R) throw err;
        init = init || {};
        var hdr = {};
        try { if (init.headers) new Headers(init.headers).forEach(function (v, k) { hdr[k] = v; }); } catch (e) {}
        return ask('fetch', { url: url, method: String(init.method || 'GET'), headers: hdr, body: typeof init.body === 'string' ? init.body : '' })
          .then(function (r) {
            if (!r || typeof r.status !== 'number') throw err;
            return new Response(String(r.body || ''), { status: r.status, headers: { 'Content-Type': String(r.type || 'text/plain') } });
          }, function () { throw err; });
      });
    };
  } catch (e) {}

  /* ---------- 1. 일정 스냅숏 → 위젯 ---------- */
  function ready() {
    try { return typeof buildOcc === 'function' && typeof state === 'object' && state && Array.isArray(state.events); }
    catch (e) { return false; }
  }
  function snapshot() {
    if (!ready()) return null;
    var now = Date.now(), from = now - BACK, to = now + AHEAD, o;
    try { o = buildOcc(from, to); } catch (e) { return null; }
    var blocks = [], idx = new Map();
    o.blocks.forEach(function (b) {
      if (!(b.e > from && b.s < to)) return;
      var ev = b.ev || {};
      idx.set(b, blocks.length);
      blocks.push({ k: String(b.key), t: String(ev.title || ''), c: String(ev.cat || 'etc'), s: b.s, e: b.e, p: ev.place ? String(ev.place) : '' });
    });
    var warms = [];
    o.warms.forEach(function (w) { var i = idx.get(w.parent); if (i != null && w.e > from && w.s < to) warms.push({ s: w.s, e: w.e, b: i }); });
    var marks = o.marks.filter(function (m) { return m.t > now - HOUR; })
      .sort(function (a, b) { return a.t - b.t; }).slice(0, 12)
      .map(function (m) { return { t: String((m.ev && m.ev.title) || ''), c: String((m.ev && m.ev.cat) || 'etc'), at: m.t }; });
    return { v: 1, ver: (typeof VER === 'string' ? VER : ''), gen: now, from: from, to: to, blocks: blocks, warms: warms, marks: marks };
  }
  var lastSig = '';
  function sync(force) {
    var s = snapshot(); if (!s) return null;
    var json = JSON.stringify(s);
    var sig = JSON.stringify([s.blocks, s.warms, s.marks]);
    if (force || sig !== lastSig) { lastSig = sig; post('snapshot', json); }
    return json;
  }

  /* ---------- 4. 배경색 → 상태 막대 ---------- */
  var lastBg = '';
  function theme() {
    var m = document.getElementById('themeColor');
    var bg = m && m.getAttribute('content');
    if (bg && bg !== lastBg) { lastBg = bg; post('theme', bg); }
  }

  function start() {
    theme();
    try {
      var m = document.getElementById('themeColor');
      if (m) new MutationObserver(theme).observe(m, { attributes: true, attributeFilter: ['content'] });
    } catch (e) {}
    setTimeout(function () { sync(true); backupNow(); }, 600);
    setInterval(function () { sync(false); }, 15000);
  }
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', start); else start();
  document.addEventListener('visibilitychange', function () { if (document.hidden) { sync(true); backupNow(); } });
  window.addEventListener('pagehide', function () { sync(true); backupNow(); });

  window.__tm = {
    snapshotJSON: function () { return sync(true); },
    backup: backupNow
  };
})();
