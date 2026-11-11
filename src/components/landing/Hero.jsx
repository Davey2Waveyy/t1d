import { motion, useReducedMotion } from 'framer-motion';
import { ArrowRight, ArrowDown, ArrowUp, Check, Lock, MessageCircle } from 'lucide-react';
import { dinnerRise } from './demoWeek';

const ease = [0.32, 0.72, 0, 1];

const rise = {
  hidden: { opacity: 0, y: 30, filter: 'blur(8px)' },
  show: (i = 0) => ({
    opacity: 1,
    y: 0,
    filter: 'blur(0px)',
    transition: { delay: 0.1 + i * 0.1, duration: 0.9, ease },
  }),
};

const CHECK_IN = 'Pasta for dinner, about 70g. Took 7 units. Was 142 before.';

const SAVED_ROWS = [
  { tag: 'Dinner', text: 'Pasta', value: '70g', tone: 'meal' },
  { tag: 'Bolus', text: 'Insulin', value: '7u', tone: 'insulin' },
  { tag: 'Glucose', text: 'Reading', value: '142 mg/dL', tone: 'glucose' },
];

// The conversation the demo actually has when you send the first suggestion.
function PhonePreview() {
  const reduced = useReducedMotion();
  const step = (index) => ({
    initial: reduced ? false : { opacity: 0, y: 12 },
    animate: { opacity: 1, y: 0 },
    transition: { delay: 1 + index * 0.9, duration: 0.6, ease },
  });

  return (
    <motion.div
      className="hero-phone-wrap"
      initial={{ opacity: 0, y: 50, rotate: 2, filter: 'blur(10px)' }}
      animate={{ opacity: 1, y: 0, rotate: 0, filter: 'blur(0px)' }}
      transition={{ delay: 0.4, duration: 1.2, ease }}
    >
      <div className="hero-phone" role="img" aria-label="A Betatrace check-in: one sentence about dinner becomes three saved entries">
        <div className="hero-phone-core">
          <div className="hero-phone-notch" />
          <div className="hero-phone-screen hero-phone-screen--chat">
            <div className="phone-topbar">
              <span className="phone-avatar">B</span>
              <span className="phone-wordmark">Betatrace</span>
              <span className="phone-bell" />
            </div>

            <p className="chat-bubble chat-bubble--beta">
              Hi, I&apos;m Beta. Tell me what happened and I&apos;ll keep the record.
            </p>

            <motion.p className="chat-bubble chat-bubble--you" {...step(0)}>{CHECK_IN}</motion.p>

            <motion.div className="chat-bubble chat-bubble--beta" {...step(1)}>
              Saved to your timeline.
              <ul className="chat-receipt">
                {SAVED_ROWS.map((row) => (
                  <li key={row.tag} className={`chat-receipt-row chat-receipt-row--${row.tone}`}>
                    <span>{row.tag}</span>
                    <em>{row.text}</em>
                    <strong>{row.value}</strong>
                  </li>
                ))}
              </ul>
              <span className="chat-saved"><Check size={11} strokeWidth={2.6} /> Saved</span>
            </motion.div>

            {dinnerRise && (
              <motion.p className="chat-context" {...step(2)}>
                For context: {dinnerRise.title.charAt(0).toLowerCase() + dinnerRise.title.slice(1)} this week.
              </motion.p>
            )}

            <div className="chat-composer">
              <span>Tell Beta what happened</span>
              <i><ArrowUp size={13} strokeWidth={2.4} /></i>
            </div>
          </div>
          <div className="hero-phone-home" />
        </div>
      </div>
    </motion.div>
  );
}

export default function Hero({ onOpenDemo }) {
  return (
    <section className="hero" id="hero">
      <div className="hero-aurora" aria-hidden="true">
        <span className="hero-aurora-a" />
        <span className="hero-aurora-b" />
        <span className="hero-aurora-grid" />
      </div>

      <div className="container hero-inner">
        <div className="hero-copy">
          <motion.p className="text-kicker hero-kicker" variants={rise} initial="hidden" animate="show" custom={0}>
            <MessageCircle size={12} strokeWidth={1.8} />
            A check-in companion for Type 1
          </motion.p>

          <motion.h1 className="hero-title" variants={rise} initial="hidden" animate="show" custom={1}>
            Tell Beta about your day.
            <em> It keeps the record.</em>
          </motion.h1>

          <motion.p className="hero-subtitle" variants={rise} initial="hidden" animate="show" custom={2}>
            Say what you ate, took, and felt in one sentence. Betatrace files it,
            spots what repeats across the week, and gets you ready for your next appointment.
          </motion.p>

          <motion.div className="hero-actions" variants={rise} initial="hidden" animate="show" custom={3}>
            <button className="btn btn-primary btn-lg" onClick={onOpenDemo}>
              Try a check-in
              <span className="btn-orb"><ArrowRight size={15} strokeWidth={2} /></span>
            </button>
            <a className="btn btn-glass btn-lg" href="#how-it-works">
              How it works
              <span className="btn-orb"><ArrowDown size={15} strokeWidth={2} /></span>
            </a>
          </motion.div>

          <motion.ul className="hero-trust" variants={rise} initial="hidden" animate="show" custom={4}>
            <li><Lock size={12} strokeWidth={1.8} /> No account needed</li>
            <li>Demo data stays on this device</li>
            <li>Not medical advice</li>
          </motion.ul>
        </div>

        <PhonePreview />
      </div>

      <motion.div
        className="hero-scroll-hint"
        aria-hidden="true"
        initial={{ opacity: 0 }}
        animate={{ opacity: 1 }}
        transition={{ delay: 2.4, duration: 1 }}
      >
        <span />
      </motion.div>
    </section>
  );
}
