import { useState, type FormEvent } from 'react';
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { Moon, Sun } from 'lucide-react';
import { Toaster } from '@/components/ui/toaster';
import { TooltipProvider } from '@/components/ui/tooltip';
import NotFound from '@/pages/not-found';
import { Route, Switch, Router as WouterRouter } from 'wouter';

import Dashboard from '@/pages/dashboard';
import Reservations from '@/pages/reservations';
import Courts from '@/pages/courts';
import CheckIn from '@/pages/check-in';
import Refunds from '@/pages/refunds';
import Activity from '@/pages/activity';
import StaffManagement from '@/pages/staff';
import Tournaments from '@/pages/tournaments';
import { BlockedSlotsProvider } from '@/context/blocked-slots-context';
import { ThemeProvider, useTheme } from '@/context/theme-context';
import { RbacProvider } from '@/context/rbac-context';
import { YallaMatchLogo } from '@/components/yalla-logo';
import { login } from '@/lib/yalla-api';

const queryClient = new QueryClient();

type RouterProps = { authenticated: boolean };
function Router({ authenticated }: RouterProps) {
  return (
    <Switch>
      <Route path="/" component={Dashboard} />
      <Route path="/reservations" component={Reservations} />
      <Route path="/tournaments" component={Tournaments} />
      <Route path="/courts" component={Courts} />
      <Route path="/time-slots" component={Reservations} />
      <Route path="/check-in" component={CheckIn} />
      <Route path="/refunds" component={Refunds} />
      <Route path="/activity" component={Activity} />
      <Route path="/staff" component={StaffManagement} />
      <Route component={NotFound} />
    </Switch>
  );
}

function LoginPage({ onLogin }: { onLogin: (token: string, email: string) => void }) {
  const [email, setEmail] = useState('admin@yallamatch.local');
  const [password, setPassword] = useState('Admin@12345');
  const [error, setError] = useState('');
  const [loading, setLoading] = useState(false);
  const { theme, toggleTheme } = useTheme();

  const submit = async (event: FormEvent) => {
    event.preventDefault();
    setLoading(true);
    setError('');
    try {
      const session = await login(email, password);
      onLogin(session.token, session.email);
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Invalid email or password. Please try again.');
    } finally {
      setLoading(false);
    }
  };

  return (
    <main className="login-shell relative">
      <button
        type="button"
        onClick={toggleTheme}
        aria-label="Toggle theme"
        className="fixed top-5 right-5 z-20 flex h-9 w-9 items-center justify-center rounded-full border border-border/60 dark:border-white/10 bg-card/70 dark:bg-white/[0.06] backdrop-blur-md text-foreground hover:bg-accent/50 transition-colors cursor-pointer"
      >
        {theme === 'dark' ? <Sun className="h-4 w-4 text-amber-400" /> : <Moon className="h-4 w-4" />}
      </button>

      <section className="login-hero-frame">
        {/* Subtle Football Pitch Architectural Wireframe Overlay */}
        <svg
          className="pointer-events-none absolute inset-0 h-full w-full opacity-20 dark:opacity-15"
          viewBox="0 0 600 720"
          preserveAspectRatio="none"
          aria-hidden="true"
        >
          <rect x="2" y="2" width="596" height="716" rx="22" fill="none" stroke="currentColor" strokeWidth="1.5" />
          <line x1="2" y1="360" x2="598" y2="360" stroke="currentColor" strokeWidth="1.5" />
          <circle cx="300" cy="360" r="68" fill="none" stroke="currentColor" strokeWidth="1.5" />
          <rect x="170" y="2" width="260" height="105" fill="none" stroke="currentColor" strokeWidth="1.5" />
          <rect x="170" y="613" width="260" height="105" fill="none" stroke="currentColor" strokeWidth="1.5" />
        </svg>

        <div className="relative z-10">
          <YallaMatchLogo size="md" wordmarkClassName="text-base tracking-[0.07em]" />
        </div>

        <div className="login-copy">
          <h1>
            Run your venue.
            <br />
            Own the game.
          </h1>
          <p className="mt-3 text-sm font-medium text-muted-foreground">Yalla Match by zspark</p>
          <div className="login-points text-foreground/90">
            <span>
              <i className="h-2 w-2 rounded-full bg-emerald-400 shadow-[0_0_8px_#4ade80]" />
              Live court schedule with instant booking updates
            </span>
            <span>
              <i className="h-2 w-2 rounded-full bg-emerald-400 shadow-[0_0_8px_#4ade80]" />
              Payment review, refunds and QR check-in
            </span>
            <span>
              <i className="h-2 w-2 rounded-full bg-emerald-400 shadow-[0_0_8px_#4ade80]" />
              Role-based access for every venue team
            </span>
          </div>
        </div>

        <div className="relative z-10 text-xs text-muted-foreground/70">
          SQL Server · Real-time SignalR · Multi-venue RBAC
        </div>
      </section>

      <section className="login-panel">
        <form onSubmit={submit} className="login-card">
          <div className="mobile-brand">
            <YallaMatchLogo size="md" />
          </div>
          <h2>Welcome back</h2>
          <p className="login-subtitle">Sign in to the admin dashboard</p>
          {error && <p className="login-error">{error}</p>}
          <label>
            Email
            <input
              value={email}
              onChange={(e) => setEmail(e.target.value)}
              type="email"
              placeholder="admin@yallamatch.local"
              required
            />
          </label>
          <label>
            Password
            <input
              value={password}
              onChange={(e) => setPassword(e.target.value)}
              type="password"
              placeholder="Enter your password"
              required
            />
          </label>
          <button className="login-submit" disabled={loading}>
            {loading ? 'Signing in…' : 'Sign In'}
          </button>
        </form>
      </section>
    </main>
  );
}

function App() {
  const [authenticated, setAuthenticated] = useState<boolean>(() => {
    return Boolean(localStorage.getItem('yalla-admin-token'));
  });

  const handleLogin = (token: string, email: string) => {
    localStorage.setItem('yalla-admin-token', token);
    localStorage.setItem('yalla-admin-email', email);
    setAuthenticated(true);
  };

  if (!authenticated) {
    return (
      <ThemeProvider>
        <LoginPage onLogin={handleLogin} />
      </ThemeProvider>
    );
  }

  return (
    <ThemeProvider>
      <QueryClientProvider client={queryClient}>
        <TooltipProvider>
          <RbacProvider>
            <BlockedSlotsProvider>
              <WouterRouter base={import.meta.env.BASE_URL.replace(/\/$/, '')}>
                <Router authenticated={authenticated} />
              </WouterRouter>
            </BlockedSlotsProvider>
          </RbacProvider>
          <Toaster />
        </TooltipProvider>
      </QueryClientProvider>
    </ThemeProvider>
  );
}

export default App;
