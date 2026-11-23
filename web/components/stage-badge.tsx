import { Badge } from '@/components/ui/badge';
import type { StageName } from '@agent/ux/reasons';

const tone: Record<StageName, 'shadow' | 'seeded' | 'funded' | 'frozen' | 'neutral'> = {
  None: 'neutral',
  Shadow: 'shadow',
  Seeded: 'seeded',
  Funded: 'funded',
  Frozen: 'frozen',
  Retired: 'neutral',
};

export function StageBadge({ stage }: { stage: StageName }) {
  return (
    <Badge tone={tone[stage]} className="rounded-[4px] normal-case tracking-normal">
      {stage}
    </Badge>
  );
}
