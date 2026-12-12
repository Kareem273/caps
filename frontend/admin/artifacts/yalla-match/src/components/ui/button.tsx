import * as React from "react"
import { Slot } from "@radix-ui/react-slot"
import { cva, type VariantProps } from "class-variance-authority"
import { cn } from "@/lib/utils"

const buttonVariants = cva(
  "inline-flex items-center justify-center whitespace-nowrap rounded-full text-sm font-medium ring-offset-background transition-all focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring focus-visible:ring-offset-2 disabled:pointer-events-none disabled:opacity-50 hover:-translate-y-[1px] hover:shadow-sm active:translate-y-[0px] active:shadow-none cursor-pointer",
  {
    variants: {
      variant: {
        default:
          "yalla-btn-primary font-semibold backdrop-blur-md",
        destructive:
          "bg-rose-500/15 backdrop-blur-md border border-rose-500/35 text-rose-700 dark:text-rose-300 hover:bg-rose-500/25",
        outline:
          "border border-border/70 dark:border-white/12 bg-card/70 dark:bg-white/[0.04] backdrop-blur-md text-foreground hover:bg-accent/70 dark:hover:bg-white/[0.09] hover:text-foreground shadow-xs",
        secondary:
          "bg-secondary/75 dark:bg-white/[0.06] backdrop-blur-md border border-border/50 dark:border-white/10 text-secondary-foreground hover:bg-secondary/90 dark:hover:bg-white/[0.11]",
        ghost: "hover:bg-accent/60 hover:text-accent-foreground hover:shadow-none hover:-translate-y-0",
        link: "text-emerald-600 dark:text-emerald-400 underline-offset-4 hover:underline hover:shadow-none hover:-translate-y-0",
      },
      size: {
        default: "h-10 px-4 py-2",
        sm: "h-9 rounded-full px-3 text-xs",
        lg: "h-11 rounded-full px-8",
        icon: "h-10 w-10",
      },
    },
    defaultVariants: {
      variant: "default",
      size: "default",
    },
  }
)

export interface ButtonProps
  extends React.ButtonHTMLAttributes<HTMLButtonElement>,
    VariantProps<typeof buttonVariants> {
  asChild?: boolean
}

const Button = React.forwardRef<HTMLButtonElement, ButtonProps>(
  ({ className, variant, size, asChild = false, ...props }, ref) => {
    const Comp = asChild ? Slot : "button"
    return (
      <Comp
        className={cn(buttonVariants({ variant, size, className }))}
        ref={ref}
        {...props}
      />
    )
  }
)
Button.displayName = "Button"

export { Button, buttonVariants }
