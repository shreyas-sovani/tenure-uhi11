import type { Hex } from 'viem';

/** Wait for a send, then reread the views that decide the next button. */
export async function refreshAfterSend(
  hash: Hex,
  wait: (hash: Hex) => Promise<'success' | 'reverted'>,
  refetch: Array<() => Promise<unknown>>,
): Promise<void> {
  const status = await wait(hash);
  if (status !== 'success') throw new Error('transaction reverted');
  await Promise.all(refetch.map((read) => read()));
}
