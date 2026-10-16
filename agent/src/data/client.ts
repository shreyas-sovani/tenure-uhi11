import { createPublicClient, http, type PublicClient } from 'viem';

export function makeClient(url: string): PublicClient {
  return createPublicClient({
    transport: http(url, { timeout: 30_000, retryCount: 4, retryDelay: 400 }),
  }) as PublicClient;
}
