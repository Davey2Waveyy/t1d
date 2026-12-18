// Bridge to the iOS app shell (Capacitor). Everything here is a no-op on the web.
import { Capacitor, registerPlugin } from '@capacitor/core';
import { Haptics, ImpactStyle } from '@capacitor/haptics';
import { Keyboard, KeyboardStyle } from '@capacitor/keyboard';

export const isNativeApp = () => Capacitor.isNativePlatform();

/** Light tap on key actions (saves, Log button). No-op on the web. */
export const tapFeedback = () => {
  if (isNativeApp()) Haptics.impact({ style: ImpactStyle.Light }).catch(() => {});
};

/** Match the iOS keyboard to the app theme. No-op on the web. */
export const setKeyboardDark = (dark) => {
  if (isNativeApp()) Keyboard.setStyle({ style: dark ? KeyboardStyle.Dark : KeyboardStyle.Light }).catch(() => {});
};

/**
 * iOS shell only: mark <html> so CSS can drop web-page behaviour (selection, callouts, overscroll), and
 * dismiss the keyboard on a tap on empty space. Taps on buttons (Save, steppers) keep focus: blurring on
 * pointerdown would hide the keyboard, resize the web view, and move the button out from under the finger.
 * The keyboard plugin hides the accessory bar, and with it the Done key the decimal pads relied on.
 */
export function initNativeShell() {
  if (!isNativeApp()) return;
  document.documentElement.classList.add('native');
  document.addEventListener('pointerdown', (e) => {
    const active = document.activeElement;
    if (active?.matches?.('input, textarea, [contenteditable="true"]') && !e.target.closest?.('input, textarea, select, label, button, a, [role="button"], [contenteditable="true"]')) active.blur();
  }, { capture: true, passive: true });
}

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
