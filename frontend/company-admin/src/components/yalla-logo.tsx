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
      <svg
        viewBox="0 0 64 64"
        fill="none"
        xmlns="http://www.w3.org/2000/svg"
        className={cn(iconSizes[size], 'shrink-0 drop-shadow-[0_4px_14px_rgba(34,197,94,0.28)]')}
        aria-hidden="true"
      >
        <rect x="2" y="2" width="60" height="60" rx="16" fill="#0F5C33" />
        <rect
          x="7.5"
          y="7.5"
          width="49"
          height="49"
          rx="11.5"
          stroke="#FFFFFF"
          strokeOpacity="0.92"
          strokeWidth="2.5"
        />
        <rect
          x="21"
          y="46.5"
          width="22"
          height="10"
          stroke="#FFFFFF"
          strokeOpacity="0.92"
          strokeWidth="2.4"
        />
        <line
          x1="20.5"
          y1="19"
          x2="28"
          y2="27"
          stroke="#FFFFFF"
          strokeWidth="5.2"
          strokeLinecap="round"
        />
        <line
          x1="43.5"
          y1="19"
          x2="36"
          y2="27"
          stroke="#FFFFFF"
          strokeWidth="5.2"
          strokeLinecap="round"
        />
        <line
          x1="32"
          y1="36.5"
          x2="32"
          y2="46.5"
          stroke="#FFFFFF"
          strokeWidth="4.4"
          strokeLinecap="round"
        />
        <circle cx="32" cy="30.5" r="5.5" fill="#2EE87A" />
      </svg>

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
