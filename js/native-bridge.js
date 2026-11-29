/* Xiaowo Hybrid native bridge.
 * Web pages remain fully usable in a browser; Android-only capabilities are optional.
 * Legacy Flutter preferences are copied into a namespaced snapshot and never deleted.
 */
(function () {
  'use strict';

  const PLUGIN_NAME = 'XiaowoNative';
  const SNAPSHOT_KEY = 'xiaowo:legacy-flutter-preferences:v1';

  function plugin() {
    if (!window.Capacitor) return null;
    if (window.Capacitor.Plugins && window.Capacitor.Plugins[PLUGIN_NAME]) {
      return window.Capacitor.Plugins[PLUGIN_NAME];
    }
    // Capacitor 7 exposes registerPlugin on the global runtime. Registering here
    // creates the JS proxy for the Kotlin plugin's generated native method headers.
    if (typeof window.Capacitor.registerPlugin === 'function') {
      return window.Capacitor.registerPlugin(PLUGIN_NAME);
    }
    return null;
  }

  async function invoke(method, options) {
    const native = plugin();
    if (!native || typeof native[method] !== 'function') {
      return { available: false, reason: 'native-plugin-unavailable' };
    }
    try {
      return await native[method](options || {});
    } catch (error) {
      console.warn('[XiaowoNative] ' + method + ' failed', error);
      return { available: false, reason: 'native-call-failed' };
    }
  }

  async function getRuntimeInfo() {
    return invoke('getRuntimeInfo');
  }

  async function readLegacyPreferences() {
    return invoke('readLegacyPreferences');
  }

  async function preserveLegacyPreferences() {
    try {
      if (localStorage.getItem(SNAPSHOT_KEY)) {
        return { preserved: true, alreadyPresent: true };
      }
      const result = await readLegacyPreferences();
      if (!result || !result.available || !result.preferences) {
        return { preserved: false, reason: result && result.reason || 'no-legacy-data' };
      }
      // Keep the original Flutter keys and values intact in a separate namespace.
      // Feature-specific migration will be performed only after each data schema is verified.
      localStorage.setItem(SNAPSHOT_KEY, JSON.stringify({
        capturedAt: new Date().toISOString(),
        source: 'FlutterSharedPreferences',
        preferences: result.preferences
      }));
      return {
        preserved: true,
        keyCount: Object.keys(result.preferences).length
      };
    } catch (error) {
      console.warn('[XiaowoNative] legacy preference snapshot failed', error);
      return { preserved: false, reason: 'snapshot-failed' };
    }
  }

  window.XiaowoNative = Object.freeze({
    isNative: function () {
      return !!(window.Capacitor && window.Capacitor.isNativePlatform &&
        window.Capacitor.isNativePlatform());
    },
    getRuntimeInfo: getRuntimeInfo,
    readLegacyPreferences: readLegacyPreferences,
    preserveLegacyPreferences: preserveLegacyPreferences
  });

  document.addEventListener('DOMContentLoaded', function () {
    // Non-blocking, additive migration. Existing browser/local data is never overwritten.
    preserveLegacyPreferences();
  }, { once: true });
})();