import { Card, CardContent } from './ui/card';
import { Dialog, DialogContent, DialogTrigger } from './ui/dialog';
import { Tooltip, TooltipTrigger, TooltipContent } from './ui/tooltip';
import { Badge } from './ui/badge';
import { DetailsModalBody, type ModalCourtRow, type ModalReservationRow } from './details-modal-body';
import { motion } from 'framer-motion';

export type CourtItem = ModalCourtRow;

interface StatCardProps {
  title: string;
  value: string | number;
  icon: React.ReactNode;
  trend?: string;
  trendUp?: boolean;
  pillText?: string;
  pillTone?: 'success' | 'warning' | 'secondary';
  delay?: number;
  reservations?: ModalReservationRow[];
  courts?: CourtItem[];
  formula?: string;
}

const SPARKLINE_PATHS = [
  'M2 18 C 12 18, 16 10, 26 12 C 35 14, 41 6, 51 8 C 56 9, 60 5, 62 3',
  'M2 16 C 10 11, 18 17, 28 13 C 38 9, 44 13, 52 7 C 57 4, 60 6, 62 3',
  'M2 19 C 11 19, 19 14, 27 16 C 36 18, 43 9, 53 10 C 58 10, 60 6, 62 4',
  'M2 15 C 12 17, 19 8, 29 11 C 39 14, 46 6, 54 8 C 58 9, 60 5, 62 3',
];

function KpiSparkline({ seed }: { seed: string }) {
  const idx = Array.from(seed).reduce((acc, ch) => acc + ch.charCodeAt(0), 0) % SPARKLINE_PATHS.length;
  return (
    <svg
      width="58"
      height="22"
      viewBox="0 0 64 22"
      fill="none"
      className="shrink-0 opacity-90 drop-shadow-[0_0_6px_rgba(34,197,94,0.35)]"
      aria-hidden="true"
    >
      <path
        d={SPARKLINE_PATHS[idx]}
        stroke="#22c55e"
        strokeWidth="2.1"
        strokeLinecap="round"
        strokeLinejoin="round"
      />
    </svg>
  );
}

export function StatCard({ title, value, icon, trend, trendUp, pillText, pillTone = 'success', delay = 0, reservations = [], courts, formula }: StatCardProps) {
  return (
    <Dialog>
      <DialogTrigger asChild>
        <motion.div
          initial={{ opacity: 0, y: 14 }}
          animate={{ opacity: 1, y: 0 }}
          transition={{ duration: 0.32, delay }}
        >
          <Card className="cursor-pointer card-hover-glow transition-all duration-150 group">
            <CardContent className="p-5">
              <div className="flex items-center justify-between gap-2 pb-1.5">
                <div className="flex items-center gap-1.5">
                  <p className="text-xs font-medium text-muted-foreground group-hover:text-emerald-600 dark:group-hover:text-emerald-400 transition-colors">
                    {title}
                  </p>
                  {typeof formula === 'string' && formula.length > 0 && (
                    <Tooltip>
                      <TooltipTrigger asChild>
                        <span className="text-[11px] text-muted-foreground/70">i</span>
                      </TooltipTrigger>
                      <TooltipContent>{formula}</TooltipContent>
                    </Tooltip>
                  )}
                </div>
                <div className="p-1.5 bg-emerald-500/12 rounded-lg text-emerald-600 dark:text-emerald-400">
                  {icon}
                </div>
              </div>
              <h2 className="text-2xl sm:text-[26px] font-bold tracking-tight tabular-nums text-foreground">
                {value}
              </h2>
              <div className="mt-2.5 flex items-center justify-between gap-2 min-h-[24px]">
                <div className="flex items-center gap-2 min-w-0">
                  {pillText && (
                    <Badge variant={pillTone} className="text-[11px] font-semibold px-2.5 py-0.5 truncate">
                      {pillText}
                    </Badge>
                  )}
                  {trend && (
                    <span className={`text-xs font-medium whitespace-nowrap ${trendUp ? 'text-emerald-600 dark:text-emerald-400' : 'text-rose-600 dark:text-rose-400'}`}>
                      {trendUp ? '↑' : '↓'} {trend}
                    </span>
                  )}
                </div>
                <KpiSparkline seed={title} />
              </div>
            </CardContent>
          </Card>
        </motion.div>
      </DialogTrigger>
      <DialogContent className="max-w-4xl max-h-[84vh] overflow-hidden flex flex-col">
        <DetailsModalBody
          title={title}
          icon={icon}
          reservations={reservations}
          courts={courts}
        />
      </DialogContent>
    </Dialog>
  );
}
