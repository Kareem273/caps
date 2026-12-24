import React from 'react';
import { motion, useReducedMotion } from 'framer-motion';
import { LogOut, ShieldCheck } from 'lucide-react';
import { YallaMatchLogo } from './yalla-logo';

export type CompanyTab =
  | 'analytics'
  | 'courts'
  | 'videos'
  | 'tournaments'
  | 'notifications'
  | 'templates'
  | 'referees'
  | 'staff';

export interface NavItem {
  id: CompanyTab;
  label: string;
  icon: React.ComponentType<{ className?: string }>;
}

interface CompanyNavigationProps {
  navItems: NavItem[];
  activeTab: CompanyTab;
  role: string;
  onSelectTab: (tab: CompanyTab) => void;
  onLogout: () => void;
}

export const CompanyNavigation = React.memo(function CompanyNavigation({
  navItems,
  activeTab,
  role,
  onSelectTab,
  onLogout,
}: CompanyNavigationProps) {
  const reduceMotion = useReducedMotion();
  const dockRef = React.useRef<HTMLElement | null>(null);

  const selectByPointer = (clientX: number) => {
    const dock = dockRef.current;
    if (!dock || navItems.length === 0) return;
    const rect = dock.getBoundingClientRect();
    const ratio = Math.min(0.999, Math.max(0, (clientX - rect.left) / Math.max(1, rect.width)));
    const idx = Math.floor(ratio * navItems.length);
    const target = navItems[idx];
    if (target && target.id !== activeTab) onSelectTab(target.id);
  };

  return (
    <>
      <aside
        aria-label="Company desktop navigation sidebar"
        className="hidden md:flex flex-col w-60 md:m-3.5 md:mr-0 md:h-[calc(100vh-1.75rem)] md:rounded-[22px] liquid-sidebar-adaptive text-sidebar-foreground z-30 overflow-hidden shrink-0"
      >
        <div className="flex h-16 items-center px-5 pt-2">
          <YallaMatchLogo size="md" wordmarkClassName="text-base tracking-[0.07em]" />
        </div>

        <nav className="flex-1 px-3 py-4 space-y-1.5 overflow-y-auto">
          {navItems.map((item) => {
            const Icon = item.icon;
            const active = activeTab === item.id;
            return (
              <button
                key={item.id}
                type="button"
                onClick={() => onSelectTab(item.id)}
                className={`relative w-full flex items-center gap-3 px-3.5 py-2.5 rounded-full text-[13.5px] font-medium transition-colors duration-200 cursor-pointer ${
                  active
                    ? 'nav-link-active text-foreground dark:text-white font-semibold'
                    : 'text-muted-foreground hover:text-foreground hover:bg-black/[0.04] dark:hover:bg-white/[0.06]'
                }`}
              >
                {active && (
                  <motion.div
                    layoutId="company-nav-pill"
                    className="beveled-active-glass-frame"
                    transition={
                      reduceMotion
                        ? { duration: 0 }
                        : { type: 'spring', stiffness: 420, damping: 32, mass: 0.7 }
                    }
                  />
                )}
                <Icon className="relative z-10 h-[18px] w-[18px] shrink-0" />
                <span className="relative z-10">{item.label}</span>
              </button>
            );
          })}
        </nav>

        <div className="p-3.5 border-t border-border/60 dark:border-white/[0.08] space-y-2.5">
          <div className="flex items-center gap-2 rounded-full bg-emerald-500/10 border border-emerald-500/20 px-3 py-1.5 text-[11.5px] font-semibold text-emerald-600 dark:text-emerald-400">
            <ShieldCheck className="h-3.5 w-3.5 shrink-0" />
            <span className="truncate">{role}</span>
          </div>
          <button
            type="button"
            onClick={onLogout}
            className="w-full flex items-center justify-center gap-2 rounded-full border border-border/60 dark:border-white/10 bg-card/40 px-3 py-2 text-xs font-medium text-muted-foreground hover:text-foreground transition-colors cursor-pointer"
          >
            <LogOut className="h-3.5 w-3.5" /> Sign Out
          </button>
        </div>
      </aside>

      <nav
        ref={dockRef}
        aria-label="Mobile floating navigation"
        onPointerMove={(e) => {
          if (e.buttons === 1) selectByPointer(e.clientX);
        }}
        className="md:hidden fixed bottom-[max(0.75rem,env(safe-area-inset-bottom))] left-3 right-3 z-40 rounded-full liquid-mobile-dock p-1.5 flex items-center justify-around gap-0.5 select-none touch-none"
      >
        {navItems.map((item) => {
          const Icon = item.icon;
          const active = activeTab === item.id;
          return (
            <button
              key={item.id}
              type="button"
              onClick={() => onSelectTab(item.id)}
              className={`relative flex-1 min-w-0 flex flex-col items-center justify-center gap-0.5 py-2 px-1 rounded-full text-[10px] font-medium transition-colors cursor-pointer ${
                active
                  ? 'nav-link-active text-foreground dark:text-white'
                  : 'text-foreground/65 dark:text-white/65 hover:text-foreground'
              }`}
            >
              {active && (
                <motion.div
                  layoutId="company-mobile-pill"
                  className="beveled-active-glass-frame"
                  transition={
                    reduceMotion
                      ? { duration: 0 }
                      : { type: 'spring', stiffness: 440, damping: 30, mass: 0.7 }
                  }
                />
              )}
              <Icon className="relative z-10 h-4 w-4 shrink-0" />
              <span className="relative z-10 truncate max-w-full leading-tight">
                {item.label.split(' ')[0]}
              </span>
            </button>
          );
        })}
      </nav>
    </>
  );
});
