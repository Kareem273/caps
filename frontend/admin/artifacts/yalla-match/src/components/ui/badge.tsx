import * as React from "react"
import { cva, type VariantProps } from "class-variance-authority"
import { cn } from "@/lib/utils"

const badgeVariants = cva(
  "inline-flex items-center rounded-full border px-2.5 py-0.5 text-xs font-semibold backdrop-blur-md transition-colors focus:outline-none focus:ring-2 focus:ring-ring focus:ring-offset-2",
  {
    variants: {
      variant: {
        default:
          "border-emerald-500/35 bg-emerald-500/18 text-emerald-700 dark:text-emerald-300 shadow-xs",
        secondary:
          "border-border/60 dark:border-white/12 bg-secondary/75 dark:bg-white/[0.07] text-secondary-foreground",
        destructive:
          "border-rose-500/35 bg-rose-500/15 text-rose-700 dark:text-rose-300",
        outline: "border-border/70 dark:border-white/14 bg-card/55 dark:bg-white/[0.04] text-foreground",
        success: "border-emerald-500/35 bg-emerald-500/15 text-emerald-700 dark:text-emerald-300",
        warning: "border-amber-500/35 bg-amber-500/15 text-amber-700 dark:text-amber-300",
      },
    },
    defaultVariants: {
      variant: "default",
    },
  }
)

export interface BadgeProps
  extends React.HTMLAttributes<HTMLDivElement>,
    VariantProps<typeof badgeVariants> {}

function Badge({ className, variant, ...props }: BadgeProps) {
  return (
    <div className={cn(badgeVariants({ variant }), className)} {...props} />
  )
}

export { Badge, badgeVariants }
