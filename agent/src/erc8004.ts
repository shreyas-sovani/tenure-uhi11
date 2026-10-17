/** ERC-8004 register helper (P1 S7). Builds the arguments; the live call needs Base Sepolia funds. */
export function registerPlan(uri: string): { method: 'register(string)'; uri: string } {
  const u = uri.trim();
  if (!u.startsWith('https://') && !u.startsWith('ipfs://')) {
    throw new Error('uri must start with https:// or ipfs://');
  }
  return { method: 'register(string)', uri: u };
}

export const ERC8004_IDENTITY_BASE_SEPOLIA = '0x8004A818BFB912233c491871b3d84c89A494BD9e';
export const ERC8004_REPUTATION_BASE_SEPOLIA = '0x8004B663056A597Dffe9eCcC1965A193B7388713';
