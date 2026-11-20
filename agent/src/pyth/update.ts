import type { Hex } from 'viem';
import { PYTH_ETH_USD_ID } from '../brains/pyth';

/** Ethereum Sepolia Pyth contract. Not the Unichain Sepolia address. */
export const SEPOLIA_PYTH = '0xDd24F84d36BF92C65F92307595335bdFab5Bbd21' as const;

export const pythCoreAbi = [
  {
    type: 'function',
    name: 'getUpdateFee',
    stateMutability: 'view',
    inputs: [{ name: 'updateData', type: 'bytes[]' }],
    outputs: [{ name: 'feeAmount', type: 'uint256' }],
  },
  {
    type: 'function',
    name: 'updatePriceFeeds',
    stateMutability: 'payable',
    inputs: [{ name: 'updateData', type: 'bytes[]' }],
    outputs: [],
  },
  {
    type: 'function',
    name: 'getPriceUnsafe',
    stateMutability: 'view',
    inputs: [{ name: 'id', type: 'bytes32' }],
    outputs: [
      {
        name: 'price',
        type: 'tuple',
        components: [
          { name: 'price', type: 'int64' },
          { name: 'conf', type: 'uint64' },
          { name: 'expo', type: 'int32' },
          { name: 'publishTime', type: 'uint256' },
        ],
      },
    ],
  },
] as const;

export interface HermesUpdate {
  updateData: Hex[];
  publishTime: number;
}

/** Latest ETH/USD update. Hermes returns 401 unless `Authorization: Bearer` is set. */
export function hermesLatestUrl(priceId: string = PYTH_ETH_USD_ID): string {
  const id = priceId.replace(/^0x/, '');
  return `https://hermes.pyth.network/v2/updates/price/latest?ids[]=${id}`;
}

/** Bearer token from `pyth_api_key` or `PYTH_API_KEY`. The key is not put in the URL. */
export function hermesRequestHeaders(
  env: Record<string, string | undefined>,
): Record<string, string> {
  const key = (env.pyth_api_key ?? env.PYTH_API_KEY ?? '').trim();
  const headers: Record<string, string> = {
    accept: 'application/json',
    'user-agent': 'tenure-keeper',
  };
  if (key) headers.authorization = `Bearer ${key}`;
  return headers;
}

function asHex(value: string): Hex {
  const body = value.startsWith('0x') ? value : `0x${value}`;
  if (!/^0x[0-9a-fA-F]+$/.test(body) || body.length < 4)
    throw new Error('Hermes update is not hex');
  return body as Hex;
}

/** Pull the binary update and publish time out of a Hermes v2 JSON body. */
export function parseHermesUpdate(body: unknown): HermesUpdate {
  if (!body || typeof body !== 'object') throw new Error('Hermes body is empty');
  const record = body as {
    binary?: { data?: unknown };
    parsed?: Array<{ price?: { publish_time?: number } }>;
  };
  const data = record.binary?.data;
  if (!Array.isArray(data) || data.length === 0)
    throw new Error('Hermes update has no binary data');
  const updateData = data.map((item) => {
    if (typeof item !== 'string') throw new Error('Hermes update is not a string');
    return asHex(item);
  });
  const publishTime = record.parsed?.[0]?.price?.publish_time;
  if (typeof publishTime !== 'number') throw new Error('Hermes update has no publish time');
  return { updateData, publishTime };
}
