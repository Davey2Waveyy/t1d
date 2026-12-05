import { describe, it, expect, vi, beforeEach } from 'vitest';
import { render, screen, fireEvent, waitFor } from '@testing-library/react';
import { MemoryRouter, Route, Routes, useLocation } from 'react-router-dom';
import EntrySheet, { canDeleteEntry, prefillFrom } from './EntrySheet';
import { staleNotice } from '../cards/GlucoseHero';
import * as dataService from '../../../lib/dataService';

vi.mock('../../../lib/dataService', () => ({
  deleteMeal: vi.fn(async () => ({ error: null })),
  deleteInsulinDose: vi.fn(async () => ({ error: null })),
  deleteGlucoseReading: vi.fn(async () => ({ error: null })),
}));
vi.mock('../../../contexts/SettingsContext', () => ({ useSettings: () => ({ settings: { glucoseUnit: 'mmol/L' } }) }));

const meal = { kind: 'meal', id: 'demo-meal-1', food_name: 'Oats', carbs: 40, meal_type: 'breakfast', logged_at: '2026-12-01T08:00:00Z', source: 'manual', user_id: 'guest-uid' };

function LogProbe() {
  const { state, pathname } = useLocation();
  return <p>at {pathname} {JSON.stringify(state)}</p>;
}

function renderSheet(entry, onOpenChange = vi.fn()) {
  render(
    <MemoryRouter initialEntries={['/dashboard/meals']}>
      <Routes>
        <Route path="/dashboard/meals" element={<EntrySheet entry={entry} onOpenChange={onOpenChange} />} />
        <Route path="*" element={<LogProbe />} />
      </Routes>
    </MemoryRouter>,
  );
  return onOpenChange;
}

beforeEach(() => vi.clearAllMocks());

describe('EntrySheet', () => {
  it('deletes only after the second confirm, then closes', async () => {
    const onOpenChange = renderSheet(meal);
    fireEvent.click(screen.getByRole('button', { name: 'Delete' }));
    expect(dataService.deleteMeal).not.toHaveBeenCalled();
    expect(screen.getByText(/Delete this meal\?/)).toBeInTheDocument();
    fireEvent.click(screen.getByRole('button', { name: 'Delete' }));
    await waitFor(() => expect(onOpenChange).toHaveBeenCalledWith(false));
    expect(dataService.deleteMeal).toHaveBeenCalledWith('demo-meal-1');
  });

  it('cancel backs out of the confirm without deleting', () => {
    renderSheet(meal);
    fireEvent.click(screen.getByRole('button', { name: 'Delete' }));
    fireEvent.click(screen.getByRole('button', { name: 'Cancel' }));
    expect(screen.queryByText(/Delete this meal\?/)).not.toBeInTheDocument();
    expect(dataService.deleteMeal).not.toHaveBeenCalled();
  });

  it('Log again opens the log route with a prefill and no old time', () => {
    renderSheet(meal);
    fireEvent.click(screen.getByRole('button', { name: 'Log again' }));
    const text = screen.getByText(/at \/dashboard\/meals\/log/).textContent;
    expect(text).toContain('"background":"/dashboard/meals"');
    expect(text).toContain('"food_name":"Oats"');
    expect(text).not.toContain('logged_at');
  });

  it('shows mmol/L with one decimal and no Delete or Log again for Dexcom', () => {
    renderSheet({ kind: 'glucose', id: 'dx-1', value: 198, recorded_at: '2026-12-01T08:00:00Z', source: 'dexcom' });
    expect(screen.getByText('11.0 mmol/L')).toBeInTheDocument();
    expect(screen.queryByRole('button', { name: 'Delete' })).not.toBeInTheDocument();
    expect(screen.queryByRole('button', { name: 'Log again' })).not.toBeInTheDocument();
  });
});

describe('canDeleteEntry', () => {
  it('blocks Dexcom and seeded samples, allows user entries', () => {
    expect(canDeleteEntry({ id: 'a', source: 'dexcom' })).toBe(false);
    expect(canDeleteEntry({ id: 'd1' })).toBe(false); // seeded dose
    expect(canDeleteEntry({ id: 'mock-g-1', user_id: 'guest-uid' })).toBe(false); // seeded glucose
    expect(canDeleteEntry({ id: 'a', source: 'manual', user_id: 'guest-uid' })).toBe(true);
    expect(canDeleteEntry({ id: 'a', user_id: 'real-user' })).toBe(true); // synced row
  });

  it('shows plain copy when delete fails, never the raw error', async () => {
    dataService.deleteMeal.mockResolvedValueOnce({ error: { message: 'JWT expired PGRST301' } });
    const onOpenChange = renderSheet(meal);
    fireEvent.click(screen.getByRole('button', { name: 'Delete' }));
    fireEvent.click(screen.getByRole('button', { name: 'Delete' }));
    expect(await screen.findByRole('alert')).toHaveTextContent("Couldn't delete this. Check your connection and try again.");
    expect(screen.queryByText(/JWT/)).not.toBeInTheDocument();
    expect(onOpenChange).not.toHaveBeenCalled();
  });

  it('meal prefill carries the account photo path', () => {
    expect(prefillFrom({ kind: 'meal', food_name: 'Oats', carbs: 40, photo_id: 'local-1', photo_path: 'u1/local-1.jpg' })).toMatchObject({ photo_id: 'local-1', photo_path: 'u1/local-1.jpg' });
  });

  it('insulin prefill keeps type lowercase', () => {
    expect(prefillFrom({ kind: 'insulin', units: 4, insulin_type: 'Bolus', brand: 'Humalog' })).toEqual({ units: 4, insulin_type: 'bolus', brand: 'Humalog', notes: '' });
  });
});

describe('staleNotice', () => {
  const now = Date.parse('2026-12-01T12:00:00Z');
  const ago = (min) => new Date(now - min * 60000).toISOString();
  it('warns after 15 min with one phrasing: min, h, then d', () => {
    expect(staleNotice(ago(10), now)).toBeNull();
    expect(staleNotice(ago(20), now)).toBe('Last reading 20 min ago');
    expect(staleNotice(ago(150), now)).toBe('Last reading 2 h ago');
    expect(staleNotice(ago(3 * 1440), now)).toBe('Last reading 3 d ago');
  });
});
