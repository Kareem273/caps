import React from 'react';
import { Link, useLocation } from 'wouter';
import { motion, useReducedMotion } from 'framer-motion';
import {
  LayoutDashboard,
  CalendarDays,
  MapPin,
  QrCode,
  Activity,
  Bell,
  Users,
  Trophy,
  LogOut,
} from 'lucide-react';
import { Button } from './ui/button';
import { YallaMatchLogo } from './yalla-logo';
import { useRbac } from '@/context/rbac-context';

export type NavItem = {
  icon: React.ComponentType<{ className?: string }>;
  label: string;
  path: string;
  badge?: number;
};

export const defaultNavItems: NavItem[] = [
  { icon: LayoutDashboard, label: 'Dashboard', path: '/' },
  { icon: CalendarDays, label: 'Reservations', path: '/reservations' },
  { icon: Trophy, label: 'Tournaments', path: '/tournaments' },
  { icon: MapPin, label: 'Courts', path: '/courts' },
  { icon: QrCode, label: 'Check-in', path: '/check-in' },
  { icon: Activity, label: 'Activity', path: '/activity' },
  { icon: Bell, label: 'Refunds', path: '/refunds' },
  { icon: Users, label: 'Staff', path: '/staff' },
];

interface NavigationBarProps {
  pendingRefundsCount?: number;
  className?: string;
}

export function NavigationBar({ pendingRefundsCount = 0, className = '' }: NavigationBarProps) {
  const [location, setLocation] = useLocation();
  const [isScrubbing, setIsScrubbing] = React.useState(false);
  const mobileDockRef = React.useRef<HTMLElement | null>(null);
  const reduceMotion = useReducedMotion();
  const { permissions, venues } = useRbac();
  const activeVenueName = venues[0]?.name || 'Yalla Match Venue';

  const items: NavItem[] = defaultNavItems
    .filter((item) => (item.path === '/staff' ? permissions.canManageStaff : true))
    .map((item) => ({
      ...item,
      badge: item.path === '/refunds' && pendingRefundsCount > 0 ? pendingRefundsCount : undefined,
    }));

  const selectByPointer = (clientX: number) => {
    const dock = mobileDockRef.current;
    if (!dock || items.length === 0) return;
    const rect = dock.getBoundingClientRect();
    const ratio = Math.min(0.999, Math.max(0, (clientX - rect.left) / Math.max(1, rect.width)));
    const idx = Math.floor(ratio * items.length);
    const target = items[idx];
    if (target && target.path !== location) {
      setLocation(target.path);
    }
  };

  return (
    <>
      {/* =========================================================================
          DESKTOP: Floating Rounded Liquid Glass Sidebar Rail
          ========================================================================= */}
      <aside
        aria-label="Desktop navigation sidebar"
        className={`hidden md:flex flex-col w-60 md:m-3.5 md:mr-0 md:h-[calc(100vh-1.75rem)] md:rounded-[22px]
          liquid-sidebar-adaptive text-sidebar-foreground
          z-30 overflow-hidden shrink-0 transition-colors duration-200 ${className}`}
      >
        {/* Brand / Logo Header */}
        <div className="flex h-16 items-center px-5 pt-2">
          <Link href="/" className="outline-none">
            <YallaMatchLogo size="md" wordmarkClassName="text-[14px] tracking-[0.07em]" />
          </Link>
        </div>

        {/* Navigation Items */}
        <div className="flex-1 overflow-y-auto py-3 px-3">
          <nav className="space-y-1.5" role="navigation">
            {items.map((item) => {
              const isActive = location === item.path;
              return (
                <Link
                  key={item.path}
                  href={item.path}
                  aria-current={isActive ? 'page' : undefined}
                  className={`group relative flex items-center gap-3 px-4 py-2.5 rounded-full transition-all duration-200 outline-none focus-visible:ring-2 focus-visible:ring-white/40 ${
                    isActive
                      ? 'nav-link-active text-foreground dark:text-white font-semibold'
                      : 'text-muted-foreground hover:text-foreground hover:bg-white/[0.06]'
                  }`}
                >
                  {/* Active Item Background Pill */}
                  {isActive && (
                    <motion.div
                      layoutId="desktop-active-pill"
                      className="absolute inset-0 rounded-full beveled-active-glass-frame overflow-hidden"
                      transition={
                        reduceMotion
                          ? { duration: 0 }
                          : {
                              layout: { type: 'spring', stiffness: 250, damping: 20, mass: 0.9 },
                              scale: { type: 'spring', stiffness: 320, damping: 22 },
                            }
                      }
                      whileHover={reduceMotion ? undefined : { scale: 1.015 }}
                      whileTap={reduceMotion ? undefined : { scale: 0.96 }}
                    />
                  )}

                  <item.icon
                    className={`relative z-10 w-[18px] h-[18px] transition-transform duration-200 group-hover:scale-105 ${
                      isActive ? 'text-foreground dark:text-white' : 'text-muted-foreground group-hover:text-foreground'
                    }`}
                  />
                  <span className="relative z-10 text-sm tracking-tight flex-1">
                    {item.label}
                  </span>

                  {item.badge !== undefined && (
                    <span className="relative z-10 text-[11px] font-bold bg-amber-500/20 text-amber-600 dark:text-amber-300 border border-amber-500/40 rounded-full px-2 py-0.5 leading-none">
                      {item.badge}
                    </span>
                  )}
                </Link>
              );
            })}
          </nav>
        </div>

        {/* Footer: Active Venue Box & Sign Out */}
        <div className="p-3.5 pt-2 space-y-2.5">
          <div className="rounded-2xl border border-emerald-900/10 dark:border-white/10 bg-white/45 dark:bg-white/[0.03] px-3.5 py-2.5 backdrop-blur-md">
            <p className="text-[11px] font-medium text-muted-foreground leading-tight">
              Venue
            </p>
            <p
              className="mt-0.5 text-sm font-semibold text-foreground truncate"
              dir="auto"
              title={activeVenueName}
            >
              {activeVenueName}
            </p>
          </div>

          <Button
            variant="outline"
            className="w-full justify-center rounded-full h-10 text-sm font-medium border-border/60 dark:border-white/12 bg-white/50 dark:bg-white/[0.04] hover:bg-rose-500/10 hover:text-rose-600 dark:hover:text-rose-300 hover:border-rose-500/30 transition-all duration-200"
            onClick={() => {
              localStorage.removeItem('yalla-admin-token');
              localStorage.removeItem('yalla-admin-email');
              localStorage.removeItem('yalla-admin-role');
              localStorage.removeItem('yalla-admin-venues');
              localStorage.removeItem('yalla-admin-permissions');
              window.location.assign('/');
            }}
          >
            <LogOut className="mr-2 h-4 w-4" />
            <span>Sign Out</span>
          </Button>
        </div>
      </aside>

      {/* =========================================================================
          MOBILE: Adaptive Floating Bottom Navigation Bar
          ========================================================================= */}
      <nav
        ref={mobileDockRef}
        aria-label="Mobile floating navigation bar"
        onPointerDown={(e) => {
          setIsScrubbing(true);
          e.currentTarget.setPointerCapture?.(e.pointerId);
          selectByPointer(e.clientX);
        }}
        onPointerMove={(e) => {
          if (isScrubbing) selectByPointer(e.clientX);
        }}
        onPointerUp={() => setIsScrubbing(false)}
        onPointerCancel={() => setIsScrubbing(false)}
        className={`md:hidden fixed bottom-[max(1rem,env(safe-area-inset-bottom))] inset-x-0 mx-auto z-50
          w-[calc(100%-2rem)] max-w-sm rounded-full p-1.5
          liquid-mobile-dock touch-none select-none
          flex items-center justify-between transition-all duration-200 ${
            isScrubbing ? 'scale-[1.022]' : 'scale-100'
          }`}
        style={{
          left: 0,
          right: 0,
          marginLeft: 'auto',
          marginRight: 'auto',
          width: 'calc(100% - 2rem)',
          maxWidth: '24rem',
        }}
      >
        {items.map((item) => {
          const isActive = location === item.path;
          return (
            <Link
              key={item.path}
              href={item.path}
              aria-label={item.label}
              aria-current={isActive ? 'page' : undefined}
              className={`relative flex items-center justify-center w-11 h-11 rounded-full transition-all duration-200 outline-none ${
                isActive
                  ? 'nav-link-active text-foreground dark:text-white'
                  : 'text-foreground/65 dark:text-white/65 hover:text-foreground'
              }`}
            >
              {/* Active Indicator Pill */}
              {isActive && (
                <motion.div
                  layoutId="mobile-active-pill"
                  animate={
                    reduceMotion
                      ? undefined
                      : { scale: isScrubbing ? [1.08, 1.06] : 1 }
                  }
                  className="absolute inset-0 rounded-full beveled-active-glass-frame overflow-hidden"
                  transition={
                    reduceMotion
                      ? { duration: 0 }
                      : {
                          layout: { type: 'spring', stiffness: 250, damping: 19, mass: 0.95 },
                          scale: { type: 'spring', stiffness: 300, damping: 20 },
                        }
                  }
                />
              )}

              <motion.div
                className="relative z-10 flex flex-col items-center justify-center"
                animate={reduceMotion ? undefined : { scale: isActive ? 1.14 : 1 }}
                transition={
                  reduceMotion
                    ? { duration: 0 }
                    : { type: 'spring', stiffness: 320, damping: 22 }
                }
              >
                <div className="relative">
                  <item.icon className={`w-5 h-5 transition-colors duration-200 ${isActive ? 'text-foreground dark:text-white' : 'text-muted-foreground'}`} />
                  {item.badge !== undefined && (
                    <span className="absolute -top-1 -right-1 w-2 h-2 bg-amber-500 rounded-full ring-2 ring-background animate-pulse" />
                  )}
                </div>
              </motion.div>
            </Link>
          );
        })}
      </nav>
    </>
  );
}
