import React, { useEffect, useState } from 'react';
import { Link } from 'wouter';
import { CalendarDays, Bell, Sun, Moon } from 'lucide-react';
import { Avatar, AvatarFallback, AvatarImage } from './ui/avatar';
import { Button } from './ui/button';
import { Badge } from './ui/badge';
import { NavigationBar } from './navigation-bar';
import { YallaMatchLogo } from './yalla-logo';
import { useTheme } from '@/context/theme-context';
import { useRbac } from '@/context/rbac-context';

export function AppLayout({ children }: { children: React.ReactNode }) {
  const [pendingRequestsCount, setPendingRequestsCount] = useState<number>(0);
  const { theme, toggleTheme } = useTheme();
  const { role, roleLabels } = useRbac();
  const email = localStorage.getItem('yalla-admin-email') || 'Admin';
  const avatarInitial = email.trim().charAt(0).toUpperCase() || 'A';
  const today = new Date().toLocaleDateString('en-GB', { weekday: 'long', day: 'numeric', month: 'long', year: 'numeric' });

  useEffect(() => {
    const storedCount = Number(sessionStorage.getItem('yalla-pending-refund-requests') || '0');
    setPendingRequestsCount(Number.isFinite(storedCount) ? storedCount : 0);
    const onCountChanged = (event: Event) => {
      const count = Number((event as CustomEvent<number>).detail);
      setPendingRequestsCount(Number.isFinite(count) ? count : 0);
    };
    window.addEventListener('yalla-refund-request-count', onCountChanged);
    return () => window.removeEventListener('yalla-refund-request-count', onCountChanged);
  }, []);

  return (
    <div className="liquid-dashboard-shell flex h-screen overflow-hidden bg-background">
      {/* Sleek Floating Responsive Navigation Bar (Desktop Vertical Sidebar + Mobile Bottom Dock) */}
      <NavigationBar pendingRefundsCount={pendingRequestsCount} />

      {/* Main Content Area: sticky floating topbar over scrollable surface */}
      <main className="liquid-main-surface flex-1 overflow-y-auto relative pb-[calc(6rem+env(safe-area-inset-bottom))] md:pb-8">
        {/* Subtle Pitch Blueprint Watermark (matches brand PDF) */}
        <div className="pointer-events-none fixed inset-0 md:left-60 z-0 overflow-hidden opacity-[0.045] dark:opacity-[0.055]">
          <svg
            viewBox="0 0 1000 700"
            preserveAspectRatio="xMidYMid slice"
            className="h-full w-full"
            fill="none"
            aria-hidden="true"
          >
            <line x1="500" y1="0" x2="500" y2="700" stroke="#16a34a" strokeWidth="1.5" />
            <circle cx="500" cy="350" r="115" stroke="#16a34a" strokeWidth="1.5" />
            <circle cx="500" cy="350" r="4" fill="#16a34a" />
          </svg>
        </div>

        {/* Sticky Topbar Wrapper (soft feathered desktop fade; fully transparent flush header on mobile) */}
        <div className="liquid-topbar-gutter sticky top-0 z-30 px-3 pt-1 pb-1 md:px-5 md:pt-3.5 md:pb-1.5 pointer-events-none">
          <header className="liquid-topbar pointer-events-auto rounded-[20px] flex h-14 md:h-15 items-center justify-between px-3 md:px-5">
          <div className="flex items-center gap-3">
            {/* Mobile Brand indicator */}
            <div className="flex items-center md:hidden">
              <YallaMatchLogo size="sm" wordmarkClassName="text-xs tracking-[0.06em]" />
            </div>

            <div className="hidden md:flex items-center gap-2 text-sm text-muted-foreground font-medium">
              <CalendarDays className="h-4 w-4 text-emerald-500" />
              <span>{today}</span>
            </div>
          </div>

          <div className="flex flex-1 items-center justify-end gap-2.5 md:gap-3">
            {/* Light / Dark Mode Toggle Pill */}
            <Button
              variant="outline"
              size="icon"
              onClick={toggleTheme}
              className="relative cursor-pointer h-9 w-9 rounded-full transition-all"
              title={theme === 'dark' ? 'Switch to Light Mode' : 'Switch to Dark Mode'}
              aria-label="Toggle theme"
            >
              {theme === 'dark' ? (
                <Sun className="h-4 w-4 text-amber-400" />
              ) : (
                <Moon className="h-4 w-4 text-foreground/80" />
              )}
            </Button>

            <Link href="/refunds">
              <Button
                variant="outline"
                size="icon"
                className="relative cursor-pointer h-9 w-9 rounded-full transition-all"
                aria-label="Refund notifications"
              >
                <Bell className="h-4 w-4 text-muted-foreground hover:text-foreground transition-colors" />
                {pendingRequestsCount > 0 && (
                  <span className="absolute -top-1 -right-1 flex h-4 min-w-4 px-1 items-center justify-center rounded-full bg-amber-500 text-[10px] font-bold text-black shadow-sm">
                    {pendingRequestsCount}
                  </span>
                )}
              </Button>
            </Link>

            <div className="flex items-center gap-2.5 pl-2">
              <span className="hidden sm:inline text-sm font-medium text-foreground/95">
                {email}
              </span>
              <Badge variant="success" className="hidden md:inline-flex text-[11px] px-2.5 py-0.5 rounded-full font-semibold">
                {roleLabels[role].en}
              </Badge>
              <Avatar className="h-9 w-9 ring-2 ring-emerald-500/35">
                <AvatarImage src="" />
                <AvatarFallback className="bg-emerald-700/80 text-white font-bold text-sm">
                  {avatarInitial}
                </AvatarFallback>
              </Avatar>
            </div>
          </div>
        </header>
        </div>

        {/* Page Content */}
        <div className="relative z-10 mx-auto w-full max-w-7xl px-4 py-3 md:px-5 md:py-5">
          {children}
        </div>
      </main>
    </div>
  );
}
