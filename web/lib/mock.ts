/** Mock mode renders from fixtures/ so UI work never blocks on contracts (NEXT_PUBLIC_MOCK=1). */
export function isMock(): boolean {
  return process.env.NEXT_PUBLIC_MOCK === '1';
}
