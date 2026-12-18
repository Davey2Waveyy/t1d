import { BrowserRouter, Routes, Route, Navigate, useLocation, useNavigate } from 'react-router-dom';
import { useEffect } from 'react';
import { App as CapacitorApp } from '@capacitor/app';
import { isNativeApp, routeFromDeepLink, setWidgetConfig } from './lib/native';
import { getDexcomConnection } from './lib/dexcomShare';
import { AuthProvider, useAuth } from './contexts/AuthContext';
import Landing from './pages/Landing';
import Dashboard from './pages/Dashboard';
import PublicPage from './pages/PublicPage';
import { SettingsProvider } from './contexts/SettingsContext';

function ProtectedRoute({ children }) {
  const { user, loading, isGuest } = useAuth();
  const location = useLocation();

  if (loading) {
    return (
      <div className="loading-screen">
        <div className="loading-spinner" />
        <p>Loading...</p>
      </div>
    );
  }

  if (!user && !isGuest) {
    return <Navigate to="/" replace state={{ from: location.pathname + location.search }} />;
  }

  return children;
}

function ScrollManager() {
  const location = useLocation();

  useEffect(() => {
    if (location.hash) {
      const element = document.getElementById(location.hash.slice(1));

      if (element) {
        element.scrollIntoView({ behavior: 'smooth', block: 'start' });
        return;
      }
    }

    window.scrollTo({ top: 0, left: 0, behavior: 'auto' });
  }, [location.pathname, location.hash]);

  return null;
}

// Widget taps and Home Screen quick actions (betatrace://dashboard/...) open the route as if fresh:
// no router state, so sheets sit over Home and ProtectedRoute keeps the link through sign-in.
function NativeLinks() {
  const navigate = useNavigate();

  useEffect(() => {
    if (!isNativeApp()) return undefined;
    const open = (url) => {
      const route = routeFromDeepLink(url);
      if (route) navigate(route);
    };
    // appUrlOpen alone covers cold starts too (Capacitor retains the event until this listener attaches);
    // getLaunchUrl() would double-navigate and replay a stale link after a web view reload.
    const handle = CapacitorApp.addListener('appUrlOpen', ({ url }) => open(url));
    return () => { handle.then((h) => h.remove()); };
  }, [navigate]);

  // Keychain items outlive an app reinstall; localStorage doesn't. Widgets only keep a login the app still remembers.
  useEffect(() => {
    if (isNativeApp() && !getDexcomConnection()?.hasPassword) setWidgetConfig({ dexcom: null });
  }, []);

  return null;
}

function AppRoutes() {
  return (
    <>
      <ScrollManager />
      <NativeLinks />
      <Routes>
        <Route path="/" element={<Landing />} />
        <Route path="/documentation" element={<PublicPage pageKey="documentation" />} />
        <Route path="/api-reference" element={<PublicPage pageKey="apiReference" />} />
        <Route path="/changelog" element={<PublicPage pageKey="changelog" />} />
        <Route path="/privacy-policy" element={<PublicPage pageKey="privacyPolicy" />} />
        <Route path="/terms-of-service" element={<PublicPage pageKey="termsOfService" />} />
        <Route path="/contact" element={<PublicPage pageKey="contact" />} />
        <Route
          path="/dashboard/*"
          element={
            <ProtectedRoute>
              <Dashboard />
            </ProtectedRoute>
          }
        />
      </Routes>
    </>
  );
}

export default function App() {
  return (
    <BrowserRouter>
      <AuthProvider>
        <SettingsProvider>
          <AppRoutes />
        </SettingsProvider>
      </AuthProvider>
    </BrowserRouter>
  );
}
