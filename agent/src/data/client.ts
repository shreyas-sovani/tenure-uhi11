import { createPublicClient, http, type PublicClient } from 'viem';

export function makeClient(url: string): PublicClient {
  return createPublicClient({
    transport: http(url, { timeout: 30_000, batch: { batchSize: 50, wait: 20 }, retryCount: 3 }),
  }) as PublicClient;
}
