import { describe, it, expect, vi, afterEach } from 'vitest';
import { routeFromDeepLink, setWidgetConfig, reloadWidgets, isNativeApp } from '../lib/native';

describe('routeFromDeepLink', () => {
  it('maps every widget/quick-action target to its dashboard route', () => {
    expect(routeFromDeepLink('betatrace://dashboard/meals/log?photo=1')).toBe('/dashboard/meals/log?photo=1');
    expect(routeFromDeepLink('betatrace://dashboard/meals/log')).toBe('/dashboard/meals/log');
    expect(routeFromDeepLink('betatrace://dashboard/insulin/log')).toBe('/dashboard/insulin/log');
    expect(routeFromDeepLink('betatrace://dashboard')).toBe('/dashboard');
    expect(routeFromDeepLink('betatrace://dashboard/meals/log?repeat=last')).toBe('/dashboard/meals/log?repeat=last');
    expect(routeFromDeepLink('betatrace://dashboard/meals')).toBe('/dashboard/meals');
  });

  it('rejects other schemes, other paths and path tricks', () => {
    for (const url of [
      'https://dashboard/meals', 'javascript://dashboard', 'xbetatrace://dashboard', '', null, undefined,
      'betatrace://', 'betatrace://privacy-policy', 'betatrace://dashboardx', 'betatrace:///dashboard',
      'betatrace:////evil.com', 'betatrace://dashboard//evil.com', 'betatrace://dashboard/../privacy-policy',
      'betatrace://dashboard/%2e%2e/x', 'betatrace://dashboard\\evil', ' betatrace://dashboard',
    ]) expect(routeFromDeepLink(url), String(url)).toBeNull();
  });
});

describe('native wrappers on the web', () => {
  afterEach(() => vi.restoreAllMocks());

  it('are no-ops that never throw', async () => {
    const warn = vi.spyOn(console, 'warn');
    expect(isNativeApp()).toBe(false);
    await expect(setWidgetConfig({ dexcom: null })).resolves.toBeUndefined();
    await expect(reloadWidgets()).resolves.toBeUndefined();
    expect(warn).not.toHaveBeenCalled();
  });
});
