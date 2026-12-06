// Bridge to the iOS app shell (Capacitor). Everything here is a no-op on the web.
import { Capacitor, registerPlugin } from '@capacitor/core';

export const isNativeApp = () => Capacitor.isNativePlatform();

// Implemented in Swift (ios/): stores widget config in the shared Keychain and reloads widgets.
const BetaTraceNative = registerPlugin('BetaTraceNative');

const warned = new Set();
async function call(method, arg) {
  if (!isNativeApp()) return;
  try {
    await BetaTraceNative[method](arg);
  } catch (err) {
    if (!warned.has(method)) console.warn(`BetaTraceNative.${method} failed.`, err);
    warned.add(method);
  }
}

/** { dexcom?: {accountName,password,region}|null, unit?: 'mmol'|'mgdl', low?, high? } — omitted keys keep the stored value. */
export const setWidgetConfig = (cfg) => call('setWidgetConfig', cfg);
export const reloadWidgets = () => call('reloadWidgets', {});

/** Widget/quick-action link -> in-app route. Only plain /dashboard paths; anything else is null. */
export function routeFromDeepLink(url) {
  const match = /^betatrace:\/\/(.*)$/i.exec(String(url ?? ''));
  if (!match) return null;
  const route = `/${match[1]}`;
  return /^\/dashboard(?:\/[\w-]+)*\/?(?:[?#][^\\]*)?$/.test(route) ? route : null;
}
