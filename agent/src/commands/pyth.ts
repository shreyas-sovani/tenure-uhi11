import type { Command } from 'commander';
import { createPublicClient, createWalletClient, http, type Hex } from 'viem';
import { privateKeyToAccount } from 'viem/accounts';
import { anvil } from 'viem/chains';
import { makeLogger } from '../log';
import {
  hermesLatestUrl,
  hermesRequestHeaders,
  parseHermesUpdate,
  pythCoreAbi,
  SEPOLIA_PYTH,
} from '../pyth/update';

function keeperAccount() {
  const key = process.env.KEEPER_PRIVATE_KEY;
  if (!key) throw new Error('missing KEEPER_PRIVATE_KEY in the environment');
  return privateKeyToAccount(key as Hex);
}

export function registerPyth(program: Command): void {
  program
    .command('pyth-push')
    .description('Fetch the Hermes ETH/USD update and call Pyth updatePriceFeeds')
    .option('--rpc <url>', 'rpc url', 'https://ethereum-sepolia-rpc.publicnode.com')
    .option('--pyth <address>', 'Pyth contract', SEPOLIA_PYTH)
    .action(async (o: { rpc: string; pyth: string }) => {
      const log = makeLogger('pyth');
      const res = await fetch(hermesLatestUrl(), { headers: hermesRequestHeaders(process.env) });
      if (!res.ok) throw new Error(`Hermes HTTP ${res.status}`);
      const update = parseHermesUpdate(await res.json());
      const account = keeperAccount();
      const transport = http(o.rpc);
      const publicClient = createPublicClient({ chain: anvil, transport });
      const wallet = createWalletClient({ account, chain: anvil, transport });
      const fee = await publicClient.readContract({
        address: o.pyth as Hex,
        abi: pythCoreAbi,
        functionName: 'getUpdateFee',
        args: [update.updateData],
      });
      const hash = await wallet.writeContract({
        address: o.pyth as Hex,
        abi: pythCoreAbi,
        functionName: 'updatePriceFeeds',
        args: [update.updateData],
        value: fee,
        account,
        chain: anvil,
      });
      const receipt = await publicClient.waitForTransactionReceipt({ hash });
      log.info(
        { hash, status: receipt.status, fee: fee.toString(), publishTime: update.publishTime },
        'updatePriceFeeds',
      );
      if (receipt.status !== 'success')
        throw new Error(`updatePriceFeeds receipt ${receipt.status}`);
    });
}
