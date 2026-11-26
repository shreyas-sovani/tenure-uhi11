'use client';

import { useBlock, useReadContract } from 'wagmi';
import type { Address } from 'viem';
import { Badge } from '@/components/ui/badge';
import type { StageName } from '@agent/ux/reasons';
import { tenureHookAbi } from '@/lib/abi';
import { useTenure } from '@/lib/useTenure';

const ZERO = '0x0000000000000000000000000000000000000000' as Address;

const badgeShape = 'rounded-[4px] normal-case tracking-normal';

function hasBondedShares(stage: StageName): boolean {
  return stage === 'Seeded' || stage === 'Funded' || stage === 'Frozen' || stage === 'Retired';
}

export function BondBadge({
  strategyId,
  stage,
  unbondAt,
  live,
}: {
  strategyId: string;
  stage: StageName;
  unbondAt: number;
  live: boolean;
}) {
  const { hook } = useTenure();
  const parsable = /^\d+$/.test(strategyId);
  const id = parsable ? BigInt(strategyId) : 0n;
  const relevant = hasBondedShares(stage);
  const readEnabled = live && hook !== undefined && relevant && parsable;
  const onChain = useReadContract({
    address: hook ?? ZERO,
    abi: tenureHookAbi,
    functionName: 'getStrategy',
    args: [id],
    query: { enabled: readEnabled },
  });
  const cooldown = stage === 'Frozen' || stage === 'Retired';
  const blockEnabled = live && hook !== undefined && cooldown;
  const block = useBlock({ query: { enabled: blockEnabled } });

  if (!relevant) return null;

  if (!live) {
    if (stage === 'Seeded' || stage === 'Funded')
      return (
        <Badge tone="accent" className={badgeShape}>
          Bond locked
        </Badge>
      );
    if (unbondAt === 0) return null;
    return <Badge tone="accent" className={badgeShape}>{`Bond locked until ${unbondAt}`}</Badge>;
  }

  if (readEnabled && (onChain.isLoading || onChain.isPending)) {
    return (
      <Badge role="status" className={badgeShape}>
        Reading bond
      </Badge>
    );
  }

  const chain = onChain.data;
  if (!chain || chain.bondedShares === 0n) return null;

  if (cooldown) {
    const until = onChain.isSuccess ? chain.unbondAt : BigInt(unbondAt);
    if (!block.data) {
      if (blockEnabled && (block.isLoading || block.isPending)) {
        return (
          <Badge role="status" className={badgeShape}>
            Reading bond
          </Badge>
        );
      }
      return null;
    }
    if (block.data.timestamp < until) {
      return (
        <Badge
          tone="accent"
          className={badgeShape}
        >{`Bond locked until ${until.toString()}`}</Badge>
      );
    }
    if (block.data.timestamp >= until && chain.bondedShares > 0n) {
      return (
        <Badge tone="funded" className={badgeShape}>
          Bond ready to unbond
        </Badge>
      );
    }
    return null;
  }

  if ((stage === 'Seeded' || stage === 'Funded') && chain.bondedShares > 0n) {
    return (
      <Badge tone="accent" className={badgeShape}>
        Bond locked
      </Badge>
    );
  }

  return null;
}
