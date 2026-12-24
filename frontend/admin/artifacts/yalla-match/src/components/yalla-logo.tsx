import React from 'react';
import { cn } from '@/lib/utils';

interface YallaMatchLogoProps {
  size?: 'sm' | 'md' | 'lg';
  showWordmark?: boolean;
  stacked?: boolean;
  className?: string;
  wordmarkClassName?: string;
}

const iconSizes = {
  sm: 'w-8 h-8',
  md: 'w-9 h-9',
  lg: 'w-12 h-12',
};

/**
 * Official Yalla Match pitch-mark brand emblem and geometric uppercase wordmark.
 */
export function YallaMatchLogo({
  size = 'md',
  showWordmark = true,
  stacked = false,
  className,
  wordmarkClassName,
}: YallaMatchLogoProps) {
  return (
    <div className={cn('inline-flex items-center gap-2.5 select-none', className)}>
      <img
        src="/logo.png?v=4"
        alt="Yalla Match"
        className={cn(iconSizes[size], 'shrink-0 rounded-xl object-contain drop-shadow-[0_4px_14px_rgba(34,197,94,0.28)]')}
      />

      {showWordmark && (
        stacked ? (
          <div className={cn('flex flex-col leading-[0.95] font-black tracking-[0.06em] uppercase', wordmarkClassName)}>
            <span className="text-foreground">YALLA</span>
            <span className="text-emerald-600 dark:text-emerald-400">MATCH</span>
          </div>
        ) : (
          <span
            className={cn(
              'font-extrabold tracking-[0.08em] uppercase text-sm md:text-[15px] text-foreground whitespace-nowrap',
              wordmarkClassName
            )}
          >
            YALLA MATCH
          </span>
        )
      )}
    </div>
  );
}
