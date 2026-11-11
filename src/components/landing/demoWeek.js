// The landing page shows the same seeded demo week the app opens with, run
// through the same pattern engine, so the page can never claim something the
// demo does not show.
import { downsampleDemoGlucose } from '../../lib/dataService';
import { mockDoses, mockGlucoseReadings, mockMeals, mockNotes } from '../../lib/mockData';
import { buildVisitSummary, findPatterns, summarizeWeek } from '../../lib/patterns';

// Sampled exactly as the app samples it, so both show the same numbers.
export const demoWeek = { glucose: downsampleDemoGlucose(mockGlucoseReadings), meals: mockMeals, insulin: mockDoses, notes: mockNotes };
export const demoPatterns = findPatterns(demoWeek);
export const demoSummary = buildVisitSummary(summarizeWeek(demoWeek), demoPatterns);

export const dinnerRise = demoPatterns.find((pattern) => pattern.id === 'rise-dinner');
export const walkEffect = demoPatterns.find((pattern) => pattern.id === 'activity-dinner');
