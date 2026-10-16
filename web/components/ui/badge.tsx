import { cva, type VariantProps } from 'class-variance-authority';
import type { HTMLAttributes } from 'react';
import { cn } from '@/lib/utils';

const badgeVariants = cva(
  'inline-flex items-center rounded-sm border px-2 py-0.5 text-xs font-medium uppercase tracking-wider',
  {
    variants: {
      tone: {
        neutral: 'border-line text-muted',
        shadow: 'border-shadow/40 text-shadow bg-shadow/10',
        seeded: 'border-seeded/40 text-seeded bg-seeded/10',
        funded: 'border-funded/40 text-funded bg-funded/10',
        frozen: 'border-frozen/40 text-frozen bg-frozen/10',
        accent: 'border-accent/40 text-accent bg-accent/10',
      },
    },
    defaultVariants: { tone: 'neutral' },
  },
);

export interface BadgeProps
  extends HTMLAttributes<HTMLSpanElement>, VariantProps<typeof badgeVariants> {}

export function Badge({ className, tone, ...props }: BadgeProps) {
  return <span className={cn(badgeVariants({ tone }), className)} {...props} />;
}
