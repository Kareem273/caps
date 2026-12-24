import React from 'react';
import { motion, useReducedMotion } from 'framer-motion';
import { LogOut } from 'lucide-react';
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
  const [isScrubbing, setIsScrubbing] = React.useState(false);
  const mobileDockRef = React.useRef<HTMLElement | null>(null);

  const selectByPointer = (clientX: number) => {
    const dock = mobileDockRef.current;
    if (!dock || navItems.length === 0) return;
    const rect = dock.getBoundingClientRect();
    const ratio = Math.min(0.999, Math.max(0, (clientX - rect.left) / Math.max(1, rect.width)));
    const idx = Math.floor(ratio * navItems.length);
    const target = navItems[idx];
    if (target && target.id !== activeTab) {
      onSelectTab(target.id);
    }
  };

  return (
    <>
      {/* =========================================================================
          DESKTOP: Floating Rounded Liquid Glass Sidebar Rail
          ========================================================================= */}
      <aside
        aria-label="Company desktop navigation sidebar"
        className="hidden md:flex flex-col w-60 md:m-3.5 md:mr-0 md:h-[calc(100vh-1.75rem)] md:rounded-[22px] liquid-sidebar-adaptive text-sidebar-foreground z-30 overflow-hidden shrink-0 transition-colors duration-200"
      >
        <div className="flex h-16 items-center px-5 pt-2">
          <YallaMatchLogo size="md" wordmarkClassName="text-[14px] tracking-[0.07em]" />
        </div>

        <div className="flex-1 overflow-y-auto py-3 px-3">
          <nav className="space-y-1.5" role="navigation">
            {navItems.map((item) => {
              const Icon = item.icon;
              const isActive = activeTab === item.id;
              return (
                <button
                  key={item.id}
                  type="button"
                  onClick={() => onSelectTab(item.id)}
                  aria-current={isActive ? 'page' : undefined}
                  className={`group relative w-full flex items-center gap-3 px-4 py-2.5 rounded-full transition-all duration-200 outline-none focus-visible:ring-2 focus-visible:ring-white/40 cursor-pointer ${
                    isActive
                      ? 'nav-link-active text-foreground dark:text-white font-semibold'
                      : 'text-muted-foreground hover:text-foreground hover:bg-black/[0.04] dark:hover:bg-white/[0.06]'
                  }`}
                >
                  {isActive && (
                    <motion.div
                      layoutId="company-desktop-active-pill"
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

                  <Icon
                    className={`relative z-10 w-[18px] h-[18px] transition-transform duration-200 group-hover:scale-105 ${
                      isActive ? 'text-foreground dark:text-white' : 'text-muted-foreground group-hover:text-foreground'
                    }`}
                  />
                  <span className="relative z-10 text-sm tracking-tight flex-1 text-left">
                    {item.label}
                  </span>
                </button>
              );
            })}
          </nav>
        </div>

        <div className="p-3.5 pt-2 space-y-2.5">
          <div className="rounded-2xl border border-emerald-900/10 dark:border-white/10 bg-white/45 dark:bg-white/[0.03] px-3.5 py-2.5">
            <p className="text-[11px] font-medium text-muted-foreground leading-tight">
              Portal
            </p>
            <p className="mt-0.5 text-sm font-semibold text-foreground truncate" title={role}>
              Yalla Match HQ ({role})
            </p>
          </div>

          <button
            type="button"
            onClick={onLogout}
            className="w-full flex items-center justify-center rounded-full h-10 text-sm font-medium border border-border/60 dark:border-white/12 bg-white/50 dark:bg-white/[0.04] hover:bg-rose-500/10 hover:text-rose-600 dark:hover:text-rose-300 hover:border-rose-500/30 transition-all duration-200 cursor-pointer"
          >
            <LogOut className="mr-2 h-4 w-4" />
            <span>Sign Out</span>
          </button>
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
        {navItems.map((item) => {
          const Icon = item.icon;
          const isActive = activeTab === item.id;
          return (
            <button
              key={item.id}
              type="button"
              onClick={() => onSelectTab(item.id)}
              aria-label={item.label}
              aria-current={isActive ? 'page' : undefined}
              className={`relative flex items-center justify-center w-11 h-11 rounded-full transition-all duration-200 outline-none cursor-pointer ${
                isActive
                  ? 'nav-link-active text-foreground dark:text-white'
                  : 'text-foreground/65 dark:text-white/65 hover:text-foreground'
              }`}
            >
              {isActive && (
                <motion.div
                  layoutId="company-mobile-active-pill"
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
                <Icon
                  className={`w-5 h-5 transition-colors duration-200 ${
                    isActive ? 'text-foreground dark:text-white' : 'text-muted-foreground'
                  }`}
                />
              </motion.div>
            </button>
          );
        })}
      </nav>
    </>
  );
});
