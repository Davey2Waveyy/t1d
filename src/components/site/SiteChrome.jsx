import { Link, useNavigate } from 'react-router-dom';
import { useAuth } from '../../contexts/AuthContext';

// Header and footer shared by the home page and the public pages (privacy, terms, docs).
// onOpenApp: the home page passes its own (it keeps a deep link the auth guard bounced); elsewhere open as guest.
export function SiteHeader({ onOpenApp, links = true }) {
  const navigate = useNavigate();
  const { user, continueAsGuest } = useAuth();
  const openApp = onOpenApp ?? (() => { if (!user) continueAsGuest(); navigate('/dashboard'); });
  return (
    <header className="site-header">
      <div className="site-wrap site-header-row">
        <Link to="/" className="site-brand" aria-label="BetaTrace home">
          <img src="/site/icon.png" alt="" width="28" height="28" />
          <span>BetaTrace</span>
        </Link>
        {links && (
          <nav className="site-nav" aria-label="Primary">
            <a href="/#logging">Logging</a>
            <a href="/#trace">Trace</a>
            <a href="/#glucose">Glucose</a>
            <a href="/#privacy">Privacy</a>
          </nav>
        )}
        <div className="site-header-actions">
          <button type="button" className="site-btn" onClick={openApp}>Open web app</button>
        </div>
      </div>
    </header>
  );
}

export function SiteFooter() {
  return (
    <footer className="site-footer">
      <div className="site-wrap site-footer-row">
        <div className="site-footer-brand">
          <Link to="/" className="site-brand" aria-label="BetaTrace home">
            <img src="/site/icon.png" alt="" width="24" height="24" />
            <span>BetaTrace</span>
          </Link>
          <p>Named after the beta cells that make insulin. Not medical advice and not a medical device.</p>
        </div>
        <nav className="site-footer-links" aria-label="Footer">
          <Link to="/privacy-policy">Privacy</Link>
          <Link to="/terms-of-service">Terms</Link>
          <Link to="/documentation">Docs</Link>
          <Link to="/contact">Contact</Link>
          <a href="https://github.com/Davey2Waveyy/t1d" target="_blank" rel="noopener noreferrer">GitHub</a>
        </nav>
      </div>
      <div className="site-wrap site-footer-legal">© {new Date().getFullYear()} BetaTrace</div>
    </footer>
  );
}
