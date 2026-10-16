import fs from 'node:fs';
import path from 'node:path';
import { getContract, type Address, type Hex, type PublicClient, type WalletClient } from 'viem';
import { z } from 'zod';
import { mockERC20Abi, tenureHookAbi } from './abi';
import { deploymentsDir } from './paths';

const hex32 = z.string().regex(/^0x[0-9a-fA-F]{64}$/);
const addr = z.string().regex(/^0x[0-9a-fA-F]{40}$/);

export const deploymentSchema = z.object({
  chainId: z.number().int(),
  poolManager: addr,
  hook: addr,
  weth: addr,
  usdc: addr,
  poolSwapTest: addr.optional(),
  poolModifyLiquidityTest: addr.optional(),
  defaultPoolId: hex32.optional(),
  defaultStrategyId: z.number().int().optional(),
  blockDeployed: z.number().int().optional(),
});

export type Deployment = z.infer<typeof deploymentSchema>;

export const DEPLOYMENT_NAMES = ['local', 'unichain-sepolia', 'base-sepolia'] as const;
export type DeploymentName = (typeof DEPLOYMENT_NAMES)[number];

/** Reads `deployments/<name>.json` at runtime (so a fresh `make local` is picked up without regenerating). */
export function loadDeployment(name: DeploymentName | string, dir = deploymentsDir()): Deployment {
  const file = path.join(dir, `${name}.json`);
  if (!fs.existsSync(file)) throw new Error(`deployment not found: ${file}`);
  return deploymentSchema.parse(JSON.parse(fs.readFileSync(file, 'utf8')));
}

export function tryLoadDeployment(name: string, dir = deploymentsDir()): Deployment | undefined {
  try {
    return loadDeployment(name, dir);
  } catch {
    return undefined;
  }
}

export function tenureContract(
  address: Address,
  client: PublicClient | { public: PublicClient; wallet: WalletClient },
) {
  return getContract({ address, abi: tenureHookAbi, client: client as PublicClient });
}

export function erc20Contract(address: Address, client: PublicClient) {
  return getContract({ address, abi: mockERC20Abi, client });
}

/** Sample read used to prove the generated ABI typechecks: `getPool(poolId)`. */
export function readPool(client: PublicClient, hook: Address, poolId: Hex) {
  return client.readContract({
    address: hook,
    abi: tenureHookAbi,
    functionName: 'getPool',
    args: [poolId],
  });
}
