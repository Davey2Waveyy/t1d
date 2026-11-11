import { motion } from 'framer-motion';
import { Footprints } from 'lucide-react';
import { demoSummary, demoWeek, dinnerRise, walkEffect } from './demoWeek';

const ease = [0.23, 1, 0.32, 1];

const reveal = (delay = 0) => ({
  initial: { opacity: 0, y: 24 },
  whileInView: { opacity: 1, y: 0 },
  viewport: { once: true, margin: '-80px' },
  transition: { delay, duration: 0.65, ease },
});

// ---- 01 · Remember: the demo week as one timeline --------------------------

const TAG_LABEL = { meal: 'Meal', insulin: 'Insulin', symptom: 'Symptom', activity: 'Activity', life: 'Note' };

function timelineRows() {
  const rows = [
    ...demoWeek.meals.map((meal) => ({ at: meal.logged_at, tag: 'meal', text: `${meal.name.toLowerCase()} · ${meal.carbs}g` })),
    ...demoWeek.insulin.map((dose) => ({ at: dose.logged_at, tag: 'insulin', text: `${dose.brand.toLowerCase()} · ${dose.units}u` })),
    ...demoWeek.notes.map((note) => ({ at: note.logged_at, tag: note.kind, text: note.text.toLowerCase() })),
  ].sort((a, b) => new Date(b.at) - new Date(a.at));

  // Two full days that include a walk, so the timeline tells the same story the pattern does.
  const walkDay = new Date(demoWeek.notes.find((note) => note.kind === 'activity').logged_at).toDateString();
  const days = [...new Set(rows.map((row) => new Date(row.at).toDateString()))];
  const from = days.indexOf(walkDay);
  return days.slice(from, from + 2).map((day) => rows.filter((row) => new Date(row.at).toDateString() === day));
}

function MemoryVisual() {
  return (
    <div className="viz-screen memory" role="img" aria-label="Two days of the demo timeline: meals, insulin, and notes in one list">
      <span className="memory-badge">Beta · Memory</span>
      {timelineRows().map((rows) => (
        <div className="memory-day" key={rows[0].at}>
          <span className="memory-date">
            {new Date(rows[0].at).toLocaleDateString([], { month: 'short', day: 'numeric' })}
          </span>
          <ul>
            {rows.map((row) => (
              <li key={row.at + row.text} className={`memory-row memory-row--${row.tag}`}>
                <time>{new Date(row.at).toLocaleTimeString([], { hour: '2-digit', minute: '2-digit', hour12: false })}</time>
                <span>{row.text}</span>
                <em>{TAG_LABEL[row.tag]}</em>
              </li>
            ))}
          </ul>
        </div>
      ))}
    </div>
  );
}

// ---- 02 · Notice: after-dinner rise, night by night ------------------------

function PatternVisual() {
  const nights = dinnerRise?.evidence ?? [];
  const tallest = Math.max(...nights.map((night) => night.rise), 1);
  return (
    <div className="viz-screen insight">
      <span className="memory-badge">Pattern found</span>
      <p className="insight-title">{walkEffect?.title ?? dinnerRise?.title}</p>
      <ol className="insight-bars" aria-label="Glucose rise after dinner on each of the last seven nights">
        {nights.map((night) => (
          <li key={night.at} className={night.moved ? 'is-moved' : ''}>
            <span className="insight-value">+{Math.max(night.rise, 0)}</span>
            <span className="insight-bar" style={{ height: `${Math.max((night.rise / tallest) * 100, 6)}%` }} />
            <span className="insight-day">
              {night.moved && <Footprints size={11} strokeWidth={2} aria-label="walk logged" />}
              {new Date(night.at).toLocaleDateString([], { weekday: 'narrow' })}
            </span>
          </li>
        ))}
      </ol>
      <p className="insight-legend">
        <Footprints size={12} strokeWidth={2} aria-hidden="true" /> Walk logged after dinner · rise in mg/dL
      </p>
      <p className="insight-detail">{walkEffect?.detail ?? dinnerRise?.detail}</p>
    </div>
  );
}

// ---- 03 · Prepare: the page you bring --------------------------------------

function VisitVisual() {
  return (
    <div className="visit-page">
      <p className="visit-page-head">Betatrace · last 7 days</p>
      <h3>The week in numbers</h3>
      <ul className="visit-numbers">
        {demoSummary.numbers.map((line) => <li key={line}>{line}</li>)}
      </ul>
      <h3>Questions to ask</h3>
      <ol className="visit-questions">
        {demoSummary.questions.map((question) => <li key={question}>{question}</li>)}
      </ol>
      <p className="visit-page-foot">Descriptive summary of self-logged data. Not medical advice.</p>
    </div>
  );
}

const CHAPTERS = [
  {
    id: 'how-it-works',
    step: '01 · Remember',
    title: 'Say it once.',
    accent: ' It’s on the record.',
    copy: 'Every check-in lands on one timeline: meals, insulin, readings, and the things no meter can see. A walk, a rough night, feeling shaky before bed.',
    Visual: MemoryVisual,
  },
  {
    id: 'patterns',
    step: '02 · Notice',
    title: 'Patterns',
    accent: ' you can point to.',
    copy: 'Beta lines up your meals, notes, and glucose across the week and tells you what repeats, with the count behind it. Observations only, never a dose.',
    Visual: PatternVisual,
  },
  {
    id: 'visits',
    step: '03 · Prepare',
    title: 'Walk in with the week,',
    accent: ' not a guess.',
    copy: 'Before an appointment, Beta turns the last seven days into one page: the numbers, what stood out, and the questions worth asking. Copy it and bring it.',
    Visual: VisitVisual,
  },
];

export default function Story() {
  return CHAPTERS.map((chapter, index) => (
    <section key={chapter.id} id={chapter.id} className={`chapter ${index % 2 ? 'chapter--flip' : ''}`}>
      <div className="container chapter-inner">
        <div className="chapter-copy">
          <motion.p className="text-kicker" {...reveal()}>{chapter.step}</motion.p>
          <motion.h2 {...reveal(0.08)}>
            {chapter.title}
            <em>{chapter.accent}</em>
          </motion.h2>
          <motion.p className="chapter-lede" {...reveal(0.16)}>{chapter.copy}</motion.p>
        </div>
        <motion.div className="chapter-frame" {...reveal(0.12)}>
          <chapter.Visual />
        </motion.div>
      </div>
    </section>
  ));
}
