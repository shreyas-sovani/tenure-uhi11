'use client';

import { useChainId, usePublicClient } from 'wagmi';
import { tenureHookAbi } from './abi';
import { getDeployment, type TenureDeployment } from './addresses';
import { defaultChainId } from './chains';
import { isMock } from './mock';

export interface TenureContext {
  chainId: number;
  mock: boolean;
  deployment: TenureDeployment | undefined;
  hook: TenureDeployment['hook'] | undefined;
  abi: typeof tenureHookAbi;
  /** True when we can read the chain (a deployment exists for the active chain, not in mock mode). */
  ready: boolean;
}

/** Resolves the active chain's Tenure deployment + typed ABI. Mock mode never touches a chain. */
export function useTenure(): TenureContext {
  const walletChain = useChainId();
  const chainId = walletChain ?? defaultChainId();
  const mock = isMock();
  const deployment = getDeployment(chainId);
  return {
    chainId,
    mock,
    deployment,
    hook: deployment?.hook,
    abi: tenureHookAbi,
    ready: !mock && deployment !== undefined,
  };
}

/** Typed sample read: `getPool(poolId)` through wagmi's public client. */
export function usePublicTenureClient() {
  const { chainId } = useTenure();
  return usePublicClient({ chainId });
}
