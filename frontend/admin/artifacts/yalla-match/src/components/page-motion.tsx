import { motion } from "framer-motion";
import { Skeleton } from "@/components/ui/skeleton";

interface PageMotionProps {
  loading?: boolean;
  children: React.ReactNode;
}

/**
 * Wraps page content with a subtle entrance motion and renders semantic dark/light
 * skeletons while initial page data is loading instead of a jarring full-screen spinner.
 */
export function PageMotion({ loading = false, children }: PageMotionProps) {
  if (loading) {
    return (
      <div className="space-y-6" aria-busy="true" aria-label="Loading content">
        <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-4">
          <div className="space-y-2">
            <Skeleton className="h-8 w-52 bg-muted" />
            <Skeleton className="h-4 w-80 bg-muted/70" />
          </div>
          <div className="flex gap-2">
            <Skeleton className="h-9 w-28 rounded-lg bg-muted" />
            <Skeleton className="h-9 w-32 rounded-lg bg-muted" />
          </div>
        </div>
        <div className="grid grid-cols-2 lg:grid-cols-4 gap-4">
          {[0, 1, 2, 3].map((idx) => (
            <Skeleton key={idx} className="h-28 rounded-2xl bg-card border border-border/40" />
          ))}
        </div>
        <Skeleton className="h-72 rounded-2xl bg-card border border-border/40" />
      </div>
    );
  }

  return (
    <motion.div
      initial={{ opacity: 0, y: 10 }}
      animate={{ opacity: 1, y: 0 }}
      transition={{ duration: 0.2, ease: "easeOut" }}
    >
      {children}
    </motion.div>
  );
}
