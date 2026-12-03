/** MetaMask throws this when a delegated account sends on a chain it will not treat as EIP-7702. */
export function isEip7702ChainError(err: unknown): boolean {
  const message = err instanceof Error ? err.message : String(err);
  return message.toLowerCase().includes('does not support eip-7702');
}
