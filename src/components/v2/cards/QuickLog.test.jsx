import { describe, it, expect, vi, beforeEach } from 'vitest';
import { render, screen, fireEvent } from '@testing-library/react';
import { MemoryRouter, Routes, Route, useLocation } from 'react-router-dom';
import QuickLog from './QuickLog';
import { glucoseStatus, readingAge } from './GlucoseHero';
import * as library from '../../../lib/mealLibrary';

vi.mock('../../../lib/mealLibrary', () => ({
  getMealShortcuts: vi.fn(() => []),
  subscribeToMealLibrary: vi.fn(() => () => {}),
}));

function LogSheet() {
  const { state } = useLocation();
  return <pre data-testid="state">{JSON.stringify(state)}</pre>;
}

function renderQuickLog() {
  return render(
    <MemoryRouter initialEntries={['/dashboard']}>
      <Routes>
        <Route path="/dashboard" element={<QuickLog meals={[]} />} />
        <Route path="/dashboard/*" element={<LogSheet />} />
      </Routes>
    </MemoryRouter>,
  );
}

beforeEach(() => vi.clearAllMocks());

describe('QuickLog', () => {
  it('renders nothing when there are no shortcuts', () => {
    renderQuickLog();
    expect(screen.queryByRole('heading', { name: 'Log again' })).toBeNull();
    expect(screen.queryByRole('button')).toBeNull();
  });

  it('opens the meal sheet prefilled from a shortcut', () => {
    library.getMealShortcuts.mockReturnValue([
      { key: 'toast', food_name: 'Toast', carbs: 30, meal_type: 'breakfast', photo_id: null, starred: true },
    ]);
    renderQuickLog();
    fireEvent.click(screen.getByRole('button', { name: 'Log Toast, 30 g carbs, favourite' }));
    expect(JSON.parse(screen.getByTestId('state').textContent)).toEqual({
      background: '/dashboard',
      prefill: { food_name: 'Toast', carbs: 30, meal_type: 'breakfast', photo_id: null },
    });
  });
});

describe('GlucoseHero helpers', () => {
  it('classifies against thresholds', () => {
    const t = { low: 70, high: 180 };
    expect(glucoseStatus(60, t).label).toBe('Low');
    expect(glucoseStatus(200, t).label).toBe('High');
    expect(glucoseStatus(110, t).label).toBe('In range');
    expect(glucoseStatus(null, t).label).toBe('No reading');
  });

  it('formats reading age', () => {
    const now = Date.parse('2026-01-01T12:00:00Z');
    expect(readingAge('2026-01-01T11:59:30Z', now)).toBe('just now');
    expect(readingAge('2026-01-01T11:58:00Z', now)).toBe('2 min ago');
    expect(readingAge('2026-01-01T09:00:00Z', now)).toBe('3 h ago');
    expect(readingAge(null, now)).toBeNull();
  });
});
