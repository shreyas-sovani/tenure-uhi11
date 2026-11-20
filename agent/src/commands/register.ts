import { decodeEventLog, type Address, type Hex } from 'viem';
import type { Command } from 'commander';
import { mockERC20Abi, tenureHookAbi } from '../abi';
import { encodeVolbandParams } from '../brains/volband';
import { loadDeployment, type DeploymentName } from '../contracts';
import { ANVIL_TEST_KEY_1 } from '../eip712';
import { makeLogger } from '../log';
import { fitTargetToPolicy } from '../policy';
import { ZERO_ADDRESS, backtestDeclaration, parseWad, registerArgs } from '../register';
import { privateKeyToAccount } from 'viem/accounts';
import { createPublicClient, createWalletClient, http, maxUint256 } from 'viem';
import { anvil } from 'viem/chains';

function operatorKey(rpc: string): Hex {
  const key = process.env.OPERATOR_PRIVATE_KEY ?? process.env.FLOW_PRIVATE_KEY;
  if (key) return key as Hex;
  if (rpc.includes('127.0.0.1') || rpc.includes('localhost')) return ANVIL_TEST_KEY_1;
  throw new Error('set OPERATOR_PRIVATE_KEY (or FLOW_PRIVATE_KEY)');
}

export function registerRegister(program: Command): void {
  program
    .command('register')
    .description(
      'Open a Shadow strategy: approve bondReg of the quote token, then registerStrategy',
    )
    .option('--pool <id>', 'pool id; defaults to deployments defaultPoolId')
    .option('--fee <bps>', 'performance fee bps', '500')
    .option('--operator <address>', 'operator; defaults to the signer')
    .option('--program <addr>', 'volband, or an address. Omit for an intent-managed strategy')
    .option('--lower <tick>', 'initial lower tick; default is a band around valuation')
    .option('--upper <tick>', 'initial upper tick')
    .option('--core <bps>', 'core weight', '10000')
    .option('--k <n>', 'volband k (WAD multiplier)', '3')
    .option('--horizon <blocks>', 'volband horizon', '3600')
    .option('--tau <wad>', 'volband tau', '0.5')
    .option('--min-half <ticks>', 'volband min half-width', '600')
    .option('--max-half <ticks>', 'volband max half-width', '6000')
    .option('--backtest <bytes32>', 'declared backtest hash')
    .option('--claimed-alpha <bps>', 'declared backtest alpha in bps')
    .option('--claimed-dd <bps>', 'declared backtest max drawdown in bps')
    .option('--deployment <name>', 'deployments/<name>.json', 'local')
    .option('--rpc <url>', 'rpc url', 'http://127.0.0.1:8545')
    .action(
      async (o: {
        pool?: string;
        fee: string;
        operator?: string;
        program?: string;
        lower?: string;
        upper?: string;
        core: string;
        k: string;
        horizon: string;
        tau: string;
        minHalf: string;
        maxHalf: string;
        deployment: string;
        rpc: string;
        backtest?: string;
        claimedAlpha?: string;
        claimedDd?: string;
      }) => {
        const log = makeLogger('register');
        const dep = loadDeployment(o.deployment as DeploymentName);
        const poolId = (o.pool ?? dep.defaultPoolId) as Hex | undefined;
        if (!poolId) throw new Error('pass --pool or set defaultPoolId in the deployment');
        const account = privateKeyToAccount(operatorKey(o.rpc));
        const transport = http(o.rpc);
        const publicClient = createPublicClient({ chain: anvil, transport });
        const wallet = createWalletClient({ account, chain: anvil, transport });
        const hook = dep.hook as Address;
        const pool = await publicClient.readContract({
          address: hook,
          abi: tenureHookAbi,
          functionName: 'getPool',
          args: [poolId],
        });
        const [valTick] = await publicClient.readContract({
          address: hook,
          abi: tenureHookAbi,
          functionName: 'getValuation',
          args: [poolId],
        });
        const spacing = Number(pool.key.tickSpacing);
        const band = fitTargetToPolicy({
          tickLower: o.lower !== undefined ? Number(o.lower) : Number(valTick) - 600,
          tickUpper: o.upper !== undefined ? Number(o.upper) : Number(valTick) + 600,
          spacing,
          valTick: Number(valTick),
          minWidth: Number(pool.policy.minWidth),
          maxWidth: Number(pool.policy.maxWidth),
        });
        let program: Address = ZERO_ADDRESS;
        let programParams: Hex = '0x';
        if (o.program && o.program !== '0' && o.program.toLowerCase() !== ZERO_ADDRESS) {
          program =
            o.program === 'volband'
              ? await publicClient.readContract({
                  address: hook,
                  abi: tenureHookAbi,
                  functionName: 'defaultProgram',
                })
              : (o.program as Address);
          programParams = encodeVolbandParams({
            kWad: parseWad(o.k),
            horizonBlocks: BigInt(o.horizon),
            tauWad: parseWad(o.tau),
            minHalf: Number(o.minHalf),
            maxHalf: Number(o.maxHalf),
            coreWeightBps: Number(o.core),
          });
        }
        const quote = (pool.quoteIsCurrency0 ? pool.key.currency0 : pool.key.currency1) as Address;
        const bond = pool.ladder.bondReg;
        const allowance = await publicClient.readContract({
          address: quote,
          abi: mockERC20Abi,
          functionName: 'allowance',
          args: [account.address, hook],
        });
        if (allowance < bond) {
          const approveHash = await wallet.writeContract({
            address: quote,
            abi: mockERC20Abi,
            functionName: 'approve',
            args: [hook, maxUint256],
            account,
            chain: anvil,
          });
          await publicClient.waitForTransactionReceipt({ hash: approveHash });
          log.info({ approveHash, bond: bond.toString() }, 'approved quote bond');
        }
        const args = registerArgs({
          pool: poolId,
          manager: account.address,
          operator: (o.operator as Address | undefined) ?? account.address,
          program,
          programParams,
          lower: band.tickLower,
          upper: band.tickUpper,
          coreWeightBps: Number(o.core),
          perfFeeBps: Number(o.fee),
          ...backtestDeclaration({ hash: o.backtest, alpha: o.claimedAlpha, dd: o.claimedDd }),
        });
        const hash = await wallet.writeContract({
          address: hook,
          abi: tenureHookAbi,
          functionName: 'registerStrategy',
          args: [args],
          account,
          chain: anvil,
        });
        const receipt = await publicClient.waitForTransactionReceipt({ hash });
        let strategyId: bigint | undefined;
        for (const entry of receipt.logs) {
          try {
            const ev = decodeEventLog({
              abi: tenureHookAbi,
              data: entry.data,
              topics: entry.topics,
            });
            if (ev.eventName === 'StrategyRegistered') strategyId = ev.args.id;
          } catch {
            // other contracts' logs
          }
        }
        if (strategyId === undefined)
          throw new Error(`register mined ${hash} without StrategyRegistered`);
        log.info(
          { hash, strategyId: strategyId.toString(), lower: band.tickLower, upper: band.tickUpper },
          'registered',
        );
        console.log(JSON.stringify({ strategyId: strategyId.toString(), hash }));
      },
    );
}
