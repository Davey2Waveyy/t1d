import { describe, it, expect } from 'vitest';
import { recentDoseChips } from './InsulinLogSheet';

const d = (units, logged_at, extra = {}) => ({ units, logged_at, insulin_type: 'bolus', brand: 'Humalog', source: 'manual', ...extra });

describe('recentDoseChips', () => {
  it('dedupes by type+brand+units, newest first, max 4', () => {
    const chips = recentDoseChips([
      d(4, '2026-12-01T08:00:00Z'),
      d(4, '2026-12-03T08:00:00Z'),
      d(4, '2026-12-02T08:00:00Z', { brand: 'humalog ' }),
      d(20, '2026-12-02T22:00:00Z', { insulin_type: 'basal', brand: 'Tresiba' }),
      d(2.5, '2026-12-04T08:00:00Z', { brand: '' }),
      d(6, '2026-11-30T08:00:00Z'),
      d(1, '2026-11-29T08:00:00Z'),
    ]);
    expect(chips.map((c) => c.label)).toEqual(['2.5u · bolus', '4u Humalog · bolus', '20u Tresiba · basal', '6u Humalog · bolus']);
  });

  it('skips zero/invalid units and handles empty input', () => {
    expect(recentDoseChips([d(0, '2026-12-01T00:00:00Z'), d('x', '2026-12-01T00:00:00Z')])).toEqual([]);
    expect(recentDoseChips(null)).toEqual([]);
  });

  it('never offers seeded sample doses, and lowercases the type', () => {
    const sample = { units: 4.5, logged_at: '2026-12-04T08:00:00Z', insulin_type: 'Bolus', brand: 'Humalog' };
    expect(recentDoseChips([sample])).toEqual([]);
    expect(recentDoseChips([{ ...sample, user_id: 'abc' }])[0]).toMatchObject({ insulin_type: 'bolus', label: '4.5u Humalog · bolus' });
  });
});
