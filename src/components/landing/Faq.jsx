import { motion } from 'framer-motion';

const ease = [0.23, 1, 0.32, 1];

const QA = [
  {
    q: 'Is this a real product?',
    a: 'Betatrace is a working preview. Check-ins, the timeline, patterns, and the visit summary all function, but it is not a released medical product.',
  },
  {
    q: 'Is Beta an AI model?',
    a: 'Not in this preview. Beta reads your sentence with a fixed set of rules that run in your browser, so nothing you type is sent anywhere. It always shows you what it understood before saving.',
  },
  {
    q: 'Can it tell me how much insulin to take?',
    a: 'No, deliberately. It records what you tell it and describes what repeats. Dosing decisions belong with you and your clinician.',
  },
  {
    q: 'Do I need an account?',
    a: 'No. The demo runs in guest mode on sample data. Entries you add are stored in your browser and never leave your device.',
  },
  {
    q: 'Why “Betatrace”?',
    a: 'It is named after pancreatic beta cells, which normally produce insulin.',
  },
];

export default function Faq() {
  return (
    <section className="faq" id="faq">
      <div className="container faq-inner">
        <div className="faq-head">
          <motion.p
            className="text-kicker"
            initial={{ opacity: 0, y: 16 }}
            whileInView={{ opacity: 1, y: 0 }}
            viewport={{ once: true, margin: '-80px' }}
            transition={{ duration: 0.55, ease }}
          >
            Questions
          </motion.p>
          <motion.h2
            initial={{ opacity: 0, y: 22 }}
            whileInView={{ opacity: 1, y: 0 }}
            viewport={{ once: true, margin: '-80px' }}
            transition={{ delay: 0.08, duration: 0.65, ease }}
          >
            Common questions.
            <em> Straight answers.</em>
          </motion.h2>
        </div>

        <dl className="faq-list">
          {QA.map((item, i) => (
            <motion.div
              key={item.q}
              className="faq-item"
              initial={{ opacity: 0, y: 24 }}
              whileInView={{ opacity: 1, y: 0 }}
              viewport={{ once: true, margin: '-60px' }}
              transition={{ delay: i * 0.05, duration: 0.6, ease }}
            >
              <dt>{item.q}</dt>
              <dd>{item.a}</dd>
            </motion.div>
          ))}
        </dl>
      </div>
    </section>
  );
}
