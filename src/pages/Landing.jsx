import { useEffect } from 'react';
import { useLocation, useNavigate } from 'react-router-dom';
import { useAuth } from '../contexts/AuthContext';
import { isNativeApp } from '../lib/native';
import { SiteFooter, SiteHeader } from '../components/site/SiteChrome';
import '../components/site/site.css';

// Real screenshots from the iPhone app (scripts/app-store-screens.sh). Dark versions swap in with the system theme.
function Phone({ name, dark, alt, className = '', eager }) {
  return (
    <figure className={`phone ${className}`}>
      <picture>
        {dark && <source srcSet={`/site/${name}-dark.webp`} media="(prefers-color-scheme: dark)" />}
        <img src={`/site/${name}.webp`} alt={alt} width="360" height="782" loading={eager ? 'eager' : 'lazy'} decoding="async" />
      </picture>
    </figure>
  );
}

// Fade sections in as they scroll into view. Content is visible without JS and with reduced motion.
function useReveal() {
  useEffect(() => {
    if (window.matchMedia('(prefers-reduced-motion: reduce)').matches || !('IntersectionObserver' in window)) return undefined;
    const els = [...document.querySelectorAll('.rv')];
    els.forEach((el) => el.classList.add('rv-wait'));
    const io = new IntersectionObserver((entries) => {
      entries.forEach((e) => {
        if (e.isIntersecting) { e.target.classList.remove('rv-wait'); io.unobserve(e.target); }
      });
    }, { rootMargin: '0px 0px -12% 0px' });
    els.forEach((el) => io.observe(el));
    return () => io.disconnect();
  }, []);
}

const FACTS = [
  ['452', 'foods with checked carb counts'],
  ['5 min', 'between Dexcom readings'],
  ['0', 'accounts, ads or trackers'],
  ['On device', 'coach, with Apple Intelligence'],
];

export default function Landing() {
  const navigate = useNavigate();
  // Deep link the auth guard bounced here; only in-app dashboard paths, never an open redirect.
  const from = useLocation().state?.from;
  const target = typeof from === 'string' && from.startsWith('/dashboard') ? from : '/dashboard';
  const { user, loading, continueAsGuest, isGuest } = useAuth();
  useReveal();

  const openApp = () => {
    if (!user) continueAsGuest();
    navigate(target);
  };

  // Signed-in accounts skip the marketing page. The Capacitor build never shows it.
  const native = isNativeApp();
  const skip = Boolean(user && !isGuest) || (native && !loading);
  useEffect(() => {
    if (!skip) return;
    if (native && !user) continueAsGuest();
    navigate(target, { replace: true });
  }, [skip, native, user, continueAsGuest, navigate, target]);

  if (skip || native) return null;

  return (
    <div className="site">
      <a href="#main" className="site-skip">Skip to content</a>
      <SiteHeader onOpenApp={openApp} />

      <main id="main">
        <section className="hero site-wrap">
          <div className="hero-copy">
            <p className="kicker">For people with Type 1 diabetes</p>
            <h1>Type 1, logged in seconds.</h1>
            <p className="lede">
              BetaTrace keeps your meals, insulin and Dexcom glucose together on your iPhone. Trace, a coach that runs on
              the phone itself, points out the patterns worth bringing to your care team.
            </p>
            <div className="hero-actions">
              <button type="button" className="site-btn site-btn-lg" onClick={openApp}>Open the web app</button>
              <a href="#get" className="site-link-arrow">Get the iPhone app</a>
            </div>
          </div>
          <div className="hero-phones" aria-hidden="false">
            <Phone name="glucose" dark alt="Glucose screen: 24-hour Dexcom chart, average 7.2 mmol/L, 89% time in range" className="phone-back" eager />
            <Phone name="home" dark alt="Home screen: 8.1 mmol/L in range and steady, 24-hour chart, Log again shortcuts, Trace's take" className="phone-front" eager />
          </div>
        </section>

        <section className="facts site-wrap" aria-label="At a glance">
          <dl>
            {FACTS.map(([value, label]) => (
              <div key={label}><dt>{label}</dt><dd>{value}</dd></div>
            ))}
          </dl>
        </section>

        <section id="logging" className="feature site-wrap rv">
          <div className="feature-copy">
            <p className="kicker">Logging</p>
            <h2>Carbs you can check, not guess.</h2>
            <p>
              Type what you ate and BetaTrace matches it to a table of 452 foods with checked carb counts. You see the
              breakdown, adjust servings by halves, and the total follows. Your usual breakfast is one tap away under
              Log again.
            </p>
            <ul className="ticks">
              <li><strong>Meal photo.</strong> Snap a plate and get an estimate you confirm before it saves.</li>
              <li><strong>Insulin.</strong> Bolus, basal or correction, with the time you actually took it.</li>
              <li><strong>Fingersticks.</strong> Meter readings sit alongside your Dexcom data.</li>
            </ul>
          </div>
          <Phone name="log-meal" alt="Log meal sheet: toast with peanut butter matched at 31 g carbs, with protein and fat breakdown" />
        </section>

        <section id="trace" className="feature feature-flip feature-band site-wrap rv">
          <div className="feature-copy">
            <p className="kicker">Trace</p>
            <h2>Ask what your week looked like.</h2>
            <p>
              Trace reads your last 14 days and answers in plain sentences: when highs cluster, which meals push you up,
              what is worth logging more. It runs on your iPhone with Apple Intelligence, so your logs never leave it.
            </p>
            <p className="note">
              Trace never suggests insulin doses or settings. Those are for your care team, and Trace helps you bring
              them the pattern. Needs an iPhone with Apple Intelligence.
            </p>
          </div>
          <Phone name="trace" alt="Trace answering 'When do I tend to go high?': around 7am on 8 days and 12pm on 7 days, with a bolus 10 minutes before lunch on 4 of those days" />
        </section>

        <section id="glucose" className="feature feature-wide site-wrap rv">
          <div className="feature-copy">
            <p className="kicker">Glucose</p>
            <h2>Every reading, in context.</h2>
            <p>
              Connect Dexcom Share and new readings arrive every five minutes. Time in range, average, GMI and
              variability sit under the chart. Each meal shows how far you rose and when you peaked, so the foods
              that spike you stand out on their own.
            </p>
            <ul className="ticks">
              <li><strong>Your range.</strong> Set your own low and high, in mmol/L or mg/dL.</li>
              <li><strong>Widgets.</strong> Your latest reading on the Home Screen and Lock Screen.</li>
            </ul>
          </div>
          <div className="pair">
            <Phone name="glucose" dark alt="Glucose screen: average 7.2 mmol/L, GMI 6.4%, time in range bar with 89% in range" />
            <Phone name="meals" dark alt="Meals list: each meal with carbs, time and its glucose rise, like +0.7 mmol/L in 2 h" />
          </div>
        </section>

        <section id="privacy" className="privacy site-wrap rv">
          <h2>Your health data stays yours.</h2>
          <div className="privacy-grid">
            <div><h3>No account</h3><p>Open the app and start logging. There is nothing to sign up for.</p></div>
            <div><h3>On your iPhone</h3><p>Logs and photos live on the phone and in your own backups. No BetaTrace server.</p></div>
            <div><h3>No tracking</h3><p>No analytics, ads or third-party SDKs. Dexcom is only contacted for your own readings.</p></div>
            <div><h3>Not medical advice</h3><p>BetaTrace helps you see patterns. Treatment decisions stay with you and your care team.</p></div>
          </div>
        </section>

        <section id="get" className="get site-wrap rv">
          <div>
            <h2>Try it today.</h2>
            <p>
              The web app has logging, Dexcom sync and charts, and runs in any browser. The iPhone app adds Trace, meal
              photos and widgets, and is in private testing now.
            </p>
          </div>
          <div className="get-actions">
            <button type="button" className="site-btn site-btn-lg" onClick={openApp}>Open the web app</button>
            <a className="site-btn site-btn-lg site-btn-quiet" href="mailto:davdancil@gmail.com?subject=BetaTrace%20iPhone%20beta">Ask to join the iPhone beta</a>
          </div>
        </section>
      </main>

      <SiteFooter />
    </div>
  );
}
